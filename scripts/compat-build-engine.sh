#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JAVA="${JAVA:-/opt/homebrew/opt/openjdk/bin/java}"
JAVAC="${JAVAC:-/opt/homebrew/opt/openjdk/bin/javac}"
FAT="${SUWAYOMI_JAR:-/tmp/youshiki-suwayomi.jar}"
APKSIG="${APKSIG_JAR:-$ROOT/engine/compat/fixtures/apksig-9.4.0.jar}"
if [ ! -f "$APKSIG" ]; then
  APKSIG="${APKSIG_JAR:-/tmp/apksig-9.4.0.jar}"
fi
OUT="${1:-$ROOT/engine/compat/build/YoushikiEngine.jar}"
BUILD="$ROOT/engine/compat/build"
CLASSES="$BUILD/classes"
TOOLS="$BUILD/tools"

if [ ! -f "$FAT" ]; then
  echo "[engine] missing Suwayomi fat jar: $FAT" >&2
  echo "[engine] expected SHA-256 af9feb20af9d7ebe9e30769e6c6ebc7fc7ab1c447388d42e0280b1da5fe07bfd" >&2
  exit 2
fi
if [ ! -f "$APKSIG" ]; then
  echo "[engine] missing apksig jar; run scripts/compat-fixture.sh" >&2
  exit 2
fi

rm -rf "$CLASSES" "$TOOLS"
mkdir -p "$CLASSES" "$TOOLS" "$(dirname "$OUT")"

"$JAVAC" --release 17 -encoding UTF-8 \
  -cp "$FAT:$APKSIG" \
  -d "$CLASSES" \
  "$ROOT"/engine/src/main/java/app/youshiki/*.java \
  "$ROOT"/engine/src/main/java/okhttp3/*.java \
  "$ROOT"/engine/src/main/java/eu/kanade/tachiyomi/network/*.java \
  "$ROOT"/engine/src/main/java/eu/kanade/tachiyomi/network/interceptor/*.java \
  "$ROOT"/engine/src/main/java/android/webkit/CookieManager.java \
  "$ROOT"/engine/src/main/java/android/content/*.java \
  "$ROOT"/engine/src/main/java/android/widget/*.java \
  "$ROOT"/engine/src/main/java/android/graphics/Paint.java \
  "$ROOT"/engine/src/main/java/androidx/preference/*.java \
  "$ROOT"/engine/src/main/java/android/text/*.java \
  "$ROOT"/engine/src/main/java/android/graphics/Typeface.java \
  "$ROOT"/engine/src/main/java/android/graphics/Bitmap.java \
  "$ROOT"/engine/src/main/java/android/graphics/Canvas.java

"$JAVAC" -encoding UTF-8 -cp "$FAT" -d "$TOOLS" \
  "$ROOT/engine/tools/ClosureBuilder.java"

PREFIXES="eu/kanade/tachiyomi/,okhttp3/,org/brotli/,kotlin/,kotlinx/,okio/,org/jsoup/,rx/,injekt/,android/"
FORBIDDEN="java/sql/,javax/sql/,java/awt/,java/beans/,javax/swing/,javax/accessibility/,javax/imageio/,javax/print/,javax/sound/,java/applet/,java/net/http/,java/rmi/,javax/script/,jdk/jdi/,jdk/crypto/cryptoki/,javax/transaction/xa/"
CLOSURE_PREFIXES="$PREFIXES" CLOSURE_FORBIDDEN="$FORBIDDEN" \
  "$JAVA" -cp "$TOOLS:$FAT" ClosureBuilder "$CLASSES" "$OUT" "$FAT" "$APKSIG"

"$ROOT/scripts/compat-check-modules.sh" "$OUT"
shasum -a 256 "$OUT"
ls -lh "$OUT"
