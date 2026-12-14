#!/bin/sh
# Builds the device JVM and its module image from pinned OpenJDK Mobile sources.
# The upstream snapshot image ships java.base only; extensions also need logging,
# XML, preferences, management, instrument and unsupported.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SOURCE=${YOUSHIKI_OPENJDK_SRC:-"$ROOT/build/openjdk-mobile"}
COMMIT=c1ed06aaef34c8dccf71e236d1ffa20918a77cfb
TOOLS_COMMIT=2f0a489b48cdb13901185be051004f7a9c23bf14
LIBFFI_SHA=4f39fd1d53fbd69d1bdbd915413077d130daa3f6792d1b3a03a690a9cbd4dea3
BOOT_JDK=${BOOT_JDK:-/opt/homebrew/opt/openjdk/libexec/openjdk.jdk/Contents/Home}
IOS_SDK=$(xcrun --sdk iphoneos --show-sdk-path)
MAC_SDK=$(xcrun --sdk macosx --show-sdk-path)
DEVICE_CONF=ios-aarch64-zero-release
HOST_CONF=macos-aarch64
MODULES="java.base,java.logging,java.xml,java.instrument,java.management,jdk.unsupported,java.naming,jdk.zipfs"

CACHE="$ROOT/build/downloads"
mkdir -p "$CACHE" "$ROOT/build"

if [ ! -d "$SOURCE/src" ]; then
    git clone https://github.com/openjdk/mobile.git "$SOURCE"
    git -C "$SOURCE" checkout "$COMMIT"
fi
if [ "$(git -C "$SOURCE" rev-parse HEAD)" != "$COMMIT" ]; then
    printf 'Wrong source revision in %s; expected %s.\n' "$SOURCE" "$COMMIT" >&2
    exit 1
fi

if [ ! -f "$CACHE/libffi-ios.zip" ]; then
    curl --fail --location --connect-timeout 20 --max-time 180 --retry 3 \
        "https://github.com/openjdk-mobile/ios-tools/releases/download/libffi-build/libffi-ios.zip" \
        --output "$CACHE/libffi-ios.zip.partial"
    mv "$CACHE/libffi-ios.zip.partial" "$CACHE/libffi-ios.zip"
fi
actual=$(shasum -a 256 "$CACHE/libffi-ios.zip"); actual=${actual%% *}
[ "$actual" = "$LIBFFI_SHA" ] || { printf 'libffi digest mismatch.\n' >&2; exit 1; }
rm -rf "$ROOT/build/libffi-ios"
unzip -oq "$CACHE/libffi-ios.zip" -d "$ROOT/build/libffi-ios"

# The pinned symbol_keeper.cpp names JNI functions this source removed, so it breaks
# the link. Generate an equivalent keeper from the archives we just built instead:
# it keeps every class-library native method in the final image.
rm -f "$SOURCE/src/hotspot/os/bsd/symbol_keeper.cpp"
find "$SOURCE/build/$DEVICE_CONF" -name 'symbol_keeper*.o' -delete 2>/dev/null || true
rm -f "$SOURCE/build/$DEVICE_CONF/hotspot/variant-zero/libjvm/objs/static/libjvm.a" \
      "$SOURCE/build/$DEVICE_CONF/images/static-libs/lib/zero/libjvm.a"

# iOS is __APPLE__ && AARCH64, so MACOS_AARCH64_ONLY code calls the W^X hooks, but
# os_cpu/bsd_aarch64 is compiled for macOS only. The interpreter-only VM never maps
# writable code, so iOS needs no-op definitions. macOS keeps its own file.
if ! grep -q Youshiki_WX_HOOKS "$SOURCE/src/hotspot/os/bsd/os_bsd.cpp"; then
    cat >> "$SOURCE/src/hotspot/os/bsd/os_bsd.cpp" <<'WXHOOKS'

// Youshiki_WX_HOOKS
#if defined(MACOS_AARCH64) && defined(__ENVIRONMENT_IPHONE_OS_VERSION_MIN_REQUIRED__)
WXMode DefaultWXWriteMode;
THREAD_LOCAL bool os::_jit_exec_enabled = false;
void os::thread_wx_enable_write_impl() {}
#endif
WXHOOKS
fi

# os_cpu/bsd_zero is the CPU port for the Zero build, and its ucontext helpers are
# ShouldNotCallThis stubs. On iOS arm64 the Darwin ucontext has the pc, sp and fp,
# and the signal handler needs them: without this, the first signal aborts the VM
# inside JVM_handle_bsd_signal and hides the real fault.
ZERO_OS="$SOURCE/src/hotspot/os_cpu/bsd_zero/os_bsd_zero.cpp"
if ! grep -q Youshiki_IOS_UCONTEXT "$ZERO_OS"; then
    python3 - "$ZERO_OS" <<'PATCH'
import sys

path = sys.argv[1]
src = open(path).read()

