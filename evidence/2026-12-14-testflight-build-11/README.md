# TestFlight build 1.0 (11) — 14 Dec 2026

## Result

Build `1.0 (11)` is in App Store Connect, processed and in internal beta testing. This is not an App Store approval.

| Item | Value |
|---|---|
| Build id | `28b624c5-3085-49b0-8c89-27e4d8c540dc` |
| Upload id | `28b624c5-3085-49b0-8c89-27e4d8c540dc` |
| File id | `1fbaca8e-8567-48c6-9ccb-db5c35c495e5` |
| Processing state | `VALID` |
| Internal build state | `IN_BETA_TESTING`, auto-notify on |
| External build state | `READY_FOR_BETA_SUBMISSION` |
| Min iOS | 18.0 |
| IPA | `.asc/artifacts/Komikku11.ipa`, 58,949,907 bytes, SHA-256 `793e46d8de5d59cf1740125973e5cf54c641ea12e834358109331d6f79130de6` |
| Archive | `.asc/artifacts/Komikku11.xcarchive` (version `1.0`, build `11`, Release) |

## Steps

| Step | Result |
|---|---|
| Remote newest build before archive (`asc builds list --sort=-version`) | 10, so 11 is the next number |
| `project.yml` `CURRENT_PROJECT_VERSION` | 10 → 11, `xcodegen generate` |
| Release archive (`asc xcode archive`, clean, `generic/platform=iOS`, `-allowProvisioningUpdates`) | `** ARCHIVE SUCCEEDED **` |
| Export (`scripts/tf-export.sh`, unchanged) | `** EXPORT SUCCEEDED **` (a harmless `DVTDeveloperAccountManager` credentials line appears in the log) |
| Upload (`asc builds upload --app 6827490510 --ipa ... --wait`) | committed, build discovered |
| Post-upload (`asc builds list`, `asc builds build-beta-detail view`) | `VALID`; internal `IN_BETA_TESTING`; external `READY_FOR_BETA_SUBMISSION` |

Logs: `Komikku11-archive.log`, `Komikku11-export.log`, `Komikku11-upload.log`, `Komikku11-beta-detail.json`. Secrets stay in `~/.secrets/youshiki-signing/`; none were printed.

## Contents

Build 10 plus the Gallery preview fix from thread `thr_58izka4w24`: the working-tree change to `Youshiki/Product/Reader/YKGalleryPreviewController.swift` (234 insertions, 32 deletions). The archive packages the working tree as it stood, so it also holds every other uncommitted change in the tree. Its own evidence is in `evidence/2026-12-14-gallery-fix/`.

## Not verified

- This worker did not install build 11 on a device and took no screenshot. Device proof of the Gallery fix is whatever `evidence/2026-12-14-gallery-fix/` holds, and it was not re-checked here.
- The 993 `libdevice.a` version warnings stay. The zero-warning gate is not met.
- Builds 1, 2, 3, 5, 6, 7, 8, 9 and 10 stay in App Store Connect.
