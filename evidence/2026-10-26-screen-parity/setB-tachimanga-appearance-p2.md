# Set B — Tachimanga 5.2 (525), Appearance pass 2

Device: iPhone 11, UDID `00008030-001524113E51402E`, `com.mangacrush.ios`. Tool: agent-device 0.21.12.
Evidence: `/tmp/setB_app_p2/ap-001…ap-021` (PNG) plus AX reads. Two visits: `ap-001` and `ap-007`. Every card was opened twice. Session closed; theme verified at the end.

## 1. Verdicts

| Pass 1 item | Verdict |
|---|---|
| Unknown 1: App Theme picker | `filled` — card of 3 rows, applies at once |
| Unknown 2: Rotation and Date format rows | `filled` — both open a 3-row and a 7-row card |
| Appearance "11 rows + 5 cards" | `corrected` — 9 rows, and the card strip holds ≥30 cards |
| Pass 1: 3 taps on App Theme missed | `corrected` — the sticky blurred header eats the row after a scroll |

## 2. The three pickers

| Card | Rows | Selected | On tap |
|---|---|---|---|
| App Theme | System, Light, Dark | System | Applies at once, card closes |
| Rotation | Follow Device, Portrait, Landscape, each with a trailing glyph | Follow Device | Applies at once, card closes |
| Date format | 7 rows, each shows a pattern code and a sample date | `yMMMd` / Oct 26, 2026 | Applies at once, card closes |

- **App Theme:** card is a centred rounded dialog on a dim scrim, no title bar, `Cancel` bottom right. Light turns the whole app light and **removes the Pure black row**; System returns the dark UI and the row (`ap-002`, `ap-003`, `ap-004`).
- **Rotation:** `Portrait` sets the row sub-label to **"Portrait (App)"**, not "Portrait" (`ap-010`).
- **Date format:** rows are `yMMMd` Oct 26, 2026, `yMd` 10/26/2026, `MM/dd/yy` 10/26/26, `dd/MM/yy` 26/10/26, `yyyy-MM-dd` 2026-10-26, `dd MMM yyyy` 26 Oct 2026, `MMM dd, yyyy` Oct 26, 2026. **Two rows show the same sample** (`yMMMd` and `MMM dd, yyyy`); only the code tells them apart. Apply of `yyyy-MM-dd` set the row label to `2026-10-26` (`ap-006`).

## 3. Appearance screen, visit 2

- 9 rows: App Theme, Liquid glass (on), Pure black (off), Color blend 10, App Icon (Default), Customize Tabs, Items per row (2), Rotation, Date format.
- Date format is the last row and sits off screen in dark mode. `scroll bottom` and `scroll top` report "already at bottom/top" and do nothing; `scroll down 0.4` moves the list (`ap-008`).
- After any scroll the blurred sticky header covers App Theme. A tap on the row frame hits the header. This is the likely cause of the pass 1 failure.
- The theme strip is not 5 cards. It holds **at least 30** "Theme mode option button" cards and lazy-loads 7 per AX snapshot: Default (selected, check badge), Green Apple (crown), Lavender, Midnight Dusk, Strawberry Daiquiri, Tako, Teal & Turquoise, Tidal Wave, Yin & Yang, Yotsuba, Material 2 default, Material high contrast, Blue delight, Indigo nights, Hippie blue, Green forest, Green money, Green jungle, Grey law, Willow and wasabi, Gold sunset, Shark and orange, Big stone tulip, Damask and lunar, Bahama and trinidad, Mallard and valencia, Espresso and crema, Outer space stage, Purple brown, Material 3 purple, Verdun green, Dell genoa green, Thunderbird red, Lipstick pink, Eggplant purple, Indigo San Marino. Card order is not reliable: momentum skips cards.

## 4. Second visit and restored state

- Visit 2 shows the same 9 rows, the same values, and the same card shapes. No drift.
- Restored:

| Change | Restored | Proof |
|---|---|---|
| App Theme Light | System | `ap-021`, AX "App Theme / System" |
| Rotation Portrait (App) | Follow Device | AX read after tap |
| Date format yyyy-MM-dd | Oct 26, 2026 | AX read after tap |
| Theme strip scroll | Start, Default checked | `ap-021` |
| Cancelled cards | App Theme (visit 2), Rotation (visit 1), Date format (visits 1 and 2) | AX read after each `Cancel` |

Liquid glass on, Pure black off, Color blend 10, App Icon Default and Items per row 2 never changed. No login, purchase, download, or owner data change.

## 5. Final requirements for Youshiki
1. A value row opens one picker. A tap applies at once and closes it. `Cancel` only dismisses. All three pickers here follow this.
2. A picker row shows the value it will set. Rotation shows "Portrait (App)" and Date format shows the sample date.
3. Date format must not show two rows with the same sample. Show one date per row and drop the bare pattern code.
4. A strip of 30 themes needs a count or a page marker. One horizontal row with momentum skips cards.
5. The last row clears the bottom edge without a scroll, and a sticky header must not cover a row that is still tappable.

## 6. Not covered

- Full theme strip order and count: needs one dedicated pass with small swipes.
- Landscape rotation: not applied. App Icon and Customize Tabs: from pass 1.
- Timings: `not measured`. Reason: `agent-device record` is reported unreliable, and tool overhead cannot be separated from the app.
