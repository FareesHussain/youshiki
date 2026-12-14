# Sources screen and source search against Mihon, 28 Oct 2026

## Mihon

The source search result list shows, per entry: a content thumbnail, the source name, the language
under it, and a trailing arrow. A tap opens the source. `mihon-source-search-android.png`.

## Youshiki, changed in this build

The Sources screen (`YKSourcesFilterViewController`) used a row tap to enable or disable a source.
Mihon uses a row tap to open the source, so:

- a tap on the row body now pushes `YKSourceSearchViewController` for that source;
- the circle at the trailing edge is its own button (44 x 44 pt) that enables or disables the
  source, with the label `<name>, Hide source` or `<name>, Show source`;
- the row label keeps `Opens the source` as its accessibility hint.

## Device proof, iPhone 11

| Action | Result |
|---|---|
| Tap the `Coomer` row body | opens `Coomer` with Popular / Latest |
| Tap the circle at the trailing edge | `Coomer` changes to Off |
| Tap the circle again | back to On; the source list is left unchanged |

`youshiki-sources-list-ios.png` is the list with the circles.

## Covers in the list

The source rows now carry a 40 pt thumbnail. The list reuses the newest cover the library already
holds for that source, so it costs no network call. `youshiki-sources-list-covers-ios.png` shows
`Kiutaku`, `Mitaku` and `NHentai` with real covers; a source with no library entry keeps the
placeholder icon.

## The per-source latest fetch, restored after the engine lane fix

With the two-worker lane and the call deadline in place, the fetch returns. Device trace:

```
814847194 start latest
814847195 done latest bytes=4915
814847416 failed latest Engine.latest did not answer within 6 s.
```

- `3Hentai` now shows a fetched cover with no library entry.
- A source that does not answer inside the row budget is marked empty and never retried, so the list
  keeps its placeholders instead of waiting.
- The app stays responsive during the wait: the list scrolls and rows open.

`youshiki-sources-list-fetched-cover-ios.png` is the current list.

## The earlier attempt

A fetch of each source's latest page was added, cached per source and limited to three at a time.
The DEBUG engine trace showed `start latest` for 3Hentai and Coomer with **no** `done`, `failed` or
`cancelled` line, and no cover ever arrived. Those calls sit in the serial engine queue, so the next
engine call waits behind them.

`yk.engine.trace` now writes `failed <method> <message>` too, so the next attempt has a reason.

The fetch was removed. A row keeps the newest library cover for its source, and a source with no
library entry keeps the placeholder icon. The remaining work needs a deadline inside the engine
before any per-row network call is safe.

## Still open

Mihon fetches the source's latest entry so **every** row shows a thumbnail.
