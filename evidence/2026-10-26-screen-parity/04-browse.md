# Browse — Tachimanga v5.2 (525)

Evidence: `/tmp/ref/screenparity/tachimanga/50-browse.png`, `57-browse-search.png`, `58-browse-search-filtered.png`, `67-browse-sources.png`, `69-source-popular.png`, `70-source-popular-loading.png`, `72-source-filter.png`, `74-source-more.png`, `75-source-display-mode.png`, `76-source-list-mode.png`, `81-source-search.png`, `82-source-search-results.png`, `20-global-search-from-library.png`, `21-global-search-pinned-only.png`, `31-global-search-results.png`.

## 1. Route and entry

Tab bar, middle tab. Back: none at the root. Pushed source screens show a back chevron and the swipe-back gesture works.

## 2. Element table — Browse root

| Element | Position | Type | Label | State | Tap result | Long press |
|---|---|---|---|---|---|---|
| Title | top left | large title | "Browse" | — | none | none |
| Sync status | right of title | icon | "Sync Settings" | cloud | unknown — not opened | — |
| Search | nav pill, left | button | "Search" | idle | in-place field, keyboard, filters both segments | none |
| Global Search | nav pill, middle | globe button | "Global Search" | Sources segment only | pushes Global Search | none |
| Languages | nav pill, right | "文A" button | "Languages" | Sources segment only | unknown — not opened | none |
| Install extension | nav pill, right | "+" button | "Install extension" | Extensions segment only | install menu (see `05-extensions.md`) | none |
| Sources | segmented pill, left | segment | "Sources" | selected | — | — |
| Extensions | segmented pill, right | segment | "Extensions" | idle | swaps the list | — |
| Section header | list | text | "Last used", "Multi", "Local source" | — | none | — |
| Source row | list | button | "<name>\n<language>" e.g. "Kiutaku\nMulti" | — | pushes the source screen | unknown — not tested |
| Pin icon | row right | icon button | no label | outline | unknown — ref collided with the row; not isolated | — |
| Warning badge | row right | icon button | no label | exclamation burst | unknown — same | — |
| Gear icon | row right, Kemono only | icon button | "Settings" | — | unknown — not opened (source settings) | — |

Sections observed: "Last used" → Kiutaku. "Multi" → Kemono, Kiutaku. "Local source" → Local source.

## 3. Element table — Source screen (Kiutaku)

| Element | Position | Type | Label | State | Tap result |
|---|---|---|---|---|---|
| Back | top left | round chevron | "Back" | — | pops |
| Search | nav pill, left | button | "Search" | — | source search screen |
| More | nav pill, right | "…" | "More" | — | menu: Open in Web View, Display Mode |
| Title | top | large title | "Kiutaku" | — | — |
| URL | under title | text | "https://kiutaku.com" | — | none |
| Popular | pill | button | "Popular" (heart) | selected on first load, spinner while loading | reloads the Popular feed |
| Latest | pill | button | "Latest" (check) | selected when entered from the Latest shortcut | reloads Latest |
| Filter | pill | button | "Filter" (sliders) | idle; selected during an active search | source filter sheet |
| Cover card | 2-column grid | button | "<title> - Mitaku" | — | pushes the manga detail |
| Grid | body | scroll | — | 2 columns, 2-line titles | scroll loads more |

### 3a. Source filter sheet (`72-source-filter.png`)

Full-width bottom sheet with grabber and 3 footer buttons: Reset (text), Save (filled, disabled), Filter (filled, disabled).
Body is empty for Kiutaku 1.6.0: the source declares no filters, so both commit buttons stay disabled. Scrim tap closes.

### 3b. Display Mode dialog (`75-source-display-mode.png`, `76-source-list-mode.png`)

Centred card. Rows: Grid (radio, selected), List (radio), Items per row − 2 + , Close.
List switches the feed to one column with a 132 pt square thumb and the "Items per row" row disappears. Grid restores it.

### 3c. Source search (`81-source-search.png`, `82-source-search-results.png`)

Field replaces the title, X closes, keyboard's blue search key submits. After submit the grid shows results and the "Filter" pill becomes selected. Query "byoru" returned 5 titles.

## 4. Element table — Global Search (`20-…`, `31-…`)

| Element | Type | State | Tap result |
|---|---|---|---|
| Back | nav chevron | — | returns to the caller (library search or Browse) |
| Search field | field | prefilled with the caller query | edits, clear X |
| "Only include pinned sources" | checkbox | off | filters the result set; the list re-renders |
| Source header e.g. "Kemono (ALL)" | row with ">" | — | unknown — the header push was not isolated; a result tap opened a detail instead |
| Result card | horizontal carousel item | — | pushes the manga detail |
| Local source row | row | "No results found" | — |

The body is a stack of per-source sections, each with a header and a horizontal carousel. One section may still show a spinner dot while another has results.

## 5. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | segment | swaps Sources / Extensions |
| Tap | source row | source screen (Popular or Latest) |
| Swipe up | source grid | scroll, loads the next page |
| Horizontal swipe | global search carousel | scrolls that source's results only |
| Swipe back from the left edge | any pushed screen | pops (assumed standard; not timed) |
| Tap | scrim | closes the source filter sheet |

## 6. State matrix

| State | Observed | Note |
|---|---|---|
| loading | yes | "Latest" pill showed a spinner while another feed loaded; global search shows a dot per pending source |
| empty | yes | global search → "Local source / No results found" |
| error | no | none shown |
| content | yes | 2-column grid, real titles |
| selected | yes | segment, source pill, filter pill during search |
| disabled | yes | Filter sheet Save/Filter with no filters |

Migrate: not present on Browse, in the source screen, in the source menu, in the detail menu or in the library overflow. This build does not surface it.

## 7. Timing

Not measured. Reason: `agent-device record` was not started in this pass (request budget). No estimate.

## 8. Requirements for Youshiki

1. Browse shows a large leading title and one trailing pill with search, global search and a language filter.
2. A two-segment pill switches Sources and Extensions. The trailing pill swaps global search for an install action on the Extensions segment.
3. Sources group under headers: last used, then language groups, then local.
4. Each source row shows icon, name, language, a pin toggle and a warning badge. A source that offers settings shows a gear.
5. A source screen shows the source name, its URL, and three pills: Popular, Latest, Filter.
6. The feed is a 2-column grid with 2-line titles, and scrolling loads more.
7. A display-mode dialog offers Grid, List and Items per row, and closes with a text button.
8. The filter sheet sits on the bottom edge with Reset, Save and Filter in the footer, and disables the commit buttons when the source has no filters.
9. Source search replaces the title with a field and submits from the keyboard.
10. Global Search shows one section per source with a ">" header and a horizontal carousel, plus "Only include pinned sources".
11. A source with no hits shows "No results found" inside its section.

## 9. Evidence

`50-browse.png`, `57-browse-search.png`, `58-browse-search-filtered.png`, `67-browse-sources.png`, `69-source-popular.png`, `70-source-popular-loading.png`, `71-source-popular-loaded.png`, `72-source-filter.png`, `74-source-more.png`, `75-source-display-mode.png`, `76-source-list-mode.png`, `80-source-restored-grid.png`, `81-source-search.png`, `82-source-search-results.png`, `20-global-search-from-library.png`, `21-global-search-pinned-only.png`, `31-global-search-results.png`.
Second visit: Browse was re-entered after the Extensions pass (`67`), and the source screen was re-entered after the detail pop (`71`, `80`).
Not captured: Languages sheet, pin toggle, warning badge dialog, source settings gear, source header push in global search, Migrate (absent).
