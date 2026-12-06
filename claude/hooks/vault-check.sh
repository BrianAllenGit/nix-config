#!/usr/bin/env bash
# SessionStart hook. Silent when the vault is cloned. Otherwise tells Claude what to do.
# Always exits 0 so a missing vault never blocks a session.

if [ -d "$HOME/.claude/vault/.git" ]; then
  exit 0
fi

cat <<'JSON'
{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"Vault missing at ~/.claude/vault. Tell Brian to run ~/Code/nix-config/bootstrap.sh, then read me/new-machine.md."}}
JSON
exit 0
