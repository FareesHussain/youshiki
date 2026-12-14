# TestFlight builds — 27 Oct 2026

## Result

App Store Connect holds the app record `Komikku` with bundle id `app.farees.youshiki`.

| Build | Uploaded | State |
|---|---|---|
| `1.0 (1)` | 15:11 | Crashed on launch: null `JIMAGE_*` pointer. Do not test. |
| `1.0 (2)` | 15:38 | Aborted on a signal inside `ucontext_get_pc`. Do not test. |
| `1.0 (3)` | 16:06 | Aborted when a notification was opened. Do not test. |
| `1.0 (5)` | 23:40 | Notification tap fixed. Test this one. |

`project.yml` already carried `CURRENT_PROJECT_VERSION` 4 when this change started, so the new archive took build 5. Expire every build below 5.

## Notification crash — build 3

The owner opened a failed-download notification and the app aborted.

```
NSAssertionHandler handleFailureInMethod:object:file:lineNumber:description:
-[UIApplication _performBlockAfterCATransactionCommitSynchronizes:]        UIApplication.m:3426
-[UIApplication _updateStateRestorationArchiveForBackgroundEvent:...]      UIApplication.m:12156
-[UIApplication _updateSnapshotAndStateRestorationWithAction:windowScene:] UIApplication.m:12201
@objc closure #1 in AppDelegate.userNotificationCenter(_:didReceive:)
...
completeTaskWithClosure
```

The exception was thrown on thread 31, a Swift concurrency worker. The main thread sat idle in
`mach_msg`.

### Cause

The response callback ran inside the window transition and state-restoration commit that the
notification tap causes. It walked `UIApplication.shared.connectedScenes` and started navigation
at once (`popToRootViewController`, `select`, `pushViewController`). UIKit asserts when its
transaction and snapshot work is re-entered from that delivery.

### Fix

- `YKNotificationRouter` is a main-actor object with a weak reference to the live `SceneDelegate`,
  set in `scene(_:willConnectTo:options:)`.
- The delegate now records the destination and nothing else. It no longer reads
  `UIApplication.shared`.
- `SceneDelegate.queueNotification` appends the destination and drains on the next main-queue
  block, after UIKit finishes the commit.
- The cold-launch response path uses the same method.
- `-YoushikiNotificationRoute` (DEBUG only) routes a `downloads` tap four seconds after launch so
  the path can be checked without a real notification.

### Verification on the iPhone 11

1. Debug build with `-YoushikiNotificationRoute`: `YK time screen YKDownloadsViewController +6212ms`.
   The routing, the deferred drain and the navigation all work.
2. Release-testing build of `1.0 (5)`: the JVM starts, the Webtoons JAR loads, the app stays up.
   No crash report.
3. Limit: the device check cannot tap a real notification banner, so the exact UIKit transition
   that aborted build 3 is not replayed. The code path that touched UIKit inside the delivery is
   gone.

## Build 1 crash


The owner sent a TestFlight crash report for `1.0 (1)` on the iPhone 15 (iOS 26.2.1).
`EXC_BAD_ACCESS`, `SIGKILL`, `CODESIGNING 2 Invalid Page` at address `0x0`.

The stack, resolved from the archive dSYM:

```
0x0
ClassLoader::lookup_vm_options() + 120
Arguments::parse(JavaVMInitArgs const*) + 1208
Threads::create_vm(JavaVMInitArgs*, bool*) + 188
JNI_CreateJavaVM + 148
YKCreateVM (RuntimeBridge.m:103)
```

The crash reproduced on the iPhone 11 with a `release-testing` export of the same archive.
It was not the signature and not the device: a Debug build on the same phone worked.

### Cause

`ClassLoader::load_jimage_library()` finds the four `JIMAGE_*` functions with
`os::lookup_function` = `dlsym(RTLD_DEFAULT, name)`. `os::lookup_function` is the only path:
the class-library natives use the same lookup through `os::dll_lookup`.

Two Release steps removed those symbols from the executable:

1. `-Wl,-all_load` keeps the JVM objects, then `-dead_strip` deletes every function that only
   `dlsym` refers to. The generated keeper array `youshiki_keep_natives` is itself unreferenced,
   so it dies too.
2. `STRIP_STYLE = all` runs `strip -u -r` on the archive product, which removes the remaining
   global names from the export table.

| Binary | Exported `JIMAGE_*` | Exported `Java_*` |
|---|---|---|
| Debug app | yes | 814 in total |
| Release archive of build 1 | 0 | 0 |

In a Debug build the assert in `load_jimage_library()` is active and the symbols survive. In a
Release build `NDEBUG` removes the assert, `JImageOpen` stays null, and the call jumps to `0x0`.

A local link experiment reproduced both steps: `-all_load` + `-dead_strip` + `-u _loadfunctions`
gives 0 exports, `-export_dynamic` restores them, and `strip -u -r` removes them again.

### Fix

`project.yml`, target `Youshiki`:

- `OTHER_LDFLAGS` gains `-Wl,-export_dynamic`. The JVM natives stay alive and exported.
- `STRIP_STYLE` is `non-global`, so the archive strip keeps the global names.

The Release archive of build 3 exports `JIMAGE_*` (5), 606 `Java_*` and 203 `JVM_*` symbols.

