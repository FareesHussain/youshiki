# Library filter and group parity

Reference: the connected Android Komikku, `reference-android-filter.png`. Its
`LibrarySettingsDialog` has four tabs (Filter, Sort, Display, Group) and its Filter page lists
Downloaded, Unread, Started, Bookmarked, Completed, Lewd, Categories.

## Added

| Item | State before | Now |
|---|---|---|
| Lewd filter | missing | tri-state row after Completed, Komikku's genre rule |
| Categories filter | missing | value row + the tri-state sheet, include-only as the filter is |
| Group tab | three tabs | Filter, Sort, Display, Group |
| Group modes | none | Categories, Sources, Status, Ungrouped; a section header per group |

The tab row and the page behind it use the same `YKLibraryCategorySheet` as "add to categories"; the
filter passes `allowsExclusion: false` so a row toggles between unchecked and checked, as Komikku's
filter does.

The group mode is stored under `pref_library_grouping`, the owner's Mihon key. The grid keeps one
section with no header when the mode is Categories, so nothing changes for the default.

Not ported: `BY_TRACK_STATUS`. The app keeps no tracker status per entry, so a tracking group has
nothing to read; the Group page says so in one line.

## Checked on the iPhone 11

- Filter page: Lewd moved the count from 12 to 7 while excluded, then back.
- Categories: picking "binge" left 0 in Default (Default holds only uncategorized entries, so that is
  the correct result), and Reset restored the list.
- Group: Sources showed a MANGADEX header; Status showed READING, PLAN TO READ, COMPLETED;
  Ungrouped showed one UNGROUPED header with the 12 uncategorized entries.
- The owner's setting was put back to Categories and the row shows no header again.

`YKLibraryFilterCheck` covers the lewd rule, the category rule and the four group builders; the
parity probe runs it.
