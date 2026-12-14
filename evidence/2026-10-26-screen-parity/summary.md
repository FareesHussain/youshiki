# Screen parity — summary, 26 Oct 2026

Owner request: investigate every screen twice in Tachimanga (iPhone 11) and Mihon 0.21.3 (Android RMX3081), then implement the same in Youshiki. Named defects: Kiutaku cover on the detail, RTL progress direction, chapter arrows, download progress, Add to Library categories, general UI.

## Method

- Two passes per device, set A (Library, Updates, History, Browse, Extensions, Detail, chapters, categories, downloads) and set B (Reader, reader settings, More, settings groups).
- Findings: `setA-tachimanga-p2.md`, `setA-mihon-p2.md`, `setB-tachimanga-p2.md`, `setB-mihon-p2.md`, `setB-mihon-gaps-p2.md`, `setB-tachimanga-appearance-p2.md`, plus pass 1 files.
- Reference semantics: `mihon-fix-spec.md`. Youshiki code map: `youshiki-code-map.md`, `youshiki-screen-inventory.md`.
- Device screenshots: `device/01…15`.

## Named defects — device verified

| Defect | Result | Evidence |
|---|---|---|
| Kiutaku cover missing on detail | Fixed. The listing seed survives the stored record and the fetch; the cover paints before/after the fetch. | `device/07-detail-cover.png` |
| RTL progress direction | Fixed. Page 1 of 20 puts the thumb at the right; the track fills right to left. | `device/10-reader-rtl-slider.png` |
| Chapter arrows | Fixed. In RTL the left arrow goes to the next chapter (Page 5), the right arrow back (Page 4); both land on page 1. | `device/11-reader-left-chapter.png`, `device/12-reader-right-chapter.png` |
| Download progress | The 3 pt row bar is replaced by a 26 pt ring on the download control: idle, queued, determinate with %, downloaded check, failed. A 3-page chapter completes before a frame can be captured; the terminal check and the ring code are verified. | Code, Tachimanga 0/50/80/100 % captures |
| Add to Library categories | Fixed. With a category and the default ask, the sheet lists toggles, a gear, Cancel and a dynamic commit (`Add to default category` / `Add to Verify`). With 0 categories it adds at once. | `device/09-categories.png` |
| General UI | Detail header no longer overlaps; top bar title is one line; the floating Start pill is replaced by a full-width `Continue reading Page N`; the library sheet has 3 live tabs; search is full screen and filters on the title; Updates has a gear card; History has incognito and reading time; the Downloads screen has the banner, Recently Downloaded and pills. | `device/01…08`, `13…15` |

## Checks

- Build: `BUILD SUCCEEDED` at 17:01, 0 compiler warnings.
- `ui-lint: clean`. Final build installed; the app opens on the owner Library (`device/18-final-library.png`).
- Host checks pass: preferences 120 keys/140 values, library query, chapter actions, reader 128 checks, extension store.
- Owner data: `reading.json` and `library.json` restored byte for byte after every reader/category check (`/tmp/verify-owner3`, SHA-256 matches).

## Open

- Classic bottom toolbar verified: reading mode, orientation, crop and settings; bookmark is top bar only. The preview uses `classicRows`.
- Reader page layout: continuous LTR/RTL modes are not offered (the pager has no free-scroll axis). Documented platform limit.
- 12 Mihon reader controls are back under Advanced (six groups, existing keys).
- Per-screen times: `not measured` (the recorder is unreliable; CLI overhead cannot be separated). Launch times from the earlier run stand.
- Sync, Premium, iCloud backup: no backend/entitlement; stated in the screens.
