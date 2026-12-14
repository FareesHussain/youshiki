# Mihon 0.21.3 — set B, pass 2: verdicts and final requirements

Device RMX3081, serial `bf948460`, `app.mihon` 0.21.3. App bounds 0,110…1080,2268 (1080 × 2158), screenshots 1080 × 2400, 480 dpi.
Evidence `/tmp/p2b/*.png|.xml`. Verdicts: `confirmed` = the pass 1 row holds in both visits; `corrected:` = new value; `missing:` = absent; `unknown` = not observable read-only.
Geometry rule learned this pass: `uiautomator` bounds stop at y 2158, but the render continues to the system nav bar at 2250. A node clipped at 2158 is **not** proof of a lost row. Every clipping claim below is re-read from pixels.

## 1. Reader chrome (rd2, reader-v2; visit 1 and visit 3 after re-entry)

- confirmed: back `Navigate up` at [48,170][120,242], inside a 120 × 120 button at [24,146][144,266]; title `Byoru – Maki Zenin Dress` at [168,140][768,218]; subtitle `Chapter` at [168,218][305,272]; `Bookmark chapter` [816,170][888,242]; `More options` [960,170][1032,242].
- corrected: the title is **one line, ellipsized** (`Byoru – Maki Zenin …`). Pass 1 recorded 2 lines.
- confirmed: page row — next arrow left, `71`, seek bar [245,1962][835,2094], current page, previous arrow right. `Next chapter` desc [60,1992][132,2064] (button [36,1968][156,2088]); `Previous chapter` desc [948,1992][1020,2064] (button [924,1968][1044,2088]). The RTL mirror holds.
- corrected: both counter nodes report the **total** as text. At page 14 the nodes at [216,2006] and [835,2006] both read `71` in 4 of 5 dumps; one dump read `28`. The render is correct (`71` and `14`). A screen reader gets the wrong current page.
- corrected: the 4 action buttons have **zero-bounds** labels: `Reading mode`, `Rotation`, `Crop borders`, `Settings` at [0,0][0,0]. The clickable buttons at [127,2136][247,2158] … [833,2136][953,2158] carry no label. So the labels exist (pass 1 §1 holds) but are detached from the tap target (pass 1 req 3 "exposes none" is wrong in both directions). Buttons are 22 px tall; the icons draw 8 px lower, inside the bar.
- corrected: the seek mapping is **not linear**. Measured taps: x 600 → 28, x 698 → 15, x 701 → 14, x 705 → 13. Pass 1's `page = 71 − 0.143(x − 299)` fits only near x 600.
- confirmed: the chrome hides and shows on a middle tap. With the chrome hidden the counter reads `N / 71` at bottom centre and stays up. `Show page number` off removes it, on restores it (tested, restored).

## 2. Gestures and tap zones

- confirmed: left third → next (28 → 29), right third → previous (29 → 28), middle → chrome. Top-centre tap shows the chrome. Vertical swipe: no change, chrome state unchanged.
- corrected: on page 14 a left tap, a right tap and a horizontal swipe all did **nothing** (counter stayed `14 / 71`, no toast, no error). The page is an online-video still. The seek bar still worked on that page. Cause `unknown`; a page can trap paging input.
- corrected: double tap cycles **3 zoom states**, not 2. Frame means (0–255): fit 81.5 → whole page 25.0 → 100 % 55.8 → whole page 25.0. The initial fit frame is never restored. Pass 1's "second double tap returns to the exact fit frame (AE 0)" did not reproduce.
- confirmed: long press opens a 4-cell page sheet: `Set as cover`, `Copy to clipboard`, `Share`, `Save` (labels at y 2088…2158, sheet from ~1760). Back dismisses it. Pinch `unknown` (no root).
- confirmed: a title tap opens the manga detail. corrected: it **ends the reader** — back from the detail lands on the Library, not the reader. Pass 1's "reader stays in the stack" does not hold.

## 3. Reader overflow and pickers

- confirmed: overflow holds **3** rows at y 213 / 357 / 501: `Open in WebView`, `Open in browser`, `Share`.
- confirmed: the reading-mode picker is a bottom sheet: title `Reading mode`, 5 modes in 2 columns, grey `Apply` at [832,2121]. No current-value mark, no Cancel.
- confirmed: the rotation picker: title `Rotation`, 6 values (`Free`, `Portrait`, `Landscape`, `Locked portrait`, `Locked landscape`, `Reverse portrait`), `Apply`. No mark, no Cancel.
- new: a tap **outside** the sheet dismisses it and does not touch the page (pass 1 had this `unknown`). No value commits.
- confirmed: crop toggles at once with a toast `On` / `Off` and the crop glyph. Restored off.

