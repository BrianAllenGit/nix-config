#!/usr/bin/env bash
# Tests claude/activate.sh and claude/hooks/vault-check.sh in throwaway HOMEs. No Nix needed.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ACT="$ROOT/claude/activate.sh"
HOOK="$ROOT/claude/hooks/vault-check.sh"
FAILS=0
TMPS=()

pass() { printf 'PASS %s\n' "$1"; }
fail() { printf 'FAIL %s\n' "$1"; FAILS=$((FAILS + 1)); }
cleanup() { rm -rf "${TMPS[@]}"; }
trap cleanup EXIT

new_home() {
  local h
  h="$(mktemp -d)"
  TMPS+=("$h")
  mkdir -p "$h/.claude/vault/.git" "$h/.claude/vault/claude" "$h/.claude/vault/skills"
  echo "# stub" > "$h/.claude/vault/claude/CLAUDE.md"
  local s
  for s in spec-then-plan execute-plan future infodump; do mkdir -p "$h/.claude/vault/skills/$s"; done
  echo "$h"
}

# 1. Empty home with stub vault: links created, settings.json equals base.
h="$(new_home)"
HOME="$h" bash "$ACT" >/dev/null
if [ "$(readlink "$h/.claude/CLAUDE.md")" = "$h/.claude/vault/claude/CLAUDE.md" ] \
  && [ "$(readlink "$h/.claude/skills/infodump")" = "$h/.claude/vault/skills/infodump" ] \
  && cmp -s "$h/.claude/settings.json" "$h/.claude/settings.base.json"; then
  pass "1 links created and settings.json equals base"
else
  fail "1 links created and settings.json equals base"
fi

# 2. Existing settings.json is left byte-identical.
h="$(new_home)"
echo '{"permissions":{"allow":["X"]}}' > "$h/.claude/settings.json"
before="$(sha256sum < "$h/.claude/settings.json")"
HOME="$h" bash "$ACT" >/dev/null
after="$(sha256sum < "$h/.claude/settings.json")"
if [ "$before" = "$after" ]; then pass "2 existing settings.json unchanged"; else fail "2 existing settings.json unchanged"; fi
settings_home="$h"

# 3. Existing regular CLAUDE.md is moved aside, link in place.
h="$(new_home)"
echo "old" > "$h/.claude/CLAUDE.md"
HOME="$h" bash "$ACT" >/dev/null
if [ -L "$h/.claude/CLAUDE.md" ] && grep -qx old "$h"/.claude/CLAUDE.md.bak-*; then
  pass "3 existing CLAUDE.md backed up and linked"
else
  fail "3 existing CLAUDE.md backed up and linked"
fi

# 4. Second run: "no changes", no new .bak files.
n1="$(find "$h/.claude" -maxdepth 1 -name '*.bak-*' | wc -l)"
out="$(HOME="$h" bash "$ACT")"
n2="$(find "$h/.claude" -maxdepth 1 -name '*.bak-*' | wc -l)"
if [ "$n1" = "$n2" ] && printf '%s' "$out" | grep -q "no changes"; then
  pass "4 second run prints no changes and makes no new backup"
else
  fail "4 second run prints no changes and makes no new backup ($out)"
fi

# 5. Hook output shape and exit code.
h="$(mktemp -d)"; TMPS+=("$h")
out="$(HOME="$h" bash "$HOOK")"; rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | jq -e .hookSpecificOutput.additionalContext >/dev/null; then
  pass "5a hook without vault emits JSON, exit 0"
else
  fail "5a hook without vault emits JSON, exit 0"
fi
mkdir -p "$h/.claude/vault/.git"
out="$(HOME="$h" bash "$HOOK")"; rc=$?
if [ "$rc" -eq 0 ] && [ -z "$out" ]; then pass "5b hook with vault is silent, exit 0"; else fail "5b hook with vault is silent, exit 0"; fi

# 6. --merge-claude-settings on the case-2 file.
h="$settings_home"
orig="$(sha256sum < "$h/.claude/settings.json")"
HOME="$h" bash "$ACT" --merge-claude-settings >/dev/null
bak="$(find "$h/.claude" -maxdepth 1 -name 'settings.json.bak-*' | head -1)"
if [ -n "$bak" ] && [ "$(sha256sum < "$bak")" = "$orig" ] \
  && jq -e '.permissions.allow == ["X"] and (.hooks.SessionStart | length) == 1' "$h/.claude/settings.json" >/dev/null; then
  pass "6 merge keeps permissions, adds hook, backup matches original"
else
  fail "6 merge keeps permissions, adds hook, backup matches original"
fi

# 7. Merge twice does not duplicate the hook.
HOME="$h" bash "$ACT" --merge-claude-settings >/dev/null
if jq -e '(.hooks.SessionStart | length) == 1' "$h/.claude/settings.json" >/dev/null; then
  pass "7 merge is idempotent"
else
  fail "7 merge is idempotent"
fi

# 8. No vault: nothing real is moved aside.
h="$(mktemp -d)"; TMPS+=("$h"); mkdir -p "$h/.claude"; echo keep > "$h/.claude/CLAUDE.md"
HOME="$h" bash "$ACT" >/dev/null
if [ ! -L "$h/.claude/CLAUDE.md" ] && grep -qx keep "$h/.claude/CLAUDE.md"; then
  pass "8 without a vault, existing CLAUDE.md is untouched"
else
  fail "8 without a vault, existing CLAUDE.md is untouched"
fi

# 9. Vault directory without .git: no links.
h="$(mktemp -d)"; TMPS+=("$h"); mkdir -p "$h/.claude/vault/claude"; echo v > "$h/.claude/vault/claude/CLAUDE.md"; echo keep > "$h/.claude/CLAUDE.md"
HOME="$h" bash "$ACT" >/dev/null
if [ ! -L "$h/.claude/CLAUDE.md" ]; then pass "9 vault without .git is not linked"; else fail "9 vault without .git is not linked"; fi

printf '%s failure(s)\n' "$FAILS"
[ "$FAILS" -eq 0 ]
