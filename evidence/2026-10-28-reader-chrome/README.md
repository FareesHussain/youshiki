# Reader chrome: the Mihon bar

Date 2026-10-28. iPhone 11 (iOS 26.2) against Mihon Stable v0.21.3 on the Pixel 10.

Mihon's reader chrome has two parts. The top bar is a back arrow, the manga title with the chapter
beneath it, a bookmark and an overflow. The bottom bar is one row of previous chapter, the page total,
a seekbar, the page, the next chapter, then a second row of four reader actions.

The app already had the top bar in that shape. The bottom bar put `1 / 17` in the action row instead
of the two page numbers around the seekbar.

## What changed

- `YKReaderChromeView` adds `totalPagesLabel` and `currentPageLabel`.
- The classic seek row is `leftChapterButton, totalPagesLabel, slider, currentPageLabel, rightChapterButton`.
- The action row holds the four buttons: page layout, rotation, crop, settings. The counter left it.

## Proof on the phone

- `youshiki-reader-chrome-paged-ios.png`: `<  17  ─────────  ●1  >` over the page, then the four
  icons. The top bar reads `Baki The Grappler` over `# 371`.
- `mihon-reader-chrome-android.png`: Mihon's `‹ |4|  ●────  13 |›` row and its four icons.
- The check used the All series scope, so the global mode went to Right to left for the capture.
  `youshiki-reader-mode-restored-ios.png` shows Gallery back in place.

## Open

- Mihon draws a tick dot for every page on the seekbar track. The app draws a plain track.
- Mihon's fourth icon is "keep the screen on". The app uses a rotation button there.
