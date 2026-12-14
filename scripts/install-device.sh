#!/bin/sh
# Builds, signs, installs and launches Youshiki on the connected iPhone 11,
# then copies the probe report back. Usage: scripts/install-device.sh [probe|store|plain]
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MODE=${1:-plain}
DEVICE_ID=16E6D61E-11FA-5497-8CEA-E38044430630
UDID=00008030-001524113E51402E
DERIVED=/tmp/youshiki-dd
REPORT="$ROOT/evidence/iphone11-runtime-probe.txt"

cd "$ROOT"
xcrun devicectl list devices | grep -q "$DEVICE_ID" || {
    printf 'iPhone 11 %s is not connected.\n' "$DEVICE_ID" >&2
    exit 1
}
xcodegen generate --spec project.yml >/dev/null
xcodebuild -project Youshiki.xcodeproj -scheme Youshiki \
    -destination "id=$UDID" -derivedDataPath "$DERIVED" \
    -allowProvisioningUpdates DEVELOPMENT_TEAM=JVVUN7BSSF CODE_SIGN_STYLE=Automatic build \
    >/tmp/youshiki-build.log 2>&1 || {
        printf 'Build failed. Full log: /tmp/youshiki-build.log\n' >&2
        tail -20 /tmp/youshiki-build.log >&2
        exit 1
    }
xcrun devicectl device install app --device "$DEVICE_ID" "$DERIVED/Build/Products/Debug-iphoneos/Youshiki.app" >/dev/null

case "$MODE" in
    probe) ARGS="-YoushikiProbe YES -YoushikiStoreCheck YES -YoushikiEngineCheck YES" ;;
    store) ARGS="-YoushikiStoreCheck YES" ;;
    plain) ARGS="" ;;
    *) printf 'Unknown mode %s (probe|store|plain).\n' "$MODE" >&2; exit 1 ;;
esac

START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
# shellcheck disable=SC2086
xcrun devicectl device process launch --device "$DEVICE_ID" --terminate-existing app.farees.youshiki -- $ARGS >/dev/null
[ "$MODE" = "plain" ] && { printf 'Launched without probe arguments.\n'; exit 0; }

# The previous report stays on the device, so only a report stamped after the
# launch counts as this run.
for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
    sleep 3
    if xcrun devicectl device copy from --device "$DEVICE_ID" \
        --domain-type appDataContainer --domain-identifier app.farees.youshiki \
        --source Documents/runtime-probe.txt --destination "$REPORT" >/dev/null 2>&1; then
        STAMP=$(sed -n '2p' "$REPORT")
        if awk -v stamp="$STAMP" -v start="$START" 'BEGIN { exit !(stamp >= start) }'; then
            cat "$REPORT"
            exit 0
        fi
    fi
done
printf 'No report newer than %s after 36 s. Open the app on the phone.\n' "$START" >&2
exit 1
