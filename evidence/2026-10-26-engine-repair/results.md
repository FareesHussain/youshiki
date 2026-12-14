# Engine repair — MangaDex 1.6.0 and trust sheet, 26 Oct 2026

Device: iPhone 11, UDID `00008030-001524113E51402E`, iOS 27.0.1.
Host: macOS arm64, OpenJDK 17.
App build: Debug, `app.farees.youshiki`, 26 Oct 2026, BUILD SUCCEEDED, installed on the iPhone 11.

## Root cause

MangaDex 1.6.0 failed at `keiyoushi.source.Generated.createSources`:

```
java.lang.VerifyError: Bad <init> method call
Location: x.<init>(ILjava/lang/String;)V @19: invokespecial
Reason: Type 'java/lang/Object' is not assignable to 'x'
```

The converted class `x` extends `u`, but dex2jar 2.4.38 emitted
`invokespecial java/lang/Object.<init>` for the super constructor call inside `x.<init>`.
The JVM allows only the direct superclass constructor there. `u` had no no-arg
constructor in the converted JAR either.

The second failure after that fix was `ClassNotFoundException:
kotlinx.serialization.internal.EnumsKt`. The engine build's closure kept only
`eu/kanade/tachiyomi/`, `okhttp3/` and `org/brotli/` whole, so the kotlinx-serialization
entry point that only extension code uses was pruned.

## Fixes

1. `engine/src/main/java/app/youshiki/DexRepair.java` — second repair pass. For a class
   whose super is not `java/lang/Object`, a constructor call with owner
   `java/lang/Object`, name `<init>` and receiver `aload 0` is rewritten to the direct
   superclass. A no-arg constructor is added to the superclass when it has none.
2. `scripts/compat-build-engine.sh` — closure prefixes add `kotlin/`, `kotlinx/`,
   `okio/`, `org/jsoup/`, `rx/`, `injekt/`.
3. `engine/compat/src/dev/youshiki/compat/CompatHarness.java` — a dotted
   `tachiyomi.extension.factory` value is resolved against the APK package; the run
   scans the search results for the first manga with chapters instead of failing on the
   first licensed title with empty pages.
4. `scripts/compat-run.sh` — compiles the same engine source set as the build script.
5. Local APK import — the trust sheet is presented after the document picker leaves the
   screen (`documentPicker` dismissal completion). `YKSheetController.present` defers
   when the current top controller is dismissing, so no sheet lands under a leaving
   controller and takes no touches.
6. `Youshiki/Engine/EngineProbe.swift` — `-YoushikiMangaDexCheck`: downloads the pinned
   MangaDex 1.6.0 APK, verifies its SHA-256, installs it with the Keiyoushi signer and
   runs two searches. The installed-source check now names MangaDex.
7. `Youshiki/App.swift` — the DEBUG probe prints its report between
   `YOUSHIKI_PROBE_REPORT_BEGIN` and `YOUSHIKI_PROBE_REPORT_END`, so the device report can
   be read through `devicectl ... process launch --console` without a file copy.

## Inputs

| Item | SHA-256 |
|---|---|
| `Suwayomi-Server-v2.4.2366.jar` (pinned fat jar) | `af9feb20af9d7ebe9e30769e6c6ebc7fc7ab1c447388d42e0280b1da5fe07bfd` |
| `tachiyomi-all.mangadex-v1.6.0.apk` (Keiyoushi) | `12fde77601d48c8b231340694db8446fba5a555ced4109b231c9d2e3000915fb` |
| `Java/YoushikiEngine.jar` (MangaDex build, 26 Oct 2026) | `db69f9c29bb538266d068954de1e084f4933d1a10b77762185486549a730a4cc` |
| `Java/YoushikiEngine.jar` (final, Mitaku repair) | `1ca59726180290ec49b3e028622f87be5763ed10125198fb2534437087d81884` |

