#!/usr/bin/env bash
# Usage: append-keys.sh <keys-file> <authorized_keys>
# Appends each non-empty line of keys-file that is not already present. Never removes or rewrites lines.
# If the target does not end in a newline, one is added first so the last key is not corrupted.
set -euo pipefail

keys="$1"
target="$2"

mkdir -p "$(dirname "$target")"
touch "$target"

while IFS= read -r key || [ -n "$key" ]; do
  [ -n "$key" ] || continue
  if ! grep -qxF -- "$key" "$target"; then
    if [ -s "$target" ] && [ -n "$(tail -c1 "$target")" ]; then
      printf '\n' >> "$target"
    fi
    printf '%s\n' "$key" >> "$target"
  fi
done < "$keys"