old = """address os::Posix::ucontext_get_pc(const ucontext_t* uc) {
  ShouldNotCallThis();
  return nullptr;
}

void os::Posix::ucontext_set_pc(ucontext_t * uc, address pc) {
  ShouldNotCallThis();
}

address os::fetch_frame_from_context(const void* ucVoid,
                                     intptr_t** ret_sp,
                                     intptr_t** ret_fp) {
  ShouldNotCallThis();
  return nullptr;
}

frame os::fetch_frame_from_context(const void* ucVoid) {
  ShouldNotCallThis();
  return frame();
}"""

new = """// Youshiki_IOS_UCONTEXT
address os::Posix::ucontext_get_pc(const ucontext_t* uc) {
#if defined(__APPLE__) && defined(AARCH64)
  if (uc == nullptr) return nullptr;
  return (address)uc->uc_mcontext->__ss.__pc;
#else
  ShouldNotCallThis();
  return nullptr;
#endif
}

void os::Posix::ucontext_set_pc(ucontext_t * uc, address pc) {
#if defined(__APPLE__) && defined(AARCH64)
  uc->uc_mcontext->__ss.__pc = (uint64_t)pc;
#else
  ShouldNotCallThis();
#endif
}

address os::fetch_frame_from_context(const void* ucVoid,
                                     intptr_t** ret_sp,
                                     intptr_t** ret_fp) {
#if defined(__APPLE__) && defined(AARCH64)
  const ucontext_t* uc = (const ucontext_t*)ucVoid;
  if (uc == nullptr) {
    if (ret_sp) *ret_sp = nullptr;
    if (ret_fp) *ret_fp = nullptr;
    return nullptr;
  }
  if (ret_sp) *ret_sp = (intptr_t*)uc->uc_mcontext->__ss.__sp;
  if (ret_fp) *ret_fp = (intptr_t*)uc->uc_mcontext->__ss.__fp;
  return (address)uc->uc_mcontext->__ss.__pc;
#else
  ShouldNotCallThis();
  return nullptr;
#endif
}

frame os::fetch_frame_from_context(const void* ucVoid) {
#if defined(__APPLE__) && defined(AARCH64)
  intptr_t* sp = nullptr;
  intptr_t* fp = nullptr;
  address pc = os::fetch_frame_from_context(ucVoid, &sp, &fp);
  frame fr = frame();
  fr.set_sp(sp);
  fr.set_pc(pc);
  return fr;
#else
  ShouldNotCallThis();
  return frame();
#endif
}"""

if old not in src:
    sys.exit("ucontext block not found in " + path + "; the pinned source changed")
open(path, "w").write(src.replace(old, new, 1))
PATCH
fi

cd "$SOURCE"
if [ ! -f "build/$DEVICE_CONF/spec.gmk" ]; then
    bash configure --with-conf-name=$DEVICE_CONF --disable-warnings-as-errors \
        --openjdk-target=aarch64-macos-ios --with-sysroot="$IOS_SDK" \
        --with-libffi-include="$ROOT/build/libffi-ios/include/ffi" \
        --with-libffi-lib="$ROOT/build/libffi-ios" \
        --with-cups-include="$MAC_SDK/usr/include" --with-boot-jdk="$BOOT_JDK"
fi
if [ ! -f "build/$HOST_CONF/spec.gmk" ]; then
    bash configure --with-conf-name=$HOST_CONF --with-boot-jdk="$BOOT_JDK" --disable-warnings-as-errors
fi

gmake CONF=$DEVICE_CONF JOBS=${JOBS:-6} static-libs-image \
    java.logging-java java.xml-java java.instrument-java \
    java.management-java java.naming-java jdk.unsupported-java jdk.zipfs-java

