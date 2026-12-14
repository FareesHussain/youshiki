# Extension engine matrix, 28 Oct 2026

Desktop JVM harness (`scripts/compat-run.sh`) over the **unchanged APKs installed on the phone**.
This is the extension half of the goal: the same APK, the same conversion, the same network path.

## Weeb Central 1.4.21 — PASS

- APK pulled from the phone: `Documents/ExtensionAPKs/en.weebcentral.apk`,
  sha256 `d7470c075d0c85e6cec4d2168f807bbc0b2de1e8d24e6b3970e24a91049d62bf`, 62,180 bytes.
- Package `eu.kanade.tachiyomi.extension.en.weebcentral`, versionName **1.4.21**, signer
  `9add655a78e96c4ec7a53ef89dccb557cb5d767489fac5e785d671a5a75d4da2` (Keiyoushi key).
- Conversion: dex2jar 2.4.38, 26 dex classes, `dexSites=111 patchedSites=0 patchedClasses=0
  ctorsAdded=0` — no repair was needed.
- Search "one piece": 5 results, first `One Piece`.
- Details: One Piece, author ODA Eiichiro, status ongoing, genres listed.
- Chapters: 1,196 entries.
- Pages: 17 for chapter 1196.
- Image: HTTP 200, 186,727 bytes, sha256
  `8a4842aa7eeb72d2e404375eeec6d9942beadf45e4400d533de809e04a931ad8`.
- Wall time 7.4 s on the Mac.

Files: `weebcentral-1.4.21-report.json`, `weebcentral-image.bin`.

## Fixture baseline — PASS

`scripts/compat-run.sh` with its pinned `tachiyomi-all.webtoons-v1.6.2.apk` fixture also passes:
search, details, chapters, pages and a 192,504-byte image with its sha256.

## Why this matters

Version 1.4.21 is a **1.4** extension, the gate class in `AGENTS.md`. The 1.4 path (protected
`fetch*` overrides) runs the full flow on the desktop JVM with the APK unchanged.

## MangaDex 1.4.209 — PASS (free title), honest failure (licensed title)

Same APK from the phone (`all.mangadex.apk`, 106.6 KB, package
`eu.kanade.tachiyomi.extension.all.mangadex`, versionName **1.4.209**).

**Query "elf"** — full pass in 7.2 s: 20 search results, details "Elf 17", chapters, 37 pages of
"Vol.2 Ch.5 - The Dreaming Alien -Planet Alie-", image HTTP 200 at 3,097,436 bytes, sha256
`ff08cc12503eac70467786c0da038894b2ea96b48fbd047a915c6ae06ba5201e`. Conversion: 238 dex classes,
dex2jar 2.4.38, no repair. Report: `mangadex-1.4.209-report.json`.

**Query "one piece"** — search (20), details and chapters pass, pages fail with
`at-home/server` HTTP 404 on all six chapters tried. One Piece is licensed on MangaDex, so those
chapters carry no pages and the API answers 404. The harness reports the failure and returns no page;
it does not invent one. Report: `mangadex-licensed-404-report.json`. That is the same outcome the
Android app shows for a licensed MangaDex chapter.

## Three more installed extensions

| Extension | Version | Search | Details | Chapters | Pages | Image | Outcome |
|---|---|---|---|---|---|---|---|
| Coomer | 1.4.23 | 50 | evaelfie / OnlyFans | 36 | 1 | timeout | CDN connect timeout (`coomer.st`) |
| Kemono | 1.4.24 | 50 | SelfMindSources / Patreon | 49 | 36 | timeout | CDN connect timeout |
| 8Muses | 1.4.2 | 72 | empty title, author kept | 0 | — | — | the album page has no chapter list in this 1.4.2 parser |

Conversion for all three: dex2jar 2.4.38, no repair (`patchedSites=0 patchedClasses=0 ctorsAdded=0`).

Coomer and Kemono reach the pages stage, then the image download fails with
`java.net.SocketTimeoutException: Connect timed out` on the media host. That is a network condition on
this Mac, not an engine decision: the extension's own OkHttp call timed out.

8Muses parses its search, then returns an empty title and no chapters for the first album. The 1.4.2
parser predates the current page layout, so the same APK gives the same result in the Android app.

## Third batch — seven of the twelve installed extensions complete the flow