The engine JAR has 14,280 classes, 23 MB, and contains
`kotlinx/serialization/internal/EnumsKt`, `kotlinx/coroutines/Dispatchers`,
`okio/Buffer`, `org/jsoup/Jsoup`, `rx/Observable` and `kotlin/collections/CollectionsKt`.
`injekt/Injekt` is not present in the pinned fat jar; no installed extension asks for it.

## Host proof

Command:

```sh
FIXTURE=/tmp/ext/mangadex-1.6.0.apk \
WORK="$PWD/evidence/2026-10-26-engine-repair/work" \
QUERY=yuri \
SUWAYOMI_JAR=/tmp/youshiki-suwayomi.jar \
./scripts/compat-run.sh
```

Result: `ok=true`, 20 search results, details for
"Yuri!!! on Ice - Rinya's Summer Vacation 2019", 1 chapter, 5 pages, and image
HTTP 200 `image/jpeg`, 320,806 bytes, SHA-256
`87b100d534f3e9a280a21066983474ea697be95e80e971b0bbad1caa3266cf18`.
Conversion: 138 dex classes, `dexSites=636 patchedSites=79 patchedClasses=66 ctorsAdded=62`.

Files: `host.log`, `report.json`, `work/image.bin`, `work/report.json`,
`suwayomi-jar-sha256.txt`, `mangadex-apk-sha256.txt`.

## Device proof

Command:

```sh
xcrun devicectl device process launch --console \
  --device 00008030-001524113E51402E --terminate-existing app.farees.youshiki \
  -- -YoushikiProbe -YoushikiMangaDexCheck
```

Report (`console-probe-mangadex.log`):

```
RESULT: 10 passed, 0 failed          (runtime probe)
MANGADEX 1.6.0 DEVICE CHECK
install: eu.kanade.tachiyomi.extension.all.mangadex 1.6.0 in 8877 ms
converted classes: 138
source: MangaDex [eu.kanade.tachiyomi.extension.all.mangadex#0] lang af
search 1: 20 results, 0 broken in 1329 ms
search 2: 20 results, 0 broken in 186 ms
MANGADEX 1.6.0 DEVICE CHECK PASS
```

The earlier installed-source report (`console-probe.log`) has `sources listed: 34`,
Weeb Central PASS (5 + 5, One Piece true), NHentai.to PASS (24 + 24) and MangaDex absent
before the install. The MangaDex row now exists on the phone; the second search is 186 ms
against 1329 ms for the first (warm JVM and HTTP cache).

## Device UI checks — 26 Oct 2026

The iPhone 11 unlocked after the probe run. `agent-device` **does** accept the CoreDevice
UDID `00008030-001524113E51402E` despite the older AGENTS note; snapshots time out on the
extension list, so the flow used screenshots and point coordinates (the viewport is
414 × 896 points).

- `[VERIFIED]` Local APK import, picker path: Extensions overflow → Install from file →
  the document picker opened in the app's Documents (`UIFileSharingEnabled`), the APK
  selected, the trust sheet appeared after the picker left the screen, and its filled
  **Update** button accepted the tap. The MangaDex row is Keiyoushi · All · 1.6.0 ·
  Mixed · **Trusted** afterwards. Screenshots `agent-device-picker.png`,
  `agent-device-trust-sheet.png`, `agent-device-trust-button-tapped.png`,
  `agent-device-mangadex-row.png`.
- `[VERIFIED]` The Extensions overflow now has Filter, **Install from file** and Extension
  stores; the import row remains as the store-unreadable fallback. `agent-device-extension-menu.png`.
- `[VERIFIED]` Updates Refresh runs: the first run reported Skipped: 216 · Failed: 3 and
  the next Skipped: 217 · Failed: 3; the header then read `Library last updated: 1 second
  ago`. `RelativeDateTimeFormatter.dateTimeStyle = .named` replaces the earlier
  `in 0 seconds`. `agent-device-refresh-tap.png`, `agent-device-update-relative.png`.

## Mitaku 1.6.4 and the remaining Keiyoushi sources — 26 Oct 2026

