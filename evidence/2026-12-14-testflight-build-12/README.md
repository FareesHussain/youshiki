# TestFlight build 1.0 (12) — 14 Dec 2026

Build `1.0 (12)` is in App Store Connect, processed and in internal beta testing. Not an App Store approval.

| Item | Value |
|---|---|
| Build id | `89afa86f-77f8-4de6-8cd0-e7a05647f008` |
| File id | `e43c5afe-4219-4a4e-a59f-81b71039b430` |
| Processing | `VALID` |
| Internal state | `IN_BETA_TESTING`, auto-notify on, group `INTERNAL` (`285a5883-fe68-4a8d-a306-9aac17ca0146`) |
| External state | `READY_FOR_BETA_SUBMISSION` |
| What to Test | localization `147a5843-0f26-4e71-a38a-dc6b3a316a8e` (en-US) |
| IPA | `.asc/artifacts/Komikku12.ipa`, 59,103,284 bytes, SHA-256 `0afb5e84f3dea791d266379f9c47c403e59549ad693d777574e9dac180abc427` |

## Steps

| Step | Result |
|---|---|
| Remote newest before archive | 11, so 12 is next |
| `project.yml` `CURRENT_PROJECT_VERSION` | 11 → 12, `xcodegen generate` |
| Archive (Release, `generic/platform=iOS`) | `** ARCHIVE SUCCEEDED **` |
| Export (`scripts/tf-export.sh`) | `** EXPORT SUCCEEDED **` |
| `ui-lint` | clean |
| Upload (`asc builds upload --app 6827490510 --wait`) | committed, discovered, `VALID` |

## Contents since build 11

Selectable app icons (9; Settings → Appearance → App icon), reader and fullscreen gallery preview fixes, blank-page fix, UI/UX fix pass, download queue and engine fixes. Evidence: `evidence/2026-12-14-app-icons/`, `2026-12-14-gallery-fix/`, `2026-12-14-ui-fix-pass/`, `2026-12-14-device-check/`.

GitHub release: tag `v1.0-12` on `FareesHussain/youshiki` (created for this release; commit `e2b620c` plus evidence).
