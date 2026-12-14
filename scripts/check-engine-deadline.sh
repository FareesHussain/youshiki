#!/usr/bin/env bash
# Runs the engine call deadline check on the Mac. No test framework, no device.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
xcrun swiftc -O "$ROOT/Youshiki/Policy/YoushikiPolicy.swift" \
    "$ROOT/Youshiki/Engine/EngineClient.swift" \
    "$ROOT/tests/EngineDeadlineCheck.swift" -o "$OUT/engine-deadline-check"
"$OUT/engine-deadline-check"
