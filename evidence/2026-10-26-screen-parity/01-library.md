# Library — Tachimanga v5.2 (525)

Evidence: `/tmp/ref/screenparity/tachimanga/01…16`, `120-final-library-empty.png`.

## 1. Route and entry

Tab bar, far left. The app restores the last tab, so Library is not always first.
Back: none (tab root). Re-tap on the Library tab does nothing visible.
Leaving: any other tab, or the "Browse" link in the empty state.

## 2. Element table

| Element | Position | Type | Label | State | Tap result | Long press | Swipe |
|---|---|---|---|---|---|---|---|
| Title | top left | large title | "Library" | — | none | none | scrolls list |
| Sync status | right of title | icon button | "Sync Settings" (AX) | cloud glyph, no badge | unknown — not opened | — | — |
| Filter | top right, first | icon button | "Filter" (3 lines) | idle | opens filter sheet | none | — |
| Search | top right pill, left half | icon button | "Search" | idle | replaces title with a field, keyboard up | none | — |
| More | top right pill, right half | icon button | "More" (…) | idle | opens 5-row menu | none | — |
| Empty art | centre | text | "(˘･_･˘)" | empty only | none | none | — |
| Empty text | centre | text | "Your library is empty. Add manga from the browse tab." | empty only | none | none | — |
| Browse link | below text | button | "Browse" (compass) | enabled | switches to Browse tab | none | — |
| Tab bar | bottom | 5 tabs | Library (selected) / Updates / Browse / History / More | — | switches tab | — | — |

### 2a. Filter sheet — Filter tab (`02-library-filter.png`)

| Element | Type | State | Tap result |
|---|---|---|---|
| Scrim | overlay | — | dismisses the sheet |
| Tab "Filter" | pill tab (1 of 3) | selected, underline | — |
| Tab "Sort" | pill tab (2 of 3) | idle | shows Sort |
| Tab "Display" | pill tab (3 of 3) | idle | shows Display |
| Unread | checkbox | off | toggles; applies live, no Apply button |
| Completed | checkbox | off | toggles |
| Downloaded | checkbox | off | toggles |
| Sources | row with filter glyph | — | unknown — not opened (not retried) |

### 2b. Sort tab (`03-library-sort.png`)

| Element | Type | State | Tap result |
|---|---|---|---|
| Alphabetical | radio row | selected, ↑ | tap toggles to ↓ |
| Total chapters | radio row | idle | selects |
| Last Read | radio row | idle | selects |
| Unread | radio row | idle | selects |
| Latest chapter | radio row | idle | selects |
| Chapter fetch date | radio row | idle | selects |
| Date Added | radio row | idle | selects |
| Set as default | text button | disabled until a change | makes current the default |
| Reset to default | text button | disabled until a change | restores the shipped default |

Two labels, no confirm. The arrow on the selected row shows direction; it is the only direction control.

### 2c. Display tab (`06-library-display.png`, `07-…-scrolled.png`)

| Element | Type | State | Tap result |
|---|---|---|---|
| Display Mode — Grid | radio row | selected (default) | — |
| Display Mode — List | radio row | idle | list layout |
| Display Mode — Descriptive List | radio row | idle | descriptive list |
| Items per row − | stepper | value 2 | decrements; 1 is the floor |
| Items per row + | stepper | value 2 | increments; 10 is the ceiling |
| Badges legend X / Y | text | — | none |
| Badges — Unread | checkbox | on | toggles X badge |
| Badges — Downloaded | checkbox | off | toggles Y badge |
| Tabs — Show number of items | switch | off | toggles tab counters |

The sheet scrolls. "Tabs" sits below the fold at default height.

### 2d. More menu (`12-library-overflow.png`)

| Row | Icon | Tap result |
|---|---|---|
| Select | check circle | enters selection mode |
| Category Update | circular arrow | unknown — menu tap missed, not retried |
| Global Update | sync arrows | unknown — same |
| Updates Summary | info circle | unknown — same |
| Open random entry | shuffle | menu closes, no visible change, no toast (library empty) |

Menu is a popover under the "…" button, 5 rows, no separators, no cancel row.

### 2e. Selection mode (`13-library-select-mode.png`, `14-library-select-options.png`)

| Element | Type | State with 0 entries | Tap result |
|---|---|---|---|
| Close (X) | nav button | enabled | leaves selection mode |
| "0 Selected" | nav title | live count | — |
| Options | nav pill | enabled | menu: Select all / Invert selection / Select between |
| Categories | bottom toolbar icon | disabled | none |
| Mark as read | bottom toolbar icon | disabled | none |
| Mark as unread | bottom toolbar icon | disabled | none |
| More | bottom toolbar icon | disabled | none |

The tab bar hides in selection mode. Long-press selection was not reachable: the library holds 0 entries, so no row exists to hold.

## 3. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | filter / search / more | sheet, search field, menu |
| Tap | scrim above the filter sheet | dismisses the sheet |
| Pan down from the sheet body | filter sheet | did NOT dismiss (one try) |
| Swipe down on the grid | body | scroll; overscroll none observed |
| Long press | empty area | nothing |
| Tap tab | Library | stays; no scroll-to-top observed |

## 4. State matrix

| State | Observed | Note |
|---|---|---|
| loading | no | library is local; no spinner |
| empty | yes | face + sentence + Browse link (`01-library-empty.png`) |
| error | no | none shown |
| content | no | 0 entries in this account; grid/list/rows and search results could not be captured |
| selected | yes | selection mode, 0 selected, toolbar disabled |
| disabled | yes | Set/Reset to default; toolbar icons at 0 selection |

## 5. Timing

Not measured. Reason: `agent-device record` was not started in this pass (request budget). No estimate.

## 6. Requirements for Youshiki

1. The Library root shows a large leading title and one trailing action cluster: filter, then a pill holding search and overflow.
2. The empty state shows a face, one sentence, and a button that switches to Browse.
3. The filter sheet has three tabs in one row: Filter, Sort, Display.
4. Filter and Sort apply live. There is no Apply or Cancel button. A scrim tap closes the sheet.
5. Sort keys: Alphabetical, Total chapters, Last Read, Unread, Latest chapter, Chapter fetch date, Date Added.
6. A tap on the selected sort key flips the direction and the arrow shows it.
7. "Set as default" and "Reset to default" stay disabled until the sort differs from the default.
8. Display Mode offers Grid, List, Descriptive List. Items per row accepts 1 to 10.
9. Badges can be switched off per type, and the legend explains X and Y.
10. The overflow menu holds Select, Category Update, Global Update, Updates Summary, Open random entry.
11. Selection mode replaces the title with "N Selected", offers an Options menu, and hides the tab bar.
12. Selection toolbar actions are disabled at zero selected.
13. Search replaces the title in place and keeps the list visible. The query offers a "Search for "<q>" globally" row.

## 7. Evidence

`01-library-empty.png`, `02-library-filter.png`, `03-library-sort.png`, `04-library-sort-toggled.png`, `05-library-display.png`, `06-library-display.png`, `07-library-display-scrolled.png`, `08-library-items-per-row.png`, `09-items.txt`, `10-items-max.txt`, `11-after-sheet-dismiss.png`, `12-library-overflow.png`, `13-library-select-mode.png`, `14-library-select-options.png`, `15-library-restored.png`, `16-library-random-entry.png`, `18-library-search.png`, `19-library-search-typed.png`, `120-final-library-empty.png`.
Second visit: `05-library-display.png` → `07-library-display-scrolled.png` (sheet scroll), `120-final-library-empty.png` (state check after all writes).
