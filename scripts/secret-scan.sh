#!/usr/bin/env bash
# Fails if the tree or the diff against origin/main contains secrets or files that must never be committed.
# Usage: scripts/secret-scan.sh [repo-dir]   (default: the repo this script lives in)
# The patterns are assembled from fragments, so this script never contains a token-shaped string
# and is scanned like every other file.
set -uo pipefail

ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$ROOT" || exit 2
G=(git -c safe.directory='*')
"${G[@]}" rev-parse --git-dir >/dev/null 2>&1 || { echo "secret-scan: not a git repo" >&2; exit 2; }
FOUND=0

hit() { printf 'SECRET-SCAN: %s\n' "$*"; FOUND=1; }

B='-----BEGIN'
PATTERN="$B [A-Z ]*PRIVATE KEY"
PATTERN="$PATTERN|gh[pso]""_[A-Za-z0-9]{20,}"
PATTERN="$PATTERN|github""_pat_[A-Za-z0-9_]{20,}"
PATTERN="$PATTERN|xox[bp]""-[A-Za-z0-9-]{10,}"
PATTERN="$PATTERN|AK""IA[0-9A-Z]{16}"
PATTERN="$PATTERN|sk""-ant-[A-Za-z0-9_-]{10,}"
PATTERN="$PATTERN|sk""-[A-Za-z0-9]{20,}"
PATTERN="$PATTERN|ZEROTIER[A-Z_]*TOKEN"

FILES="$("${G[@]}" ls-files --cached --others --exclude-standard)"

while IFS= read -r f; do
  [ -n "$f" ] || continue
  [ -f "$f" ] || continue
  if grep -IEq -e "$PATTERN" "$f"; then hit "pattern in $f"; fi
done <<< "$FILES"

if "${G[@]}" rev-parse --verify -q origin/main >/dev/null; then
  if "${G[@]}" diff origin/main...HEAD | grep -E '^\+' | grep -Eq -e "$PATTERN"; then
    hit "pattern in diff against origin/main"
  fi
fi

# Names that must never be tracked.
while IFS= read -r f; do
  [ -n "$f" ] || continue
  base="${f##*/}"
  case "$f" in
    .env|.env.*|*/.env|*/.env.*|*settings.local.json|*history.jsonl|*.credentials.json) hit "forbidden file $f" ;;
    life/*) hit "private life/ repo content $f" ;;
  esac
  case "$base" in
    id_*.pub) ;;
    id_*) hit "private key file name $f" ;;
  esac
done <<< "$FILES"

# A .pub file that is really a private key.
for f in pubkeys/*.pub; do
  [ -f "$f" ] || continue
  if grep -q 'PRIVATE KEY' "$f"; then hit "$f is a private key"; fi
done

[ "$FOUND" -eq 0 ] && echo "secret scan: clean"
exit "$FOUND"