# Second pass: keep every Java_* native from the archives, so a statically linked
# build still resolves class-library native methods after dead stripping.
NATIVES=$(for archive in build/$DEVICE_CONF/images/static-libs/lib/*.a \
                        build/$DEVICE_CONF/images/static-libs/lib/zero/libjvm.a; do
    nm -gU "$archive" 2>/dev/null | awk '$2 == "T" && ($3 ~ /^_Java_/ || $3 ~ /^_JVM_/ || $3 ~ /^_JIMAGE_/ || $3 ~ /^_ZIP_/ || $3 ~ /^_Verify/) { print substr($3, 2) }'
done | sort -u)
{
    echo '// Generated by scripts/build-runtime.sh. Do not edit.'
    index=0
    for symbol in $NATIVES; do
        echo "extern \"C\" void youshiki_keep_$index() __asm__(\"$symbol\");"
        index=$((index + 1))
    done
    echo 'void* youshiki_keep_natives[] = {'
    index=0
    for symbol in $NATIVES; do
        echo "  (void*)youshiki_keep_$index,"
        index=$((index + 1))
    done
    echo '};'
    echo 'extern "C" void loadfunctions() {}'
} > "$SOURCE/src/hotspot/os/bsd/symbol_keeper.cpp"

gmake CONF=$DEVICE_CONF JOBS=${JOBS:-6} static-libs-image

# The keeper object is now inside the device archives. Remove the source so the
# host dylib build, which resolves every symbol eagerly, does not try to link it.
rm -f "$SOURCE/src/hotspot/os/bsd/symbol_keeper.cpp"

# The host JDK is a build tool for jmod and jlink. Reuse an existing image: a new
# Xcode removes the SDK that the old host configure recorded.
if [ ! -x "build/$HOST_CONF/images/jdk/bin/jlink" ]; then
    gmake CONF=$HOST_CONF JOBS=${JOBS:-6} jdk-image
fi
HOST_JDK="build/$HOST_CONF/images/jdk"
DEVICE_LIBS="build/$DEVICE_CONF/images/static-libs/lib"
IMAGE="$ROOT/build/java_bundle-device"
rm -rf "$IMAGE" "$ROOT/build/jmods-device"
mkdir -p "$ROOT/build/jmods-device"
# jlink resolves only from the module path, so every compiled module needs a jmod.
# The image still holds just the roots and the modules they require.
for module_dir in "build/$DEVICE_CONF/jdk/modules"/*; do
    module=$(basename "$module_dir")
    [ -f "$module_dir/module-info.class" ] || continue
    "$HOST_JDK/bin/jmod" create --class-path "$module_dir" \
        --target-platform ios-aarch64 "$ROOT/build/jmods-device/$module.jmod"
done
"$HOST_JDK/bin/jlink" --module-path "$ROOT/build/jmods-device" --add-modules "$MODULES" --output "$IMAGE"

DEVICE_STAGE="$ROOT/build/device-static"
rm -rf "$DEVICE_STAGE" "$ROOT/build/OpenJDK.xcframework"
mkdir -p "$DEVICE_STAGE/headers" "$ROOT/build/OpenJDK.xcframework/ios-arm64/Headers"
cp "$ROOT/build/libffi-ios/libffi.a" "$DEVICE_STAGE/"
cp "$DEVICE_LIBS"/*.a "$DEVICE_STAGE/"
cp "$DEVICE_LIBS/zero/libjvm.a" "$DEVICE_STAGE/"
# libjava also carries launcher objects, and libjli ships both the unix and the macOS
# java_md objects, which define the same symbols. The app is not a launcher, so drop
# them; only JLI_ManifestIterate and its helpers are needed from libjli.
for member in java.o java_md_macosx.o; do
    ar d "$DEVICE_STAGE/libjava.a" "$member" 2>/dev/null || true
done
for member in java_md.o java_md_common.o java.o args.o; do
    ar d "$DEVICE_STAGE/libjli.a" "$member" 2>/dev/null || true
done
cp "build/$DEVICE_CONF/jdk/include"/*.h "$DEVICE_STAGE/headers/"
cp "build/$DEVICE_CONF/jdk/include/ios"/*.h "$DEVICE_STAGE/headers/"
(cd "$DEVICE_STAGE" && libtool -static -o libdevice.a \
    libjvm.a libffi.a libjava.a libzip.a libnet.a libnio.a libjimage.a \
    libprefs.a libinstrument.a libmanagement.a libmanagement_ext.a libjli.a libverify.a)
cp "$DEVICE_STAGE/libdevice.a" "$ROOT/build/OpenJDK.xcframework/ios-arm64/"
cp "$DEVICE_STAGE/headers/"*.h "$ROOT/build/OpenJDK.xcframework/ios-arm64/Headers/"

cat > "$ROOT/build/OpenJDK.xcframework/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>AvailableLibraries</key>
    <array>
        <dict>
            <key>LibraryIdentifier</key><string>ios-arm64</string>
            <key>LibraryPath</key><string>libdevice.a</string>
            <key>SupportedArchitectures</key><array><string>arm64</string></array>
            <key>SupportedPlatform</key><string>ios</string>
        </dict>
    </array>
    <key>CFBundlePackageType</key><string>XFWK</string>
    <key>XCFrameworkFormatVersion</key><string>1.0</string>
</dict>
</plist>
PLIST

mkdir -p "$ROOT/Runtime/lib/lib" "$ROOT/Runtime/lib/conf/security"
cp "$IMAGE/lib/modules" "$ROOT/Runtime/lib/lib/modules"
# The port resolves time zone data as <java.home>/lib/tzdb.dat.
cp "$HOST_JDK/lib/tzdb.dat" "$ROOT/Runtime/lib/lib/tzdb.dat"
# The source java.security is a template ("security.provider.tbd"); the built image
# holds the configured file, so providers and TLS are registered.
cp "$HOST_JDK/conf/security/java.security" "$ROOT/Runtime/lib/conf/security/java.security"
mkdir -p "$ROOT/Runtime/lib/conf/security/policy"
cp -R "$HOST_JDK/conf/security/policy/." "$ROOT/Runtime/lib/conf/security/policy/"
cp "$HOST_JDK/conf/net.properties" "$ROOT/Runtime/lib/conf/net.properties"

rm -rf "$ROOT/Vendor/OpenJDK.xcframework"
cp -R "$ROOT/build/OpenJDK.xcframework" "$ROOT/Vendor/OpenJDK.xcframework"
printf 'Runtime ready: %s modules, device library and bundle resources updated.\n' "$MODULES"
