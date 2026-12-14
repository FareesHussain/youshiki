#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JAVA="${JAVA:-/opt/homebrew/opt/openjdk/bin/java}"
JAVAC="${JAVAC:-/opt/homebrew/opt/openjdk/bin/javac}"
JAR="${ENGINE_JAR:-$ROOT/Java/YoushikiEngine.jar}"
CLASSES="$ROOT/build/widget-check"

if [ ! -f "$JAR" ]; then
  echo "[check] missing engine jar: $JAR" >&2
  echo "[check] run: ./scripts/compat-build-engine.sh $JAR" >&2
  exit 2
fi
echo "[check] jar=$JAR"

rm -rf "$CLASSES"
mkdir -p "$CLASSES"
"$JAVAC" -encoding UTF-8 -cp "$JAR" -d "$CLASSES" "$ROOT/tests/WidgetStubCheck.java"
"$JAVA" -cp "$CLASSES:$JAR" app.youshiki.WidgetStubCheck
