#!/usr/bin/env bash
# One command to set up this machine: Nix, SSH key, vault, and the nix-config environment.
# Usage: bootstrap.sh [--yes] [--dry-run] [--merge-claude-settings] [--empty-passphrase]
#   --yes                    answer yes to the install and switch prompts (never sets an empty SSH passphrase)
#   --empty-passphrase       make the SSH key with an empty passphrase (otherwise ssh-keygen asks)
#   --dry-run                print the stages, change nothing
#   --merge-claude-settings  add the SessionStart hook to an existing ~/.claude/settings.json (backup first)
# Env overrides (mostly for tests):
#   BOOTSTRAP_HOST             host name from hosts.nix (default: mac on Darwin, linux-pc on Linux)
#   BOOTSTRAP_NIX_INSTALL_CMD  command that installs Nix (default: Determinate Systems installer)
#   BOOTSTRAP_VAULT_REPO       vault clone URL (default: git@github.com:BrianAllenGit/vault.git)
# Every stage is idempotent and prints ok, skip or done. Never deletes anything.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VAULT_REPO="${BOOTSTRAP_VAULT_REPO:-git@github.com:BrianAllenGit/vault.git}"
VAULT_DIR="$HOME/.claude/vault"
KEY="$HOME/.ssh/id_ed25519"
DEFAULT_INSTALL_CMD='curl --proto =https --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install'
NIX_INSTALL_CMD="${BOOTSTRAP_NIX_INSTALL_CMD:-$DEFAULT_INSTALL_CMD}"

YES=0
DRY=0
MERGE=0
EMPTY_PASS=0
SUMMARY=()

say() { printf '%s\n' "$*"; }
stage() { printf '[%s] %s: ' "$1" "$2"; }
note() { SUMMARY+=("$*"); }

# Flakes are off by default in the upstream installer. Enable them for this run only (no file written).
export NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG
}experimental-features = nix-command flakes"

nixc() { nix "$@"; }

usage() { sed -n '2,13p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

parse_args() {
  local arg
  for arg in "$@"; do
    case "$arg" in
      --yes) YES=1 ;;
      --dry-run) DRY=1 ;;
      --empty-passphrase) EMPTY_PASS=1 ;;
      --merge-claude-settings) MERGE=1 ;;
      -h|--help) usage; exit 0 ;;
      *) say "unknown argument: $arg"; usage; exit 2 ;;
    esac
  done
}

source_nix_profile() {
  local f
  for f in /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh "$HOME/.nix-profile/etc/profile.d/nix.sh"; do
    # shellcheck disable=SC1090
    if [ -e "$f" ]; then . "$f"; fi
  done
}

# Stage 1
detect_os() {
  stage 1 "detect OS"
  case "$(uname -s)" in
    Darwin) OS=Darwin; HOST="${BOOTSTRAP_HOST:-mac}" ;;
    Linux) OS=Linux; HOST="${BOOTSTRAP_HOST:-linux-pc}" ;;
    *) say "unsupported OS $(uname -s)"; exit 1 ;;
  esac
  say "ok ($OS, host $HOST)"
}

# Stage 2
ensure_nix() {
  stage 2 "nix"
  source_nix_profile
  if command -v nix >/dev/null 2>&1; then
    say "skip (already installed)"
    return 0
  fi
  if [ "$DRY" -eq 1 ]; then
    say "would ask to install Nix with: $NIX_INSTALL_CMD"
    return 0
  fi
  say "not installed"
  if [ "$YES" -eq 0 ]; then
    if [ ! -t 0 ]; then
      say "Install Nix? This changes the OS. No terminal to ask on, so stopping. Re-run in a terminal, or pass --yes. Nothing was changed."
      exit 1
    fi
    local answer=""
    read -r -p "Install Nix? This changes the OS. [y/N] " answer
    case "$answer" in
      y|Y|yes|YES) ;;
      *) say "Install Nix declined. Nothing was changed."; exit 1 ;;
    esac
  fi
  bash -c "$NIX_INSTALL_CMD"
  source_nix_profile
  if ! command -v nix >/dev/null 2>&1; then
    say "Nix installed but not on PATH. Open a new shell and re-run bootstrap.sh."
    exit 1
  fi
  say "done (nix installed)"
  note "installed Nix"
}

# Stage 3
ensure_ssh_key() {
  stage 3 "ssh key"
  if [ -e "$KEY" ]; then
    say "skip ($KEY exists)"
  elif [ "$DRY" -eq 1 ]; then
    say "would run ssh-keygen -t ed25519"
    return 0
  else
    mkdir -p "$HOME/.ssh"
    chmod 700 "$HOME/.ssh"
    if [ "$EMPTY_PASS" -eq 1 ]; then
      ssh-keygen -q -t ed25519 -N "" -C "$(whoami)@$(hostname)" -f "$KEY"
    elif [ -t 0 ]; then
      ssh-keygen -t ed25519 -C "$(whoami)@$(hostname)" -f "$KEY"
    else
      say "no terminal to ask for a passphrase. Re-run in a terminal, or pass --empty-passphrase. Nothing was changed."
      exit 1
    fi
    say "done"
    note "created SSH key $KEY"
  fi
  if [ -e "$KEY.pub" ]; then
    say "    public key (safe to share): $(cat "$KEY.pub")"
    say "    to trust this machine everywhere: save that line as $REPO/pubkeys/$HOST.pub, commit it, and add it at github.com/settings/keys"
  fi
}

