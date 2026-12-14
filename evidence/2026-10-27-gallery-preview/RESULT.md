# Gallery mode is a grid, a tap opens a fullscreen preview, 27 Oct 2026

Device: iPhone 11, UDID `00008030-001524113E51402E`. Entry: Library → category gallery →
Byoru - Cinderella Crystal Wave (NIKKE) - Mitaku → Continue reading, reading mode Gallery,
20 pages.

## What the user asked for

1. Gallery mode shows no next chapter and no progress bar with next and previous chapter controls.
2. A tap on a gallery image opens it in a non-gallery reading mode: fullscreen, with a progress bar,
   and swipes to change the image, like the Photos viewer.

## Result

| Check | Result |
|---|---|
| Grid holds only the open chapter | Scrolled to the end: page 20 is the last cell, no next chapter |
| No page seek and no chapter arrows | Screenshot `02`: the bar holds back, title, bookmark and more only |
| Tap opens the page under the finger | Taps opened the preview at page 11 and page 19 |
| Swipe changes the image | 11 → 12, 19 → 20 |
| Last page stops | Three forward swipes stay at `Page 20 / 20` |
| Counter and progress bar | `Page 13 / 20` with the fill bar at 13/20 |
| Tap hides and shows the bars | Screenshot `04` is the same page without bars |
| Drag down closes | A drag from y 300 to 700 returned to the grid |
| Close button | Top left, 44 × 44, label "Close" |

Screenshots: `01` grid, `02` grid with the top bar, `03` and `05` preview, `04` preview without bars.

## Code

- `YKReaderFeed.Input.singleChapter`: gallery builds items from the open chapter only.
- `YKReaderViewController`: gallery skips the adjacent chapter preload and calls
  `setPageControlsHidden(true)`.
- `YKReaderChromeView.setPageControlsHidden`: hides the bottom bar.
- `YKReaderStripView`: a grid tap finds the cell under the point and asks for the preview.
- `YKGalleryPreviewController`: fullscreen pager with a counter, a progress bar, tap to toggle the
  bars, drag down to close, and `accessibilityPerformEscape`.

## Known limit

The gallery counter names the page at the top row of the masonry. Rows pack by height, so at the
end of a 20 page chapter the top row can still start at page 10.
