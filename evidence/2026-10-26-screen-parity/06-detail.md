# Detail and chapter list — Tachimanga v5.2 (525)

Primary sample: "Byoru - Nami - Mitaku" (Kiutaku, 4 chapters, owner progress "Page 4").
Second sample: "bluethebone" (Kemono, 50 posts).
Evidence: `/tmp/ref/screenparity/tachimanga/83-detail-byoru-nami.png`, `84-chapter-filter.png`, `85-chapter-filter-menu.png`, `86-chapter-sort.png`, `87-chapter-sort-toggled.png`, `90-chapter-search.png`, `22-detail-accidental.png`, `27-detail-overflow.png`, `28-detail-edit-category.png`, `104-detail-tracking.png`, `106-detail-webview.png`.

## 1. Route and entry

Browse → source (Kiutaku) → tap a cover, or Browse → source search → result.
Back: chevron pops to the listing; swipe-back works. Downloads and overflow sit in the nav, not the tab bar.

## 2. Element table

| Element | Position | Type | Label | State | Tap result | Long press |
|---|---|---|---|---|---|---|
| Back | nav left | round chevron | "Back" | — | pops | — |
| Download | nav right, left | round button | "Downloads" (arrow-into-tray) | enabled | 6-row download menu | — |
| More | nav right, right | round "…" | "More" | enabled | 7-row overflow menu | — |
| Banner art | top | image | — | blurred cover | none | none |
| Cover card | over banner, left | image | — | 132 × 196 | unknown — not tapped | — |
| Title | header | text | manga title | — | none | — |
| Author | header | text | "Unknown Author" | — | none | — |
| Status line | header | text | "✓ Completed · Kiutaku (ALL)" | — | none | — |
| URL | header | text | "https://kiutaku.com/7329" | — | none (not a link) | — |
| Global Search | header row | button | "Global Search" | enabled | unknown — not tapped | — |
| Add to Library | flat button 1 | button | "Add to Library" / "In library" | toggles in place | adds or removes the entry, no dialog at 0 categories | — |
| Tracking | flat button 2 | button | "Tracking" | enabled | pushes the Tracking screen | — |
| Web View | flat button 3 | button | "Web View" | enabled | in-app browser sheet | — |
| Tag chips | chip row | chips | "One Piece", "Nami", "Byoru" | — | unknown — not tapped | unknown |
| Continue reading | full-width | filled button | "Continue reading Page 4" | when progress exists | opens the reader (not tapped: writes progress) | — |
| Chapters header | list header | text | "4 Chapters" | — | none | — |
| Chapter search | header icon 1 | icon button | no label | enabled | collapses the header into a search field | — |
| Chapter download | header icon 2 | icon button | no label | enabled | download menu | — |
| Chapter filter | header icon 3 | icon button | no label | enabled | filter/sort sheet | — |
| Chapter row | list | button | "<chapter>\nToday\n • Page: n" | read rows dimmed | opens the reader (not tapped) | unknown — not tested on a row |
| Row download | row right | icon button | no label; shows "15%" while running | idle / ring / filled check | starts or opens the chapter download | — |
| Start reading | full-width | filled button | "Start reading" (Kemono sample, no progress) | — | opens the reader | — |

Author and status come from the source. The Kemono sample shows "Unknown" / "Completed" and the note "You can change how many posts to load in the extension preferences." plus no tag chips.

## 3. Download menu (`24-downloads-empty.png`)

Rows: Next chapter, Next 5 chapters, Next 10 chapters, All unread chapters, All chapters, Download queue.
The menu is a popover under the nav download button. "Download queue" pushes the Downloads screen (see `08-downloads.md`).

## 4. Overflow (`27-detail-overflow.png`)

Rows: Select, Share, Edit Category, Notes, Refresh, Reset reading progress, Open in Web View.
"Share" and "Refresh" were not tapped. "Edit Category" opens the category dialog (see `07-categories.md`).

## 5. Chapter filter / sort sheet (`84`–`88`)

Full-height bottom sheet, 2 tabs, "⋮ Show menu" at the right, live apply, no Apply button.

