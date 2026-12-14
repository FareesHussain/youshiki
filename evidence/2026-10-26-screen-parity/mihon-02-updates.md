# Mihon 0.21.3 — Updates and Upcoming (set A, screen 2)

Device RMX3081, serial `bf948460`. Content window 1080 × 2158 px. Two visits: 13:10 and 13:18.
Shots and dumps: `/tmp/ref/screenparity/mihon/B*.png|.xml`.

## 1. Route and entry

1. Bottom tab `Updates` (index 1), at 324,2129. The tab carries a badge with the unseen-chapter count; it clears when the tab opens.
2. Leave: another tab, or Back → returns to the **Library** tab.
3. `View Upcoming Updates` (852,206) pushes the Upcoming screen; Back returns to Updates.

## 2. Element table

| Element | Position (px) | Type | Label / content-desc | State | Tap | Long press | Swipe | Result |
|---|---|---|---|---|---|---|---|---|
| Title | 159,206 | text | `Updates` | pinned while scrolling (B15) | — | — | — | — |
| Filter | 708,206 | icon | `Filter` | on | opens the 2-tab sheet | — | — | B02 |
| View Upcoming Updates | 852,206 | icon | `View Upcoming Updates` | on | pushes Upcoming | — | — | B04 |
| Update library | 996,206 | icon | `Update library` | on | starts a library update | — | — | snackbar `Updating library`; header becomes `Library last updated: Just now` (B10) |
| Sub-header | 330,348 | text | `Library last updated: 58 minutes ago` → `Just now` | — | — | — | — | relative time, follows the `Relative timestamps` setting |
| Day header | 101,445 | text | `Today` | — | — | — | — | not clickable |
| Row | 1080 × 168 | clickable container, long-clickable | — | — | not tapped: opens the reader and writes history | enters selection (B09) | scroll | — |
| Row cover | 114,580 | Button, 144 px (48 dp) | `Cover` | — | opens the manga detail | selection | — | — |
| Row title | 428,558 | text | title | — | reader | selection | — | — |
| Unread dot | 240,607 | dot 24 px | `Unread` | on for unread chapters | — | — | — | — |
| Chapter line | 349,607 | text | `Chapter 43` (also `Chapter 43.5`) | — | reader | — | — | — |
| Download button | 972,580 | 48 dp icon | `Download` | idle: circle outline with a down arrow; download: progress ring | queues that chapter | — | — | not tapped here: see `mihon-08-download.md` |
| Selection cancel | 84,206 | icon | `Cancel` | selection only | leaves selection | — | — | — |
| Selection count | 179,206 | text | `1` | selection only | — | — | — | — |
| Select all | 852,206 | icon | `Select all` | selection only | selects every row | — | — | — |
| Select inverse | 996,206 | icon | `Select inverse` | selection only | inverts | — | — | — |
| Bookmark chapter | 196,2141 | bottom action | `Bookmark chapter` | selection only | bookmark all selected | — | — | not tapped |
| Mark as read | 540,2141 | bottom action | `Mark as read` | selection only | marks selected read | — | — | not tapped |
| Download | 884,2141 | bottom action | `Download` | selection only | download menu | — | — | not tapped |
| Bottom nav | as Library | 5 tabs | `Updates` selected | — | — | — | — | no badge after the visit |

Updates selection has **three** actions, not the five of Library. There is no `More` and no `Mark as unread`.

## 3. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | row body | opens the reader at that chapter |
| Long press 1 s | row body | selection mode, toolbar and bottom action bar swap |
| Tap | row cover | opens the manga detail |
| Tap | download circle | queues the chapter (observable as a progress ring) |
| Swipe down at the top | list | pull-to-refresh: shows a pull indicator and starts the same update as `Update library` (B14) |
| Swipe up / down | list | scrolls; the row at the top is cut under the pinned toolbar |
| Back | tab | returns to Library |
| Tap day cell | Upcoming calendar | scrolls the list to that date group (B05) |
| Chevron left / right | Upcoming month header | changes the month only; the list stays (B06: `October 2026` → `November 2026`) |

## 4. State matrix

| State | What shows |
|---|---|
| Content | `Today` header, chapter rows, 1 update per chapter |
| Refreshing | snackbar `Updating library` above the nav bar, sub-header flips to `Just now` |
| Empty | not reached: the list holds one row per unread chapter and would need all chapters read. Reason recorded. |
| Error | none observed (the update finished without an error message) |
| Selection | toolbar count + `Select all` / `Select inverse`; bottom bar 3 actions; nav bar hidden |
| Filter on | filter icon tints (same component as Library) |
| Upcoming | calendar month, weekday letters `M T W T F S S`, day cells, a dot under a day with a predicted release, group list `Tomorrow 1`, `07/11/2026 1` |

Filter sheet tab `Filter`: `Downloaded`, `Unread`, `Started`, `Bookmarked`, switch `Filter excluded scanlators` (on).
Tab `Categories`: note `Updates in excluded categories will not be shown even if they are also in any included categories.`, then `Default`, `up to date`, `binge`, `catch up`, `ech`, `hanga`, `gallery`.
Both tabs clip their last row at the screen edge, exactly like the Library sheet (B02, B03).

Upcoming filter sheet: one tab `Categories` with the note `Titles in excluded categories are not shown` and the same category list (B07).

## 5. Timing

`not measured` for row loads and for the refresh result. Reason: no `/system/bin/screenrecord` on this ROM and one dump costs ≈ 1.5 s.
Observed bound: after `Update library`, the sub-header read `Just now` 3 s after the tap, and the `Updating library` snackbar was still visible at that point (B10).

## 6. Requirements for Youshiki

1. The Updates tab MUST list one row per new chapter with cover, title, unread dot and chapter label.
2. A row MUST open the reader; the cover MUST open the detail.
3. The toolbar MUST hold three actions: filter, upcoming, refresh.
4. The sub-header MUST state when the library last updated, in relative words.
5. Refresh MUST be reachable from the toolbar **and** by a pull gesture, and it MUST show a running state.
6. A long press on a row MUST start selection with `Bookmark chapter`, `Mark as read`, `Download` and no further overflow.
7. The filter sheet MUST have `Filter` and `Categories` tabs; the category tab MUST explain the exclusion rule.
8. The Upcoming screen MUST show a month calendar with day dots, a per-date list, month paging and a category filter.
9. A tap on a calendar day MUST scroll the list to that date.
10. Every sheet on this screen MUST keep its whole content reachable; on this device the last row of both tabs is clipped (defect, B02/B03).
11. The Updates badge MUST clear on open.

## 7. Evidence

- `B01-updates.png` content; `B02-updates-filter.png`; `B03-updates-filter-categories.png`
- `B04-upcoming.png`; `B05-upcoming-day27.png`; `B06-upcoming-nextmonth.png`; `B07-upcoming-filter.png`
- `B09-updates-selection.png`; `B10-updates-refresh.png`; `B12-download-queue.png` (queue stayed empty after the update)
- `B14-updates-pulldown.png`; `B15-updates-scrolled.png`; `B13-updates-visit2.png` second visit

## 8. Restore notes

- One library update ran (`Update library`, then a pull-to-refresh). No new chapters arrived and the download queue stayed empty (`No downloads`), so no data changed. The sub-header now reads `Just now`; keep that in mind when judging later screenshots.
- No row was opened, no chapter was marked read, no download was started from this screen.