## 4. Reader settings sheet (sheet1, sheetV2, sheetG1…G3, sheetC1…C7)

Opens on the **Reading mode** tab on both visits (confirmed). Tabs y 513..567. Sheet top: 468 (Reading mode), 1548 (Custom filter), 1278 (Custom brightness on). Height follows content (confirmed). Controls: outline pills, the chosen pill filled (`#777` edge 119); rows use **square checkboxes** (confirmed). `For this series` marks the two per-series rows (confirmed).

| Tab | Rows, in order | Value, both visits |
|---|---|---|
| Reading mode | `For this series` header | — |
| | Reading mode (per series) | Default ●, + 5 modes |
| | Rotation (per series) | Default ●, + 6 values |
| | `Paged` header | — |
| | Tap zones | Default ●, L shaped, Kindle-ish, Edge, Right and Left, Disabled |
| | Invert tap zones | None ●, Horizontal, Vertical, Both |
| | Scale type | Fit screen ●, Stretch, Fit width, Fit height, Original size, Smart fit |
| | Zoom start position | Automatic ●, Left, Right, Center |
| | Crop borders | ☐ |
| | Automatically zoom into wide images | ☑ |
| | Pan wide images | ☑ |
| | **Split wide pages** | ☐ — new; pass 1 missed it |
| | **Rotate wide pages to fit** | ☐ — new; pass 1 missed it |
| General | Background color | Black ●, Gray, White, Auto |
| | Show page number | ☑ |
| | Use vertical chapter navigator in | 5 boxes, all clear |
| | Fullscreen | ☑ |
| | Show content in cutout area | ☑ |
| | Keep screen on | ☐ |
| | Show actions on long tap | ☑ |
| | Always show chapter transition | ☑ |
| | **Animate page transitions** | ☑ — new; pass 1 missed it |
| | **Flash on page change** | ☐ — new; pass 1 missed it |
| Custom filter | Custom brightness | ☐; on → inline slider, value `0` at x 966 |
| | Custom color filter | ☐; on → 4 sliders Red/Green/Blue/Alpha `0` + blend row |
| | Color filter blend mode | Default ●, Multiply, Screen, Overlay, Dodge / Lighten, Burn / Darken |
| | Grayscale | ☐ |
| | Inverted | ☐ |

- corrected: **no row of the sheet is lost**. The General tab's last row (`Flash on page change`) renders at y 2170…2205; the Custom filter tab's last rows `Grayscale` / `Inverted` render at 2046 / 2180; the Reading mode tab's last row `Rotate wide pages to fit` renders fully. Only the accessibility viewport cuts at 2158. Pass 1's "last row of each tab clips" is a measurement artifact; the real defect is **no bottom padding** (the last row touches the system nav bar at 2250).
- confirmed: both per-series values stay `Default`; the 4 Custom filter boxes are off on both visits.

## 5. Global Settings → Reader (reader-g-v1a…v1e, r2a…r2e2)

40 rows in 7 sections, identical on both visits. Layout corrected: a value row shows the value as a **second left-aligned line** under the title (`Default rotation` / `Free` at x 48), not as a trailing text.

| Section | Row | Value |
|---|---|---|
| — | Default reading mode | Paged (right to left) |
| — | Double tap animation speed | Normal (No animation, Normal, Fast) |
| — | Show reading mode | ON |
| — | Show tap zones overlay | off |
| — | Animate page transitions | ON |
| — | Load ahead only on Wi-Fi | ON |
| Display | Default rotation | Free (6 values, no `Default`) |
| Display | Background color | Black |
| Display | Fullscreen | ON |
| Display | Show content in cutout area | ON |
| Display | Keep screen on | off |
| Display | Show page number | ON |
| E-Ink | Flash on page change | off |
| Reading | Skip chapters marked read | off |
| Reading | Skip filtered chapters | ON |
| Reading | Skip duplicate chapters | off |
| Reading | Always show chapter transition | ON |
| Paged | Tap zones | Default (6 values) |
| Paged | Invert tap zones | None (4 values) |
| Paged | Scale type | Fit screen (6) |
| Paged | Zoom start position | Automatic (4) |
| Paged | Crop borders | off |
| Paged | Automatically zoom into wide images | ON |
| Paged | Pan wide images | ON |
| Paged | Split wide pages | off |
| Paged | Rotate wide pages to fit | off |
| Long strip | Tap zones | Default (6) |
| Long strip | Invert tap zones | None (4) |
| Long strip | Side padding | 0 % (trailing value at x 960) |
| Long strip | Sensitivity for hiding menu on scroll | Low (Highest, High, Low, Lowest) |
| Long strip | Crop borders | off |
| Long strip | Split wide pages | off |
| Long strip | Rotate wide pages to fit | off |
| Long strip | Double tap to zoom | ON |
| Long strip | Disable zoom out | off |
| Navigation | Volume keys | ON |
| Navigation | Invert volume keys | ON |
| Navigation | Use vertical chapter navigator in | None (5 boxes; OK / Cancel) |
| Actions | Show actions on long tap | ON |
| Actions | Save pages into separate folders | off |

