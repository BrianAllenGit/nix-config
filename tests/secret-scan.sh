#!/usr/bin/env bash
# Plants a private key, a .env, tokens and an id_ file in scratch git repos. Each must exit 1; a clean repo exits 0.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCAN="$ROOT/scripts/secret-scan.sh"
FAILS=0
pass() { printf 'PASS %s\n' "$1"; }
fail() { printf 'FAIL %s\n' "$1"; FAILS=$((FAILS + 1)); }

# Token-shaped strings are built at runtime so this file holds none.
tok() { printf '%s%s' "$1" "$2"; }
long=aBcDeFgHiJkLmNoPqRsT0123

repo() {
  local d; d="$(mktemp -d)"
  git -C "$d" init -q
  printf 'hello\n' > "$d/readme.txt"
  echo "$d"
}
expect() { # name expected-exit dir
  local out rc
  out="$(bash "$SCAN" "$3" 2>&1)"; rc=$?
  if [ "$rc" -eq "$2" ]; then pass "$1 (exit $rc)"; else fail "$1 (exit $rc, wanted $2): $out"; fi
}

d="$(repo)"; git -C "$d" add -A; expect "clean repo" 0 "$d"; rm -rf "$d"
d="$(repo)"; printf '%s OPENSSH PRIVATE KEY-----\nzz\n' '-----BEGIN' > "$d/k.txt"; git -C "$d" add -A; expect "planted private key" 1 "$d"; rm -rf "$d"
d="$(repo)"; : > "$d/.env"; git -C "$d" add -f -A; expect "planted .env" 1 "$d"; rm -rf "$d"
for pre in ghp_ ghs_ gho_ github_pat_ sk-ant- sk- xoxb- ; do
  d="$(repo)"; tok "$pre" "$long" > "$d/t.txt"; git -C "$d" add -A; expect "token $pre" 1 "$d"; rm -rf "$d"
done
d="$(repo)"; tok AKIA ABCDEFGHIJKLMNOP > "$d/t.txt"; git -C "$d" add -A; expect "token AKIA" 1 "$d"; rm -rf "$d"
d="$(repo)"; echo x > "$d/id_ed25519"; git -C "$d" add -A; expect "file named id_ed25519" 1 "$d"; rm -rf "$d"
d="$(repo)"; echo x > "$d/id_ed25519.pub"; git -C "$d" add -A; expect "id_ed25519.pub allowed" 0 "$d"; rm -rf "$d"
d="$(repo)"; echo 'the task-list and risk-free' > "$d/t.txt"; git -C "$d" add -A; expect "ordinary words with sk-" 0 "$d"; rm -rf "$d"
expect "this repo" 0 "$ROOT"

printf '%s failure(s)\n' "$FAILS"; [ "$FAILS" -eq 0 ]
