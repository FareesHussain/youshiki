#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JAVA="${JAVA:-/opt/homebrew/opt/openjdk/bin/java}"
JAVAC="${JAVAC:-/opt/homebrew/opt/openjdk/bin/javac}"
JAR="${ENGINE_JAR:-$ROOT/engine/compat/build/YoushikiEngine.jar}"
CLASSES="$ROOT/engine/compat/build/http-check"

if [ ! -f "$JAR" ]; then
  JAR="$ROOT/Java/YoushikiEngine.jar"
fi
if [ ! -f "$JAR" ]; then
  echo "[check] missing engine jar: $JAR" >&2
  echo "[check] run: ./scripts/compat-build-engine.sh $JAR" >&2
  exit 2
fi
echo "[check] jar=$JAR"

rm -rf "$CLASSES"
mkdir -p "$CLASSES"
"$JAVAC" -encoding UTF-8 -cp "$JAR" -d "$CLASSES" "$ROOT/tests/HttpCompressionCheck.java"
"$JAVA" -cp "$CLASSES:$JAR" dev.youshiki.check.HttpCompressionCheck
