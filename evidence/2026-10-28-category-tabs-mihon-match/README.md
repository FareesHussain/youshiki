# Category tabs: the Mihon match

Date 2026-10-28. iPhone 11 (iOS 26.2) against Mihon Stable v0.21.3 on the Pixel 10.

The owner said three times that the categories in Mihon do not hide or unhide, and that a swipe
moves the tab. The Mihon source and the phone agree:

- `LibraryContent.kt` holds the categories in a `HorizontalPager`, so a content drag moves the page.
- `LibrarySettingsDialog.kt` has one `Tabs` heading with `Show category tabs` and
  `Show number of items`. There is no per-category hide.
- `CategoryListItem.kt` is a drag handle, a name, a pencil and a trash can. There is no eye.

The app had a per-category hide and no count chip. Both are now Mihon's shape.

## What changed

- The per-category hidden set is gone: `YKLibraryTabMenuSheet`, the tab long press, `setCategory`,
  `YKLibraryKey.hiddenCategories`, and the eye in `YKCategoriesViewController`.
  Every category is a tab again, and a stored hidden key is ignored.
- The title carries the current category count in a chip when `Show number of items` is on, and the
  old second line is gone. `YKTopBar.badge` draws the chip.
- The four display mode chips wrap onto a second line in `YKWrapStack`, so `List` is visible without
  a scroll. Mihon wraps the same four chips.
- The earlier hit claim in `2026-10-28-category-tabs-swipe/` still holds for the swipe. Its hide
  section is superseded by this folder.

## Proof on the phone

- `youshiki-library-count-chip-ios.png`: `Library 12`, then `Default 12`, `up to date 9`,
  `binge 47`, `catch up 13`. A long press on a tab opens nothing.
- `youshiki-display-modes-wrap-ios.png`: Compact grid, Comfortable grid, Cover-only grid on the
  first line, List on the second. The Tabs section holds Show category tabs and Show number of items.
- `youshiki-edit-categories-no-eye-ios.png`: handle, name, pencil, trash. No eye.
- `mihon-title-chip-android.png`, `mihon-tabs-with-counts-android.png`,
  `mihon-display-tab-android.png`: the Mihon reference.
- The category counts agree with Mihon where the categories match: `up to date` 9, `binge` 47,
  `catch up` 13.

## Open

- Mihon's Add category control is a floating action button. The app uses a text button.
