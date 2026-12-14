# Mihon 0.21.3 — Browse: Sources, source screen, Global search, Migrate (set A, screen 4)

Device RMX3081, serial `bf948460`. Content window 1080 × 2158 px. Two visits: 13:35 (Sources, source screen, Migrate) and 13:40.
Shots and dumps: `/tmp/ref/screenparity/mihon/D*.png|.xml`, `E08`–`E14`, `A45`–`A47`.

## 1. Route and entry

1. Bottom tab `Browse` (index 3), at 756,2129. It carries a badge with the number of extension updates (`12`).
2. Three text tabs at y=374: `Sources` (180), `Extensions` (502, badge), `Migrate` (900). One underline marks the selection.
3. Leave: another tab, or Back → returns to the **Library** tab.
4. Pushed from here: source filter, source screen, extension info, extension stores, global search, migrate list.

## 2. Element table

### Sources tab (D01, E12)

| Element | Position (px) | Type | Label / content-desc | State | Tap | Long press | Swipe | Result |
|---|---|---|---|---|---|---|---|---|
| Title | 112,206 | text | `Browse` | — | — | — | — | — |
| Global search | 852,206 | icon | `Global search` | on | pushes Global search | — | — | E10 |
| Filter | 996,206 | icon | `Filter` | on | pushes the source filter screen | — | — | D02 |
| Tabs | 180 / 502 / 900, 374 | text tabs | `Sources`, `Extensions` + count, `Migrate` | Sources selected | switches | — | — | toolbar actions change per tab |
| Section header | 132,521 | text | `Last used`, then a language name (`Multi`, `English`, `Other`) | — | — | — | — | not clickable |
| Source row | 1080 × 192 | clickable + long-clickable | — | — | opens the source screen | no dialog observed | scroll | D03 |
| Row icon | 114,610 | 96 px image | — | — | — | — | — | — |
| Row name | 304,646 | text | source name | — | opens the source | — | — | — |
| Row language | 278,695 | text | `Multi` / `English` | — | opens the source | — | — | — |
| Row sort label | 798,668 | text | `Latest` (current listing) | — | opens the source | — | — | `Mitaku` shows no label |
| Pin | 960,668 | 48 dp icon | `Pin` / `Unpin` | outline | pins the source into a `Pinned` section above the language groups; the icon then reads `Unpin` (E15); tapping again unpins | — | — | verified both ways |
| Bottom nav | as Library | 5 tabs | `Browse` selected, badge `12` | — | — | — | — | — |

### Source filter screen (D02)

| Element | Position | Type | Label | Tap result |
|---|---|---|---|---|
| Back | 84,206 | icon | `Navigate up` | pops |
| Title | 95,388 | text | `Sources` | — |
| Language row | 1080 × 192 | switch row | `Multi`, `English`, `Other`, … | toggles the whole language |
| Source row | 1080 × 192 | checkbox row | source name | shows or hides one source |

### Source screen — AllPornComic (E08) and Kiutaku (D03)

| Element | Position | Type | Label | State | Tap result |
|---|---|---|---|---|---|
| Back | 84,206 | icon | `Navigate up` | — | pops |
| Title | 343,206 | text | source name | — | — |
| Search | 708,206 | icon | `Search` | on | inline field, live results, chips replace the tab row (D07) |
| Display mode | 852,206 | icon | `Display mode` | on | popup `Comfortable grid` / `Compact grid` (Selected) / `List`, check glyph on the selected row (D05) |
| More options | 996,206 | icon | `More options` | on | menu with a single row `Open in WebView` (D06) |
| Tab | 192,374 | text tab | `Popular` | selected by default | shows the popular listing |
| Tab | 486,374 | text tab | `Latest` | — | shows the latest listing (D04) |
| Tab | 757,374 | text tab | `Filter` | present only when the source has filters | opens the filter sheet (E09) |
| Grid cell | 3 columns, 249 × 362, first at 24,473 | cover card | title under the cover | — | opens the manga detail |
| Grid cell | — | — | — | — | long press opens `Set categories` (D08) |

### Source filter sheet (E09)

`Reset` text action at the left and a filled `Filter` pill at the right of the sheet header. Fields: `Author`, `Artist`, `Year of Released` (text), `Status` (collapsed dropdown), `Order By` = `Relevance`, `Adult Content` = `All`, note `Genres filter may not work for all sources`, `Genre condition` = `OR`, `Genres` (collapsed). The source grid stays behind the sheet.

### Global search (A45–A47, E10)

| Element | Position | Type | Label | State | Tap result |
|---|---|---|---|---|---|
| Back | 84,206 | icon | `Navigate up` | — | pops |
| Field | 612,206 | EditText | hint `Search…` | — | keyboard, live search |
| Reset | 996,206 | icon | `Reset` | after a query | clears |
| Chip | 187,374 | filter chip | `Pinned` | selected by default | searches pinned sources only |
| Chip | 444,374 | filter chip | `All` | off | searches every source |
| Chip | 761,374 | filter chip | `Has results` | off | shows only sources with hits |
| Source header | 558,521 | row | source name + language + chevron (996,521) | — | opens that source with the query |
| Result cell | 288 × 542, 3.5 per row | cover card | title on the cover | — | opens the manga |

