#!/bin/sh
# Runs the storage self-check on the Mac. No test framework, no simulator.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
xcrun swiftc -D DEBUG \
    "$ROOT/Youshiki/Policy/YoushikiPolicy.swift" \
    "$ROOT/Youshiki/Store/AppPaths.swift" \
    "$ROOT/Youshiki/Store/JSONFile.swift" \
    "$ROOT/Youshiki/Store/LibraryStore.swift" \
    "$ROOT/tests/StorageCheck.swift" \
    -o "$OUT/storage-check"
"$OUT/storage-check"
