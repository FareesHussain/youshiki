# Mihon 0.21.3 — set B, pass 1: Reader and reader settings

Device RMX3081, serial `bf948460`, `app.mihon` 0.21.3. App window 1080 × 2158 px, screenshots 1080 × 2400, 480 dpi.
Tool: `uiautomator dump` + `exec-out screencap`. Evidence `/tmp/ref/setB/b0*.png|.xml`.
Two visits, 14:2x…14:3x (walk) and 14:4x (state check). Verdicts: `confirmed` = seen in both visits, `new` = first record, `missing` = absent, `unknown` = not reachable without a state change.
Entry: library cell `Byoru – Maki Zenin Dress` → detail → the single chapter → reader at the stored page **14 of 71**. This series uses the global reading mode `Paged (right to left)`, so every page arrow is mirrored.

## 1. Reader chrome (visit 1 b004, visit 2 b047)

| Element | Position (px) | Type | Label | Tap | Notes |
|---|---|---|---|---|---|
| Back | 48,170 in a 144² box at 12,134 | icon | `Navigate up` | closes the reader | returns to the detail |
| Title | 168,140…768,218 | text, 2 lines | `Byoru – Maki Zenin Dress` | opens the **manga detail** (b035) | pushes the detail, the reader stays in the stack |
| Subtitle | 168,218…305,272 | text | `Chapter` | not tested | the chapter name, under the title |
| Bookmark | 816,170 in a 144² box at 780,134 | icon | `Bookmark chapter` | not tapped | toggles the entry bookmark |
| More | 960,170 in a 144² box at 924,134 | icon | `More options` | opens a popup | 3 rows, §4 |
| Previous chapter | 912,1956…1056,2100 | round icon | `Previous chapter` | nothing happens, **no toast** | sits on the right; RTL mirror |
| Next chapter | 24,1956…168,2100 | round icon | `Next chapter` | nothing happens, **no toast** | sits on the left; RTL mirror |
| Page counter, total | 216,2006…251,2050 | text | `71` | — | left value = page count |
| Page slider | 245,1962…835,2094 | seek bar | — | tap or drag seeks | fills from the right; 5 px bar thumb |
| Page counter, current | 835,2006…864,2050 | text | `14` | — | right value = the page |
| Reading mode | 115,2124…259 | icon | `Reading mode` | dialog, §4 | phone + gear glyph |
| Rotation | 350,2124…494 | icon | `Rotation` | dialog, §4 | phone + rotate arrows |
| Crop borders | 586,2124…730 | icon | `Crop borders` | toggles at once | glyph is slashed while off |
| Settings | 821,2124…965 | icon | `Settings` | opens the sheet on the **Reading mode tab** | gear glyph |

- The page row is 144 px high at y 1956 with one pill 200…880. The action row is 4 buttons of 144 px at y 2124: its AX box stops at the window edge 2158 (34 px tall), while the icons draw at centre 2165 above the gesture bar.
- Tap-zone split at x = 360 and x = 720. A tap on x = 719 counts as the right zone.
- Slider mapping, measured on two seeks: `page = 71 − 0.143 × (x − 299)`; a tap at 600 gave 28, at 705 gave 14. With the chrome hidden the counter reads `14 / 71` at the bottom centre and stays up (5 s, b049), not transient.

## 2. Tap zones and gestures

| Gesture | Where | Result |
|---|---|---|
| Tap | left third, any height | next page (RTL) |
| Tap | right third, any height | previous page |
| Tap | middle third | show or hide the chrome |
| Tap | top-left 150,90 and bottom-left | next page; the zones reach every edge |
| Tap | top-centre 540,90 and bottom-centre 540,2130 | show chrome |
| Tap | bottom-right 930,2130 with the chrome up | hits the Settings button, not a zone |
| Swipe right 200→800 / left 800→200 | page | next page (28 → 29) / previous page |
| Swipe up or down | page | nothing, the chrome state does not change |
| Double tap | centre | zooms in; a second double tap returns to the exact fit frame (`b020` = `b022`, AE 0) |
| Long press 0.9 s | page | page action sheet, §4 |
| Pinch | page | `not run`: `input` cannot send a two-pointer gesture and the device has no root |
| Drag down | settings sheet | `unknown`; a swipe up inside it scrolled the content, no dismiss |

