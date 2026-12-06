#!/usr/bin/env bash
# Safe on any machine: --dry-run writes nothing, and the no-TTY case stops before installing.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BOOT="$ROOT/bootstrap.sh"
FAILS=0
pass() { printf 'PASS %s\n' "$1"; }
fail() { printf 'FAIL %s\n' "$1"; FAILS=$((FAILS + 1)); }

# Use a scratch HOME so a dry run can never touch the real one.
H="$(mktemp -d)"
trap 'rm -rf "$H"' EXIT

out="$(HOME="$H" bash "$BOOT" --dry-run </dev/null 2>&1)"; rc=$?
stages="$(printf '%s\n' "$out" | grep -cE '^\[[1-6]\] ')"
if [ "$rc" -eq 0 ] && [ "$stages" -eq 6 ]; then pass "dry run exits 0 and lists 6 stages"; else fail "dry run lists 6 stages (rc=$rc, stages=$stages)"; fi
if [ -z "$(find "$H" -mindepth 1 | head -1)" ]; then pass "dry run wrote nothing"; else fail "dry run wrote nothing"; fi

# Second pass: same output, still nothing written.
out2="$(HOME="$H" bash "$BOOT" --dry-run </dev/null 2>&1)"
if [ "$out" = "$out2" ] && [ -z "$(find "$H" -mindepth 1 | head -1)" ]; then
  pass "second dry run is identical and writes nothing"
else
  fail "second dry run is identical and writes nothing"
fi

# --merge-claude-settings and --empty-passphrase parse (empty-array expansion must work on bash 3.2).
out3="$(HOME="$H" bash "$BOOT" --dry-run --merge-claude-settings --empty-passphrase </dev/null 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out3" | grep -q "activate.sh --merge-claude-settings"; then pass "flags parse"; else fail "flags parse (rc=$rc)"; fi

# No nix on PATH, stdin not a TTY, no --yes: exit 1, message, nothing changed.
BIN="$(mktemp -d)"
for t in bash uname dirname readlink cat sed grep mkdir date sleep env hostname whoami; do
  p="$(command -v "$t" 2>/dev/null)" && ln -s "$p" "$BIN/$t"
done
out="$(HOME="$H" PATH="$BIN" bash "$BOOT" </dev/null 2>&1)"; rc=$?
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q "Install Nix"; then
  pass "no TTY and no nix: exit 1 with the reason"
else
  fail "no TTY and no nix: exit 1 with the reason (rc=$rc)"
fi
if [ -z "$(find "$H" -mindepth 1 | head -1)" ]; then pass "refusal changed nothing"; else fail "refusal changed nothing"; fi
rm -rf "$BIN"

# Destructive commands are banned from the script.
n="$(grep -c 'rm -rf\|--force' "$BOOT" || true)"
if [ "$n" -eq 0 ]; then pass "no rm -rf or --force in bootstrap.sh"; else fail "no rm -rf or --force ($n hits)"; fi

printf '%s failure(s)\n' "$FAILS"
[ "$FAILS" -eq 0 ]