- corrected: every dialog marks the current value with a filled radio, and all carry one `Cancel` (the multi-select adds `OK`). Dialogs are centred cards (`x 96…1020`), not sheets. 12 dialogs opened and cancelled.
- corrected: `Sensitivity` has **4** values (`Highest`, `High`, `Low`, `Lowest`) — no medium; the order is Highest, High, Low, Lowest.
- corrected: the screen ends at `Save pages into separate folders`; its subtitle renders at 2170…2210 and is readable. No row is lost. The list gives no bottom padding; the extra swipe moves nothing.
- new: `Show reading mode`, `Show tap zones overlay`, `Animate page transitions`, `Load ahead only on Wi-Fi` each carry a 2-line subtitle (`Briefly show …`, `Saves mobile data …`). Pass 1 dropped these subtitles.

## 6. More root, Statistics, Support Us

- confirmed: 9 rows and 2 switches in one screen, no scroll: Downloaded only 280, Incognito 496, Download queue 715, Categories 887, Statistics 1059, Data and storage 1231, Settings 1406, Support Us 1578, About 1750, Help 1922. Row pitch 172; switch rows 216. Both switches **off** on both visits.
- corrected: `About` and `Help` are fully visible on entry (Help 1922…1998). Pass 1's 265 px scroll and their row list were a scrolled frame.
- confirmed: Statistics = 4 sections × 3 cells, one screen: Overview `214` / `1d 7h` / `40`; Entries `5` / `91` / `0`; Chapters `19739` / `4559` / `3304`; Trackers `0` / `N/A` / `0`. A cell tap changes nothing (only the clock differed).
- corrected: Support Us holds **3** paragraphs and 3 links (`Patreon (preferred)` 506, `OpenCollective` 702, `Discord` 1216). Pass 1 said 2 paragraphs.

## 7. Settings root and Appearance

- confirmed: 9 groups with the pass 1 subtitles and order. `missing`: no `General` group (absent from the tree, not just the screen).
- confirmed: no `About` footer node, and no text below y 2195 in pixels. The footer never lays out.
- corrected: `Advanced` and its subtitle render fully (2101…2195) on entry. Pass 1's "Advanced clips, list stops" is the same AX artifact.
- confirmed: `Theme` segmented control marks `System` with a check glyph and a filled pill; `Light` / `Dark` are outlined.
- confirmed: 15 theme cards in one scroll row, last three `Yotsuba`, `Tokyo Night`, `Monochrome`; `Monochrome` carries the `Selected` badge; a swipe on the card row scrolls it and does not change the theme.
- confirmed: `Pure black dark mode` off (row taps are the switch body); `App language` no subtitle; `Tablet UI` Auto; `Date format` Default (26/10/2026); `Time format` Follow language (16:00); `Relative timestamps` ON.
- corrected: `Render images in manga descriptions` = **ON** and reachable; its row renders at 2160…2240 with the toggle at 2182. Pass 1's `unknown` and "unreachable" are wrong.

## 8. Not re-opened in this pass (budget stop)

`Settings → Library`, `Downloads`, `Tracking`, `Browse`, `Data and storage`, `Security and privacy`, `Advanced`, `About`, the settings search, and every dialog inside those 8 screens keep their pass 1 values.
Verdict for each pass 1 row there: `unknown — not re-read this pass`; do not treat them as corrected. Pass 1's clipping findings for those screens are **unverified** and, given §4 and §7, likely the same AX artifact, except `Advanced` (`Revoke trusted unknown extensions`) which pass 1 put at 2048.

## 9. Restored owner state

| Change | Restored | Proof |
|---|---|---|
| `Downloaded only` on → off | off (left fill 26, no strip) | t_on, v0r |
| Reader page 28 → 14 | yes; detail reads `Page: 14` | seek14c, det3 |
| Crop borders on → off | off; toast `On`, then `Off` | crop-on, crop-toast, crop-toast2 |
| `Show page number` off → on | on; counter gone, then `14 / 71` | pn1, pn2, pn4, pn5 |
| Custom brightness on → off | off; inline slider gone | sheetC2, sheetC3 |
| Custom color filter on → off | off; 4 sliders gone | sheetC4, sheetC7 |
| Reader zoom | reset by re-entering the reader | reader-v2 |
| Per-series Reading mode / Rotation | untouched, both `Default` | sheet1, sheetV2 |
| 12 global Reader dialogs | all cancelled; 40 values identical on visit 2 | r2a…r2e2 |
| Appearance theme row | scrolled to the end and left there; theme unchanged (`Monochrome`) | ap-themes2 |

