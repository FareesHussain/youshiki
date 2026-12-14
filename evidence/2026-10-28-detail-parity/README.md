# Manga detail: the Mihon shape

Date 2026-10-28. iPhone 11 (iOS 26.2) against Mihon Stable v0.21.3 on the Pixel 10.

Mihon's detail screen: back, download, filter and overflow in the bar. Cover, title, a person with
the credits, a clock with the status and the source. Four actions: library, next update, tracking,
WebView. Three description lines and a chevron. Outlined genres. `1178 chapters`. Rows of unread dot,
`Chapter 1178`, `27/03/2026 · Unknown`, and a filled check when downloaded. A compact `Resume` pill
at the bottom right.

## What changed

- `✓✓` left the meta line. A person glyph and a clock glyph sit before the credits and the meta, the
  way Mihon draws them.
- The source URL row and its Global search row are gone. Mihon has neither on this screen.
- The full-width start button is gone. `resumePill` floats at the bottom right, reads `Resume` for a
  started chapter and `Start reading` for an unread title. It hides when nothing is unread.
- The description folds with a chevron instead of the word `More`.
- Chapter dates read `15/10/2025` from a `ddMMyyyy` template, not `15 Oct 2025`.
- A downloaded chapter check uses the theme ink, the way Mihon fills it.

## Kept on purpose

Two rows are not in Mihon and stay, because they hold owner data and the earlier Tachimanga request
asked for them: the `Add notes` row and the reading-time bar under the meta line.
The top bar keeps the manga title, because the house rule says a pushed screen shows a title.

## Proof on the phone

- `youshiki-detail-before-ios.png`: the double check, the URL and Global search rows, the full-width
  button, `27 Jun 2026`.
- `youshiki-detail-after-ios.png`: person and clock glyphs, no URL or search row, chevron, `15/10/2025`,
  the floating `Start reading` pill, and a theme-ink check on a downloaded chapter.
- `mihon-detail-android.png`: the reference.

## Chapter header, second pass

Mihon's chapter header is `1178 chapters` alone. Download and the funnel live in the top bar, so the
copy in the header row was a duplicate. The genre chips are 48 dp tall with a 1 dp outline and a 15 pt
label. The Resume pill is about 56 dp high with a 17 pt label.

- The header row lost the download and filter buttons, and the header callbacks with them.
- `YKGenrePill` is 48 pt tall with an 18 pt side pad, a 15 pt label and the theme ink.
- The floating pill takes 16 pt vertical padding and a 17 pt label.
- `youshiki-detail-chapter-header-ios.png` shows the result. `mihon-detail-chapter-header-android.png`
  is the same region in Mihon.

## Open

- The app keeps a chapter search button in the header, which Mihon does not have. It is an extra. Mihon
  also puts its description chevron over the faded last line; the app puts it under the text.