`Pinned` with no pinned source gave an **empty body with no empty-state text** (A46). `All` filled the body with one section per source (8Muses, AllPornComic, …) (A47).

### Migrate tab (D15–D17)

| Element | Position | Type | Label | Tap result |
|---|---|---|---|---|
| Help | 996,206 | icon | `Source migration guide` | opens the guide (not tapped) |
| Header | 540,538 | text | `Select a source to migrate from` | — |
| A→Z toggle | 861,538 | icon | sort toggle | re-orders the list (D16: `8Muses` moved from 1045 to 1456) |
| Jump to top | 1008,538 | icon | — | scrolls to the top |
| Source row | 1080 × 192 | clickable | warning triangle when the source is not installed, name, language, `Not installed`, count badge at 1005 | pushing opens the migrate list for that source (D17) |
| Migrate row | 1080 × 168 | clickable | cover + title | selects the entry for migration; **not tapped** (it starts a migration) |

## 3. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | source row | opens the source listing |
| Tap | pin | moves the source into the `Pinned` section at the top; a second tap on `Unpin` puts it back |
| Tap | tab | switches Sources / Extensions / Migrate |
| Swipe up / down | any list | scrolls |
| Long press | source grid cell | `Set categories` dialog (add to library) |
| Tap | global search chip | re-runs the search with the new filter |
| Back | tab / pushed screen | pops one level; from the tab root, goes to Library |

## 4. State matrix

| State | What shows |
|---|---|
| Sources, content | `Last used` section, then language sections with rows |
| Sources, loading | no spinner seen |
| Source screen, loading | covers paint in place; no skeleton |
| Source screen, empty query result | not reached |
| Global search, empty query | chips only, empty body |
| Global search, pinned with no pin | empty body, **no empty state** |
| Global search, results | one section per source with a horizontal row of hits |
| Migrate | rows with count badges, `Not installed` inline |
| Error | no error state observed |

## 5. Timing

`not measured`. Reason: no `/system/bin/screenrecord` on this ROM, one `uiautomator dump` costs ≈ 1.5 s. Observed bound: source listing showed covers 3 s after the row tap.

## 6. Requirements for Youshiki

1. Browse MUST hold three tabs and MUST switch the trailing actions per tab: Sources shows global search and a filter, Extensions shows search and an overflow, Migrate shows the guide.
2. The Browse tab badge MUST show the number of extension updates.
3. Sources MUST group rows under `Last used` and then by language.
4. A source row MUST show icon, name, language, the current listing and a pin control.
5. A tap on a row MUST open the source listing; a tap on the pin MUST pin without opening the row.
6. The source filter MUST list languages with a master switch and the sources under each language with their own switch.
7. A source screen MUST show `Popular` and `Latest`, and a `Filter` tab only when the source exposes filters.
8. The source screen MUST offer search, a display-mode popup and an overflow with `Open in WebView`.
9. Search inside a source MUST replace the tab row with two chips and results live as you type.
10. Global search MUST offer `Pinned`, `All` and `Has results`, and MUST group results by source with a chevron to open that source.
11. Global search MUST show an honest empty state: on this device a pinned search with no pinned source shows a blank body (defect, A46).
12. A pinned source MUST move to a `Pinned` section above the language groups, and the control MUST read `Unpin`.
13. The Migrate tab MUST mark sources that are not installed, show the entry count per source, and allow a sort toggle.
13. A long press on a source item MUST open the category dialog for the add (see `mihon-07-categories.md`).

## 7. Evidence

- `D01-browse-sources.png` sources; `D02-sources-filter.png` language + source switches
- `D03-source-browse.png`, `D04-source-latest.png`, `D05-source-display.png`, `D06-source-more.png`, `D07-source-search.png`
- `E08-source-allporn.png`, `E09-source-filter-tab.png` (source filter form with `Reset` / `Filter`)
- `D15-browse-migrate.png`, `D16-migrate-az.png`, `D17-migrate-manga.png`
- `E10-global-search-empty.png`, `A45-global-search-from-library.png`, `A46-global-search-wait.png`, `A47-global-search-all.png`
- `D08-source-item-longpress.png` add-to-library dialog; `D09-after-cancel-add.png`

## 8. Restore notes

- The `Set categories` dialog from the source long press was cancelled. Statistics then read `214 In library`, the same value as the pre-run inventory, so nothing was added (`D10-statistics.png`).
- The Migrate sort toggle was used twice and returned to its first order. No migration was started. No store was added or deleted. `Open in WebView`, `Enable all`, `Disable all`, `Clear cookies` and `Update all` were not tapped.
- One source (`Playmate Hunter`) was pinned and then unpinned with the `Unpin` control; the `Pinned` section is gone and no `Unpin` node remains (E15 + final dump).
- The Sources list is left scrolled; the tab state is `Sources` with the same selection.
