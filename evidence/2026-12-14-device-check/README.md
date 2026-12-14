# Device check, 2026-12-14

Device: iPhone 11, UDID `00008030-001524113E51402E`, iOS 27.2 (host dialog offered 27.2.1).
Build: Debug, `1.0 (10)`, working tree with the UI fix pass plus the TestFlight build 10 code.
Driver: `agent-device` 0.21.12 (screenshots and point taps, 414 x 896 pt; screenshots are 828 x 1792 px).
Scope: no code was changed, no TestFlight upload, no commit.

## Build and install

- `xcodegen generate`, then `xcodebuild` Debug for the UDID: **BUILD SUCCEEDED** (`build.log`).
- 993 warnings, almost all the linker note "built for newer iOS version (27.2) than being linked (18.0)" from `libdevice.a`. No Swift compile warning was seen in the grep. AGENTS.md says zero warnings, so the linker note still needs an owner decision.
- `devicectl device install app` over the existing install, same bundle id. User data kept. Launch OK.

## Results

| # | Check | Result | Evidence |
|---|---|---|---|
| 1 | Cold launch: Library renders, no blank band at the bottom, tabs and counts | **PASS** | `01-library-cold.png`, `51-library.png`, `53-library-final.png` |
| 2a | Paged RTL reader (Liar Game): pages fit the width and are centred | **PASS** | `17`, `18`, `20`, `21` |
| 2b | Tap zones move pages from a page above 0 | **PASS** | `19-liar-after-left-tap.png` |
| 2c | Forward at the last page opens the NEXT chapter (Ch 1 p39 to Ch 2 p1) | **PASS** | `21`, `22`, `22b`, `23` |
| 2d | Backward at page 1 returns to the previous chapter (Ch 2 p1 to Ch 1 p39) | **PASS** | `24-liar-back-to-prev.png` |
| 2e | Tall page renders at full height | **NOT TESTED** | No tall (webtoon-style) page was found in the downloaded chapters I opened. |
| 2f | Gallery mode reader (Frieren, the per-manga mode) | **FAIL** | See below. |
| 3a | App icon row shows the current name | **PASS** | `33-appearance.png` |
| 3b | Sheet: 3-column grid fits the screen, all 9 icons reachable | **PASS** | `34-app-icon-sheet.png`, `42-icon-sheet.png` |
| 3c | Soot Sprites: label updates, home icon changes | **PASS** | `36`, `41`, `40-icon-soot-sprites-siri-suggestions.png` |
| 3d | Pixel Book: label updates, home icon changes | **PASS** | `44`, `46-icon-pixel-book-siri-suggestions.png` |
| 3e | Restore Default | **PASS** | `48-default-restored.png` (label reads Default) |
| 4a | Library selection mode, bars docked at the bottom | **PASS** | `52-library-selection.png` |
| 4b | Manga detail: download menu anchored under the tapped icon | **PASS** | `27-detail-download-menu.png` (menu card sits under the icon, trailing aligned) |
| 4c | Download queue opens without layout breaks | **PASS** | `50-download-queue.png` (Recently Downloaded 586, Resume, Concurrent 5) |
| 4d | History opens without layout breaks | **PASS** | `29-history.png` |
| 4e | More tab | **PASS** | `28`, `49` |

Home-screen icons were confirmed through the Spotlight "Siri Suggestions" tile, because the Youshiki icon was not on home pages 1 to 3 and the App Library was not searched.

## Failures

### F1. Gallery reader mode (Frieren, per-manga Gallery mode)

Observed on the iPhone 11 with the chapter opened from the detail page:

- The reader came up stuck: a lone tile at the bottom right, page counter 7/17, taps ignored (`03`, `03b`, `04`). Relaunch with `devicectl --terminate-existing` was needed (`08-relaunch.png`).
- After relaunch the grid opened with about 380 px of black at the top and a white block (`09`, `10`).
- The fullscreen preview showed Chapter 144 while the grid said Chapter 145 (`10-gallery-tap-center.png`).
- Scrolling the grid led to an all-black screen (`14-gallery-scrolled-top.png`).
- I found no way to leave the gallery reader except the app relaunch (`11`, `12`, `13`).

This is a real bug in the Gallery layout, not an agent-device artefact: the same chapter list in paged mode (Liar Game) works.

### F2. One missed forward tap

At the last page of Liar Game Chapter 1 the first forward tap did not advance (`22-liar-after-advance.png`); the next tap did (`22b`). Possibly a tap landing during a prefetch. Not reproduced a second time.

## Notes on the evidence files

- `15-vinland-detail.png` is the Library, not a Vinland detail.
- `16-liar-ch4-open.png` shows Chapter 1 page 2.
- `26-detail-download-menu.png` is the Sarashi Asobi detail, reached by a mis-tap on a Suggestions item.
- `29-history.png` was first named `29-settings.png`.
- `45b-ios-software-update-prompt-dismissed.png`: an iOS "Software Update" prompt appeared over the home screen. I chose Later, then Remind Me Later. No OS update was scheduled.

## Data risk

- No data was deleted or reset. Before the first launch I copied `reading.json` (23,010,022 bytes) and `library.json` (98,006 bytes) to `/tmp/yk-backup-1214/` with checksums in `sha.txt`.
- The reading store did change as expected from real use: Liar Game Chapter 1 read, Frieren history entry at Chapter 144 page 1.
- The app icon is back to Default.
- Selection mode was exited with nothing changed.

## Still open

- Tall-page check (bug A) in paged mode.
- Fix F1, then re-run the Frieren check.
- The linker warning noise versus the zero-warning rule.