## 3. Reader settings sheet (b010, b032, visit 2 b048)

Bottom sheet, round top corners, full width, **no title, no handle, no scrim**. 3 tabs at y 513: `Reading mode` 53…308, `General` 473…607, `Custom filter` 789…1011. The selected tab has an underline. The body is a scroll view from 636 to 2158. The height follows the content: the Custom filter tab shrinks the sheet to 610 px (top edge 1548), the Reading mode tab is full height (top edge 468).
Controls: pills are outline, the chosen pill is filled grey; switches here are **square checkboxes**, not toggles. `For this series` marks the per-series block: `Reading mode` and `Rotation` apply to this title only.

| Tab | Rows, in order | Values and defaults |
|---|---|---|
| Reading mode | header `For this series` | — |
| | `Reading mode` | Default ●, Paged (left to right), Paged (right to left), Paged (vertical), Long strip, Long strip with gaps |
| | `Rotation` | Default ●, Free, Portrait, Landscape, Locked portrait, Locked landscape, Reverse portrait |
| | header `Paged` | — |
| | `Tap zones` | Default ●, L shaped, Kindle-ish, Edge, Right and Left, Disabled |
| | `Invert tap zones` | None ●, Horizontal, Vertical, Both |
| | `Scale type` | Fit screen ●, Stretch, Fit width, Fit height, Original size, Smart fit |
| | `Zoom start position` | Automatic ●, Left, Right, Center |
| | `Crop borders` | ☐ off |
| | `Automatically zoom into wide images` | ☑ on |
| | `Pan wide images` | ☑ on |
| General | `Background color` | Black ●, Gray, White, Auto |
| | `Show page number` | ☑ on |
| | `Use vertical chapter navigator in` | Paged (left to right), Paged (right to left), Paged (vertical), Long strip, Long strip with gaps — all clear |
| | `Fullscreen` | ☑ on |
| | `Show content in cutout area` | ☑ on |
| | `Keep screen on` | ☐ off |
| | `Show actions on long tap` | ☑ on |
| | `Always show chapter transition` | ☑ on |
| Custom filter | `Custom brightness` | ☐ off; when on, an inline slider appears, value `0`, thumb centred |
| | `Custom color filter` | ☐ off; when on, 4 inline sliders `Red` / `Green` / `Blue` / `Alpha`, all `0` |
| | `Color filter blend mode` (with the filter on) | Default ●, Multiply, Screen, Overlay, Dodge / Lighten, Burn / Darken |
| | `Grayscale`, `Inverted` | ☐ off, ☐ off |

- The last row of each tab clips at the window edge (`Tap zones`, `Inverted`: 4–28 px). The sheet scrolls, so the row is reachable.
- Both visits show `Reading mode = Default` and the four Custom filter rows off.

## 4. Reader menus and dialogs

| Surface | Shape | Rows |
|---|---|---|
| More menu (b019) | popup at 492…1080, rows 144 px at y 168 / 312 / 456 | `Open in WebView`, `Open in browser`, `Share` — **only 3** |
| Page action sheet (b023) | bottom sheet, 4 equal cells of 252 px | `Set as cover`, `Copy to clipboard`, `Share`, `Save` |
| Reading mode dialog (b027) | bottom sheet, title, 2-column icon grid | `Paged (left to right)`, `Paged (right to left)`, `Paged (vertical)`, `Long strip`, `Long strip with gaps`, plus `Apply` at 664,2076…1008,2158 |
| Rotation dialog (b031) | same component | `Free`, `Portrait`, `Landscape`, `Locked portrait`, `Locked landscape`, `Reverse portrait`, plus `Apply` |
| Crop toast (b028, b029) | small dark pill at the bottom centre, short lived | the crop glyph and `On` or `Off` |

