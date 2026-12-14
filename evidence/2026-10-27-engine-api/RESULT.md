# Engine API gate, 27 Oct 2026

Host checks on `Java/YoushikiEngine.jar` (built 27 Oct 17:11).

## Module gate

```
./scripts/compat-check-modules.sh Java/YoushikiEngine.jar
[gate] jar=Java/YoushikiEngine.jar classes=17170
[gate] PASS: no forbidden runtime module references
```

## Extension API surface

`javap -protected eu.kanade.tachiyomi.source.online.HttpSource`, full output in
`httpsource-api.txt`:

| Kind | Methods |
|---|---|
| 1.6 entry points (public) | `fetchPopularManga`, `fetchSearchManga`, `fetchLatestUpdates`, `fetchMangaDetails`, `fetchChapterList`, `fetchPageList` |
| 1.4 override points (protected) | `popularMangaRequest/Parse`, `searchMangaRequest/Parse`, `latestUpdatesRequest/Parse`, `mangaDetailsParse`, `chapterListRequest/Parse`, `pageListRequest/Parse`, `imageUrlRequest/Parse` |

`mangaDetailsRequest` is public, as in the pinned source.

## What it does not prove

- A 1.4 APK on the device. That needs the archived Kavita, Komga, Lanraragi or Tachidesk APK and a
  local server for its settings.
