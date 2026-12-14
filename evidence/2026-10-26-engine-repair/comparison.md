# Changed screens vs Mihon 0.21.3 and Tachimanga — 26 Oct 2026

References read: `evidence/2026-10-26-screen-parity/mihon-05-extensions.md` (RMX3081,
Mihon 0.21.3, its element and gesture tables) and `mihon-02-updates.md`; Tachimanga
captures in `evidence/2026-10-26-tachimanga-parity/`. Youshiki screenshots are in this
directory (`agent-device-extension-menu.png`, `agent-device-trust-sheet.png`,
`agent-device-mangadex-row.png`, `agent-device-update-relative.png`).

## Extensions

- Browse tab with `Sources`, `Extensions` and `Migrate`: matches Mihon's title + three
  text tabs.
- Search field filters in place. Mihon's overflow has `Filter` and `Extension stores`;
  Youshiki has those plus `Install from file`. Mihon installs a local file outside this
  overflow; Youshiki needs the local path for files the owner supplies, and Tachimanga
  offers file import. This is an addition, not a replacement.
- Rows show name, repo (`Keiyoushi`), language · version, the warning chip (`18+`,
  `Mixed`), `Trusted`, a settings glyph and a chevron. Mihon's row table shows the same
  fields plus an `Update` action when one exists; Youshiki shows the update row when the
  store has one.
- The local import row stays as the store-unreadable fallback, so neither path is lost.

## Trust sheet

Mihon asks for an explicit package and signer decision. Youshiki's sheet adds the exact
APK SHA-256, the signer SHA-256, the content warning and the replace/update sentence, and
uses the house sheet with an `Update` / `Cancel` footer. Device: the `Update` button
accepted the tap on the tall sheet after the document picker, and the extension became
Trusted 1.6.0.

## Updates

- Mihon: `Library last updated: 58 minutes ago` then `Just now` after `Update library`.
  Youshiki: the header now reads `1 second ago` and `now` at the moment of finish
  (`RelativeDateTimeFormatter.dateTimeStyle = .named`); the earlier `in 0 seconds` is
  gone.
- Mihon starts the update from the top-bar icon and from pull-to-refresh. Youshiki keeps
  the top-bar action and the empty-state `Refresh` and has **no** pull-to-refresh by house
  rule 7. The refresh now runs on the device: `Skipped: 216 · Failed: 3`, then
  `Skipped: 217 · Failed: 3`.
- Skipped entries are the restored `stub#…` sources; installing the 12 missing extensions
  is the remaining data step, not a UI difference.

## Remaining

No other difference on the changed screens. The 12 missing source extensions and the
recorded Sync / Premium / iCloud limits stay open.
