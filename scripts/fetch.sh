#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT/data/downloads"
partial=''
trap 'if [[ -n "$partial" ]]; then rm -f "$partial"; fi' EXIT
while IFS=$'\t' read -r filename url; do
    if [[ ! -f "$filename" ]]; then
        partial="$(mktemp "$filename.XXXXXX")"
        curl --fail --location --silent --show-error --retry 2 "$url" -o "$partial"
        expected="$(awk -v file="$filename" '$2 == file { print $1 }' "$ROOT/db/sources.sha256")"
        printf '%s  %s\n' "$expected" "$partial" | shasum -a 256 --status -c -
        mv "$partial" "$filename"
        partial=''
    fi
done < "$ROOT/db/sources.tsv"
shasum -a 256 -c "$ROOT/db/sources.sha256"
