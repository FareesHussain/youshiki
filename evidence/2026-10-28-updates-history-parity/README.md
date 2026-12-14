# Updates and History: the last two Mihon tabs

Date 2026-10-28. iPhone 11 (iOS 26.2) against Mihon Stable v0.21.2 on the Pixel 10.

## Updates
Mihon has the title, three header actions (filter, calendar, refresh), the italic
"Library last updated: N hours ago" line, day sections and rows of cover, title,
`* Chapter n` and a trailing check or download control.

Youshiki already had all of that. Four differences, all closed:

- Youshiki printed an extra `Skipped: 219` line under the header. Mihon prints none.
  Removed from `YKUpdatesViewController`.
- The update line was not italic. `YKUpdateStatusHeader.isTitleItalic` now sets it.
- The row marked an unread chapter with `•` and put the scanlator first.
  Mihon uses `*` and shows no scanlator. Both changed.
- A downloaded row used `checkmark.circle.fill`. Mihon uses a bare check.
  `youshiki-updates-ios.png` shows `* Chapter 212`, `* Chapter 123` and bare checks.

## History
Mihon has the title, search and clear actions, day sections, and rows of cover,
title, `Ch. 2 - 23:56`, a heart and a trash button.

Youshiki had the same structure but the subtitle reads `Chapter 2 · page 3 · 23:56`.
`YKHistoryFormat.subtitle` now returns Mihon's shape: `Ch. 2 - 23:56`, no page and
no chapter name.
`youshiki-history-ios.png` shows `Ch. 1 - 02:33` and `Ch. 1177 - 00:30`.

- The History clear action was a trash can. Mihon uses a list with a minus, so it is
  now `text.badge.minus`. `youshiki-history-ios.png` shows the new icon.

## Open
- None on these two tabs.

## Note
- A source can store chapter number 0. History then reads `Ch. 0`, which is the
  stored value and not a format error.
