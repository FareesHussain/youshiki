#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JAVA="${JAVA:-/opt/homebrew/opt/openjdk/bin/java}"
JAVAC="${JAVAC:-/opt/homebrew/opt/openjdk/bin/javac}"
JAR="${ENGINE_JAR:-$ROOT/engine/compat/build/YoushikiEngine.jar}"
FIXTURE="${FIXTURE:-$ROOT/engine/compat/fixtures/tachiyomi-all.webtoons-v1.6.2.apk}"
WORK="${WORK:-$ROOT/engine/compat/work}"
CLASSES="$ROOT/engine/compat/build/harness"

if [ ! -f "$FIXTURE" ]; then
  "$ROOT/scripts/compat-fixture.sh"
fi
if [ ! -f "$JAR" ]; then
  "$ROOT/scripts/compat-build-engine.sh" "$JAR"
fi

mkdir -p "$CLASSES" "$WORK"
"$JAVAC" -encoding UTF-8 -cp "$JAR" -d "$CLASSES" \
  "$ROOT/engine/compat/src/dev/youshiki/compat/EngineProbe.java"

"$JAVA" --enable-final-field-mutation=ALL-UNNAMED \
  -cp "$CLASSES:$JAR" \
  dev.youshiki.compat.EngineProbe "$FIXTURE" "$WORK"
