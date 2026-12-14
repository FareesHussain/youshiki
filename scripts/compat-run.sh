#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JAVA="${JAVA:-/opt/homebrew/opt/openjdk/bin/java}"
JAVAC="${JAVAC:-/opt/homebrew/opt/openjdk/bin/javac}"
SUWAYOMI_JAR="${SUWAYOMI_JAR:-/tmp/youshiki-suwayomi.jar}"
APKSIG_JAR="${APKSIG_JAR:-$ROOT/engine/compat/fixtures/apksig-9.4.0.jar}"
FIXTURE="${FIXTURE:-$ROOT/engine/compat/fixtures/tachiyomi-all.webtoons-v1.6.2.apk}"
QUERY="${QUERY:-tower of god}"
WORK="${WORK:-$ROOT/engine/compat/work}"
SIGNER="${SIGNER:-9add655a78e96c4ec7a53ef89dccb557cb5d767489fac5e785d671a5a75d4da2}"

if [ ! -f "$SUWAYOMI_JAR" ]; then
  echo "[compat] missing Suwayomi fat jar: $SUWAYOMI_JAR" >&2
  echo "[compat] set SUWAYOMI_JAR to /tmp/youshiki-suwayomi.jar (SHA af9feb20af9d7ebe9e30769e6c6ebc7fc7ab1c447388d42e0280b1da5fe07bfd)" >&2
  exit 2
fi
if [ ! -f "$FIXTURE" ] || [ ! -f "$APKSIG_JAR" ]; then
  "$ROOT/scripts/compat-fixture.sh"
fi

mkdir -p "$WORK/classes"
# shellcheck disable=SC2046
"$JAVAC" -encoding UTF-8 -cp "$SUWAYOMI_JAR:$APKSIG_JAR" -d "$WORK/classes" \
  $(find "$ROOT/engine/compat/src" "$ROOT/engine/src/main/java/app/youshiki" \
    "$ROOT/engine/src/main/java/okhttp3" \
    "$ROOT/engine/src/main/java/eu/kanade/tachiyomi/network" \
    "$ROOT/engine/src/main/java/android" \
    "$ROOT/engine/src/main/java/androidx/preference" \
    -name '*.java' -print)

"$JAVA" --enable-final-field-mutation=ALL-UNNAMED \
  -cp "$WORK/classes:$SUWAYOMI_JAR:$APKSIG_JAR" \
  dev.youshiki.compat.CompatHarness \
  --apk "$FIXTURE" \
  --work "$WORK" \
  --query "$QUERY" \
  --expect-signer "$SIGNER" \
  --json "$WORK/report.json"
