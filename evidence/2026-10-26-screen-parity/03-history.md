# History — Tachimanga v5.2 (525)

Evidence: `/tmp/ref/screenparity/tachimanga/34-history-row.png`, `37-history-row-menu.png`, `38-history-restored.png`, `39-history-longpress.png`, `40-history-select-options.png`, `43-history-remove-menu.png`, `45-history-incognito.png`, `46-history-incognito-off.png`, `47-history-search.png`, `48-history-search-typed.png`, `49-history-swipe.png`.

Account state: 2 owner rows, both "Today", page-level (Page 4 and Page 3). One row was created and removed during this pass (see `00-method-and-state.md`).

## 1. Route and entry

Tab bar, fourth tab. Back: none (tab root).

## 2. Element table

| Element | Position | Type | Label | State | Tap result | Long press | Swipe |
|---|---|---|---|---|---|---|---|
| Title | top left | large title | "History" | — | none | none | — |
| Sync status | right of title | icon | "Sync Settings" | cloud glyph | unknown — not opened | — | — |
| Incognito | top right pill, first | glasses button | "Incognito mode"; AX announces "Incognito mode on/off" | idle / active (filled pill) | toggles incognito for the session | none | — |
| Search | pill, left half | button | "Search" | idle | replaces the title with a field | none | — |
| Remove | pill, right half | trash button | "Remove" | enabled | popover: Select / The last hour / Today / Today and yesterday / All time | none | — |
| Row cover | row left | image | — | — | opens the reader at that page | enters selection | no action |
| Row title | row | text, bold | manga title | — | same as cover | enters selection | no action |
| Row subtitle | row | text | chapter title, or "Page N" | — | same | same | same |
| Row meta | row | text + clock icon | "Today" | — | same | same | same |
| Row trash | row right | icon button | — (no AX label) | enabled | "Clear This Entry?" dialog | — | — |
| Tab bar | bottom | 5 tabs | History selected | — | switches tab | — | — |

### 2a. Per-row trash dialog (`37-history-row-menu.png`)

| Element | Type | State | Tap result |
|---|---|---|---|
| "Clear This Entry?" | title | — | — |
| Body copy | text | "This cannot be undone, and your associated reading time will be cleared." | — |
| "Reset all chapters for this entry" | checkbox (premium crown) | off | includes all chapters of the title in the clear |
| Cancel | text button | enabled | closes, no change |
| Remove | text button | enabled | deletes the row immediately; list re-renders |

### 2b. Remove popover (`43-history-remove-menu.png`)

Rows: Select, The last hour, Today, Today and yesterday, All time. The four time rows clear history in that window with no second confirm observed (not tapped).

### 2c. Selection mode (`39-history-longpress.png`, `40-history-select-options.png`)

| Element | Type | State | Tap result |
|---|---|---|---|
| Close (X) | nav button | enabled | leaves selection |
| "1 Selected" | nav title | live count | — |
| Options | nav pill | enabled | Select all / Invert selection / Select between |
| Remove | round floating bottom button | enabled | clears the selected rows (not tapped: owner data) |

## 3. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | row | opens the reader at the last page of that row |
| Long press (≈0.5 s) | row | selection mode with that row selected |
| Swipe left | row | no action; no delete affordance (`49-history-swipe.png`) |
| Tap | row trash | per-row clear dialog |
| Tap | incognito | toggles the mode; the icon fills; no banner |
| Tap | scrim | closes popovers |

## 4. State matrix

| State | Observed | Note |
|---|---|---|
| loading | no | local list |
| empty | no | not reachable without deleting owner rows; the empty art for this screen is `unknown` |
| error | no | — |
| content | yes | 2 rows, page-level granularity |
| selected | yes | highlight + floating remove |
| disabled | no | — |

## 5. Timing

Not measured. Reason: `agent-device record` was not started in this pass (request budget). No estimate.

## 6. Requirements for Youshiki

1. History shows page-level rows: cover, title, chapter or "Page N", a clock with a relative day.
2. Each row has a trailing trash button that opens a confirm dialog titled "Clear This Entry?".
3. The dialog explains the loss, offers "Reset all chapters for this entry", and has Cancel and Remove.
4. Remove deletes the row in place without a screen reload.
5. The nav holds incognito, then one pill with search and a remove popover.
6. Incognito is a toggle with an active visual state, and the accessibility layer announces "on" and "off".
7. The remove popover offers Select, The last hour, Today, Today and yesterday, All time.
8. A long press starts selection with that row selected, shows "N Selected", and offers Select all, Invert selection, Select between.
9. A row swipe does nothing. There is no swipe-to-delete.
10. Search filters rows as the user types and keeps the list on screen.

## 7. Evidence

`34-history-row.png` (content), `37-history-row-menu.png` (per-row dialog), `38-history-restored.png` (owner rows after the test row was removed), `39-history-longpress.png` (selection), `40-history-select-options.png` (options), `43-history-remove-menu.png` (popover), `45-history-incognito.png` (on), `46-history-incognito-off.png` (off), `47-history-search.png` (search field), `48-history-search-typed.png` (query "nam" → 1 row), `49-history-swipe.png` (swipe, no effect).
Second visit: rows were re-read at `38` after the delete, and the search field was opened twice (`47`, then again after the swipe test).
Not captured: empty state, row tap (writes reading progress), Remove by time window (destructive).
