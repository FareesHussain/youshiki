# AllPornComic 1.6.58 and the missing manga url, 28 Oct 2026

APK: `en.allporncomic.apk`, copied from the iPhone container.

## First run: a real defect

```
kotlin.UninitializedPropertyAccessException: lateinit property url has not been initialized
  at eu.kanade.tachiyomi.source.model.SMangaImpl.getUrl
  at dev.youshiki.compat.CompatHarness.runFixture
```

The Madara multisrc details parse builds a fresh `SManga` and never sets `url`. `SManga.url` is a
Kotlin `lateinit`, so reading it throws. `Engine.details` reads it for the response, so the app
fails the same way. Mihon keeps the entry url for this case.

## Fix

`engine/src/main/java/app/youshiki/Engine.java`: `keepUrl(SManga, requestUrl)` sets the request url
when the returned manga has none. It is called in `details` and `chapters`. The harness got the same
call, because it mirrors the app.

## Second run

| Step | Result |
|---|---|
| Signature | v1 and v2, Keiyoushi signer |
| Search | 24 results |
| Details | title, author, artist, status 1, genres parsed |
| Chapters | 1 |
| Pages | 7 |
| Page image | HTTP 200, 183300 bytes, sha256 `9d92f68648571a57829ce4c4eeb88248e5057c0be8e1687d57dda2bbd44dc2bf` |

## Extension matrix

| Extension | Version | Where | Flow |
|---|---|---|---|
| Weeb Central | 1.6 | iPhone 11 | search to page |
| MangaDex | 1.6.0 | iPhone 11 | catalogue, details, chapter, page |
| Kavita | 1.4.13 | iPhone 11 + mock | search to page |
| Webtoons | 1.6.2 | desktop JVM | search to page |
| AllPornComic | 1.6.58 | desktop JVM | search to page |
| Mitaku | 1.6 | desktop JVM | search and details; the first results are video entries with no page list. This is source behaviour, not an engine fault. |
| Ososedki | 1.6 | desktop JVM | search to page, 48 pages |
| 8Muses | 1.6 | desktop JVM | search works; details return no title and no chapters, so the run stops there |
| Kemono | 1.6 | desktop JVM | search, details and 49 chapters; the page image host times out |
| Coomer | 1.6 | desktop JVM | search, details and the page list; the page image host times out |