- `[VERIFIED]` Mitaku 1.6.4 failed the same verifier on the phone (`extension factory-load failed`).
  Host: `java.lang.VerifyError: Bad <init> method call` at `keiyoushi/source/Generated.<init>`, calling
  `h.<init>` although `Generated extends o extends h`. `DexRepair` now rewrites any **zero-argument**
  constructor call on `this` whose owner is neither the class nor its direct superclass, and adds the
  direct superclass constructor (`o.<init>` forwards to `h.<init>`). The zero-argument limit keeps a
  nested `new X(..., this)` call untouched (the first version rewrote that call and produced
  `Call to wrong <init> method`). Mitaku host: `dexSites=70 patchedSites=3 patchedClasses=2
  ctorsAdded=3`; source loads, 2 search results, 1 chapter, image 172,369 bytes
  (`mitaku-host3.log`, `work-mitaku3/`).
- `[VERIFIED]` The engine jar rebuilt with that repair: SHA-256
  `1ca59726180290ec49b3e028622f87be5763ed10125198fb2534437087d81884`, 14,280 classes.
- `[VERIFIED]` Installed on the iPhone 11 through the store and the trust sheet: 8Muses 1.6.1,
  Mitaku 1.6.4, Kemono 1.6.1, OSOSEDKI 1.6.0 and Playmate Hunter 1.6.3. The Extensions pill reads
  `Extensions · 15` and every row shows `Trusted` (`agent-device-8muses-installed.png`,
  `agent-device-mitaku-installed2.png`, `agent-device-kemono-installed.png`,
  `agent-device-ososedki.png`, `agent-device-playmate-installed.png`). The Mitaku install proves the
  generalized repair on the device: it failed before the jar rebuild and installed after it.
- `[VERIFIED]` MangaDex 1.6.0 re-run with the final DexRepair: `dexSites=636 patchedSites=79
  patchedClasses=66 ctorsAdded=62`, same details, 1 chapter and image 320,806 bytes SHA `87b100d5…`;
  no regression (`mangadex-final.log`, `work-mangadex-final/`).
- `[OPEN]` The `stub#…` library entries do not reconnect after a source install. The stub keeps the
  stable source id; the installed source's engine id is `package#index`, and the library, chapters,
  history and updates all key by the stored id. Reconnecting needs one designed migration (or a
  source-id mapping at every boundary), not an ad-hoc rewrite. Updates still reports
  `Skipped: 217 · Failed: 3`. Re-running the backup restore now would map the sources at restore time,
  because they are installed.
- `[NOTE]` The store/trust taps opened a few Mitaku source pages during the checks. History has those
  test reads (Byoru, Umeko J, …); the existing library entries and reading records were not overwritten.

## Source reconnect migration — 26 Oct 2026

- `[VERIFIED]` Implemented: `YKSourceReconnect.swift` (library and reading state),
  `YKSourceReconnectDownloads.swift` (download manifests), the launch hook in `App.swift`, and
  `tests/SourceReconnectCheck.swift`. The host check passes (`source-reconnect-check.txt`): every keyed
  collection moves, progress merges on a collision, the target wins ties, and a second run is a no-op.
- `[VERIFIED]` Device run at 23:33 on the iPhone 11 (the launch hook, with the engine's 15-extension
  source list). Library: 220 entries; **112 stub rows across 7 source ids → 43 rows across 2**
  (`3122156392225024195` ×41, `7309872737163460316` ×2). The 69 moved rows include Mitaku 43 and
  OSOSEDKI 1 plus 25 from sources installed earlier. `source-reconnect-counts.txt`.
- `[VERIFIED]` Reading state: Mitaku 117 and OSOSEDKI 140 chapter and progress keys rekeyed; the
  installed sources' stub ids are gone from the state. 17 other stub source ids remain (the owner's
  Mihon history: NHentai, NHentai.xxx, Hentai Cosplay, 3Hentai, PornPics, Collected Curios, Photos18,
  Armageddon, Metart Hunter, Questionable Content, Elite Babes, XAsiat Albums, MyHentaiGallery,
  CosplayTele).
