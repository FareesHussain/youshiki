# Library pager detail: tap slide, per-category scroll, the scroll regressions

Date 2026-10-28. iPhone 11 (iOS 26.2).

Mihon's `LibraryPager` keeps one `LazyGridState` per category, so a category keeps its own scroll
position, and a tab tap runs `pagerState.animateScrollToPage`. The app had neither, and its new
category pan also took the vertical drag away from the grid.

## What changed

- A tab tap on the next or previous tab runs the same snapshot slide as a swipe. A jump of two or
  more tabs switches at once.
- `selectCategory` saves the outgoing offset in `categoryScrollOffsets` and restores the incoming
  one, clamped to the content, the way Mihon keeps one offset per page.
- `YKHorizontalPanGestureRecognizer` fails on a vertical drag. Before it, the category pan swallowed
  the grid drag, so the library could not scroll at all. Browse uses the same recognizer.

## Proof on the phone

- `youshiki-binge-scrolled-ios.png`: `binge` scrolled to Hero, Kagurabachi, Kaiju No. 8.
- `youshiki-binge-scroll-restored-ios.png`: `binge` → `catch up` → `binge` returns to the same offset.
- `youshiki-tabs-off-title-category-ios.png`: with Show category tabs off the title reads `binge 47`
  and the row is gone, which is Mihon's `LibraryTab` title rule.
- `youshiki-tabs-on-restored-ios.png`: the setting is back on, so the owner's app is unchanged.
- `youshiki-browse-scroll-ios.png`: the Browse source list still scrolls to its end.

## Open

- A jump of two or more tabs switches without the slide. Mihon animates through the pages.
