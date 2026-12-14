# Mihon 0.21.3 — Manga detail and chapter list (set A, screen 6)

Device RMX3081, serial `bf948460`. Content window 1080 × 2158 px. Visits: 12:58 (random entry) and 13:44 (Claire's Career).
Shots and dumps: `/tmp/ref/screenparity/mihon/A00-baseline.png|.xml`, `A03-random-entry.png|.xml`, `D14-claire-detail.png|.xml`.

Coverage warning: this family is **partial**. The budget stopped the walk before the action strip, description, genres and the chapter sheets were exercised. Each untested control is marked `unknown` with the reason.

## 1. Route and entry

1. Library cell tap → detail (from a library category).
2. Also from: a history row cover, an update row cover, a source grid cell, `Open random entry`.
3. Leave: Back → the previous screen (Library / History cover / source).
4. The reader opens from a chapter row (writes history; avoided).

## 2. Element table

Entry A: `[Amatani Haruka] Kaisha no Madonna…`, source `NHentai`, status `Completed` (A03).
Entry B: `Claire's Career [Fenris Comix]`, source `AllPornComic`, status `Ongoing`, 4 chapters, in library (A00, D14).

| Element | Position (px) | Type | Label / content-desc | State | Tap | Long press | Result |
|---|---|---|---|---|---|---|---|
| Back | 84,206 | icon | `Navigate up` | — | pops | — | verified |
| Download (toolbar) | 708,206 | icon | `Download` | present on entry B, **absent on entry A** | `unknown` — not tapped (it starts downloads) | — | presence differs per entry |
| Filter | 852,206 | icon | `Filter` | on | opens the chapter filter sheet | — | `unknown`: not opened |
| More options | 996,206 | icon | `More options` | on | opens `Refresh`, `Edit categories`, `Migrate`, `Share`, `Notes` (from the shell inventory; not re-opened here) | — | `unknown` for the tap |
| Cover | 198,575 | Button | `Cover` | — | `unknown` (cover dialog) | `unknown` | — |
| Title | 714,473 | text, up to 3 lines | title | — | — | — | — |
| Author row | 601,589 | icon + text | `Unknown author` | — | `unknown` | — | — |
| Artist row | 567,641 | icon + text | `Fenris Comix` / `amatani haruka` | — | `unknown` | — | — |
| Status row | 549,727 | icon + text | `Ongoing • AllPornComic` / `Completed • NHentai` | the source part is a link (CL) | `unknown` | — | — |
| In library | 171,947 | action cell | `In library` (filled heart) | enabled, entry is in the library | `unknown` — would open the category dialog | long press = edit categories | — |
| Score cell | 417,947 | action cell | `Soon` (entry A: `N/A`) | dimmed | `unknown` | — | tracking score |
| Tracking | 663,947 | action cell | `Tracking` | dimmed (no tracker logged in) | `unknown` | — | — |
| WebView | 909,947 | action cell | `WebView` | present on entry B only | `unknown` — leaves the app | — | entry A has no WebView cell (source without webview) |
| Description | 313,1055 | text, 3 lines | description | a `More` chevron at 540,1148 when it overflows | `unknown` (expand) | — | — |
| Genre pills | y = 1282–1326 | outlined pills, horizontal scroll | `Bald`, `BBM / Fat Guy`, `Big Breasts`, `DILF`, `Garter Belt`, … | — | `unknown` (search by tag) | — | — |
| Chapter count | 155,1444 | text | `4 chapters` | — | — | — | — |
| Missing count | — | text | `Missing N chapters` | not shown on entry B | — | — | — |
| Chapter row | 1080 × 192 | clickable + long-clickable | title, date, unread dot | — | opens the reader (writes history) | selection mode (shell inventory) | not tapped |
| Unread dot | 60,1552 | 24 px dot | `Unread` | 3 dots on entry B (chapters 4, 3, 2); chapter 1 read | — | — | — |
| Chapter date | 135,1619 | text | `22/08/2025` | — | — | — | — |
| Download (row) | 1033,2140 | ring icon | `Download` | idle | `unknown` | — | — |
| Resume FAB | — | pill `▶ Resume` | — | not seen on entry B | — | — | — |

## 3. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | chapter row | opens the reader (verified twice on History rows; not repeated here) |
| Long press | chapter row | `unknown` — starts selection per the shell inventory, not exercised |
| Tap | `More` on the description | `unknown` |
| Swipe left / right | genre pill row | `unknown` (horizontal scroll expected) |
| Swipe up / down | chapter list | `unknown` |
| Back | toolbar | pops |

## 4. State matrix

| State | What shows |
|---|---|
| Loading | `unknown` |
| Content | cover, title, 3 meta rows, 4 action cells, description, genre pills, count block, chapter list |
| Error (fetch fail) | `unknown` |
| Not in library | action cell reads `Add to library` with an outline heart (from the chrome vocabulary; not observed here) |
| In library | action cell reads `In library` with a filled heart (A03, A00) |
| Dimmed cells | `Soon` / `N/A` score cell and `Tracking` render at reduced opacity when they cannot act |
| WebView cell missing | source without webview support (NHentai) shows no fourth cell |

## 5. Timing

`not measured`. Reason: the walk was cut by the request budget before the reader-free reloads; no `screenrecord` on this ROM.

## 6. Requirements for Youshiki

1. The detail MUST show a back button, a download action, a chapter filter action and an overflow.
2. The download action MUST be hidden when there is nothing to download for that title (entry A shows no download icon).
3. The cover MUST sit at 112 dp wide at the left with the title, author, artist and `Status • Source` to its right.
4. The action strip MUST have four equal cells: library state, tracker score, tracking, web view; a cell MUST dim when it cannot act.
5. The library cell MUST read `In library` with a filled heart when the entry is saved, and MUST open the category dialog.
6. The `WebView` cell MUST be hidden when the source has no webview.
7. The description MUST clamp to 3 lines and MUST offer a `More` affordance when it overflows.
8. Genres MUST be outlined pills on one horizontally scrollable row.
9. The chapter block MUST show the chapter count, an optional missing-chapter count, and rows with unread dot, title, date and a download ring.
10. A chapter row tap MUST open the reader and MUST write history; a long press MUST start selection.

## 7. Evidence

- `A03-random-entry.png|.xml` full detail of a non-webview source (3 action cells, no download icon)
- `A00-baseline.png|.xml` detail of `Claire's Career` with 3 unread dots and a snackbar
- `D14-claire-detail.png|.xml` same entry, chapter count `4 chapters`, toolbar with `Download`
- `/Users/farees/dev/indie/youshiki/evidence/2026-10-26-tachimanga-parity/mihon-device-inventory.md` §3.25–3.26 holds the deeper sheet and menu capture from the earlier run

## 8. Restore notes

- No action cell, genre, description toggle or chapter row was tapped. `Download` on the toolbar was not tapped.
- Chapter read state at the end: chapters 4, 3 and 2 unread, chapter 1 read (3 unread dots), the same as the entry state.