- `[VERIFIED]` Download manifests: 529 files, **19 stub → 3** (Hentai Cosplay ×2, 3Hentai ×1); the 16
  OSOSEDKI manifests now carry `eu.kanade.tachiyomi.extension.all.ososedki#0-…`, the file name matches
  the new id hash, and the title-based `relativePath` still resolves to the existing CBZ.
- `[VERIFIED]` Backup before the pass: `~/Downloads/youshiki-pre-reconnect/` (`library.json` 90 KB,
  `reading.json` 21.5 MB, `downloads.json`, `manifests/`).
- `[OPEN]` The update report shows `0 new · 0 checked`; the 217 skipped are the update strategy
  (complete series, unread chapters), not missing sources.
- `[VERIFIED]` Download jobs rebuilt: `YKDownloadReconcile.rebuild` ran at launch after the reconnect
  and `YKDownloadManager.restoreCompletedJobs` persisted **529 complete jobs** in `downloads.json`
  (all state `complete`, pages = the manifest page counts). Recently Downloaded lists the groups with
  covers and counts: One Piece 84, One-Punch Man 18, Blue Lock 10, Red Blue 7, Slime 3, and
  one-chapter entries. Screenshot `agent-device-jobs-recent.png`; job dump `downloads-after.json`.
  Manifests without a reading-state chapter stay unmatched; none were guessed.
- `[VERIFIED]` `agent-device` drives the app in a foreground session (`open --relaunch --foreground`).
  Earlier coordinate taps missed because the runner was reporting Tachimanga's accessibility session,
  not Youshiki. Refs work on Updates, More, Downloads and Recently Downloaded; the extension list
  falls back to the tree snapshot backend.
- `[VERIFIED]` Extension install failed on device with `NoClassDefFoundError: android/util/LruCache`:
  the engine jar carried only the Android stubs that engine classes use. `CLOSURE_PREFIXES` now
  includes `android/`, so the Suwayomi platform stubs ship with the engine (17,170 classes, 25 MB;
  `compat-check-modules.sh` passes). `ExtensionLoadException` prints the full cause chain.
  Evidence: `agent-device-nhentai-result2.png` before the fix (the cause chain), then
  nHentai.com 1.6.2 and NHentai.xxx 1.6.11 installed and Trusted (`agent-device-nhentai-installed.png`,
  `agent-device-xxx-installed3.png`); the sources appear and the covers load
  (`agent-device-nhentaicom-popular.png`).
- `[VERIFIED]` Extension and source icons: the store `iconURL` was never used. `YKExtensionIcons`
  now caches package icons in `extension-icons.json`; the extension rows, the search rows, the
  Browse source rows and the extension detail header show them. `agent-device-icons-extensions3.png`,
  `agent-device-icons-sources.png`, `agent-device-ext-detail-icon2.png` (3Hentai 1.6.6 header).
- `[VERIFIED]` The 43 library rows reconnected to the Cursed mirror's NHentai 1.4.62; library stub
  rows are 0. The 4 SilentQuill mangas stay a missing source: the installed 1.6.2 build reports a
  different source id and the old 1.4.34 APK is no longer on the releases.

## Open and blocked

- The reconnect migration ran (112 → 43 library stub rows; 16 of 19 download manifests moved) and the
  jobs rebuild lists all 529 downloads. The remaining 43 rows and 17 reading stub sources (NHentai,
  NHentai.xxx, Hentai Cosplay, 3Hentai, …) need their extensions.
- The Tachimanga Sync, Premium and iCloud Drive limits are unchanged.
- The device probe bypasses the app-level trust record: it installs through the engine
  with the explicit Keiyoushi signer. The product store and local import paths still show
  the trust sheet and require the owner's approval.