## Build 2 crashes

Two more TestFlight reports for `1.0 (2)` on the iPhone 15:

| Report | Signal | Where the main thread was | Time after launch |
|---|---|---|---|
| `6667075C` | `SIGABRT` | idle in `mach_msg` | 3 min 21 s |
| `577D0446` | `SIGABRT` | Core Animation layer commit | 5 min 55 s |

Both end in the same place:

```
os::abort
VMError::report_and_die
report_should_not_call
os::Posix::ucontext_get_pc
JVM_handle_bsd_signal
_sigtramp
```

### Cause

The Zero build uses the CPU port `src/hotspot/os_cpu/bsd_zero`, and that port defines the
ucontext helpers as stubs:

```cpp
address os::Posix::ucontext_get_pc(const ucontext_t* uc) {
  ShouldNotCallThis();
  return nullptr;
}
```

`signals_posix.cpp` calls `os::Posix::ucontext_get_pc(uc)` at line 600 for every signal the VM
handles, before any signal-specific check. A socket write that raises SIGPIPE therefore aborts
the whole app, and the abort lands on the thread that received the signal, often the main thread
inside UIKit.

### Fix

`scripts/build-runtime.sh` patches `os_bsd_zero.cpp` for `__APPLE__ && AARCH64`:

- `ucontext_get_pc` returns `uc->uc_mcontext->__ss.__pc`.
- `ucontext_set_pc` writes the same field.
- `fetch_frame_from_context` reads `__pc`, `__sp` and `__fp`, and builds the frame with
  `frame()`, `set_sp` and `set_pc`. The Zero `frame` has no three-argument constructor.

The rebuild also needed two build fixes:

- The device `spec.gmk` recorded `iPhoneOS26.2.sdk`, which Xcode 27.2 removed. The file is
  deleted so the script configures again against the current SDK.
- The hotspot precompiled header came from clang 17 and the current compiler is clang 21. The
  stale PCH directory is deleted.
- The host `jdk-image` is now reused when it exists, because its configure recorded the old
  macOS SDK.

Rebuilt artifacts: `Vendor/OpenJDK.xcframework/ios-arm64/libdevice.a` is 28,285,592 bytes from
27 Oct 15:55, and `Runtime/lib/lib/modules` is rebuilt by jlink.

## Build 3 verification on the iPhone 11

1. Installed `.asc/artifacts/Komikku3-release-testing.ipa` (release-testing signature, `get-task-allow` false).
2. Launched it. The JVM started and loaded the Webtoons 1.6.0 extension JAR.
3. `agent-device`: More tab shows `Youshiki. Version 1.0 (3)`. Browse shows the installed sources.
4. Opened Weeb Central, searched `one piece`, and got results: One Piece, One Piece (Color), One Piece Party, One Piece - Ace's Story and more. That runs the JVM, OkHttp and the socket path.
5. Opened a detail, went home, waited 100 s, and reopened the app. It stayed up.
6. About six minutes of runtime. No crash report after 15:33:52, which is build 2.

## Artifacts

| Artifact | Path | Size / hash |
|---|---|---|
| Archive 3 | `.asc/artifacts/Komikku3.xcarchive` | 120 MB, version 1.0 (3) |
| App Store IPA 3 | `.asc/artifacts/Komikku3.ipa` | 50 MB, SHA-256 `3663c578568889eb0fe4ceb25c615285a3343c3a8bf70990f68faac6de209c7a` |
| Release-testing IPA 3 | `.asc/artifacts/Komikku3-release-testing.ipa` | 50 MB |

Signing: `iOS Team Store Provisioning Profile: app.farees.youshiki`, `beta-reports-active` true,
`get-task-allow` false, team JVVUN7BSSF.

## Commands

```sh
./scripts/build-runtime.sh
xcodegen generate
asc xcode archive --project Youshiki.xcodeproj --scheme Youshiki --configuration Release \
  --clean --archive-path .asc/artifacts/Komikku3.xcarchive \
  --xcodebuild-flag=-destination --xcodebuild-flag=generic/platform=iOS \
  --xcodebuild-flag=-allowProvisioningUpdates --output json
asc xcode export --archive-path .asc/artifacts/Komikku3.xcarchive --ipa-path .asc/artifacts/Komikku3.ipa \
  --export-options .asc/ExportOptions.export.plist \
  --xcodebuild-flag=-allowProvisioningUpdates --output json
xcodebuild -exportArchive -archivePath .asc/artifacts/Komikku3.xcarchive \
  -exportOptionsPlist .asc/ExportOptions.upload.plist -exportPath .asc/artifacts/upload-out3 \
  -allowProvisioningUpdates
```

## Open

- TestFlight group, tester invite and build assignment need App Store Connect credentials.
  `asc auth status` lists zero profiles, no `ASC_*` variables exist, and no `AuthKey_*.p8` is on
  disk, so the upload used the Xcode account token, which does not serve API reads or writes.
- Builds 1 and 2 stay in App Store Connect. Test build 3 only.
- The Release link still prints 993 warnings: `Runtime/lib/libdevice.a` is built for iOS 26.2 and
  the app links it at 18.0. The zero-warning gate is not met.

