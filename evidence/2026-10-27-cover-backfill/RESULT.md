# Library cover backfill, 27 Oct 2026

## The report

Many library entries showed no cover.

## The cause

A restored or imported library carries a `thumbnailURL` per entry but no cover file in
`Library/Caches/Youshiki/Covers`. Two paths skipped the fetch:

- The tile fetch failed once and left the placeholder, with no retry.
- The enrichment pass only runs for entries without metadata (`metadata.enriched`), so an entry
  with a URL and no file never fetched anything.

Measured on the owner iPhone 15: `Library/Caches/Youshiki/Covers` held **0** `.img` files while the
library showed 24 entries.

## The fix

- `YKImageLoader.hasCachedFile(sourceID:url:kind:)` reads the disk cache.
- `YKLibraryViewController.startCoverBackfill()` runs after each snapshot: it walks the displayed
  ids in order, skips a custom cover, skips a cached file, fetches the rest through the same
  `YKImageLoader.image` path the tile uses, and reconfigures that one tile. It cancels on a reload
  and remembers a failure for the session, so a dead URL is not retried on every appear.

## Measured

| Device | Cover files before | Cover files after | Method |
|---|---|---|---|
| iPhone 15, UDID `00008120-001229E11AC2601E` | 0 | 402 | `devicectl info files`, count of `Youshiki/Covers/*.img` |
| iPhone 11, UDID `00008030-001524113E51402E` | 1281 after the run | 1281 | same count, library screenshot |

`01-library-covers-after-backfill.png` shows the `ech` tab with a cover on every visible tile.

## Open

- The backfill fetches the current tab only. A tab switch restarts it for that tab.
- No cap on the number of fetches per launch beyond the tab size; they run one at a time.

## Build numbers

- Both phones run `1.0 (5)`.
- `build/export/Youshiki.ipa` reports `CFBundleVersion` 6, because `ExportOptions.plist` sets
  `manageAppVersionAndBuildNumber`, so Xcode assigns the next free upload number at export time.
  Source stays at 5.