Unavoidable owner-data touch: the reader writes history on open. `Byoru – Maki Zenin Dress` page stays 14; its time moved. By mistake the entry `Hana Bunny - Yor Forger - Spy x Family` was opened and closed at its stored page 20 of 60; its history time moved, page unchanged. No download, read mark, bookmark, login, category, backup or delete.

## 10. Final requirements for Youshiki (numbered, observable)

1. The reader top bar MUST hold back, a **one-line ellipsized** title, the chapter name, a bookmark and one overflow. A title tap MUST open the manga detail and MUST NOT leave a dead reader in the back stack.
2. The page row MUST hold two chapter arrows, the total, a seek bar and the current page. An arrow with no target MUST give feedback; Mihon is silent.
3. A seek MUST map linearly to the page, and the same x MUST always give the same page. Mihon's map is non-linear (600→28, 701→14, 705→13).
4. The current page MUST be exposed to a screen reader. Mihon's node reports the total (`71`) while the render shows `14`.
5. Each of the 4 action buttons MUST be at least 44 × 44 pt and MUST carry its own label on the clickable node. Mihon's labels sit on zero-bounds nodes and its buttons are 22 px tall.
6. Tap zones MUST be a 3 × 3 grid at every edge: left next, right previous, middle chrome. A tap MUST NOT be swallowed by a page that also pans.
7. A horizontal swipe MUST turn one page and MUST stop at the chapter ends. A vertical swipe MUST do nothing.
8. Double tap MUST cycle 2 states only (`fit` ↔ `zoom`) and the second double tap MUST return to the exact first frame. Mihon cycles 3 and never returns.
9. A long press MUST open exactly 4 page actions: set as cover, copy, share, save.
10. The page counter MUST read `current / total` while the chrome is hidden, MUST follow the page, and MUST obey `Show page number`.
11. The overflow MUST offer at least a chapter list, reader settings, a tap-zone map and auto-scroll. Mihon 0.21.3 ships 3 rows; that is a regression.
12. Reader settings MUST be one sheet with 3 tabs, and its height MUST follow the content (Mihon does this). It MUST give the last row ≥16 pt bottom padding so the row clears the nav bar; Mihon leaves 0.
13. The Reading mode tab MUST group the per-series block under `For this series` and MUST show each enum value in place (Mihon does).
14. The Reading mode tab MUST also expose `Split wide pages` and `Rotate wide pages to fit`, which Mihon hides from pass 1's list but does show.
15. The General tab MUST expose all 10 rows, including `Animate page transitions` and `Flash on page change`; the current page-number setting MUST hide the counter at once.
16. Custom brightness MUST expand one inline slider with a live value at the trailing side. The custom colour filter MUST expand 4 sliders and a 6-value blend row.
17. A reader picker MUST mark the current value and MUST offer one cancel. Mihon marks nothing, has no cancel, and depends on a tap outside.
18. A crop toggle MUST act at once and MUST confirm with a short `On` / `Off` (Mihon's one good quick action).
19. Settings → Reader MUST keep 7 sections and 40 rows with the values in §5, MUST put every value in a second line under the title, and MUST open a centred card that marks the current value and offers one `Cancel`.
20. Settings → Reader MUST NOT clip its last row and MUST keep the 2-line descriptions that pass 1 dropped. `Save pages into separate folders` MUST end above the nav bar.
21. `Sensitivity` MUST offer the 4 values `Highest`, `High`, `Low`, `Lowest` in that order, or 3 named levels; it MUST NOT ship an unlabelled 5th level.
22. Settings MUST be one root of 9 groups (no `General`) with a version footer that lays out. Mihon's footer has no bounds.
23. No settings list MUST end without bottom padding; the last row MUST clear the nav bar. Mihon draws the last row under it on the screens checked.
24. The More root MUST hold both global switches, queue, categories, statistics, data, settings, support, about and help in one screen. A strip MUST state an active global switch without moving the rows (Mihon moves them 68 px).
25. Statistics MUST stay one read-only screen of 4 × 3 cells and MUST ignore taps.
26. Support Us MUST show the patron pitch, `Patreon (preferred)`, `OpenCollective`, the thanks paragraph and `Discord`, and MUST open each in the system browser.
27. The theme picker MUST keep the `Selected` badge inside the chosen card and MUST hide `Pure black dark mode` unless the dark theme is active. A long press MUST NOT flip a switch (Mihon's does).
28. Every setting that Mihon shows MUST be re-read on the target device before the build: Library, Downloads, Tracking, Browse, Data, Security, Advanced and About are carried from pass 1 and are not verified for 0.21.3.
