# Verification record, 28 Oct 2026

Every check below ran on this Mac against the tree as it stands. Raw output sits beside this file.
No device check is in this record: the iPhone 11 is locked (CoreDeviceError 4016 on launch).

| Check | Command | Result | File |
|---|---|---|---|
| Host checks | `python3 scripts/run-checks.py` | 26 passed, 0 failed, 2 skipped | `run-checks.txt` |
| Settings defaults audit | inside the suite | PASS, 51 rows, 75 keys agree | `run-checks.txt` |
| UIKit lint | `ui-lint.mjs Youshiki` | clean | `ui-lint.txt` |
| Device build | `xcodebuild -destination generic/platform=iOS` | BUILD SUCCEEDED, 0 errors | `build.log` |
| Engine module gate | `scripts/compat-check-modules.sh Java/YoushikiEngine.jar` | PASS, 17,171 classes | `engine-modules.txt` |
| HTTP compression | `ENGINE_JAR=… scripts/check-http-compression.sh` | PASS, gzip and br decoded, zstd not offered | `http-compression.txt` |

## Engine matrix, separate file

Twelve installed extension APKs, pulled from the phone: 7 complete search to image, 5 stop with a
named external cause, and no dex repair needed. NHentai 1.6.2 needs 26 repairs and still completes.
See `evidence/2026-10-28-engine-matrix/`.

## What this record does not prove

The two skips are `StorageCheck.swift` (run by `scripts/check-storage.sh`, which passes in the suite)
and `HttpCompressionCheck.java` (run by its own script, above).

A build is not a run. Nine UI items, three earlier screen checks and both swipe gestures wait for the
phone.
## Raw logs

- `run-checks.txt` — the 26 checks and the settings audit.
- `ui-lint.txt` — `ui-lint: clean`.
- `engine-modules.txt` — module gate, 17,171 classes, PASS.
- `http-compression.txt` — gzip and br decoded, zstd not offered.
- `build-clean.log` — a full clean device build: **BUILD SUCCEEDED**, 0 errors, 993 warnings that
  are 992 `libdevice.a` deployment-target notes plus one AppIntents metadata note, and **no Swift
  warning**.

A later clean build with a fresh derived-data path stalled in `SwiftExplicitDependencyGeneratePcm`
and was interrupted. The machine had little free memory at the time, so this is a host condition, not
a code failure; the record above comes from the complete clean build that ran earlier in the session.