| Tab | Element | State | Tap result |
|---|---|---|---|
| Filter | Unread | checkbox off | filters live |
| Filter | Bookmarked | checkbox off | filters live |
| Filter | Downloaded | checkbox off | filters live |
| Sort | By Source | radio, selected, shows ↓ | tap toggles ↑/↓ |
| Sort | By Upload Date | radio | selects |
| Sort | By Name | radio | selects |
| ⋮ | Set as default | disabled until a change | stores the current choice |
| ⋮ | Reset to default | disabled until a change | restores the default |

## 6. Chapter search (`90-chapter-search.png`)

The header icon replaces the whole header (banner, title, buttons, chips) with a search field plus X. The chapter header icons stay. Closing restores the header.

## 7. Tracking screen (`104-detail-tracking.png`)

Pushed, not a sheet. Six services (MyAnimeList, AniList, Bangumi, MangaUpdates, MangaBaka, Comick), each "Log in". An info paragraph explains local upload and manual apply. "Enhanced tracking" lists Komga, Kavita, Suwayomi with disabled toggles and setup links (the sources are not installed). FAQ rows sit at the bottom.

## 8. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | Add to Library | toggles the entry; label flips to "In library" and back |
| Tap | Downloads | 6-row download menu |
| Tap | chapter row | opens the reader; writes reading progress |
| Tap | row download | first run: "Enable Background Download?" prompt; then a % ring; then a filled check |
| Long press | chapter row | unknown — not tested in this pass |
| Swipe | chapter row | unknown — not tested in this pass |
| Swipe down | body | scrolls the detail; banner stays under the nav |
| Tap | scrim | closes the filter sheet and popovers |

## 9. State matrix

| State | Observed | Note |
|---|---|---|
| loading | yes | one chapter row showed "15%" while the download ran |
| empty | no | chapter list is never empty for these titles |
| error | no | none shown |
| content | yes | 2 samples, 4 and 50 rows |
| selected | yes | sort keys, filter checkboxes, "In library" |
| disabled | yes | Set/Reset to default; enhanced-tracking toggles |

## 10. Timing

Not measured. Reason: `agent-device record` was not started in this pass (request budget). No estimate.

## 11. Requirements for Youshiki

1. The detail shows a blurred banner with a cover card, a title, an author, a status line with source name, and the source URL.
2. Three flat buttons sit under the URL row: Add to Library, Tracking, Web View.
3. Add to Library toggles in place and its label changes to "In library". With no categories it must not open a dialog.
4. Tag chips sit under the buttons and wrap.
5. A full-width continue button names the current page. Without progress it reads "Start reading".
6. The chapter header shows the count and three icon actions: search, download, filter/sort.
7. The filter/sort sheet has two tabs, applies live, and hides Set/Reset to default until the choice differs.
8. A tap on the selected sort key flips the direction and shows the arrow.
9. Chapter search replaces the whole header with a field.
10. The nav holds a download control and an overflow, both round, with the download menu listing the 6 scopes plus the queue.
11. The overflow lists Select, Share, Edit Category, Notes, Refresh, Reset reading progress, Open in Web View.
12. Tracking is a pushed screen listing services with Log in and disabled enhanced trackers.
13. Web View opens an in-app browser sheet with the app's own bar and a close chevron.

## 12. Evidence

`83-detail-byoru-nami.png` (Kiutaku detail), `22-detail-accidental.png` (Kemono detail), `24-downloads-empty.png` (download menu), `27-detail-overflow.png` (overflow), `28-detail-edit-category.png` (category dialog), `84-chapter-filter.png`, `85-chapter-filter-menu.png`, `86-chapter-sort.png`, `87-chapter-sort-toggled.png`, `88-state.txt` (menu enabled after a sort change), `90-chapter-search.png`, `104-detail-tracking.png`, `106-detail-webview.png`, `23-detail-in-library-tap.png` (Add to Library toggle).
Second visit: the detail was re-entered from source search after a pop, and the chapter sheet was re-opened after a sort change (state check).
Not captured: tag chip tap, cover tap, chapter row long press, chapter row swipe, Global Search row, Select mode on the chapter list, Share, Refresh, Notes.