github_ssh_ok() {
  local out
  out="$(ssh -T -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 git@github.com 2>&1 || true)"
  printf '%s' "$out" | grep -q "successfully authenticated"
}

# Stage 4
ensure_vault() {
  stage 4 "vault"
  if [ -d "$VAULT_DIR/.git" ]; then
    say "skip (already cloned)"
    return 0
  fi
  if [ "$DRY" -eq 1 ]; then
    say "would clone $VAULT_REPO to $VAULT_DIR once GitHub SSH works"
    return 0
  fi
  if github_ssh_ok; then
    mkdir -p "$(dirname "$VAULT_DIR")"
    git clone "$VAULT_REPO" "$VAULT_DIR"
    say "done"
    note "cloned the vault"
  else
    say "GitHub SSH is not set up yet. One step: add the public key above at github.com/settings/keys, then run bootstrap.sh again. Continuing without the vault."
    note "vault not cloned (GitHub SSH not authorised yet)"
  fi
}

# Print the exact command, then ask unless --yes. No terminal and no --yes means stop.
confirm_switch() {
  say ""
  say "    will run: $*"
  [ "$YES" -eq 1 ] && return 0
  if [ ! -t 0 ]; then
    say "    No terminal to confirm on, so stopping. Re-run in a terminal, or pass --yes. Nothing was switched."
    exit 1
  fi
  local answer=""
  read -r -p "    Run it? [y/N] " answer
  case "$answer" in
    y|Y|yes|YES) ;;
    *) say "    Declined. Nothing was switched."; exit 1 ;;
  esac
}

current_home_path() {
  readlink -f "$HOME/.local/state/home-manager/gcroots/current-home" 2>/dev/null || true
}

# Stage 5
apply_config() {
  stage 5 "apply config"
  if [ "$DRY" -eq 1 ]; then
    if [ "$OS" = Darwin ]; then
      say "would run: sudo darwin-rebuild switch --flake $REPO#$HOST"
    else
      say "would run: nix run $REPO#home-manager -- switch -b bak --flake $REPO#<user>@$HOST"
    fi
    return 0
  fi
  if ! command -v nix >/dev/null 2>&1; then
    say "skip (no nix)"
    return 0
  fi
  if [ "$OS" = Darwin ]; then
    local sys
    sys="$(nixc build "$REPO#darwinConfigurations.$HOST.system" --no-link --print-out-paths)"
    if [ "$(readlink -f /run/current-system 2>/dev/null || true)" = "$sys" ]; then
      say "skip (already at $sys)"
    else
      if command -v darwin-rebuild >/dev/null 2>&1; then
        confirm_switch sudo darwin-rebuild switch --flake "$REPO#$HOST"
        sudo darwin-rebuild switch --flake "$REPO#$HOST"
      else
        confirm_switch sudo nix run nix-darwin -- switch --flake "$REPO#$HOST"
        sudo env NIX_CONFIG="$NIX_CONFIG" "$(command -v nix)" run nix-darwin -- switch --flake "$REPO#$HOST"
      fi
      say "done"
      note "applied darwin config $HOST"
    fi
  else
    local user attr new
    user="$(nixc eval --raw --file "$REPO/hosts.nix" "$HOST.user")"
    attr="$REPO#homeConfigurations.\"$user@$HOST\".activationPackage"
    new="$(nixc build "$attr" --no-link --print-out-paths)"
    if [ "$(current_home_path)" = "$new" ]; then
      say "skip (already at $new)"
    else
      confirm_switch nix run "$REPO#home-manager" -- switch -b bak --flake "$REPO#$user@$HOST"
      nixc run "$REPO#home-manager" -- switch -b bak --flake "$REPO#$user@$HOST"
      say "done"
      note "applied home config $user@$HOST"
    fi
  fi
}

# Claude links run every time: they depend on the vault, which may have appeared since the last apply.
claude_links() {
  printf '[5b] claude links: '
  if [ "$DRY" -eq 1 ]; then
    say "would run claude/activate.sh$([ "$MERGE" -eq 1 ] && printf " --merge-claude-settings")"
    return 0
  fi
  local args=()
  [ "$MERGE" -eq 1 ] && args+=(--merge-claude-settings)
  say ""
  bash "$REPO/claude/activate.sh" ${args[@]+"${args[@]}"} | sed 's/^/    /'
}

# Stage 6
summary() {
  stage 6 "summary"
  if [ "${#SUMMARY[@]}" -eq 0 ]; then
    say "nothing changed"
  else
    say ""
    local line
    for line in "${SUMMARY[@]}"; do say "    - $line"; done
  fi
}

main() {
  parse_args "$@"
  detect_os
  ensure_nix
  ensure_ssh_key
  ensure_vault
  apply_config
  claude_links
  summary
}

main "$@"
