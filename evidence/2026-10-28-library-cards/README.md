# Library card: the Mihon shape

Date 2026-10-28. iPhone 11 (iOS 26.2) against Mihon Stable v0.21.3 on the Pixel 10.

Mihon's compact card: a dark translucent strip at the top left with the unread count, a divider, and
the downloaded count. The title sits on the cover over a gradient. A white play disc sits in the
middle when the title has a chapter to resume.

The app already had every part: the unread and downloaded counters, the gradient title in the
compact mode, the play disc, the language and local chips, and the selection check.

## What changed

- The strip reads unread then downloaded, Mihon's order. It was downloaded then unread.
- A hairline divides the two counts.
- The strip is the background ink at two thirds with the theme ink on it. It was a white chip with
  dark digits, which read as a highlight instead of a chip.

## Proof on the phone

- `youshiki-cards-unread-and-downloaded-ios.png`: `371`, `147`, `328`, and `161 | 3` for a title with
  both counts.
- `youshiki-cards-owner-setting-restored-ios.png`: the owner keeps Unread chapters off, so the chips
  are gone again and the app looks as it did.
- `mihon-card-closeup-android.png`: Mihon's `68 \ 53` strip.

## Open

- Mihon draws the divider as a diagonal. The app draws a vertical hairline.
- Mihon's downloaded count reads higher for the same titles, because the restored download records
  do not line up with the current chapter IDs. That is owner data, not layout.