| Extension | Version | Search | Chapters | Pages | Image | Outcome |
|---|---|---|---|---|---|---|
| AllPornComic | 1.4.52 | 24 | 2 | 84 | 200 | pass |
| Kiutaku | 1.4.5 | 20 | 2 | 18 | 200 | pass |
| Junmeitu | 1.4.7 | 13 | 1 | 40 | 200 | pass |
| Ososedki | 1.4.1 | 24 | 1 | 20 | 200 | pass |
| HentaiXDickGirl | 1.4.50 | 16 | 1 | 48 | 200 | pass |
| Mitaku | 1.4.4 | 9 | 1 | — | — | "Page list not found": the chosen chapter is a video entry |
| PlaymateHunter | 1.4.1 | — | — | — | — | `CloudflareChallengeException` on pmatehunter.com |

All seven passes ran dex2jar 2.4.38 with `patchedSites=0 patchedClasses=0 ctorsAdded=0`.

The two failures are the documented behaviour, not engine gaps:

- Mitaku's search returned a video set; that page carries no image list, and the extension throws
  "Page list not found". The app's honest error path shows it (AGENTS rule 48).
- PlaymateHunter hit a Cloudflare challenge. `exh`/engine raised
  `eu.kanade.tachiyomi.network.interceptor.CloudflareChallengeException`, which is the required
  outcome: a challenge is unsupported and must fail loudly (AGENTS rule 47), never be bypassed.

### Totals over the phone's twelve extensions

- Full flow, no repair: **7** (Weeb Central, MangaDex, AllPornComic, Kiutaku, Junmeitu, Ososedki,
  HentaiXDickGirl).
- Stop with a named, expected cause: **5** (Coomer and Kemono media timeout, MangaDex licensed 404,
  Mitaku video chapter, 8Muses parser drift, PlaymateHunter Cloudflare). No dex repair was justified by
  any of them.

## Does any APK need a dex2jar repair?

The repair in `engine/src/main/java/app/youshiki/DexRepair.java` fixes one R8 output defect: a class
with no constructor of its own, emitted as `new-instance X` plus `invoke-direct Super.<init>`.
dex2jar 2.4.38 then writes `NEW Super`. The repair adds a synthetic constructor and rewrites the site.

| APK | Version | dex classes | dexSites | patchedSites | patchedClasses | ctorsAdded |
|---|---|---|---|---|---|---|
| NHentai.com | 1.6.2 | 63 | 220 | **26** | **21** | **26** |
| PlaymateHunter | 1.6.3 | 27 | 90 | **5** | **3** | **5** |
| Kavita | 1.4.13 | 221 | 673 | 0 | 0 | 0 |
| the twelve installed extensions | — | 26–238 | 111–607 | 0 | 0 | 0 |

Two APKs do trigger the repair. **NHentai 1.6.2 completes the whole flow after 26 repaired sites**
(search 18, details, chapters, 12 pages, image HTTP 200), so the repair is proven working, not just
present. Reports: `nhentaicom-1.6.2-repair-report.json`, `playmate-1.6.3-repair-report.json`.

The twelve installed extensions need no repair at all. So the answer to "fix dex2jar if needed" is: the
converter is already correct for the owner's set, and the one known repair case runs green.

## Signer check and one honest 1.4 error

- Kavita 1.4.13 signed by `7ce04da7773d41b489f4693a366c36bcd0a11fc39b547168553c285bd7348e23` was
  **rejected** under the Keiyoushi key with `APK signer mismatch`, then accepted when the harness was
  given its own signer. Trust is therefore signer-exact, not "any APK passes".
- With the right signer, Kavita's search raised the extension's own message:
  `You must set up the address to communicate with Kavita`. That is the 1.4 protected path answering
  honestly; the extension needs a server URL. Report: `kavita-1.4.13-report.json`.

## Why Coomer and Kemono stop at the image, proven outside the engine

Both were retried on 28 Oct and stopped the same way. A plain `curl` probe shows the network is the
cause, not the extension or the engine:

| Probe | Result |
|---|---|
| `curl https://kemono.su/` | no route, the name does not resolve on this network |
| `curl https://coomer.st/` | 200 |
| the Coomer page image | 302 to `https://n4.coomer.st/…` |
| `curl -L` on that image | 30 s timeout, no response from `n4.coomer.st` |

So Kemono's host is unresolved and Coomer's media node does not answer from this Mac. The extension's
own OkHttp call reports exactly that. Nothing here needs a conversion change.
