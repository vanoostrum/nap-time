#!/bin/bash
# Downloads a pinned release asset and checks its SHA-256, for the install scripts of the tools that CI pins.
# Usage: scripts/fetch-checked.sh <name> <url> <sha256> <file>
# <name> starts each message, such as install-xcodegen. On a failed download or another SHA-256, it prints why,
# removes <file>, and exits 1.
set -euo pipefail

name="$1" url="$2" sha="$3" file="$4"

if ! curl -fsSL --retry 3 -o "$file" "$url"; then
  rm -f "$file"
  echo "$name: download of $url failed" >&2
  exit 1
fi
if command -v sha256sum > /dev/null; then
  actual="$(sha256sum "$file" | cut -d' ' -f1)"
else
  actual="$(shasum -a 256 "$file" | cut -d' ' -f1)"
fi
if [ "$actual" != "$sha" ]; then
  rm -f "$file"
  echo "$name: SHA-256 of $(basename "$file") is $actual, expected $sha" >&2
  exit 1
fi
