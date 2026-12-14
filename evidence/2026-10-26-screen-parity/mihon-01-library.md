# Mihon 0.21.3 — Library (set A, screen 1)

Device RMX3081, serial `bf948460`, `app.mihon` 0.21.3. Window 1080 × 2158 px content, 480 dpi (360 × 800 dp).
Two visits: 13:0x and 13:1x, same day. Shots + dumps: `/tmp/ref/screenparity/mihon/A*.png|.xml`.

## 1. Route and entry

1. Cold start, or tap the `Library` bottom tab (index 0). Library is the root tab.
2. Leave: tap another bottom tab, or open a title (detail), or search.
3. Back on the root Library does nothing (stays); from search it closes search first; from a pushed screen it pops.

## 2. Element table

| Element | Position (px) | Type | Label / content-desc | State | Tap | Long press | Swipe | Result |
|---|---|---|---|---|---|---|---|---|
| Title | 139,206 | text 20 sp | `Library` | — | none | none | — | no action |
| Search | 708,206 | icon button 48 dp | `Search` | on | opens search mode | — | — | toolbar becomes editable field, keyboard up, grid stays |
| Filter | 852,206 | icon button | `Filter` | on; tinted accent when any filter is active (A40) | opens settings sheet | — | — | sheet at last-used tab |
| More options | 996,206 | icon button | `More options` | on | opens popup | — | — | 3-item popup |
| — `Update library` | 647,240 | popup row | `Update library` | on | starts a global update | — | — | not tapped: it adds chapters and can start auto-downloads |
| — `Update category` | 670,384 | popup row | `Update category` | on | updates the selected category | — | — | not tapped, same reason |
| — `Open random entry` | 693,528 | popup row | `Open random entry` | on | pushes a random library entry | — | — | opened `[Amatani Haruka] Kaisha no Madonna…` detail (A03) |
| Category tab | 135 / 405 / 675 / 945, 374 | text tab, scrollable, 2 dp underline | `catch up`, `ech`, `hanga`, `gallery` (4 of 6 visible) | one selected | selects category | no effect (A33) | horizontal swipe on the grid moves one tab: left = next, right = previous; stops at both ends | content swaps; no reload spinner |
| Grid cell | 4 columns, cell ≈ 249 × 484, first at 24,470 | cover card, long-clickable | title overlay (compact) or title below cover (comfortable) | — | opens Detail (from source) | enters selection mode with this item checked | swipe left/right = category change | A10, A34 |
| Badge, downloaded | cell top-left, 57,519 | pill, filled | count (e.g. `3`) | on | — | — | — | part of cell tap |
| Badge, unread | cell top-left, second pill | pill, outlined | count (e.g. `3`) | on | — | — | — | — |
| Continue button | cell right, 195,754 | 44 dp circle, white fill | `Resume` | shown when a resume point exists | opens the reader at the last page | — | — | reader opened (A11 → back) |
| Tab row count pill | beside each tab (search only) | pill | per-category hit count | search only | — | — | — | A22: `hanga 1`, others `0` |
| Selection toolbar back | 84,206 | icon | `Cancel` | — | leaves selection | — | — | — |
| Selection count | 179,206 | text | `1`, `66` | — | — | — | — | — |
| Select all | 852,206 | icon | `Select all` | — | selects every item in the current view | — | — | 66 items (A12) |
| Select inverse | 996,206 | icon | `Select inverse` | — | inverts; 66 of 66 → 0 | — | — | 0 selected ends selection mode (A13) |
| Set categories | 128,2141 | bottom action | `Set categories` | — | opens bulk category dialog | — | — | 6 checkboxes, `Edit` / `Cancel` / `OK` (A17) |
| Mark as read / unread | 335 / 541,2141 | bottom action | `Mark as read`, `Mark as unread` | — | not tapped: changes owner read state | — | — | — |
| Download | 747,2141 | bottom action | `Download` | — | not tapped: starts downloads | — | — | — |
| More | 953,2141 | bottom action | `More` | — | popup with `Migrate`, `Delete` only | — | — | A16 |
| Bottom nav | 108 / 324 / 540 / 756 / 972, 2129 | 5 tabs | `Library`, `Updates`, `History`, `Browse`, `More` | Library selected (pill) | switches tab | — | — | `Browse` carries badge `12` |

Compact grid cell = title drawn on the cover, 2 lines, ellipsized. Comfortable grid = title under the cover. List row = 56 dp high, 68 dp thumb at left, 1–2 line title, badge cluster at the right (855…915), 44 dp `Resume` circle at 990.

## 3. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | cell | opens Detail |
| Long press 1.0 s | cell | selection mode starts, item checked, bottom nav hidden, action bar shows |
| Tap | another cell while selecting | adds it (`1` → `2`, A15) |
| Swipe left / right | grid body | next / previous category tab; no effect at the ends |
| Swipe up / down | grid body | vertical scroll; no overscroll glow seen |
| Swipe down from the top | grid body | no refresh indicator appeared; not triggered (would change library) |
| Horizontal swipe | category tab row | scrolls the tab row |
| Long press | category tab | no effect (A33) |
| Back | selection mode | leaves selection (also `Cancel`) |

## 4. State matrix