- For the first host run the work directory was in `/tmp`; the host cleared `/tmp`
  before the artifacts were copied. This rerun writes the work directory under
  `evidence/2026-10-26-engine-repair/` and records the same result.
- Screenshot `browse-after-mangadex.png`: Browse shows `Extensions · 10` after the
  install; the iOS update dialog is gone.

## Extension store gap — nhentai.net, 26 Oct 2026

- The 43 library stub rows are nhentai.net entries (thumbnail hosts `t2.nhentai.net`/`t3.nhentai.net`).
  The Keiyoushi index (`index.pb`, 26 Oct) lists only `all.nhentaicom`, `all.nhentaixxx` and
  `all.nhentaito`; the original `all.nhentai` is absent, and the older index at the first recorded
  commit (2026-08-14) has no entry either. The official Mihon and Tachiyomi store URLs return 404.
- A public mirror carries it: the Cursed store (`yuzono/cursed-manga-repo`, index
  `https://raw.githubusercontent.com/yuzono/cursed-manga-repo/repo/index.pb`, signer fingerprint
  `a5e2027162d4b7294d54fd069af923eee4078cc097765d3a0d84a747d3a8356e`) lists
  `tachiyomi-all.nhentai-v1.4.62.apk` (1.4 library). The index is 5 KB, 6 extensions.
- Installing that APK is the owner's decision (third-party signer). The app's trust sheet shows the
  signer before anything loads. The 1.4 library path exercises the pinned 1.4 extension ABI.

## Extension batch and reconnect — 27 Oct 2026

- `[VERIFIED]` Installed from Keiyoushi through the store UI, each converted by the engine and Trusted:
  hentai3 1.6.6 (3Hentai), cosplaytele 1.6.0, pornpics 1.6.0, collectedcurios 1.6.0, photos18 1.6.0,
  armageddon 1.6.2 (displayed name SilentQuill), metarthunter 1.6.3, questionablecontent 1.6.0,
  elitebabes 1.6.3, xasiatalbums 1.6.0, myhentaigallery 1.6.0, hentaicosplay 1.6.0. `Extensions · 30`
  after the Cursed NHentai (below).
- `[VERIFIED]` The store search matches the extension **name**, not the package id: `en.armageddon` is
  displayed as SilentQuill, so the query "Armageddon" returns nothing.
- `[VERIFIED]` The Cursed mirror store was added through the Add store sheet
  (`https://raw.githubusercontent.com/yuzono/cursed-manga-repo/repo/index.pb`): 6 extensions, signer
  `a5e2027162d4b7294d54fd069af923eee4078cc097765d3a0d84a747d3a8356e` shown before Add. Its
  NHentai 1.4.62 installed after the trust sheet (`agent-device-nhentai-cursed-installed.png`).
- `[VERIFIED]` Launch reconnect after the installs: library **43 stub rows → 0** (every nhentai.net row
  matched the Cursed NHentai 1.4.62 source); reading **17 stub sources → 1**: `stub#1281315089117038639`
  with 4 SilentQuill mangas. The installed SilentQuill 1.6.2 reports a different source id; the
  owner's old build (1.4.34 per the 13 Aug index) is no longer on the Keiyoushi releases, so the 4
  rows stay a missing source. Covers on the reconnected rows load (`agent-device-library-reconnected.png`).

## Browse parity sweep — 27 Oct 2026

- `[VERIFIED]` Browse → Migrate opens the real migration screen: the `From` source (Weeb Central,
  104 entries in the library), the checked titles, the target sources and the copy options.
  `agent-device-migrate.png`.
- `[VERIFIED]` The extension detail page shows the store icon, package, store, version, language,
  warning, signer SHA-256, store link and the per-language source rows (`agent-device-ext-detail-icon2.png`).
- Settings has a `Security and privacy` group ("App lock, secure screen") with `YKBiometry` on
  LocalAuthentication. No open feature remains in the audit's screen list; the blocked items are the
  Duo simulator JVM, Sync/Premium, iCloud backup and the owner's tracker logins.
