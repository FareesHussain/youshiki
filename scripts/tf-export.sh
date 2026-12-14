#!/bin/zsh
# Export a TestFlight IPA from an archive with the App Store identity in a temporary keychain.
# usage: scripts/tf-export.sh <archive> <export-dir>
# Secrets stay in ~/.secrets/youshiki-signing; nothing is printed.
set -euo pipefail
ARCHIVE=$1; OUT=$2
SEC=$HOME/.secrets/youshiki-signing
WORK=$(mktemp -d)
KC=$WORK/tf-export.keychain-db
PW=$(uuidgen)
OLD=("${(@f)$(security list-keychains -d user | sed 's/^ *"//; s/"$//')}")
cleanup() {
  security list-keychains -d user -s "${OLD[@]}" || true
  security delete-keychain "$KC" 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT
# Apple CA chain: every WWDR intermediate on this Mac plus the Apple roots.
security find-certificate -a -p -c "Apple Worldwide Developer Relations Certification Authority" > $WORK/wwdr.pem
security find-certificate -a -p -c "Apple Root CA" /System/Library/Keychains/SystemRootCertificates.keychain > $WORK/root.pem
security create-keychain -p "$PW" "$KC"
security set-keychain-settings -lut 3600 "$KC"
security unlock-keychain -p "$PW" "$KC"
security import "$SEC/dist.p12" -k "$KC" -P "$(cat $SEC/p12pass.txt)" -T /usr/bin/codesign -T /usr/bin/security >/dev/null
security import $WORK/wwdr.pem -k "$KC" >/dev/null
security import $WORK/root.pem -k "$KC" >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$PW" "$KC" >/dev/null
security list-keychains -d user -s "$KC" "${OLD[@]}"
xcodebuild -exportArchive -archivePath "$ARCHIVE" \
  -exportOptionsPlist .asc/ExportOptions.manual-export.plist -exportPath "$OUT"
