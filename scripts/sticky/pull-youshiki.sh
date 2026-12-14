#!/bin/sh
# Copy the newest Youshiki CBZ downloads from a connected iPhone, then convert them for the Sticky:
#   scripts/sticky/pull-youshiki.sh <cbz-folder> [count] [udid]
#   swift scripts/sticky/cbz2xtch.swift <cbz-folder> <out-folder>
# Needs a development-signed Youshiki build: devicectl reads its data container.
set -eu
out=$1
count=${2:-20}
udid=${3:-00008030-001524113E51402E}
root="Library/Application Support/Youshiki/Downloads"
list=$(mktemp)
trap 'rm -f "$list"' EXIT
xcrun devicectl device info files --device "$udid" --domain-type appDataContainer \
  --domain-identifier app.farees.youshiki --subdirectory "$root" --search .cbz -q -j "$list" >/dev/null
jq -r --argjson n "$count" '.result.files | map(select(.relativePath | endswith(".cbz")))
  | sort_by(.metadata.lastModDate) | .[-$n:][] | .relativePath' "$list" |
while IFS= read -r rel; do
  [ -f "$out/$rel" ] && continue
  mkdir -p "$out/$(dirname "$rel")"
  xcrun devicectl device copy from --device "$udid" --domain-type appDataContainer \
    --domain-identifier app.farees.youshiki --source "$root/$rel" --destination "$out/$rel" -q
  echo "$rel"
done
