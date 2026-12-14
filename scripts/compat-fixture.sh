#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${1:-$ROOT/engine/compat/fixtures}"
APK="$DEST/tachiyomi-all.webtoons-v1.6.2.apk"
APKSIG="$DEST/apksig-9.4.0.jar"

APK_URL="https://github.com/keiyoushi/extensions/releases/download/4c8cda7/tachiyomi-all.webtoons-v1.6.2.apk"
APK_SHA="8a9842dc5db97f9d3939a35eb819b154d5805a5338f5e35706d62bd3f0476079"
APKSIG_URL="https://dl.google.com/dl/android/maven2/com/android/tools/build/apksig/9.4.0/apksig-9.4.0.jar"
APKSIG_SHA="7ae2e5980c77d853e3513074ee7c822bbdcdcde1668889d17faa7fe8bc8aa821"

mkdir -p "$DEST"

if [ ! -f "$APK" ]; then
  echo "[fixture] download $APK_URL"
  curl -fL --retry 3 --connect-timeout 20 -o "$APK" "$APK_URL"
fi
echo "$APK_SHA  $APK" | shasum -a 256 -c -

if [ ! -f "$APKSIG" ]; then
  echo "[fixture] download $APKSIG_URL"
  curl -fL --retry 3 --connect-timeout 20 -o "$APKSIG" "$APKSIG_URL"
fi
echo "$APKSIG_SHA  $APKSIG" | shasum -a 256 -c -

cat <<EOF
[fixture] APK:    $APK
[fixture] origin: Keiyoushi extension release 4c8cda7
[fixture] signer: 9add655a78e96c4ec7a53ef89dccb557cb5d767489fac5e785d671a5a75d4da2
[fixture] source: Webtoons.com (official Naver Webtoon platform), content warning SAFE
[fixture] license: extension source Apache-2.0; APK is a local test fixture, not bundled in the app
[fixture] repo index observed 2026-10-22 SHA-256 dd561ad8bec64007c3a1dc385ecde8635a0797283cbd3d67ec0d46f20856a9ca
[fixture] apksig:  $APKSIG
EOF
