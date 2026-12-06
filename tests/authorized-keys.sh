#!/usr/bin/env bash
# Tests scripts/append-keys.sh in a scratch dir.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/scripts/append-keys.sh"
FAILS=0
pass() { printf 'PASS %s\n' "$1"; }
fail() { printf 'FAIL %s\n' "$1"; FAILS=$((FAILS + 1)); }
D="$(mktemp -d)"; trap 'rm -rf "$D"' EXIT

printf 'ssh-ed25519 AAAAONE a@b\nssh-ed25519 AAAATWO c@d\n' > "$D/keys"

# 1. Target without a trailing newline: last key must not be corrupted.
printf 'ssh-ed25519 AAAAOLD old@x' > "$D/ak1"
bash "$APP" "$D/keys" "$D/ak1"
if [ "$(wc -l < "$D/ak1")" -eq 3 ] && grep -qxF 'ssh-ed25519 AAAAOLD old@x' "$D/ak1" && grep -qxF 'ssh-ed25519 AAAAONE a@b' "$D/ak1"; then
  pass "1 missing trailing newline is added before appending"
else fail "1 missing trailing newline"; fi

# 2. Idempotent.
cp "$D/ak1" "$D/before"; bash "$APP" "$D/keys" "$D/ak1"
if cmp -s "$D/before" "$D/ak1"; then pass "2 second run changes nothing"; else fail "2 second run changes nothing"; fi

# 3. Missing target is created; keys file without trailing newline works.
printf 'ssh-ed25519 AAAAEND e@f' > "$D/keys2"
bash "$APP" "$D/keys2" "$D/new/ak"
if [ "$(cat "$D/new/ak")" = 'ssh-ed25519 AAAAEND e@f' ]; then pass "3 new target created"; else fail "3 new target created"; fi

# 4. Empty keys file leaves target alone.
: > "$D/empty"; printf 'x' > "$D/ak4"; bash "$APP" "$D/empty" "$D/ak4"
if [ "$(cat "$D/ak4")" = x ]; then pass "4 empty keys file adds nothing"; else fail "4 empty keys file adds nothing"; fi

printf '%s failure(s)\n' "$FAILS"; [ "$FAILS" -eq 0 ]
