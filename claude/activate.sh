#!/usr/bin/env bash
# Links Claude Code files from the vault into ~/.claude. Idempotent. Never deletes.
# Usage: activate.sh [--merge-claude-settings]
# Env: HOME (target), CLAUDE_SRC_DIR (dir holding settings.base.json and hooks/, default: this script's dir)
set -euo pipefail

SRC="${CLAUDE_SRC_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
CLAUDE_DIR="$HOME/.claude"
VAULT="$CLAUDE_DIR/vault"
SKILLS=(spec-then-plan execute-plan future infodump)
STAMP="$(date +%Y%m%d-%H%M%S)"
CHANGES=0

say() { printf 'claude: %s\n' "$*"; }
changed() { CHANGES=$((CHANGES + 1)); say "$*"; }

# Copy src to dst only when different. dst is ours, so refreshing it is fine.
refresh() {
  local src="$1" dst="$2" mode="${3:-644}"
  if [ ! -f "$dst" ] || ! cmp -s "$src" "$dst"; then
    install -m "$mode" "$src" "$dst"
    changed "wrote $dst"
  fi
}

# link <target> <linkpath>: create, or move a different existing path aside first.
link() {
  local target="$1" path="$2"
  if [ -L "$path" ] && [ "$(readlink "$path")" = "$target" ]; then
    return 0
  fi
  if [ -e "$path" ] || [ -L "$path" ]; then
    mv "$path" "$path.bak-$STAMP"
    changed "moved existing $path to $path.bak-$STAMP"
  fi
  ln -s "$target" "$path"
  changed "linked $path -> $target"
}

merge_settings() {
  local settings="$CLAUDE_DIR/settings.json"
  command -v jq >/dev/null 2>&1 || { say "jq is required for --merge-claude-settings"; return 1; }
  if [ ! -f "$settings" ]; then
    say "no settings.json to merge into"
    return 0
  fi
  if grep -q 'vault-check.sh' "$settings"; then
    say "settings.json already has the vault hook"
    return 0
  fi
  local backup="$settings.bak-$STAMP"
  if ! cp -p "$settings" "$backup" || ! cmp -s "$settings" "$backup"; then
    say "backup failed, not touching settings.json"
    return 1
  fi
  local tmp
  tmp="$(mktemp "$CLAUDE_DIR/settings.json.XXXXXX")"
  if jq --slurpfile base "$SRC/settings.base.json" \
       '.hooks.SessionStart = ((.hooks.SessionStart // []) + $base[0].hooks.SessionStart)' \
       "$settings" > "$tmp"; then
    cat "$tmp" > "$settings"
    rm -f "$tmp"
    changed "merged vault hook into settings.json (backup: $backup)"
  else
    rm -f "$tmp"
    say "merge failed, settings.json untouched"
    return 1
  fi
}

main() {
  local merge=0
  for arg in "$@"; do
    case "$arg" in
      --merge-claude-settings) merge=1 ;;
      *) say "unknown argument: $arg"; return 2 ;;
    esac
  done

  mkdir -p "$CLAUDE_DIR/skills" "$CLAUDE_DIR/hooks"

  # Ours: always refreshed.
  refresh "$SRC/settings.base.json" "$CLAUDE_DIR/settings.base.json"
  refresh "$SRC/hooks/vault-check.sh" "$CLAUDE_DIR/hooks/vault-check.sh" 755

  # settings.json is the user's. Only create it when absent.
  if [ ! -e "$CLAUDE_DIR/settings.json" ]; then
    cp "$CLAUDE_DIR/settings.base.json" "$CLAUDE_DIR/settings.json"
    changed "created settings.json from base"
  elif ! grep -q 'vault-check.sh' "$CLAUDE_DIR/settings.json" && [ "$merge" -eq 0 ]; then
    say "settings.json exists; base is at settings.base.json; run bootstrap.sh --merge-claude-settings to add the hook"
  fi

  # Links only make sense once the vault is cloned; otherwise we would move a real file aside for nothing.
  if [ -d "$VAULT/.git" ] || [ -d "$VAULT/claude" ]; then
    if [ -e "$VAULT/claude/CLAUDE.md" ]; then
      link "$VAULT/claude/CLAUDE.md" "$CLAUDE_DIR/CLAUDE.md"
    else
      say "vault has no claude/CLAUDE.md, skipping CLAUDE.md link"
    fi
    local s
    for s in "${SKILLS[@]}"; do
      if [ -e "$VAULT/skills/$s" ]; then
        link "$VAULT/skills/$s" "$CLAUDE_DIR/skills/$s"
      else
        say "vault has no skills/$s, skipping"
      fi
    done
  else
    say "vault not cloned yet, skipping links"
  fi

  if [ "$merge" -eq 1 ]; then
    merge_settings
  fi

  if [ "$CHANGES" -eq 0 ]; then
    say "no changes"
  fi
}

main "$@"
