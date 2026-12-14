# Gallery: pages continue into the neighbours

Date 2026-10-28. iPhone 11.

## The complaint

Gallery mode stopped at the chapter end, drew a "Next chapter" card between chapters, and put the
first and last row under a bar when the chrome was visible.

## The change

- `YKReaderFeed.Input.continuousChapters` replaces `singleChapter`. When set, the loaded
  neighbours' pages join the list and no gap marker is inserted, so the grid has no chapter card.
- `YKReaderViewController` passes `settings.mode == .gallery` and loads both neighbours.
- The strip asks for a neighbour when the grid is within a screen of an end
  (`viewerNeedsChapter(forward:)`), so a fresh chapter still fills in when the preload is late.
- A running preload is no longer cancelled, and each loaded list rebuilds the grid immediately.
- `YKReaderChromeView.reservedInsets` gives the visible bars' height. The grid takes it as a top
  and bottom `contentInset`, so a bar never covers the first or last row.
- In gallery the chapter arrows scroll the grid to that chapter's first page instead of reloading.

## Proof

- `before-next-chapter-card.png`: the "Next chapter — Chapter 160" card in the grid.
- `after-no-card.png`: the same book with no card. The grid starts below the bar area.
- `grid-scrolls.png`: the grid scrolled to page 7 of 16.
- `tests/ReaderBehaviorCheck.swift` now expects four items for a three-chapter gallery input:
  the earlier chapter, the open chapter twice, the next chapter, and no transition.

## Open

- The neighbour page-list call can take longer than the engine's 25 s deadline on Weeb Central, so
  on that source the next chapter fills in only after a retry. Check again on a faster source.
- Two hangs appeared while building this and are fixed: a nested `layoutIfNeeded` inside a layout
  pass, and an inset change that reported itself as a user scroll.
