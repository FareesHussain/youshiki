# Engine flow on the device, 27 Oct 2026

Device: iPhone 11, UDID `00008030-001524113E51402E`. Build `1.0 (5)`, Debug.

Source: Weeb Central, installed from Keiyoushi and trusted. The APK is unchanged; the class files
come from the on-device DEX conversion and run in the embedded JVM.

## The flow

| Step | What ran | Evidence |
|---|---|---|
| Browse -> Sources -> Weeb Central | the source list from the loaded extension | `01-source-waiting.png` |
| Popular loads | `fetchPopularManga` over TLS, HTML parse, covers fetched | `02-popular-list.png` |
| One Piece detail | `fetchMangaDetails` and the chapter list: author, status, views, genres, 1196 chapters | `03-detail-1196-chapters.png` |
| Start reading | `fetchPageList` and the page images through the extension's OkHttp client | `04-reader-page-16-of-17.png`, `05-reader-chrome-1180.png` |

The reader opened chapter 1180, page 13-16 of 17, in the continuous mode, with real page images.

## Side effect

Chapter 1180 of One Piece is marked read in the phone's reading store, because the flow read it.

## What it does not prove

- Three APKs (Gate 3) and a 1.4 fixture. Only one 1.6 extension ran here.
- The iPad.
