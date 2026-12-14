# TestFlight build 1.0 (10) — 14 Dec 2026

## Result

Build `1.0 (10)` is in App Store Connect, processed and in internal beta testing. This is not an App Store approval.

| Item | Value |
|---|---|
| Build id | `1b02c631-3e11-4e53-b102-ac8b9c42cd0b` |
| Upload id | `1b02c631-3e11-4e53-b102-ac8b9c42cd0b` |
| File id | `e1120409-b9b6-40fa-a0bf-67a5142f8e85` |
| Processing state | `VALID` |
| Internal build state | `IN_BETA_TESTING`, auto-notify on |
| External build state | `READY_FOR_BETA_SUBMISSION` |
| Min iOS | 18.0 |
| IPA | `.asc/artifacts/Komikku10.ipa`, 58,946,503 bytes, SHA-256 `8fc2a950a3fa4fc2690937f1dea0e5416fde3ed9a6efd2f7c2460c35312022bf` |
| Archive | `.asc/artifacts/Komikku10.xcarchive` (version `1.0`, build `10`, Release) |

## Steps

| Step | Result |
|---|---|
| Remote newest build before archive | 9, so 10 is the next number |
| `project.yml` `CURRENT_PROJECT_VERSION` | 9 → 10, `xcodegen generate` |
| Release archive (`asc xcode archive`) | `** ARCHIVE SUCCEEDED **` |
| Export (`scripts/tf-export.sh`, manual signing, profile `Youshiki App Store`) | `** EXPORT SUCCEEDED **`, no script change needed |
| Upload (`asc builds upload --app 6827490510 --wait`) | committed, build discovered |
| Post-upload (`asc builds list`, `build-beta-detail view`) | `VALID`; internal `IN_BETA_TESTING`; external `READY_FOR_BETA_SUBMISSION` |

Logs: `Komikku10-archive.log`, `Komikku10-export.log`, `Komikku10-upload.log` in this folder. Secrets stay in `~/.secrets/youshiki-signing/`; none were printed.

## Contents

The build packages the working tree after the combined UI fix pass, as verified in `evidence/2026-12-14-ui-fix-pass/`: Debug build succeeded (993 warnings = 992 `libdevice.a` baseline + 1 AppIntents note, none new), `ui-lint: clean`, `ReaderBehaviorCheck` 235 checks passed. It also carries everything in build 9 (selectable app icons). The archive was a fresh Release build of the same tree; the Release configuration itself was not separately warning-counted.

## Not verified on a device

- The verification pass ran on the host only. This build was not installed on the iPhone 11 and no screenshot was taken by this worker. The owner reported the iPhone 11 connected during the upload; a separate device check is a follow-up.
- The reader tall-page and next-chapter fixes are host-verified only (`ReaderBehaviorCheck`). They are not proven on a device.
- Selectable app icon switching was already unverified on a device in build 9 and stays so.
- 993 `libdevice.a` version warnings stay. The zero-warning gate is not met.
- Builds 1, 2, 3, 5, 6, 7, 8 and 9 stay in App Store Connect.