- The two dialogs mark **no current value** and have no Cancel. `Apply` is a grey pill at the bottom right. A mode cell does nothing until `Apply`.
- `missing`: no `Chapters`, `Reader settings`, `Tap zone map`, `Auto scroll`, `Mark previous read` or `Delete download` row in the overflow. The APK resource pool has no string `Tap zone map`, `Auto scroll`, `Mark previous read` or `Reader settings`, so these features do not exist in 0.21.3. Auto-scroll is therefore `missing`, not hidden.

## 5. Global reader settings — Settings → Reader (v1…v6, `b038`)

One screen, 7 sections, no sub-screen. Route: More tab → `Settings` → `Reader` (`Reader` / `Reading mode, display, navigation`). The screen scrolls; the 40 rows need about 6 screenfuls.

| Section | Row | Value, default | Kind |
|---|---|---|---|
| — | Default reading mode | Paged (right to left) | radio dialog, 5 modes, `Cancel` only, applies on tap |
| — | Double tap animation speed | Normal | value row, dialog not opened |
| — | Show reading mode | on | toggle |
| — | Show tap zones overlay | off | toggle |
| — | Animate page transitions | on | toggle |
| — | Load ahead only on Wi-Fi | on | toggle, description |
| Display | Default rotation | Free | value row, dialog not opened |
| Display | Background color | Black | radio dialog, 4 values, `Cancel` only |
| Display | Fullscreen | on | toggle |
| Display | Show content in cutout area | on | toggle |
| Display | Keep screen on | off | toggle |
| Display | Show page number | on | toggle |
| E-Ink | Flash on page change | off | toggle, `Reduces ghosting on e-ink displays` |
| Reading | Skip chapters marked read | off | toggle |
| Reading | Skip filtered chapters | on | toggle |
| Reading | Skip duplicate chapters | off | toggle |
| Reading | Always show chapter transition | on | toggle |
| Paged | Tap zones | Default | radio dialog, 6 values, `Cancel` only |
| Paged | Invert tap zones | None | value row, dialog not opened |
| Paged | Scale type | Fit screen | value row, dialog not opened |
| Paged | Zoom start position | Automatic | value row, dialog not opened |
| Paged | Crop borders | off | toggle |
| Paged | Automatically zoom into wide images | on | toggle |
| Paged | Pan wide images | on | toggle |
| Paged | Split wide pages | off | toggle |
| Paged | Rotate wide pages to fit | off | toggle |
| Long strip | Tap zones | Default | radio dialog |
| Long strip | Invert tap zones | None | value row |
| Long strip | Side padding | 0 % | inline slider under the row, 24 step ticks, value on the right |
| Long strip | Sensitivity for hiding menu on scroll | Low | value row, dialog not opened |
| Long strip | Crop borders | off | toggle |
| Long strip | Split wide pages | off | toggle |
| Long strip | Rotate wide pages to fit | off | toggle |
| Long strip | Double tap to zoom | on | toggle |
| Long strip | Disable zoom out | off | toggle |
| Navigation | Volume keys | on | toggle |
| Navigation | Invert volume keys | on | toggle |
| Navigation | Use vertical chapter navigator in | None | multi-select row, dialog not opened |
| Actions | Show actions on long tap | on | toggle |
| Actions | Save pages into separate folders | off | toggle, `Creates folders according to entries' title` |

- Switch states read from the toggle glyph pixels (mean brightness of the 900…1030 band: 152 = on, 69 = off). Two rows clip at the window edge and came from a crop. The value dialogs are a centred **card**: title, radio list, one `Cancel`, no OK.

## 6. Timings

`not measured`. Reason: this ROM has no `screenrecord`, and one `uiautomator dump` costs 2–4 s, so no per-screen wall clock can be isolated. No value is estimated. The only timing fact is that a seek settles inside one dump (about 1.2 s).

