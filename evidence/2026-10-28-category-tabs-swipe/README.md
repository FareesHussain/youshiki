# Category tabs: swipe, hide and unhide

Date 2026-10-28. iPhone 11 (iOS 26.2) against Mihon Stable v0.21.3 on the Pixel 10.

Mihon's `LibraryContent` holds the categories in a `HorizontalPager`. A drag on the grid moves
to the next category, the tab row follows, and the row scrolls to show the chosen tab.
Mihon has no per-category hide. The app keeps its own hide, because the owner asked for it.

## What was wrong

1. The tab strip split the width equally when the names fit. Six names did not fit, so the labels
   cut to `Defa...`, `up to...`, `catc...`.
2. The library had no swipe. `installCategorySwipes` wired only a long press, and its comment
   said a drag does nothing. Mihon proved the opposite on the device: a content swipe moved
   `binge` to `catch up`.
3. `setCategory(_:hidden:)` had no caller, so the hide path was dead code.

## What changed

- `YKPills` no longer spreads a tab row. Every tab keeps its text width and the row scrolls.
- `YKLibraryViewController` adds a horizontal pan on the page area, the same snapshot slide that
  `YKBrowseViewController` already uses: the outgoing page follows the finger under a snapshot,
  the next category renders underneath, and a release past 30% or a fast flick commits.
  The last tab has no neighbour, so the row stops there and does not wrap.
- A long press on a tab opens `YKLibraryTabMenuSheet`: `Hide from library tabs` or
  `Show in library tabs`, `Edit categories`, `Cancel`. The eye in Edit categories writes the
  same preference, and the tab returns in its order.

## Proof on the phone

- `youshiki-tabs-full-names-ios.png`: full names, `Default` through `hanga`.
- `youshiki-tabs-swipe-left-ios.png`: a left swipe moved the page and the underline to `up to date`.
- `youshiki-tab-menu-ios.png`: the long press menu.
- `youshiki-edit-categories-eye-ios.png`: the eye turned `binge` back on in place.
- `youshiki-tabs-full-names-ios.png` after the return shows `binge` in its order.
- `youshiki-tabs-last-edge-ios.png`: seven left swipes stop at `hanga`.
- The hidden set survived a cold relaunch.
- `youshiki-browse-migrate-ios.png`: Browse swipes Sources, Extensions and Migrate in both
  directions.
- `mihon-tabs-row-android.png` and `mihon-tabs-swipe-android.png`: the Mihon reference rows.

## Open

- Mihon's `LibraryTabs` gets `getItemCountForCategory`, so a tab can carry a count. The app shows
  no count on a tab. This is a code reading, not a screen check.
