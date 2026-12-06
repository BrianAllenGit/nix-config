#!/usr/bin/env bash
# Fails on identifiers that this repo moved away from. Placeholders may appear only in hosts.nix and README.md.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 2
git -c safe.directory='*' rev-parse --git-dir >/dev/null 2>&1 || { echo "stale-grep: not a git repo" >&2; exit 2; }
FOUND=0

scan() {
  local label="$1" pattern="$2" hits
  hits="$(git -c safe.directory='*' grep -nE -e "$pattern" -- . ':(exclude)scripts/stale-grep.sh' ':(exclude)wezterm.lua' || true)"
  if [ -n "$hits" ]; then
    printf 'STALE (%s):\n%s\n' "$label" "$hits"
    FOUND=1
  fi
}

scan 'old Linux output' 'homeConfigurations\."brianallen"|\.#brianallen'
# shellcheck disable=SC2088 # the tilde is a literal pattern here
scan 'old clone path' '~/dotfiles|/dotfiles/'
scan 'old distro wording' 'Linux Mint'

hits="$(git -c safe.directory='*' grep -nE 'TODO-ZT-IP' -- . ':(exclude)hosts.nix' ':(exclude)README.md' ':(exclude)scripts/stale-grep.sh' ':(exclude)modules/ssh.nix' ':(exclude)lib/sshBlocks.nix' ':(exclude)flake.nix' || true)"
if [ -n "$hits" ]; then printf 'STALE (placeholder outside hosts.nix/README):\n%s\n' "$hits"; FOUND=1; fi

[ "$FOUND" -eq 0 ] && echo "stale grep: clean"
exit "$FOUND"