## 7. Restored owner state

| Change | Restored | Proof |
|---|---|---|
| Reader page 14 → 28 → 27 → 11 | Yes, back to 14 by the slider; detail reads `Page: 14` | `b033` → `b050` |
| Crop borders on | Yes, off; the glyph is slashed and the toast read `Off` | `b028` → `b029`, `crop-b047.png` |
| Custom brightness on | Yes, off, slider gone | `b013` → pg `Custom brightness … Grayscale` |
| Custom color filter on | Yes, off, 4 sliders gone | `b014` → pg |
| Reading mode dialog, Rotation dialog opened | Yes, `Apply` never pressed; the sheet still shows `Default` on visit 2 | `b027`, `b031`, `b048` |
| Default reading mode / Tap zones / Background color dialogs | Yes, `Cancel` on each; values Paged (right to left), Default, Black | `b040`, `b041`, `b042` |
| Settings → Reader scrolled end to end | No value touched; every toggle re-read on the second pass | `v1`…`v6` |
| Chapter read state | Never changed; the detail keeps the `Unread` dot | `b002` vs `b050` |

History holds the same 5 rows before and after. The only delta is the owner row `Byoru – Maki Zenin Dress / Ch. 1`: its time moved 12:50 → 14:31 (two reader opens) and its page is still 14. Nothing was downloaded, deleted, bookmarked or marked read.

## 8. Requirements for Youshiki

1. The reader MUST show a top bar with back, the title, the chapter name, a bookmark and one overflow. A title tap MUST open the manga detail.
2. The page row MUST hold two chapter arrows, a total-page value, a draggable seek bar and the current page. Both numbers MUST follow the reading direction. An arrow with no target MUST give feedback; Mihon stays silent.
3. The action row MUST hold exactly 4 equal-width icon buttons: reading mode, rotation, crop, settings. Each MUST carry an accessibility label; Mihon exposes none of the four to the tree.
4. The reading mode button MUST open a picker of 5 modes, and the rotation button one of 6 values. Each picker MUST mark the **current** value and MUST commit on the choice, with one cancel. Mihon marks nothing and shows a grey `Apply`.
5. The crop button MUST toggle at once and MUST confirm with a short `On` / `Off` label. This is the one quick action Mihon gets right.
6. Tap zones MUST be a 3 × 3 grid: left column next page, right column previous page, middle column show or hide the chrome, at every edge.
7. A horizontal swipe MUST turn one page in the reading direction and MUST NOT wrap at the chapter ends. A vertical swipe MUST do nothing.
8. A double tap MUST zoom in and the next one MUST return to the exact fit frame. A long press MUST open 4 page actions: set as cover, copy, share, save. Pinch MUST zoom inside the frame; it was not verifiable here.
9. The page counter MUST show `current / total` at the bottom centre while the chrome is hidden, MUST follow the page, and MUST obey the `Show page number` setting.
10. The overflow MUST offer the reader-level actions, including a chapter list, reader settings, a tap-zone map and auto-scroll. Mihon 0.21.3 ships 3 rows; that is a regression, not a target.
11. Reader settings MUST be one sheet with 3 tabs: reading mode, general, custom filter. Its height MUST follow the content and every row MUST be reachable; Mihon clips the last row of each tab.
12. The reading mode tab MUST group the per-series block under one header, and every enum row MUST show its current value in place.
13. Tap zones MUST be visible as a map, not only as names: `Default`, `L shaped`, `Kindle-ish`, `Edge`, `Right and Left`, `Disabled`.
14. Custom brightness MUST expand one inline slider with a live value. The custom colour filter MUST expand 4 sliders and one blend-mode row with 6 modes.
15. Auto-scroll is `missing` in Mihon. Take the Tachimanga behaviour for this entry, since Mihon has none.
16. A picker or a settings row that changes a value MUST NOT need a second confirm and MUST offer one clear cancel.