| State | What shows |
|---|---|
| Loading (cold start) | black screen until first frame, then grid without badges, badges appear later |
| Content | 4-column grid, count pill per tab only in search |
| Empty (category with no items) | not reached: would need a category without entries |
| Empty library | not reached: would need to remove owner entries |
| Search, results | toolbar with back + field + `Filter` + `More options`; tabs show hit counts; result grid; top row `Search for "<q>" globally` (A44) |
| Search, no result | face `Σ(ಠ_ಠ)`, `No results found`, and the same global-search row (A20) |
| Filter active | Filter icon tinted accent (A40) |
| Selected | cell drawn on a white surface card, bottom action bar replaces the nav bar |
| Disabled | no disabled controls observed |

Filter tab: `Downloaded`, `Unread`, `Started`, `Bookmarked`, `Completed`. Tri-state verified on `Downloaded`: tap 1 = exclude downloaded (A40, 20 of 64 rows), tap 2 = downloaded only (A41, 2 rows), tap 3 = off (A42). All filters off at rest.

Sort tab: 9 rows `Alphabetically`, `Total chapters`, `Last read` (selected, `↓`), `Last update check`, `Unread count`, `Latest chapter`, `Chapter fetch date`, `Date added`, `Random`. Selected row carries an arrow on its left. No tracker-score row (no tracker logged in).

Display tab: mode chips `Compact grid` (selected, filled), `Comfortable grid`, `Cover-only grid`, `List`; `Items per row` = `4` on a 0–10 slider (tap a position sets the value; `0` = auto, not shown as text); overlay checkboxes `Downloaded chapters`, `Unread chapters`, `Local source`, `Language`, `Continue reading button`; `Tabs`: `Show category tabs`, `Show number of items`. `Items per row` row disappears in List mode (A07).

## 5. Timing

Method: `am start -W` for the launch, 3 cold runs. In-app transitions are `not measured`: this ROM has no `/system/bin/screenrecord` (`inaccessible or not found`) and one `uiautomator dump` costs ≈ 1.5 s, which is coarser than the transition.

| Run | LaunchState | TotalTime | WaitTime |
|---|---|---|---|
| 1 | COLD | 1430 ms | 1447 ms |
| 2 | COLD | 1099 ms | 1122 ms |
| 3 | COLD | 1085 ms | 1095 ms |

## 6. Requirements for Youshiki

1. The Library root MUST show a large leading title and three trailing actions: search, filter, overflow.
2. The filter action MUST show an active state (accent tint) when at least one filter is on.
3. The filter sheet MUST have three tabs and MUST apply every change live. It MUST not have an apply button.
4. A filter row MUST cycle three states: off, exclude, include. The row MUST show the current state without opening a submenu.
5. The sort tab MUST show the active sort with a direction arrow, and a second tap on the active row MUST flip the direction.
6. The display tab MUST offer 4 display modes and MUST hide the columns control in list mode.
7. The sheet MUST remember nothing that contradicts the last state: it opened on the Filter tab in 3 of 4 opens and on Display once (A26 vs A06); treat "open on Filter" as the rule.
8. The Filter tab in the collapsed sheet MUST be fully scrollable: on this device `Completed` is clipped to 7 px and cannot be scrolled into view (defect, A27/A28).
9. A long press on a cell MUST start selection, hide the bottom bar and show 4 bulk actions plus an overflow.
10. A tap on another cell while selecting MUST add it. The navigation bar MUST stay hidden until selection ends.
11. `Select all` MUST count only the items in the current view (66 in `gallery`), not the whole library (214).
12. A horizontal swipe on the grid MUST move one category tab in the swipe direction.
13. The resume button MUST be a separate 44 pt control inside the cell and MUST NOT be triggered by a long press on the cover.
14. Search MUST filter the current category and MUST show the hit count per category tab.
15. Search with no result MUST show the face, `No results found`, and one row `Search for "<query>" globally`.
16. Columns MUST accept 0–10 with 0 meaning auto.
17. The library MUST keep the selected category and the display mode across a cold start.

## 7. Evidence

- `/tmp/ref/screenparity/mihon/A01-library.png` compact grid, 4 columns
- `A02-library-overflow.png` overflow popup; `A03-random-entry.png` random entry detail
- `A04-library-filter-tab.png`, `A05-library-sort-tab.png`, `A06-library-display-tab.png`
- `A07-display-list-selected.png` (list chip checked, columns row hidden), `A25-library-list-mode.png`
- `A10-library-selection.png`, `A12-selection-selectall.png`, `A13-selection-inverse.png`, `A15-selection-two.png`, `A16-selection-more-menu.png`, `A17-bulk-set-categories.png`
- `A19-library-search.png`, `A20-library-search-empty.png`, `A44-visit2-search.png`
- `A40-filter-downloaded-on.png`, `A41-filter-downloaded-2.png`, `A42-filter-downloaded-3.png`
- `A45`–`A47` global search from the library
- Restored: `A48-library-final-v2.png` (gallery, compact grid, filters off, sort `Last read ↓`, columns 4)

## 8. Restore notes

- Display mode was switched to List and back to Compact grid; `Items per row` was set to 3 and back to 4; the `Downloaded` filter was cycled and returned to off. All verified by dump (`Compact grid` checked, value `4`) and by screenshot.
- One accidental tap on the `Resume` circle opened the reader at page 1 of `Claire's Career [Fenris Comix]` chapter 4. Back was pressed at once. This writes one History row and one last-page value; the row is removed in the History pass (see `mihon-03-history.md`).
- `Update library`, `Update category`, `Mark as read`, `Mark as unread` and `Download` were not tapped.
