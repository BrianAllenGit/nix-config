#!/usr/bin/env bash
# Fails if the tree or the diff against origin/main contains secrets or files that must never be committed.
# Usage: scripts/secret-scan.sh [repo-dir]   (default: the repo this script lives in)
set -uo pipefail

ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$ROOT" || exit 2
G=(git -c safe.directory='*')
"${G[@]}" rev-parse --git-dir >/dev/null 2>&1 || { echo "secret-scan: not a git repo" >&2; exit 2; }
FOUND=0

hit() { printf 'SECRET-SCAN: %s\n' "$*"; FOUND=1; }

PATTERN='-----BEGIN [A-Z ]*PRIVATE KEY|ghp_[A-Za-z0-9]|github_pat_|sk-ant-|ZEROTIER[A-Z_]*TOKEN'

# Content: tracked and untracked-but-not-ignored files, plus the diff against origin/main when it exists.
while IFS= read -r f; do
  [ -f "$f" ] || continue
  [ "$f" = "scripts/secret-scan.sh" ] && continue
  if grep -IEq -e "$PATTERN" "$f"; then hit "pattern in $f"; fi
done < <("${G[@]}" ls-files --cached --others --exclude-standard)

if "${G[@]}" rev-parse --verify -q origin/main >/dev/null; then
  if "${G[@]}" diff origin/main...HEAD -- . ':(exclude)scripts/secret-scan.sh' | grep -E '^\+' | grep -Eq -e "$PATTERN"; then
    hit "pattern in diff against origin/main"
  fi
fi

# Names that must never be tracked.
while IFS= read -r f; do
  case "$f" in
    .env|.env.*|*/.env|*/.env.*|*settings.local.json|*history.jsonl|*.credentials.json) hit "forbidden file $f" ;;
    life/*) hit "private life/ repo content $f" ;;
  esac
done < <("${G[@]}" ls-files --cached --others --exclude-standard)

# A .pub file that is really a private key.
for f in pubkeys/*.pub; do
  [ -f "$f" ] || continue
  if grep -q 'PRIVATE KEY' "$f"; then hit "$f is a private key"; fi
done

[ "$FOUND" -eq 0 ] && echo "secret scan: clean"
exit "$FOUND"
