#!/bin/sh
# Development probe only: the upstream snapshot contains java.base, not a full extension runtime.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
JAVA_HOME=${JAVA_HOME:-/opt/homebrew/opt/openjdk/libexec/openjdk.jdk/Contents/Home}
CACHE=${YOUSHIKI_DOWNLOAD_CACHE:-"$ROOT/build/downloads"}
BASE=https://github.com/openjdk-mobile/ios-tools/releases/download/snapshot
mkdir -p "$CACHE" "$ROOT/Vendor" "$ROOT/Runtime/lib/lib" "$ROOT/Runtime/lib/conf/security"

fetch() {
    name=$1
    digest=$2
    if [ ! -f "$CACHE/$name" ]; then
        curl --fail --location --retry 2 "$BASE/$name" --output "$CACHE/$name.partial"
        mv "$CACHE/$name.partial" "$CACHE/$name"
    fi
    actual=$(shasum -a 256 "$CACHE/$name")
    actual=${actual%% *}
    if [ "$actual" != "$digest" ]; then
        printf 'Digest mismatch for %s; refusing mutable snapshot asset.\n' "$name" >&2
        exit 1
    fi
}

fetch OpenJDK.xcframework.zip ae8e22142e45e5c1e9e8e3541829f3cc00584658eb21eeeb0d3612e3fbaf7c9f
fetch java_bundle-device.zip 37387a48bdd7f1ce1d3a38e88356e61288673c91b42ef27cf1b71d27e05cc54a
unzip -oq "$CACHE/OpenJDK.xcframework.zip" -d "$ROOT/Vendor"
unzip -oq "$CACHE/java_bundle-device.zip" -d "$ROOT/Runtime"
cp "$ROOT/Runtime/java_bundle-device/lib/modules" "$ROOT/Runtime/lib/lib/modules"

# The snapshot omits these assets. Java 27 Homebrew configuration has been
# exercised on iPhone 11; it is not evidence of a fully matched release runtime.
for file in conf/security/java.security conf/net.properties lib/security/cacerts; do
    if [ ! -f "$JAVA_HOME/$file" ]; then
        printf 'Missing %s; set JAVA_HOME to the full Java 27 JDK home.\n' "$file" >&2
        exit 1
    fi
done
cp "$JAVA_HOME/conf/security/java.security" "$ROOT/Runtime/lib/conf/security/java.security"
cp "$JAVA_HOME/conf/net.properties" "$ROOT/Runtime/lib/conf/net.properties"
mkdir -p "$ROOT/Runtime/lib/conf/security/policy"
cp -R "$JAVA_HOME/conf/security/policy/." "$ROOT/Runtime/lib/conf/security/policy/"
cp "$JAVA_HOME/lib/security/cacerts" "$ROOT/Runtime/cacerts"
printf 'Installed pinned java.base runtime and local security configuration.\n'
printf 'Run scripts/build-probe.sh, then xcodegen generate and the physical-device build.\n'
