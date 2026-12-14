# Category and listing swipes

Date 2026-10-28. iPhone 11.

## The complaint

Mihon turns the library category page with a horizontal drag, and its source screen turns the
listing the same way. The app had a pager and a pan on both screens, but a fast drag did nothing.

## Why

Both handlers waited for a `.changed` step with more than 8 pt of travel before they started a
page move. A quick flick can arrive as `.began` then `.ended`, so nothing moved.

## The change

- `handleCategoryPan` and `handleListingPan` act on `.ended` when no live slide started: more than
  60 pt of travel, or more than 500 pt/s, turns the page through the same path as a tab tap.
- The library tab row now hides only when its setting is off or only the system category exists,
  as Mihon's `LibraryContent` does. Selection, an empty grid and a failed load keep it.

## Proof

- `library-category-swiped.png`: a fling moved Default to `up to date`; the title counts 9.
- `source-listing-swiped.png`: a fling moved Weeb Central from Popular to Latest, with the new feed.

## Tried and reverted

`collectionView.panGestureRecognizer.require(toFail:)` stopped the grid from scrolling vertically,
so it is not in the code.

## Open

A synthetic drag from the device tooling cannot scroll these grids, so vertical scrolling after the
change is checked by reading only.

## Round two

- `browse-tabs-swiped-left.png` and `browse-tabs-swiped-right.png`: the Browse root tabs move
  Sources ⇄ Extensions with a flick, like Mihon's Sources/Feed/Extensions/Migrate row.
- `library-swiped-during-selection.png`: with one title selected, a flick still turns the category
  page and the tab row stays. Mihon's pager is live during selection, so the `!isSelecting` guard
  is gone from the library pan.
- `display-sheet-tabs-section.png`: the Display sheet scrolls to TABS, which holds
  "Show category tabs" and "Show number of items", the same switches Mihon has. An earlier note
  said the sheet did not scroll; that was a coarse synthetic drag, not a defect.

## Round three, More tab build

- `library-swipe-binge.png`: a flick on the grid moved "up to date" to "binge · 48"; all four
  category tabs stay visible.
- `browse-swipe-feed.png`: a flick moved Sources to Feed; the row Sources, Feed, Extensions · 31,
  Migrate stays visible and the top actions follow the page (+, sort order).
- The only control that hides a row is Display, TABS, "Show category tabs", the same switch Mihon
  and Komikku carry in `LibrarySettingsDialog`.
