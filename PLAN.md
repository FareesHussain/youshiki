# Youshiki — low-level plan

Status: **Full Mihon v0.21.2 parity is in progress. It is not complete.**
This file is the source of truth for the build. Read `AGENTS.md` before you edit code.

Status words used below:

| Word | Meaning |
|---|---|
| `[VERIFIED]` | A person or a tool observed the result. The evidence path is given. |
| `[IMPLEMENTED]` | Code exists in this workspace. It may not be correct yet. |
| `[PLANNED]` | A decision and a design. No code exists. |
| `[BLOCKED]` | Work cannot start or continue. The blocker is named. |
| `[UNVERIFIED]` | A claim that nobody checked on hardware. |

---

## Category tabs after the Edit categories screen, 28 Oct 2026

`[VERIFIED]` The eye in the Edit categories screen wrote the hidden set, but the library tab row came back
unchanged, because `viewWillAppear` reloads only on `needsReload`. The row now rebuilds when the stored
hidden set differs from the set it was built from. Evidence: `evidence/2026-10-28-category-tabs/`.

`[VERIFIED]` On the iPhone 11: a library swipe moves the tab, a long press hides it, the eye shows it again,
and a Browse swipe moves Sources to Extensions to Migrate and back.
`[VERIFIED]` The hidden set persists: `yk.hidden_categories` in MMKV holds the ids, and a tab hidden before
a full relaunch stays hidden after it.

`[VERIFIED]` The Debug information screen shows `Hidden library tabs: N` and the ids, read from
`yk.hidden_categories`. That row separates a write fault from a row-rebuild fault.

`[VERIFIED]` The library now matches Mihon on the three gestures: a tab tap and a tab long press select,
a drag on the grid does nothing, and a drag on a fitted tab row does nothing. The page-slide code, the two
pan recognizers and the gesture delegate came out with it. The eye in Edit categories stays as the only
hide path.

`[VERIFIED]` Ososedki 1.6 completes search to page on the desktop JVM: 24 results, one `Gallery` chapter,
48 pages, image 170246 bytes. Evidence: `evidence/2026-10-28-ososedki-gate1/`.

`[VERIFIED]` Mihon does not list an 8Muses source, though 8Muses 1.6.1 is installed with its English source
on. So the empty 8Muses details are the extension against today's site, not an engine fault.

`[VERIFIED]` A tap on a source row in `YKSourcesFilterViewController` opens that source, as in Mihon. The
trailing circle is its own 44 pt button that enables or disables the source. Evidence:
`evidence/2026-10-28-source-list-parity/`.

`[IMPLEMENTED]` A source row carries a 40 pt cover from the newest library entry for that source, so the list
costs no network call. A source with no library entry keeps the placeholder icon. Evidence:
`evidence/2026-10-28-source-list-parity/`.

`[VERIFIED]` The engine lane is a two-worker `OperationQueue`, and `EngineClient.call` gives up at
`YoushikiPolicy.engineCallSeconds` (25 s) with `Engine.<method> did not answer within 25 s.` so one stuck
source call cannot freeze the app. `scripts/check-engine-deadline.sh` measures both branches: a fast call
returns the answer, and a 3 s call with a 1 s deadline fails at 1.06 s with the deadline message. Evidence:
`evidence/2026-10-28-engine-lane/`.

`[VERIFIED]` The call deadline fires on the iPhone 11: the engine trace shows `failed latest Engine.latest did
not answer within 25 s.` and, with the sources-list cover budget, `within 6 s.`. The app stays responsive.

`[VERIFIED]` A source row fetches a cover from its latest page when the library has none: `3Hentai` shows one.
A source that misses the 6 s budget keeps the placeholder and is not retried. Evidence:
`evidence/2026-10-28-source-list-parity/`.

`[VERIFIED]` Kemono 1.6 runs on the desktop gate: 42 search results, 49 chapters, a 2-page chapter. The page
image host times out like Coomer's. Evidence: `evidence/2026-10-28-kemono-gate1/`.

`[VERIFIED]` Coomer runs on the desktop gate: search, details and the page list. The first page image fails
with `Connect timed out` on the CDN host. A forced HTTP/1.1 client was tried for the `latest` stall and reverted,
because the same run completed the page list and showed no proof. Evidence:
`evidence/2026-10-28-coomer-gate1/`.

`[VERIFIED]` A per-source `latest` call for a row cover was tried and removed. The engine trace showed `start
latest` for 3Hentai and Coomer with no return line, and those calls hold the serial engine queue. A deadline
inside the engine comes first.

`[PLANNED]` Mihon fetches each source's latest entry so every row shows a thumbnail.

`[BLOCKED]` The MangaDex account path needs owner credentials, and the MangaDex 1.6 source exposes no login
preference to drive.

`[VERIFIED]` The Extensions tab matches Mihon row for row: the extension's own icon, name, store name,
`Language · version`, an `18+` badge and a gear. Youshiki adds a `Trusted` badge and a chevron. The real icons
appear once the store listings fill the icon catalog. Evidence: `evidence/2026-10-28-extension-list-parity/`.

`[VERIFIED]` Mihon's Extension info screen and `YKExtensionDetailViewController` carry the same fields and
buttons: icon, name, package id, store, version, language, warning, Uninstall, App info, Incognito mode, and
the source list with toggles. Only the visual arrangement differs.

`[IMPLEMENTED]` A source may leave a Kotlin `lateinit` field unset. `Engine.mangaJson` now reads title, url,
thumbnail, artist, author, description and genre through `text(...)`, which returns an empty string instead of
throwing, so the app shows the fields the source has. Evidence: `evidence/2026-10-28-8muses-details/`.

`[VERIFIED]` AllPornComic 1.6.58 found a real engine defect: a Madara details parse builds a fresh `SManga`
and never sets `url`, and `SManga.url` is a Kotlin `lateinit`, so reading it threw
`UninitializedPropertyAccessException`. `Engine.keepUrl` now sets the request url when the returned manga has
none, in `details` and `chapters`, the way Mihon keeps the entry url. After the fix the source completes
search to page: 7 pages, image 183300 bytes. Evidence: `evidence/2026-10-28-allporncomic-gate1/`.

`[VERIFIED]` Webtoons 1.6.2 passes the desktop gate: 7 sources, 10 search results, `Tower of God: Urek
Mazino`, a 126-page chapter, and a page image of 192504 bytes with sha256
`62279eef93e09dcbecc69ff25ad6478758217f0851f8ac0de7606bbc68527f8b`. Evidence:
`evidence/2026-10-28-webtoons-gate1/`.

`[VERIFIED]` The More screen matches Mihon row for row: Downloaded only, Incognito mode, Download queue,
Categories, Statistics, Data and storage, Settings, Support Us, About, Help. More > Categories opens the
category editor, so the eye is reachable the way Mihon reaches category editing. Evidence:
`evidence/2026-10-28-category-parity/`.

`[VERIFIED]` Browse matches Mihon: a drag on the pill row does nothing, and a drag on the page moves
Sources to Extensions. Both measured on the Android phone and re-checked on the iPhone 11
(`youshiki-browse-extensions-ios.png`).

`[VERIFIED]` Measured against Mihon Stable v0.21.2 on the connected Android phone: Mihon has no hidden
library tabs, a long press on a tab selects it and shows no menu, a drag on a wide tab row scrolls the row,
and a grid swipe does not change the category. Youshiki now matches the long press and the wide-row scroll.
The hide eye, the fitted-row drag and the grid swipe stay as extras from the Tachimanga work.
Evidence: `evidence/2026-10-28-category-parity/`.

`[VERIFIED]` "Hide does nothing" had one cause: the Default tab has no category id, and `setCategory` returns
early on an empty id. The tab menu still offered Hide for Default. The menu now offers Hide only for a real
category, and Default shows "Edit categories" only. The Library More menu also carries "Edit categories", so
the eye is reachable without a long press.

`[VERIFIED]` A finger-speed pan changes the tab in both directions: 800 ms drags of 220 pt move Default to
`up to date` and back. An earlier note called the right pan broken. The cause was the automation tool that
rejects a drag whose end point leaves the 414 x 896 viewport, not the app.

`[VERIFIED]` The system killed the app once for CPU: 90 s of CPU in 128 s, limit 50% over 180 s
(`Youshiki.cpu_resource-2026-10-28-032853.ips`). The heaviest stack is `EngineClient.call` in a JNI call that
did not return. A kill of this kind looks like an app that ignores a gesture. `EngineClient` now logs any call
that runs past `YoushikiPolicy.engineSlowCallSeconds` (30 s), so the next report names the method.

## MangaDex 1.6.0 on the device, 28 Oct 2026

`[VERIFIED]` MangaDex 1.6.0 (Keiyoushi, trust explicit) completes catalogue → details → chapters → page
on the iPhone 11. With Weeb Central 1.6 and Kavita 1.4.13 this is three APKs of Gate 3, two of them 1.6.
The iPad run stays open. Evidence: `evidence/2026-10-28-mangadex-source/`.

`[VERIFIED]` Three defects blocked it and all three are fixed:

1. `android.widget.EditText` did not extend `android.widget.TextView`, so MangaDex's
   `onBindEditText` failed the verifier with `VerifyError: Bad type on operand stack`. Every source
   preference dialog failed this way.
2. The bundled android stubs threw `RuntimeException("Stub!")` from `TextView.setText`. The engine now
   owns `engine/src/main/java/android/widget/TextView.java` and stores text, hint, filters, size, typeface,
   colour and enabled state. `EditText` adds input type, single-line and error.
3. A source row in the extension detail sheet did nothing. It now opens the source browse screen; the gear
   keeps the source settings.

`[IMPLEMENTED]` The global search placeholder says "Search all sources", because the screen searches manga
across installed sources and not the source names.

`[VERIFIED]` `./scripts/check-widget-stubs.sh` passes 10 checks. The check holds the EditText/TextView
hierarchy and the text round-trip, which are the two failures above.

## Source menu and bulk categories, 27 Oct 2026

`[VERIFIED]` On the iPhone 11: the More button on a source screen opens its menu at once. Before, the
menu waited for an engine round trip and stayed empty, so bulk selection, source settings and the display
modes were unreachable. Bulk add now opens the Set categories sheet and writes the chosen categories;
before, it wrote the default category only. Evidence: `evidence/2026-10-27-bulk-category/`.

## Gate 3 progress, 27 Oct 2026

`[VERIFIED]` Weeb Central 1.6 completes the flow on the iPhone 11 with live content: Library → Frieren →
Start reading → chapter 1 shows 39 pages and draws the artwork. With the Kavita 1.4 run this is two of the
three APKs Gate 3 names. The iPad run stays open; no iPad is connected.
Evidence: `evidence/2026-10-27-gate3-weeb-central/`.

## Kavita 1.4.13 on the device, 27 Oct 2026

`[VERIFIED]` On the iPhone 11 against the local mock server: the APK imports with its SHA-256 and signer,
installs as trusted, converts to a 312 KB jar with 221 classes, creates three sources, lists `Test Series`,
opens its details and its one chapter, and draws `Page 1 / 1` from `/api/Reader/image`. The mock log shows
authenticate, all-v2, volumes and Reader/image, each 200.

Three defects closed on the way:

1. `ClosureBuilder` dropped `*.kotlin_builtins`, so kotlin-reflect could not map `java.util.List` and the
   reflective serializer failed with "Unresolved class". The jar keeps the builtins files now.
2. The `pages` call passed only the chapter url. Kavita builds the page request from the chapter name and
   number, so the reader failed with `NumberFormatException: "null"`. `pages` now takes the whole chapter.
3. A manifest factory of `.KavitaFactory` did not resolve inside the APK package, and a saved source
   preference kept the cached sources. Both fixed.

Evidence: `evidence/2026-10-27-kavita-1.4-device/`.

## Source screen swipe, 27 Oct 2026

`[VERIFIED]` On the iPhone 11, Browse → Sources → Weeb Central: a left swipe moves Popular to Latest and
a right swipe returns. A search listing has no neighbour, so a swipe does nothing there. The swipe
follows the finger, springs back below a third of the width, and Reduce Motion switches directly.
Evidence: `evidence/2026-10-27-source-listing-swipe/`.

## Category tabs, 27 Oct 2026

`[VERIFIED]` On the iPhone 11: a horizontal swipe on the grid moves between categories, the pill row
scrolls when the tabs overflow, a tab long press opens Hide from library tabs and Edit categories,
hiding the open category leaves the row on Default, and Browse swipes Sources → Extensions →
Migrate. Fixed: the per-pill long press never fired inside the row's scroll view (`YKPills` now
holds one recognizer on the row), and hiding the open category jumped to an arbitrary tab.
Evidence: `evidence/2026-10-27-category-tabs/`.

## Gallery mode and fullscreen preview, 27 Oct 2026

`[VERIFIED]` On the iPhone 11: gallery is a grid of the open chapter only. It has no page seek and
no chapter arrows; the bar holds back, title, bookmark and more. The end of the chapter is the end
of the grid. A tap on a cell opens `YKGalleryPreviewController`: fullscreen, one page per screen,
a counter and a progress bar, swipe between pages, tap to hide the bars, drag down or the close
button to return. Forward swipes stop at the last page (`Page 20 / 20`).
`YKReaderFeed.Input.singleChapter` keeps the feed to one chapter, and `tests/ReaderBehaviorCheck.swift`
now holds the case: two pages, no transitions, both from the open chapter. Evidence:
`evidence/2026-10-27-gallery-preview/`.

## Gate 1 on a 1.4 extension, 27 Oct 2026

`[VERIFIED]` The archived unchanged Kavita 1.4.13 APK completes search → details → chapters → pages →
image on the desktop JVM. Report `ok: true`, 1864 ms. Conversion 221 classes with no repair; three
sources from the 1.4 factory; one chapter; the image returns 200 with a recorded SHA-256. The
`searchMangaRequest`, `mangaDetailsParse`, `chapterListParse` and `pageListParse` overrides run
through the 1.6 `fetch*` methods.
The server is a local mock with public-domain content, not a real Kavita instance. The host needs the
harness `--pref` option because a 1.4 extension reads `source_<id>` in its constructor.
Evidence: `evidence/2026-10-27-gate1-kavita-1.4/`. Device gates stay open.

## Engine API gate, 27 Oct 2026

`[VERIFIED]` `./scripts/compat-check-modules.sh Java/YoushikiEngine.jar` passes with 17170 classes.
`javap` lists the six public `fetch*` entry points and the protected `popularMangaRequest/Parse`,
`searchMangaRequest/Parse`, `latestUpdatesRequest/Parse`, `mangaDetailsParse`, `chapterListRequest/Parse`,
`pageListRequest/Parse` and `imageUrlRequest/Parse` pairs that a 1.4 extension overrides.
Evidence: `evidence/2026-10-27-engine-api/`.

## Accessibility targets, 27 Oct 2026

`[VERIFIED]` From the accessibility tree on the iPhone 11: the eye, rename and delete buttons are
44 × 44 and speak `category, action`; the Add category button is 166.5 × 48; the cell speaks the
category name. A container label had read `Hide in library` for the whole row. Focus order, Reduce
Motion and Dynamic Type remain open.
Evidence: `evidence/2026-10-27-accessibility-targets/`.

## Localization, 27 Oct 2026

`[VERIFIED]` The app ships 47 locale folders. `en.lproj/Mihon.strings` holds 1826 keys, `de` 1769,
`ar` 1693, and `de` reads `Library` as `Bibliothek`. `YKLocalization.text` looks a key up by Android
id or by the English source text, then falls back to English. The exported ipa holds 136 table
entries. A string added after the import shows English until a translation exists.
Evidence: `Youshiki/Localization/`, `build/export/Youshiki.ipa`.

## Engine flow — 27 Oct 2026

`[VERIFIED]` Weeb Central, an installed Keiyoushi 1.6 extension, runs sources -> popular -> details
(1196 chapters) -> pages -> images on the iPhone 11 with the unchanged APK and the on-device
conversion. Gate 3 (three APKs, one at 1.4, one on iPad) is still open.
Evidence: `evidence/2026-10-27-engine-flow/`.

## Check runner — 27 Oct 2026

`[VERIFIED]` `python3 scripts/run-checks.py` runs every standalone check from its own header
command and prints `15 passed, 0 failed, 7 skipped`; the storage script runs in the same pass. Three
check headers were broken (a missing `&&` fed the output path back as an input), one check expected
the old `All` tab name, one needed a `YKPreferences` stub and one wrapped its command in backticks.
Evidence: `evidence/2026-10-27-check-runner/`.

## Cover backfill — 27 Oct 2026

`[VERIFIED]` A restored library has thumbnail URLs and no cover files. The library now fills the
missing covers of the displayed tab after each snapshot, one at a time, and redraws the tile as the
file arrives. Measured: the owner iPhone 15 went from 0 to 402 cover files in one launch; the iPhone
11 holds 1281. Evidence: `evidence/2026-10-27-cover-backfill/`.

## Version honesty — 27 Oct 2026

`[VERIFIED]` The More card names the installed app (`CFBundleDisplayName`, Komikku) and the pinned
extension API (`Mihon v0.21.2 API`). It makes no parity claim. `YKAppName.current` is the one source
for a user-facing app name. The `Youshiki/` data folder and the tracking User-Agent keep their values.
Evidence: `evidence/2026-10-27-version-honesty/`.

## Category tabs — hide and swipe, 27 Oct 2026

`[VERIFIED]` The library category tab row hides a category through the eye on the Edit categories row.
The category keeps its entries. The hidden ids live in `yk.hidden_categories` as a string array.
`[VERIFIED]` A horizontal swipe moves to the adjacent category and a vertical drag scrolls the grid.
`[VERIFIED]` The swipe keeps the outgoing page as a snapshot, loads the next category under it and
moves both pages with the finger. It waits for an 8 pt drag before it locks a side.
`[VERIFIED]` The Browse pages follow the finger across Sources, Extensions and Migrate.
`[VERIFIED]` With the tab row hidden, the title is the active category name, as in `LibraryViewModel`.
`[VERIFIED]` `1.0 (4)` is installed on the owner iPhone 15. The install kept the app data.
`1.0 (4)` archives and exports to `build/export/Youshiki.ipa` for `app-store-connect`; no TestFlight
upload yet, because `asc` has no credentials on this Mac.
`[VERIFIED]` A long press on a library tab opens `Hide from library tabs` and `Edit categories`.
The hidden set has one writer. A drag on the Browse tab row changes the tab.
Evidence: `evidence/2026-10-27-category-tabs/`.

## Full-source parity audit - 28 Oct 2026

Three read-only audits ran against the restored v0.21.2 source:

- `[VERIFIED]` **Screens**: a second pass over the full source counts 51 screens: 40 present,
  8 partial, 3 missing. Closed after that pass: Clear database (per-source screen), Web view
  (toolbar, menu, challenge markers), Debug (background work, backup format), Migrate search (the
  manual query sheet), Track info unbind (`unbind(_:alsoDelete:)` plus the toggle sheet) and Download
  queue sort (four entries that reorder the queue through the manager), Onboarding (the four-step
  flow with Debug proof on the phone) and the crash screen (the next-launch "Whoops!" note). Remaining
  partial: Deep link. Missing with
  reasons: App update (iOS install path absent; About states the limit), Crash screen, App
  migrating (no legacy Android store).
- `[VERIFIED]` **Settings**: every group is present. Rows that only read a value are listed below.
- `[VERIFIED]` **Behaviours**: 22 checked; the download queue reorder had a store call and no UI.

Closed from that audit:

- `[IMPLEMENTED]` **Download queue drag reorder**: the queue table now has `UITableViewDragDelegate`
  and `UITableViewDropDelegate`; a drop calls `YKDownloadManager.reorder(chapterIDs:)`, which already
  existed with no caller.
- `[IMPLEMENTED]` **VoiceOver move up / move down** for a queued row: `YKDownloadsViewController`
  gives every queued cell two `UIAccessibilityCustomAction`s (`queueActions`, line 495) that call
  `moveQueueRow` and then the same `reorder`. No queue row was present on the phone, so the actions
  are compiled but unexercised.
- `[IMPLEMENTED]` **Seven reader rows** for keys the reader already honours: skip read chapters, skip
  filtered chapters, load ahead on Wi-Fi only, crop borders, crop borders in Webtoon mode, rotate wide
  pages, invert page rotation.
- `[VERIFIED]` The reader rows render on the iPhone 11: Skip read chapters, Skip filtered chapters,
  Default orientation (Free), Load ahead on Wi-Fi only, Auto webtoon mode and the crop rows
  (`evidence/2026-10-28-verification/device-reader-settings.png`). The drag reorder and the VoiceOver
  actions stay unexercised because the queue held no job.

Still open, with a reason:

- Deep link (`ui/deeplink`): iOS needs a universal-link domain, which the owner has not authorised. A
  `youshiki://` scheme is possible later; Mihon's real-web-URL behaviour is not.
- Migration per-source browse: Mihon `MigrateSourceSearchScreen` reuses `BrowseSourceViewModel` and
  opens a confirm dialog. On iOS the apply path lives inside `YKMigrationViewController.migrate(_:)`,
  so this needs that core lifted into a shared service first, then a selection callback in
  `YKSourceSearchViewController`. Deliberately deferred: the refactor writes to the reading store and
  must be proved on the phone before it ships.
- First-run onboarding wizard: UI work that needs a design pass and a frame in `design/INDEX.md`.
- New update screen download: `AGENTS.md` forbids an update path.
- `create_folder_per_manga` and `reader_volume_keys`: Android only.
- `[IMPLEMENTED]` **Default orientation** row: a choice row over `YKReaderOrientation`, key
  `pref_default_orientation_type_key`, with the six Mihon values plus Default. `YKSettingOptions.orientations`
  gained the Default entry, so the per-manga sheet offers it too.
- Reader rows still read-only: reader hide threshold (needs a fine-grained slider) and the page-number
  type, which the app derives from the mode.

## Mihon reference restored - 28 Oct 2026

- `[VERIFIED]` The old `/tmp/mihon-0.21.2` checkout was gone. It is restored from the upstream tag
  `v0.21.2` (`https://github.com/mihonapp/mihon/archive/refs/tags/v0.21.2.tar.gz`, 6.4 MB) at the same
  path, 23 MB unpacked, read-only.
- `[VERIFIED]` The tree holds the real `ui/` folders: browse, category, download, history, home,
  library, manga, more, reader, security, setting, stats, updates, track, webview.
- The earlier gap list came from a 12-file extract. Three read-only audits now cover screens, settings
  and behaviours against the full source.

## Mihon gap close-out - 28 Oct 2026

A read-only comparison of `/tmp/mihon-ref` (the surviving Mihon files) and the app checked 113
features: 104 present, 4 partial, 5 missing.

- `[IMPLEMENTED]` **Clear database** (`pref_clear_database`): `YKClearDatabaseViewController` is
  Mihon's screen. One row per source with its non-library count, Select all / Select inverse, the
  Delete count, then a confirm sheet with `clear_db_exclude_read` (on by default) and the history
  warning. `YKReadingState.dropNonLibrary(sources:keeping:keepRead:)` drops the selected sources and
  keeps a manga with a read chapter or a history row when asked. The all-source form stays.
- `[IMPLEMENTED]` **Reindex downloads** (`pref_invalidate_download_cache`): the Advanced row calls
  `YKDownloadReconcile.rebuild(context:)`, the same pass the launch uses, and reports how many
  downloads it added.
- `[VERIFIED]` `tests/ReadingStateCheck.swift` covers the rule: library entries stay whole, a dropped
  manga loses its metadata, a chapter known only to history or progress still loses its progress, and
  a clear with nothing to drop is a no-op. The first draft missed the stale-progress case; the check
  caught it.
- `[VERIFIED]` The Clear database screen renders on the iPhone 11 with 32 sources and its confirm
  sheet shows the keep-read toggle; the delete was not run on the owner's data. Reindex downloads has
  not run. `evidence/2026-10-28-verification/device-pass.md`.
- Platform limits, not gaps: iOS has no storage-location choice, no volume-key API, no way to block a
  screen capture, and house rule 7 forbids pull-to-refresh.
- `[IMPLEMENTED]` **Statistics tracker card**: tracked titles, mean score and titles in global update,
  with Mihon's `label_tracker_section`, `label_tracked_titles`, `label_mean_score` and
  `label_titles_in_global_update` strings. `YKStatisticsSummary` holds the rule; `YKUpdateRules` moved
  to its own Foundation-only file so the check can compile it.
- `[VERIFIED]` `tests/StatisticsSummaryCheck.swift`: a title with two trackers counts once and only
  inside the library, a score of 0 stays out of the mean, an excluded category leaves the global count,
  an include list keeps only its categories, and an uncategorised title lives in the system category.
- `[UNVERIFIED]` The card has not rendered on the iPhone 11; it is locked.
- Partial rows that stay: secure screen (iOS limit), display profile and bitmap threshold (Android-only),
  crash-log dump and battery optimisation (iOS limit).

## Extension engine matrix - 28 Oct 2026

- `[VERIFIED]` Weeb Central 1.4.21 (APK from the phone, unchanged): search, details, 1,196 chapters,
  17 pages and an image pass in the desktop harness; dex2jar 2.4.38 needed no repair.
- `[VERIFIED]` MangaDex 1.4.209: the full flow passes on a free title; on licensed One Piece the
  chapter list passes and `at-home` answers 404, which the harness reports as a failure and does not
  fake.
- `[VERIFIED]` The pinned Webtoons 1.6.2 fixture still passes the same five stages.
- Evidence: `evidence/2026-10-28-engine-matrix/`.
- `[VERIFIED]` Coomer 1.4.23 and Kemono 1.4.24 reach the pages stage; the image call times out on their
  media hosts from this Mac.
- `[VERIFIED]` 8Muses 1.4.2 parses search, then returns an empty title and no chapters: a parser that
  predates the site layout, not an engine gap.
- `[VERIFIED]` Seven of the twelve installed extensions complete search to image with no repair:
  Weeb Central, MangaDex, AllPornComic 1.4.52, Kiutaku 1.4.5, Junmeitu 1.4.7, Ososedki 1.4.1,
  HentaiXDickGirl 1.4.50.
- `[VERIFIED]` Mitaku 1.4.4 stops on a video chapter ("Page list not found") and PlaymateHunter 1.4.1
  on a Cloudflare challenge, both the required honest failures.
- `[VERIFIED]` No dex repair was needed on any of the twelve; dex2jar 2.4.38 reports
  `patchedSites=0 patchedClasses=0 ctorsAdded=0` every time.
- `[VERIFIED]` The DexRepair path works when an APK needs it: NHentai.com 1.6.2 has 26 repaired sites
  (21 classes, 26 constructors) and still completes search to image; PlaymateHunter 1.6.3 has 5.
- `[VERIFIED]` Kavita 1.4.13 converts 221 classes with no repair; under the Keiyoushi key the harness
  rejects it as `APK signer mismatch`, and with its own signer it answers
  "You must set up the address to communicate with Kavita".

## Reader settings and Feed bar - 28 Oct 2026

- `[IMPLEMENTED]` Reader Advanced gains "Show reading mode" and "Double tap animation speed", the two
  Android rows this app had no control for. The three seekbar rows stay out: the reader draws no
  vertical seekbar.
- `[IMPLEMENTED]` The Feed top bar gains the checklist selection action, and the shared card cell
  drops to 104 pt with two-line titles under the cover.
- `[VERIFIED]` Both items and the five earlier reader rows render on the iPhone 11, and the Feed
  checklist opens the bulk bar (`evidence/2026-10-28-verification/`).

## History filter rule - 28 Oct 2026

- `[IMPLEMENTED]` `YKHistoryFilter` holds the three Komikku rules as a pure function, the History
  screen uses it, and `YKHistoryFilterCheck` covers them; the parity probe runs the check.

## History, Updates and Feed detail pass - 28 Oct 2026

- `[IMPLEMENTED]` A history row prints "Page: n" when the chapter has progress, as the Android row does.
- `[IMPLEMENTED]` History gains the funnel: `YKHistoryFilterSheet` with Unfinished manga, Unfinished
  chapter and Non-library entries, stored under `pref_filter_history_*`.
- `[IMPLEMENTED]` The history remove action uses the checklist symbol, as the Android bar does.
- `[IMPLEMENTED]` The result card row prints the title under the cover (34 pt more height), so Browse
  Feed and Global search match the Android card row.
- `[IMPLEMENTED]` More ends with a centred bordered "Sponsor Me" button.
- `[VERIFIED]` All five render on the iPhone 11: the history Page line, the funnel sheet, the card
  titles, and the Sponsor Me button (`evidence/2026-10-28-verification/device-pass.md`).

## Library filters and groups - 28 Oct 2026

- `[IMPLEMENTED]` The Filter page gains Lewd (`YKLibraryFilterState.isLewd`, Komikku's genre rule)
  and Categories (the include-only tri-state sheet). State lives in `pref_filter_library_lewd_v2` and
  `pref_filter_library_categories`.
- `[IMPLEMENTED]` The settings sheet gains the fourth tab, Group, with Categories, Sources, Status and
  Ungrouped. `pref_library_grouping` holds the mode; `YKLibraryGroupSections` builds the grid sections
  and `YKLibraryGroupHeaderView` draws the header.
- `[VERIFIED]` All four modes run on the iPhone 11 with screenshots under
  `evidence/2026-10-28-library-filters/`.
- `[IMPLEMENTED]` `YKLibraryFilterCheck` covers the rules; the parity probe runs it.
- `[PLANNED]` `BY_TRACK_STATUS` stays out: the app keeps no tracker status per entry.

## More tab parity - 28 Oct 2026

- `[IMPLEMENTED]` More now lists Library update errors and Batch Add in Mihon's positions. The
  `YKBatchAddViewController` takes pasted links or titles, routes a link to the source that owns its
  host, and skips a title the library holds. Komikku's own screen is E-Hentai only.
- `[IMPLEMENTED]` The app section follows Mihon: Settings, About, Help, then Support Us.
- `[VERIFIED]` The row order and the Batch Add run are checked on the iPhone 11 with screenshots
  under `evidence/2026-10-28-more-tab/`.
- `[VERIFIED]` A test run added one title, which the library UI then removed. The library file reads
  221 entries with no test title.

## Browse Feed tab - 28 Oct 2026

- `[IMPLEMENTED]` `YKFeedViewController`, `YKFeedAddSheet`, `YKFeedOrderViewController`, `YKFeedStore`
  add Komikku's fourth Browse tab. Browse now has Sources, Feed, Extensions and Migrate.
- `[VERIFIED]` The tab swipe moves between all four pages on the phone.
- `[VERIFIED]` A pinned saved search loads real results, the header opens the source with the query,
  the long press opens the row menu, and bulk selection reaches two items.
- `[VERIFIED]` `YKBrowseSelfCheck.checkFeedOrder` covers the pure order rules; the build has it.
- `[PLANNED]` Komikku's source-only feed row (no saved search) is not modelled.

## Category and listing swipes - 28 Oct 2026 (round two)

- `[VERIFIED]` The Browse root tabs swipe Sources ⇄ Extensions on the phone.
- `[VERIFIED]` The library pager turns during a selection and the tab row stays.
- `[VERIFIED]` The Display sheet scrolls to TABS, which holds the category-tab switch.
- `[IMPLEMENTED]` The library pan no longer stops in selection mode; Mihon keeps its pager live.

## Category and listing swipes - 28 Oct 2026

- `[VERIFIED]` A horizontal flick turns the library category and the source listing on the phone.
- `[IMPLEMENTED]` Both pans act on `.ended` when no live slide started, so a flick with no `.changed` step still turns the page.
- `[IMPLEMENTED]` The library tab row hides only when its setting is off or only the system category exists.
- `[VERIFIED]` `require(toFail:)` on the grid pan breaks vertical scrolling, so it is reverted.
- Evidence: `evidence/2026-10-28-category-swipe/`.

## Suggestions - 28 Oct 2026

- `[VERIFIED]` A title's detail shows a Suggestions strip built from source searches, in Komikku's keyword order.
- `[VERIFIED]` A tap on a suggestion opens that title.
- `[IMPLEMENTED]` `YKSuggestions` ports the Komikku keyword splitter and the search path; four keywords per title.
- `[OPEN]` A long-press menu on a suggestion card, and the extension's own related API (not in Mihon 1.6).
- Evidence: `evidence/2026-10-28-suggestions/`.

## Gallery continuity - 28 Oct 2026

- `[IMPLEMENTED]` Gallery mode lists the loaded neighbours' pages and inserts no chapter card.
- `[IMPLEMENTED]` The grid asks for a neighbour within one screen of an end; each list rebuilds the grid.
- `[IMPLEMENTED]` The chapter arrows scroll the grid to that chapter's first page.
- `[IMPLEMENTED]` The grid keeps the visible bars' height as a top and bottom inset.
- `[VERIFIED]` The "Next chapter" card is gone on the phone.
- `[VERIFIED]` The grid scrolls inside the chapter on the phone.
- `[OPEN]` A neighbour page list on Weeb Central can pass the engine deadline, so the next chapter fills in late on that source.
- Evidence: `evidence/2026-10-28-gallery-continuous/`.

## Cloudflare resolve path - 28 Oct 2026

- `[VERIFIED]` A loopback 503 with `Server: cloudflare` throws `CloudflareChallengeException` that carries the page and the status.
- `[VERIFIED]` `Engine.putCookie` stores the cookie in the jar the sources send, and `clearCookies` reports it.
- `[VERIFIED]` `YKCloudflareChallenge.pageURL` reads the page from the plain message, from a cause chain and refuses three bad cases.
- `[IMPLEMENTED]` The alert explains the check; "Open page" shows the WebView in cookie-share mode; the solved cookies go to the jar and the request retries.
- `[OPEN]` No installed source challenges now, so the alert and WebView step need a device run on a source that does.
- Evidence: `evidence/2026-10-28-cloudflare-resolve/`. Checks: `tests/EngineCloudflareCheck.java`, `tests/CloudflareMessageCheck.swift`.

## Reader chrome parity - 28 Oct 2026

- `[VERIFIED]` The reader top bar is the back arrow, the title with the chapter beneath it, a bookmark and an overflow.
- `[VERIFIED]` The seek row is previous chapter, page total, seekbar, page, next chapter.
- `[VERIFIED]` The action row holds four buttons and no page counter.
- `[VERIFIED]` The owner's global reading mode is back to Gallery after the check.
- `[IMPLEMENTED]` `YKReaderChromeView` adds the two page labels and moves the counter out of the action row.
- `[OPEN]` Mihon draws a page tick per page on the track. Its fourth action is keep-screen-on; the app uses rotation.
- Evidence: `evidence/2026-10-28-reader-chrome/`.

## Library card parity - 28 Oct 2026

- `[VERIFIED]` The card strip reads the unread count, a divider, then the downloaded count: `161 | 3`.
- `[VERIFIED]` The strip uses the background ink at two thirds with the theme ink on it, so it reads over any cover.
- `[VERIFIED]` The compact mode already puts the title on the cover gradient and the play disc in the middle, as Mihon does.
- `[IMPLEMENTED]` `YKCoverCell` swaps the counter order and adds the divider.
- `[OPEN]` Mihon draws the divider as a diagonal. Mihon's counts are higher for the same titles because the restored download records do not match the current chapter IDs.
- Evidence: `evidence/2026-10-28-library-cards/`.

## Manga detail parity - 28 Oct 2026

- `[VERIFIED]` The header reads title, a person glyph with the credits, and a clock glyph with the status and the source.
- `[VERIFIED]` The source URL row and the Global search row are gone from the detail.
- `[VERIFIED]` A floating pill sits at the bottom right: Resume for a started chapter, Start reading for an unread title. It hides when nothing is unread.
- `[VERIFIED]` The description folds with a chevron.
- `[VERIFIED]` Chapter rows read `15/10/2025 · Page: 4 · Unknown` and a downloaded chapter carries a theme-ink check.
- `[IMPLEMENTED]` `YKDetailHeaderView` drops the two rows and adds the glyph rows; `YKMangaDetailViewController.resumePill` replaces the header start button.
- `[KEPT]` The Add notes row and the reading-time bar are not in Mihon. They stay because they hold owner data and the earlier request asked for them.
- `[VERIFIED]` The chapter header carries the count alone, as Mihon shows it. The download and funnel copies are removed.
- `[VERIFIED]` The genre chips are 48 pt tall with a 1 pt outline and a 15 pt label.
- `[VERIFIED]` The floating pill takes a 56 pt body and a 17 pt label.
- `[OPEN]` The chapter search button is an app extra that Mihon does not have.
- Evidence: `evidence/2026-10-28-detail-parity/`.

## Library pager detail - 28 Oct 2026

- `[VERIFIED]` A tab tap on the next or previous tab slides the page the way a swipe does.
- `[VERIFIED]` Every category keeps its own scroll offset. `binge` scrolled to Kaiju No. 8, then `catch up`, then `binge` returns to that offset.
- `[VERIFIED]` With Show category tabs off, the title reads `binge 47` and the row is gone. With it on, the row and the count chips return.
- `[VERIFIED]` The library grid scrolls again. The category pan had taken the vertical drag.
- `[IMPLEMENTED]` `YKHorizontalPanGestureRecognizer` fails on a vertical drag and is used by the library and Browse.
- `[OPEN]` A jump of two or more tabs switches without the slide.
- Evidence: `evidence/2026-10-28-library-pager-detail/`.

## Category tabs: the Mihon match - 28 Oct 2026

The owner said three times that Mihon's categories do not hide or unhide, and that a swipe moves the tab.
The Mihon source (`LibraryContent.kt`, `LibrarySettingsDialog.kt`, `CategoryListItem.kt`) and the phone both confirm it.

- `[VERIFIED]` Every category is a tab. A long press on a tab opens nothing.
- `[VERIFIED]` The title carries the current category count in a chip when Show number of items is on.
- `[VERIFIED]` Each tab carries its count chip: `Default 12`, `up to date 9`, `binge 47`, `catch up 13`. The values agree with Mihon.
- `[VERIFIED]` The four display mode chips wrap onto a second line, so List is visible.
- `[VERIFIED]` Edit categories is a drag handle, a name, a pencil and a trash can. There is no eye.
- `[IMPLEMENTED]` The per-category hidden set, its sheet and its key are removed. A swipe still moves the category.
- `[OPEN]` Mihon's Add category is a floating action button; the app uses a text button.
- Evidence: `evidence/2026-10-28-category-tabs-mihon-match/`.

## Category tabs: swipe, hide and unhide - 28 Oct 2026

- `[VERIFIED]` A horizontal drag on the library grid moves to the next category in both directions, and the tab underline follows.
- `[VERIFIED]` The tab row keeps each name at full width and scrolls. Seven left swipes stop at the last tab; the row does not wrap.
- `[VERIFIED]` A long press on a tab opens Hide from library tabs, Edit categories and Cancel. The hidden set survives a cold relaunch.
- `[VERIFIED]` The Edit categories eye turns a hidden tab back on in place, and the tab returns in its order.
- `[VERIFIED]` Browse swipes Sources, Extensions and Migrate in both directions.
- `[IMPLEMENTED]` `YKPills` no longer splits a tab row equally; `YKLibraryViewController` uses the snapshot slide from `YKBrowseViewController`; `setCategory(_:hidden:)` has a caller again.
- `[UNVERIFIED]` Mihon's per-tab count. The app shows no count on a tab.
- Evidence: `evidence/2026-10-28-category-tabs-swipe/`.

## Updates and History parity - 28 Oct 2026

- `[VERIFIED]` Both tabs compare row for row with Mihon on the iPhone 11.
- `[VERIFIED]` Updates: title, filter, calendar, refresh, italic "Library last updated" line, day sections, `* Chapter n` rows and a bare check when downloaded.
- `[VERIFIED]` History: title, search, clear, day sections, `Ch. n - HH:mm` rows, heart and trash.
- `[IMPLEMENTED]` The `Skipped: N` header line and the scanlator prefix are gone; a `•` marker became `*`; the downloaded icon is a bare check.
- `[VERIFIED]` The History clear action uses Mihon's list-with-minus icon.
- Evidence: `evidence/2026-10-28-updates-history-parity/`.

## Current owner request — Tachimanga clone, Duo, MMKV and speed, 26 Oct 2026

The owner asks for a complete feature clone of the installed Tachimanga app in Youshiki.
The same request also adds iPhone Duo support, MMKV preferences, per-manga reader settings,
more gestures, and the fastest practical caching.

### Reference facts

- `[VERIFIED]` Tachimanga is installed on the gate iPhone 11 as `com.mangacrush.ios`. Its More screen lists Premium, General, Appearance, Library, Reader, Sync, Tracking, Extensions, Backup & Restore, Security, Reading Insights, Downloads, Help and About.
- `[VERIFIED]` Its library is empty. Detail and reader screens are therefore not reachable for a UI comparison. Reader and detail behavior use Mihon as the reference.
- `[VERIFIED]` The connected Android device is `RMX3081`, serial `bf948460`, with Mihon `0.21.3` and 13 extension packages.
- `[VERIFIED]` The Mihon source reference is `/tmp/mihon-0.21.2`, tag `v0.21.2`. The `v0.21.3` diff is one release commit and 144 files, mostly translations and the tab component.
- `[VERIFIED]` Xcode is 27.2 with the iOS 27.2 SDK. The app deployment target is 18.0. The OpenJDK archive is device-only, so the Duo simulator cannot run this app.
- Evidence: `evidence/2026-10-26-tachimanga-parity/`.

### Owner decisions in this request

1. MMKV replaces UserDefaults as the preference backend. UserDefaults stays read-only as the migration source. Owner wrote the yes in this request; AGENTS.md rule 35 is satisfied.
2. Reader settings are per manga, with the global value as the fallback.
3. iPhone Duo support uses the harness `iphone-duo-*` skills and measured width, never a device-name branch.
4. Every new surface stays UIKit and follows the house rules.

### Fixed limits

- No sync backend. Tachimanga Sync is a premium cloud service. AGENTS.md forbids a new app backend. The app states this limit; it does not fake sync.
- No image watermark. The app never adds one. Tachimanga's watermark removal setting has no counterpart because there is nothing to remove.
- No OCR or page text. AGENTS.md rule 49 stays.
- No Liquid Glass, system bars, system sheets, scroll indicators or pull-to-refresh. The house rules win over a Tachimanga control.
- No iOS Simulator gate. The device-only JVM archive blocks it. Duo verification uses the iPhone 11 at a measured regular width.

### Acceptance list

Each row is `[PLANNED]` until the audit names the code path and the observed check.

| ID | Required behavior |
|---|---|
| T01 | Record every reachable Tachimanga screen, setting and gesture with a screenshot and a dump. |
| T02 | Record every Mihon 0.21.2 screen, setting key and default from the pinned source. |
| T03 | Compare each feature family on UI and time, with the device and method named. |
| T04 | Store app preferences in MMKV with a type-exact one-time copy from UserDefaults. |
| T05 | Keep every preference API and the backup export/restore rules after the MMKV change. |
| T06 | Support per-manga reader settings for every reader key, with the global value as fallback and a reset. |
| T07 | Support Tachimanga reader extras: auto webtoon by genre tag, swipe-right back, press-and-hold scroll, auto scroll with a stop timer, strict zoom range, pinch toggle, status bar, home-indicator auto-hide, status-bar tap to top. |
| T08 | Show one Start/Continue reading action on details. The classic-start toggle is removed by the screen-parity pass; the CTA is always full width. |
| T09 | Remember the last tab, support a default tab, and support tab visibility, order and labels. |
| T10 | Apply the Mihon re-tap actions on an open tab root. |
| T11 | Keep every chapter, library and reader gesture: long press, swipe actions, selection, bulk actions. |
| T12 | Adapt the custom chrome to regular width: safe-area rows, an 84 pt side rail, fold-clear sheets, menus and alerts. |
| T13 | Show two panes on regular width for library and detail, with independent navigation and selection-only updates. |
| T14 | Place reader chrome and tap zones clear of an active fold and inside the safe area. |
| T15 | Cache the decoded reading and library state in memory; remove whole-file decodes from the reader write path. |
| T16 | Measure cold launch, library first frame, detail, reader first page and page turn on the iPhone 11. |
| T17 | Build with zero Swift warnings, pass ui-lint, and pass every host check. |
| T18 | Run the changed screens on the iPhone 11 and record screenshots. |
| T19 | Exercise the regular-width layout on the iPhone 11 in landscape and state the Duo simulator limit. |
| T20 | Update PLAN, AUDIT and AGENTS with observed results and exact blockers. |

### Shared implementation rules

- One owner per file. Workers do not build, test, lint or touch the device.
- The cache keeps the actor API and the atomic JSON write. No schema change.
- New reader keys use Mihon-style names and typed defaults. No key changes for an existing setting.
- Duo logic reads `view.bounds`, `safeAreaInsets` or `traitCollection`. It never reads a model name.
- The `.pen` design pass for the new surfaces lands before the final device check. The owner saves with Cmd+S.

### Integration checkpoint — 26 Oct 2026

`[VERIFIED]` MMKV 2.4.3 stores the preferences. The one-time typed copy from UserDefaults moved all 25 `yk.*` keys on the iPhone 11. The migration marker is set. The library, 24 entries and the Catppuccin theme stayed.
`[VERIFIED]` T04, T05: `PreferencesBehaviorCheck` passes 120 keys and 140 registered values. A UI toggle written through MMKV survived a cold relaunch.
`[IMPLEMENTED]` T06, T07: per-manga reader settings with an `All series` / `This series` scope and a series reset; auto Webtoon by genre, swipe-right close, hold-to-scroll, auto scroll with a stop timer, strict zoom, pinch toggle, status bar, home-indicator auto-hide and status-bar tap to top. UI check: `youshiki-final-reader-settings.png`.
`[IMPLEMENTED]` T08, T09, T10: the detail always shows the full-width Start/Continue reading action (the screen-parity pass removed the classic-start toggle); last tab, default tab and tab visibility, order and labels; re-tap pops an open tab root. A cold relaunch opened Updates after Default tab = Updates. Customize tabs has Reset.
`[IMPLEMENTED]` T11: long press, chapter swipe actions, library selection and reader gestures exist in `YKLibraryViewController`, `YKMangaDetailViewController` and the reader views. Device gestures on each path are not all exercised.
`[IMPLEMENTED]` T12–T14: regular-width chrome (84 pt rail at ≥ 700 pt), two panes for library and detail, fold-clear reader chrome, sheet width cap and menu/alert fold flip. The layout runs on the iPhone 11 in landscape; the Duo simulator cannot run the device-only JVM.
`[IMPLEMENTED]` T15: reading and library state stay decoded in their actors. The atomic JSON write, `.bak` recovery and schema are unchanged.
`[VERIFIED]` T16: cold launch first frame 0.46–0.60 s; library content 2.16–2.31 s over three runs. Tachimanga window-to-content is 2.30 s on the same phone. App-side tap-to-appear: Library 62 ms, Updates 39 ms, History 33 ms, Browse 52 ms (sources data at 359 ms), More 77 ms, manga detail 564 ms, reader 515 ms. `evidence/2026-10-26-engine-repair/screen-timings.md`.
`[VERIFIED]` T17, T18: final build at 12:16 on 26 Oct, BUILD SUCCEEDED, 0 compiler warnings, `ui-lint: clean`, installed on the iPhone 11. Screenshots in `evidence/2026-10-26-tachimanga-parity/`.
`[VERIFIED]` The reader check opened One Piece chapter 1100; the restore returned `reading.json` byte for byte.
`[BLOCKED]` T19: the Duo simulator has no JVM slice. Regular-width behavior is checked on the iPhone 11.
`[IMPLEMENTED]` T20: PLAN, AUDIT and AGENTS list the observed results, the fixed limits and the blocked items.
Evidence: `evidence/2026-10-26-tachimanga-parity/final-checks.txt`, `launch-timings.txt`, `tachimanga-comparison-final.md` and the `youshiki-*` screenshots.

### Screen parity audit — 26 Oct 2026

The owner asked for two investigation passes on every Tachimanga screen and the same check on Mihon 0.21.3, then the fixes.
Findings: `evidence/2026-10-26-screen-parity/setA-*.md`, `setB-*.md`, `mihon-fix-spec.md`, `youshiki-code-map.md`.
`[VERIFIED]` Detail cover: the Kiutaku listing image survives the stored record and the fetch; the cover paints before and after. `device/07-detail-cover.png`.
`[VERIFIED]` RTL progress: page 1 of 20 puts the thumb at the right and fills right to left. `device/10-reader-rtl-slider.png`.
`[VERIFIED]` Chapter arrows follow RTL: left goes to the next chapter, right back; both start at page 1. `device/11`, `device/12`.
`[VERIFIED]` Add to Library: category toggles, dynamic commit label, zero-category fast path. `device/09-categories.png`.
`[IMPLEMENTED]` Download progress: 26 pt ring on the download control; idle, queued, %, check and failed states. Host download checks pass.
`[IMPLEMENTED]` General UI: detail header spacing, one-line top titles, full-width `Continue reading`, live library sheet tabs, full-screen search, Updates gear card, History incognito and time, Downloads banner and Recently Downloaded, Settings hub.
`[VERIFIED]` Reader settings sheet scrolls; all 10 rows and Advanced are reachable. `device/14-reader-sheet-scrolled.png`.
`[VERIFIED]` Classic bottom toolbar: the four icons are reading mode, orientation, crop and settings; bookmark stays in the top bar. The toolbar preview uses the same `classicRows`. `device/16-classic-bar.png`.
`[LIMIT]` Continuous LTR/RTL page layout is not offered; the pager has no free-scroll axis. Recorded, not faked.
`[VERIFIED]` App-side screen times: the touch handler to `viewDidAppear` is 33–77 ms for the five tab roots, 359 ms for the Browse source list data, 564 ms for the manga detail and 515 ms for the reader. Tachimanga warm screens are 0.39–0.48 s. `evidence/2026-10-26-engine-repair/screen-timings.md`.
`[VERIFIED]` Owner `reading.json` and `library.json` restored byte for byte after every check (`/tmp/verify-owner3`, SHA-256 equal).

### Device parity check — 26 Oct 2026

The owner asked to compare the added chapters and library/chapter settings, check every extension, verify save-to-gallery and custom cover, and restore a backup.
Evidence: `evidence/2026-10-26-device-parity/results.md`.
`[VERIFIED]` A real Mihon 0.21.3 backup (862,438 bytes) restored in Youshiki: 214 entries, 24,613 chapters, 2,204 history, 6 categories and 14 sources previewed; 220 entries, 32,775 chapters, 4,004 history and the 6 categories after the merge. The restore never erases; 6 prior entries stay.
`[VERIFIED]` Save image now works: a MainActor isolation trap in the Photos change block crashed the app, then WebP failed with PHPhotosError 3302. The change block is nonisolated and the export is JPEG; the page appears in Photos.
`[VERIFIED]` Custom cover: reader `Set as cover` updates the detail and library cover and shows the badge; `Remove custom cover` restores the source cover.
`[IMPLEMENTED]` `Engine.resolve` rejects `stub#…` with `source not installed` and parses the index safely. The prior `NumberFormatException` crash is fixed in the jar and the app.
`[BLOCKED]` MangaDex 1.6.0 fails at `createSources`: `VerifyError: Bad <init> method call` in `keiyoushi.source.Generated`. A DEX-to-JVM conversion defect.
`[BUG]` The local APK import trust sheet's primary button is not tappable when the content is tall; the store install path works. 9 extensions installed.
`[OPEN]` Youshiki Updates stays "Not updated yet" after the restore; the Refresh tap did not start the updater. The restored entries have no update rows until a library refresh runs.
`[OPEN]` 112 restored entries use `stub#…` because 12 source extensions are missing; the remaining extensions are OSOSEDKI, PlaymateHunter, 8Muses, Mitaku and Kemono.

### Engine repair — MangaDex 1.6.0, 26 Oct 2026

This section supersedes the MangaDex block and the trust-sheet bug above.
`[VERIFIED]` Host: MangaDex 1.6.0 (`tachiyomi-all.mangadex-v1.6.0.apk`, SHA-256 `12fde776…`) completes search → details → chapter → 5 pages → image. Image: `image/jpeg`, 320,806 bytes, SHA-256 `87b100d5…`. Report `evidence/2026-10-26-engine-repair/report.json`, log `host.log`.
`[VERIFIED]` Root cause: dex2jar 2.4.38 emitted `invokespecial java/lang/Object.<init>` inside `x.<init>` although `x` extends `u`; the verifier rejected the super call. `DexRepair` rewrites a constructor's `Object.<init>` call to the direct superclass and adds a no-arg constructor when needed. MangaDex 1.6.0: `dexSites=636 patchedSites=79 patchedClasses=66 ctorsAdded=62`.
`[VERIFIED]` The engine jar keeps the provided libraries whole (`kotlin/`, `kotlinx/`, `okio/`, `org/jsoup/`, `rx/`, `injekt/` added to the closure prefixes): 14,280 classes, 23 MB, `kotlinx/serialization/internal/EnumsKt` present. Final SHA-256 `1ca59726…` (the MangaDex build was `db69f9c2…`). The old closure dropped the serialization entry point that only extension code uses.
`[VERIFIED]` Mitaku 1.6.4 exposed a second super-call shape: `Generated.<init>` called `h.<init>` while `Generated extends o extends h`. `DexRepair` now rewrites any zero-argument constructor call on `this` whose owner is neither the class nor its direct superclass and adds the direct superclass constructor; the zero-argument limit keeps nested `new X(..., this)` calls intact. Mitaku host: `dexSites=70 patchedSites=3 patchedClasses=2 ctorsAdded=3`, search 2, 1 chapter, image 172,369 bytes. MangaDex re-run with the final repair: unchanged `79/66/62`, same image SHA.
`[IMPLEMENTED]` The harness resolves dotted factory names against the APK package, scans search results for the first manga with chapters, and compiles the same engine sources as the build.
`[VERIFIED]` Device: the 10-check runtime probe passes; `-YoushikiMangaDexCheck` installs the pinned APK through the engine in 8,877 ms, lists `MangaDex … lang af` and returns 20 + 20 results in 1,329 ms and 186 ms. The source now lists on the phone. `console-probe-mangadex.log`.
`[VERIFIED]` Local APK import on the phone: Extensions overflow → Install from file → picker → `mangadex-1.6.0.apk` → the tall trust sheet appeared after the picker left → the **Update** button accepted the tap → MangaDex is Keiyoushi · All · 1.6.0 · Mixed · **Trusted**. `agent-device-trust-sheet.png`, `agent-device-trust-button-tapped.png`, `agent-device-mangadex-row.png`.
`[VERIFIED]` The Extensions overflow always has Filter, **Install from file** and Extension stores; the local import row remains the store-unreadable fallback. `agent-device-extension-menu.png`.
`[VERIFIED]` Updates Refresh runs (Skipped: 216 · Failed: 3, then 217 · 3) and the header shows `1 second ago`; `RelativeDateTimeFormatter.dateTimeStyle = .named` replaces `in 0 seconds`. `agent-device-update-relative.png`.
`[IMPLEMENTED]` The local APK trust sheet waits for the document picker to leave the screen; `YKSheetController.present` defers behind a dismissing controller.
`[IMPLEMENTED]` `agent-device` drives the iPhone 11 in a foreground session (`open --relaunch --foreground`); refs work on Updates, More, Downloads and Recently Downloaded. The extension list falls back to the tree snapshot backend; checks there use screenshots.
`[VERIFIED]` The reconnect migration is implemented and ran: library 112 stub rows across 7 source ids → 43 across 2 (`3122156392225024195` ×41, `7309872737163460316` ×2); Mitaku 117 and OSOSEDKI 140 chapter/progress keys rekeyed; 529 download manifests, 19 stub → 3. The update strategy skips complete series and unread-chapter entries (0 new, 0 checked); it is not a source failure. After the extension batch (30 packages, Cursed NHentai 1.4.62 included), the next launch moved all 43 rows and 16 of the 17 reading stub sources; 4 SilentQuill mangas keep an id that the installed 1.6.2 build does not carry, and its old 1.4.34 APK is no longer on the releases.
`[NOTE]` The host cleared `/tmp`, including the read-only `/tmp/mihon-0.21.2` reference. The recorded Mihon evidence in `evidence/2026-10-22-mihon-parity/` and the Tachimanga comparison remain.

### Source reconnect migration — 26 Oct 2026

`[VERIFIED]` Implemented in `YKSourceReconnect.swift`, `YKSourceReconnectDownloads.swift` and the launch hook in `App.swift`; `tests/SourceReconnectCheck.swift` passes five consecutive runs (moves, collision, idempotency). A `stub#<stable>` entry reconnects when an installed source has `stableID == <stable>`.
The stored identity is `sourceID + U+001F + url` for a manga and for a chapter; every collection keys by it.
The migration runs once when the source list loads or after an extension install, and only for matched stubs:

1. `LibraryStore`: replace each matched entry with a new entry whose `sourceID` is the source's engine id
   (`package#index`); keep `mangaURL`, title, author, thumbnail, status, lastRead, unread and addedAt.
2. `YKReadingState`: rekey `mangas` and rewrite `YKManga.sourceID`; rekey `chapters` and rewrite each
   `YKChapter.sourceID`; rekey `progress`; rewrite the manga and chapter ids in `history` and `updates`;
   rekey `categoryIDs`, `mangaOptions`, `notes` and `fetchedAt`; update a `YKTrack` that names the old manga.
3. Collision: when the target id already exists, keep the target's records and take the later read state;
   never drop a library row that has no target.
4. Writes: the reading state first (atomic JSON with the existing `.bak`), then the library. Both are
   idempotent, so a re-run after a failed second write finishes the job. No reset and no delete.
5. Tests: host only. A synthetic state with one stub manga, its chapters, progress, history and update rows,
   category/option/note/fetched entries and a matching source; assert every key and nested id changes, no row
   is lost, a second run changes nothing, and a collision keeps the target.

Evidence: `evidence/2026-10-26-engine-repair/`.

### Download jobs rebuild — 26 Oct 2026

`[VERIFIED]` The 529 valid download manifests had no job rows, so Downloads reported 0 and Recently Downloaded was empty while the files existed. `YKDownloadReconcile.rebuild` joins the manifest chapter ids with the reading state, builds a completed `YKDownloadJob` for each unmatched id (state `complete`, pages = the manifest `pageCount`, `createdAt` = the manifest `completedAt`) and calls `YKDownloadManager.restoreCompletedJobs`, which appends by id and persists once. It runs after the reconnect in the launch hook and is idempotent. A manifest without a reading-state chapter stays unmatched; nothing is guessed.
Device: `downloads.json` holds 529 complete jobs; Recently Downloaded shows the groups with covers and counts (One Piece 84, One-Punch Man 18, Blue Lock 10, Red Blue 7, Slime 3, one-chapter entries). Screenshot `agent-device-jobs-recent.png`.

### Cloudflare interceptor replacement — 27 Oct 2026

`[VERIFIED]` MetaRT Hunter and Playmate Hunter died with `NoClassDefFoundError: Could not initialize class xyz.nulldev.ts.config.GlobalConfigManager`. The engine client added Suwayomi's `CloudflareInterceptor`, which resolves a check with a WebView and a FlareSolverr fallback and reads `suwayomi.tachidesk.server.ServerConfig`; that config has no usable root on iOS, so its initializer throws once and the JVM marks it erroneous for the process.
`[IMPLEMENTED]` `engine/src/main/java/eu/kanade/tachiyomi/network/interceptor/CloudflareInterceptor.java` replaces the class with the same public ABI. A 403 or 503 from a `cloudflare` server, or a `cf-mitigated: challenge` header, becomes an `IOException` that names the check; the app still refuses to solve a challenge, as the platform rule says. `scripts/compat-build-engine.sh` compiles the `network/interceptor` sources.
`[VERIFIED]` Host: Playmate Hunter 1.6.3 fails with the new message and no server-config error. Jar `2826b76a…`, `compat-check-modules` PASS, `check-http-compression` PASS (gzip and br decode, zstd not offered).
`[VERIFIED]` Device: global search "one piece" answers from 27 sources with 4 failures; both Cloudflare sources now read the honest check message, and Weeb Central and 3Hentai still return results. `evidence/2026-10-27-komikku/cloudflare-honest-error.png`.
`[NOTE]` Xasiat Albums answers HTTP 404 from its own server; that is upstream, not the engine.

### Categories: no hide, swipes on Library and Browse — 27 Oct 2026

The owner chose "no hide at all; swipes only" for Mihon 0.21.2 parity, after an interim build kept hide with a lock.
`[VERIFIED]` No hide control exists: a long press on a library tab opens nothing (`no-hide-longpress.png`), the Edit categories row menu holds Rename category and Delete category (`no-hide-row-menu.png`), and Security and privacy has no hidden-category row (`no-hide-security.png`).
`[VERIFIED]` `YKCategory.hidden` and `hidden_categories_lock` are deleted, and a `reading.json` that still carries the key decodes with it ignored and drops it on the next write.
`[VERIFIED]` Library swipes: a pan moves Default -> up to date -> binge -> hanga (`final-swipe-pan.png`), a fling moves on to gallery (`final-swipe-fling.png`), and the selected pill scrolls into view.
`[VERIFIED]` Browse swipes: Mihon 0.21.3 shows three tabs (Sources, Extensions, Migrate), so Browse holds three swipeable pages again (`browse-three-tabs.png`, `browse-migrate-tab.png`). The Migrate page hosts the migration list inline; More does not carry a Migrate row, because Mihon 0.21.3 keeps Migrate in Browse only (`mihon-0213-more.png`).
`[PARITY]` Live reference: `adb` shows `app.mihon` 0.21.3 on the connected phone. Its library uses text tabs with an underline (`mihon-0213-library.png`) and Browse spreads three tabs (`mihon-0213-browse.png`); `YKPills` gained a `.tab` style that matches both, and the library and Browse rows use it.
`[NOTE]` K08 Feed and K11 Coming updates / What's new are Komikku screens. Mihon 0.21.2 has no Feed frame in `design/INDEX.md`, so both stay outside the current Mihon 1:1 objective.
`[PARITY]` Checked against mihonapp/mihon v0.21.2: `LibraryTabs` is a `PrimaryScrollableTabRow` of `TabText(text, badgeCount)` over a `HorizontalPager`; `CategoryListItem` has rename and delete only, so Mihon has no category hide control.
`[IMPLEMENTED]` Two tab details now match Mihon: the system category tab is named `Default` (`label_default`), and `Show number of items` puts the category count inside each tab, like `getItemCountForCategory`. `pills-with-badges.png`.
`[FIXED]` The count bubble first broke the pill widths; the badge constraints now activate only while a count shows.
`[FIXED]` The category tab row vanished after the library search: `installTopBar` replaced the bar but never re-applied its height to the safe area, so the header sat under the bar and the tabs could not be tapped or swiped. `YKViewController.applyTopBarInset` is extracted and now runs at the end of `installTopBar` after the new bar lays out. This affects every screen that swaps its bar (library search and selection, detail selection, Browse tabs). Verified: after a search open and close the tabs are visible and a slow pan moves gallery → hanga. `pills-after-search-final.png`.
`[PARITY]` The library's Filter, Sort and Display sheets match `LibrarySettingsDialog.kt`: the five filter tri-states, all ten sort options, four display modes, the columns row, the five overlay toggles, the two tab toggles, and the three empty-state messages with Mihon's keys. `evidence/2026-10-27-categories/final-checks.txt`.
`[PARITY]` The chapter settings sheet matches `ChapterSettingsDialog.kt`: three tabs (Filter, Sort, Display), the filter order Downloaded → Unread → Bookmarked → Scanlator, the four sort modes, the two display modes, and the Set as default / Reset overflow. A missing chapter number now falls back to the source title, as Mihon does, instead of `Chapter ?`. `evidence/2026-10-27-categories/chapter-*.png`.
`[FIXED]` A failed download kept failing: `existingPage` treated a leftover `NNN.part` with an image header as a finished page, so the job skipped that fetch, reported success and then failed the page-list check. The reuse check requires an image extension now, and the error names the missing and extra page numbers. `evidence/2026-10-27-categories/download-retry-fixed.png`.
`[PARITY]` The History screen matches `HistoryScreen.kt` and the Updates screen matches `UpdatesScreen.kt`: every toolbar action, both empty states, the date headers, and all four history row actions.
Evidence: `evidence/2026-10-27-categories/`.

### Launch caching — 27 Oct 2026

The owner asked for LRU in-memory caching where the launch and the lists read the same data again, and for an Instruments launch measurement.
`[VERIFIED]` No repeated whole-file decode remains. `YKReadingStore.cachedState` decodes `reading.json` once per process and drops it only after a failed write. `LibraryStore` keeps its entries plus a file stamp, so a restore is never hidden. The reader page lists stay in `pageLists`.
`[VERIFIED]` Decoded images are already LRU: `YKImageLoader.coverMemory` and `.pageMemory` are `NSCache` with byte cost limits from `YoushikiPolicy`, and the reader effect cache has a page count and a byte limit.
`[DECISION]` No new cache is added. The ladder rule applies: a second cache would duplicate a hit path that already exists.
`[BLOCKED]` The Instruments `App Launch` trace: two record runs on the iPhone 11 reached the time limit but produced no trace bundle, and the tool did not return within 300 s. The timestamped `devicectl --console` fallback hung for more than 240 s on three runs. The existing in-app numbers stay the measurement: first frame 0.46–0.60 s, library content 2.16–2.31 s. The launch path did not change today. `evidence/2026-10-27-reader-menus/launch-attempt.txt`.

### History matches Mihon 0.21.3 — 27 Oct 2026

`[VERIFIED]` Mihon's History (`mihon-0213-history.png`): two round bar buttons, title-case "Today", and the chapter plus clock time on the second line.
`[IMPLEMENTED]` Our History uses the standard round bar buttons, drops the incognito eye (More owns the toggle), title-cases its sections, and merges the chapter, page and time into one line without a clock glyph.
`[FIXED]` A constraint on the removed third-line stack view raised "no common ancestor" and terminated the app on History; the orphan view, its constraints and two unused labels are gone.
`[VERIFIED]` iPhone 11: two round buttons, "Today", one chapter line with the time, trash per row (`history-screen.png`).
`[OPEN]` Our rows keep a hairline divider; Mihon's do not.

### Updates matches Mihon 0.21.3 — 27 Oct 2026

`[VERIFIED]` Mihon's Updates (`mihon-0213-updates.png`): three bar actions, a header with no disclosure, "Today" in title case, rows whose second line begins "• Chapter", and a filled check for a downloaded chapter.
`[IMPLEMENTED]` Our Updates drops the overflow menu, the header chevron, the title dot (it moves to the chapter line) and the accent check; section titles are title case. The removed actions keep their homes: preferences in Settings -> Library -> Global update, selection on a long press, the report on the header tap. `showSettings` and `beginSelection` are deleted.
`[VERIFIED]` On the iPhone 11: three actions, "Today", "• Chapter", theme-ink checks (`updates-screen.png`); a long press shows "1 Selected".
`[OPEN]` Mihon sets the last-updated line in italic and shows no "Skipped" line; our rows keep a divider and rounded covers.

### More matches Mihon 0.21.3 — 27 Oct 2026

`[VERIFIED]` Mihon's More (`mihon-0213-more.png`): two toggles, Download queue, Categories, Statistics, Data and storage, Settings, Support Us, About, Help; no top-bar action, no row chevron, icons in the title ink, and no Migrate row.
`[IMPLEMENTED]` Removed our top-bar gear, the Migrate row, the Share row and every settings-row chevron; the Incognito subtitle now reads "Pauses reading history"; row icons use `textPrimary`.
`[VERIFIED]` On the iPhone 11 the More screen matches that set and order (`more-mihon-rows.png`).
`[NOTE]` Kept on purpose: the header card and the accent toggle track.

### Library settings dialog tab row — 27 Oct 2026

`[VERIFIED]` Mihon's library dialog is a bottom sheet of Filter | Sort | Display TabRow tabs with a full-slot underline over checkbox rows (`mihon-0213-library-settings.png`).
`[IMPLEMENTED]` The dialog's tab row uses `YKPills(style: .tab)`; the three tabs spread as equal thirds.
`[VERIFIED]` On the iPhone 11: Filter bold with its underline, then Downloaded, Unread, Started, Bookmarked and Completed with square checkboxes (`library-settings-tabs.png`).
`[IMPLEMENTED]` The filter rows are plain, as Mihon draws them: no card, a 22 pt square checkbox with a 2 pt outline, an accent fill for included and excluded, and no row tint (`library-filter-plain-rows.png`). The Sources value row and the Reset button keep their card.

### Library overflow matches Mihon 0.21.3 — 27 Oct 2026

`[VERIFIED]` The phone's library overflow holds Update library, Update category and Open random entry only (`mihon-0213-library-overflow.png`).
`[IMPLEMENTED]` The Select and Updates summary rows leave our overflow. Selection starts on a long press; the update report stays reachable from the Updates screen, which already used the same sheet. `beginSelectionMode` and `presentUpdatesSummary` are deleted.
`[VERIFIED]` On the iPhone 11 the overflow lists three items, and a long press on a cover shows "1 Selected".

### Tab row and cover badges — 27 Oct 2026

`[VERIFIED]` Mihon 0.21.3 portrait (`mihon-0213-library-portrait.png`): centred text tabs in equal slots, the chosen tab bold with an underline across the whole slot, both weights in the theme ink; covers carry a white unread badge and a lighter download badge with dark text.
`[IMPLEMENTED]` `YKPills` `.tab` centres its label, draws the underline across the capsule and keeps the theme ink for both weights. `YKCoverCell` draws unread as the background ink on the theme ink, and downloads at 70 %.
`[VERIFIED]` Library on the iPhone 11: centred tabs with a full-slot underline and the white "2" badge (`library-badges-mihon.png`); Browse underlines Sources across its third.
`[IMPLEMENTED]` The continue-reading disc follows Mihon: a circle about 30 % of the tile width in the theme ink, shown when the entry has downloaded chapters. The screen passes the action, so a hidden badge preference cannot hide it.
`[VERIFIED]` The one downloaded tile in the gallery category shows the disc at its bottom right (`library-play-button.png`).

### Source rows: Latest and the pin — 27 Oct 2026

`[VERIFIED]` Mihon 0.21.3 portrait (`mihon-0213-browse-portrait.png`): every latest-capable source row shows a plain-text "Latest" before the pin. An earlier read of the landscape screenshot said otherwise; that was wrong.
`[IMPLEMENTED]` The Latest pill is back in Mihon's shape: plain text at 15 pt in `textPrimary`, no capsule (`YKMiniPill.setPlainStyle()`), 44 pt hit row, accessibility action restored.
`[VERIFIED]` Browse on the iPhone 11: icon, name, language, plain Latest and pin, with LAST USED, PINNED and MULTI (`browse-latest-restored.png`). The page tabs centre in their slots and the underline follows the label.

### Edit categories matches Mihon 0.21.3 — 27 Oct 2026

`[VERIFIED]` The connected phone runs `app.mihon` 0.21.3; its Edit categories shows a drag handle, the name, a pencil and a trash can per row, no counts, no Default row and a floating Add (`mihon-0213-categories.png`).
`[IMPLEMENTED]` `YKCategoryCell` is that row: handle, name, pencil and trash at 44 pt, bare background, no counts and no overflow menu. The Default row, the in-list Add row and the top-bar plus are gone; a floating Add pill opens the create sheet. A row tap does nothing; the pencil renames.
`[VERIFIED]` On the iPhone 11: the rows draw as above (`categories-mihon-rows.png`), the pencil opens Rename category with "binge" filled, and the Add pill opens Add category with an empty field.
`[NOTE]` Mihon's Add is white on black; ours uses the theme's brightest ink.

### Gallery is a photo grid — 27 Oct 2026

The owner: gallery must be a three-column grid like the Instagram explore page, each page keeps its own aspect ratio, no fixed ratio, no next-chapter separator, like the iPhone Photos gallery.
`[IMPLEMENTED]` `YKReaderStripView.gridColumns` packs the pages into a masonry grid: three columns, 2 pt gaps and no outer margin, each cell's height from `viewerNaturalSize` (fallback 1.4), each page placed in the shortest column. A `.transition` item takes no cell at all, so no chapter separator can appear. Pinch zoom is off in the grid; the strip keeps it.
`[IMPLEMENTED]` `topItemIndex()` no longer stops at the first cell below the viewport in a grid, because masonry frames are not ordered by y; it skips zero-height items, so a transition can never become the current page.
`[VERIFIED]` Device, iPhone 11, Hana Bunny chapter with 17 pages: three columns, mixed ratios, no separator, counter follows the scroll to 7 / 17 (`gallery-grid.png`).
`[UNVERIFIED]` A multi-chapter grid pass on the phone. The grid cannot render a separator by construction; the run is still open.

### Reader menus and download policy — 27 Oct 2026

The owner asked to anchor the options dropdown to its button, and to finish the gallery, download-ahead and delete-after-read reader features.
`[IMPLEMENTED]` Reader menus hang from the button that opened them: `YKReaderChromeView.anchorView` returns the visible More or Rotation button, and the menu card's trailing edge follows it. The page long-press menu now takes the press point from the viewer and opens beside the finger. `YKReaderPageView.onLongPress` and `YKReaderViewerDelegate.viewerDidLongPress(_:at:)` carry a point in 0...1.
`[VERIFIED]` Device: the More menu sits under the `…` button; the Rotation menu sits above its button; a long press at (150, 400) opens the page menu at that point. `evidence/2026-10-27-reader-menus/`.
`[SUPERSEDED]` Gallery mode joined chapters as one strip (`gallery-joined-chapter.png`). The owner rejected that: gallery is a grid, not a strip. See "Gallery is a photo grid" below.
`[IMPLEMENTED]` `YKReaderDownloadPolicy` holds the two reader policies: `ahead(after:chapters:amount:isDownloaded:)` returns the next `amount` chapters minus the ones that already have a file, and `slotTarget(index:slots:chapters:)` returns the chapter `slots` places behind. The reader uses both; `YKReaderViewController.complete` and `maybeDownloadAhead` no longer carry the rules inline.
`[VERIFIED]` `ReaderBehaviorCheck` now has 134 checks, including six for the two policies. The device `Auto download while reading` row offers Disabled, Next 2, 3, 5 and 10 chapters.
`[UNVERIFIED]` A full device read past 25 % of a chapter whose next two chapters have no file. The host check covers the selection rule; the enqueue path is the same one the bulk download uses.

### Chapter sort default — 27 Oct 2026

The owner asked for the chapter list to show the latest chapter first by default.
`[IMPLEMENTED]` The shipped default is `YKChapterSort.number` with `ascending = false`, so the highest chapter number is at the top. `YKChapterFlags`, `YKChapterDefaults`, both `readDefaults` call sites (`default_chapter_sort_by_source_or_number` = 1) and the reader feed default (`chapterSort` = 1) follow. The reader still reads oldest to newest, because `YKReaderChapterOrder` sorts ascending by number.
`[VERIFIED]` No migration: only 2 of 1,104 `mangaOptions` rows carry a stored `chapters.sort` (both number); every other title uses the new default. A stored choice still wins.
`[VERIFIED]` Device: Mushoku Tensei chapter list opens at Chapter 123, then 122. The Sort tab shows `By chapter number ↓`. `evidence/2026-10-27-chapter-sort/`.
`[VERIFIED]` `ChapterActionsCheck` now pins the shipped default (number, descending) and passes.

### Download queue check — 27 Oct 2026

The owner asked for a full bulk download of two mangas, a working background queue, and removal of the stale failed records.
`[VERIFIED]` Bulk download: DEAD Tube detail → Download → `Download from chapter…` → take. 63 queued 47 chapters. The queue header showed `Downloading 1 of 47`; Recently Downloaded grew 529 → 561; 18 chapters remained queued at the check. The row shows the live percentage and ring. `download-from-63-queued.png`, `download-queue-dead-tube3.png`.
`[VERIFIED]` The per-row menu offers Start downloading now, Pause, Resume, Retry (failed only) and Cancel. Cancel removes the record. `failed-menu.png`.
`[VERIFIED]` The queue pauses when the app leaves the foreground and resumes on return. The Resume pill and the overflow `Resume all` both change the header to `Downloading 1 of 18` and the in-flight chapter finishes. `queue-resumed.png`.
`[VERIFIED]` The three stale `Failed · The download record is missing or damaged` records were removed one by one with the row menu's Cancel. The queue then held only live jobs. `failed-records-cleared.png`.
`[VERIFIED]` Tokyo Ghoul:re needs no download: select all shows `181 Selected`, the download action is hidden and Delete is shown, so every chapter is already downloaded. The `All chapters` action correctly queues nothing. `tokyo-select-all.png`.
`[IMPLEMENTED]` Background: `YKBackgroundTasks` holds a `beginBackgroundTask` window and a `BGProcessingTaskRequest`. iOS can still suspend the app; the Downloads banner states that limit and the queue resumes on foreground.
Evidence: `evidence/2026-10-26-engine-repair/`.

### Extension platform stubs and store icons — 26 Oct 2026

`[VERIFIED]` The nHentai.com install failed at `createSources` with `java.lang.NoClassDefFoundError: android/util/LruCache`. The engine jar included only the Android stubs that engine classes reference, so the platform classes an extension calls were absent. `scripts/compat-build-engine.sh` now lists `android/` in `CLOSURE_PREFIXES`: the Suwayomi platform stubs (Application, Context, ContextWrapper, SharedPreferences, Uri, LruCache, TextView and the rest) ship in the engine jar, and the engine's own stubs override the duplicate names. The jar holds 17,170 classes (25 MB) and `compat-check-modules.sh` passes.
The load error now prints the full cause chain (`InvocationTargetException <- <real error>`), so the device shows the real failure instead of the wrapper.
Device: nHentai.com 1.6.2 and NHentai.xxx 1.6.11 download, trust, convert and load; their sources appear in Browse and their covers load. Hentai Cosplay 1.6.0 installs the same way.
`[VERIFIED]` The extension and source rows showed a placeholder tile because no view used the store `iconURL`. `YKExtensionIcons` keeps the package to icon map in `extension-icons.json` and one memory cache; the extension rows, the store search rows, the Browse source rows and the extension detail header use it. The Browse sources screen fetches the store indexes once when the catalog is empty. Screenshots `agent-device-icons-extensions3.png`, `agent-device-icons-sources.png` and `agent-device-ext-detail-icon2.png`.

---

## Current owner request — Komikku features, 27 Oct 2026

The owner asks for the features of Komikku (`github.com/komikku-app/komikku`, a TachiyomiSY and Mihon fork) in Youshiki, with that repository as the behaviour reference. This adds to the Mihon parity request, it does not replace it.

`[VERIFIED]` The Komikku tree holds 423 Kotlin files that Mihon v0.21.2 does not have. The feature list below comes from its README and that file diff.
`[VERIFIED]` Komikku is Apache-2.0. The app takes behaviour and strings, never Kotlin code.

### The slices

Each slice names what it covers and its limit.

| Id | Slice | State |
|---|---|---|
| K01 | Saved searches: save the current source query, chips above the results, tap to run, long press to delete, kept in the store and in backup | done, `evidence/2026-10-27-komikku/` |
| K02 | Bulk favourite: multi-select in a source result list, add many entries to the library at once with a progress banner | done without the duplicate scan and category dialog, `evidence/2026-10-27-komikku/` |
| K03 | Page previews on the entry screen (thumbnails of the first pages) | done on demand from the entry overflow menu, not inline, `evidence/2026-10-27-komikku/` |
| K04 | Auto theme colour from the cover, for the entry screen and the reader | entry screen wash done; reader follows the reader background setting, `evidence/2026-10-27-komikku/` |
| K05 | Panorama cover view | done: full cover viewer with close, share and zoom; the sheet keeps Save to Files, Share and custom cover, `evidence/2026-10-27-komikku/` |
| K06 | Source categories: user groups of sources | done, `evidence/2026-10-27-komikku/` |
| K07 | Sort tags: user tags on library entries | done: entry editor, library tag chip filter, reading.json and the reconnect carry them, `evidence/2026-10-27-komikku/` |
| K08 | Feed tab: latest entries across all sources, ordered by the user | planned |
| K09 | Library update error screen: per-title reason, retry and open; no migrate action yet | done, `evidence/2026-10-27-komikku/` |
| K10 | Hidden categories behind a biometric gate | withdrawn: Mihon 0.21.2 has no hidden category, and the owner chose "no hide at all; swipes only". The app keeps no hide control, no Hidden row and no lock. `evidence/2026-10-27-komikku/` |
| K11 | Coming updates and What's new screens | planned |

### Not planned, with the reason

- Sync favourites, Google Drive and WebDAV sync: they need a backend account the owner has not authorised.
- Discord rich presence: it needs an external app id and a socket; the app sends nothing out by default.
- Auto app update: no update path is authorised. A TestFlight upload stays a manual owner-requested step.
- Merged entries and range migration: they change the entry identity model; a separate decision is needed.
- Tracker 2-way sync and tracker metadata: the tracker APIs need keys and accounts the owner has not supplied.

### Wave 1 result — 27 Oct 2026

`[IMPLEMENTED]` K01 saved searches: one JSON string per source in preferences (`saved_searches.<sourceID>`) holding a name and a query; the chip row joins Popular, Latest and Filter; the save sheet uses Komikku's `save_search` strings and refuses a blank or taken name; a long press shows Komikku's delete message; the chip survives a relaunch.
`[IMPLEMENTED]` K02 bulk favourite: the source menu enters selection, a selection bar replaces the pills with count, select all, select inverse, add and close, chosen covers take a checkmark and a tint, add writes the library default category and skips entries already in the library, and the run exits selection.
`[VERIFIED]` Device, iPhone 11: save, run, delete dialog and persistence for K01; selection, count, add (In library 220 → 222) and cleanup back to 220 for K02. `evidence/2026-10-27-komikku/`.
`[PLANNED]` K02 still needs Komikku's duplicate scan, the category dialog and the toolbar progress slot.

### Rules for this request

- A Komikku slice keeps the app's house rules: UIKit, custom chrome, no new dependency, no owner data reset.
- A slice ships only with a device check on the iPhone 11 and an evidence entry.
- The Komikku reference is read-only. No Kotlin file enters this repository.

### TestFlight distribution — 27 Oct 2026

The owner created the App Store Connect record with app name `Komikku` and bundle id `app.farees.youshiki`, and asked for a TestFlight build.

- `[VERIFIED]` The display name is `Komikku`. The product name, module name and bundle id stay `Youshiki` and `app.farees.youshiki`.
- `[IMPLEMENTED]` `ITSAppUsesNonExemptEncryption` is false. The app uses OS and standard HTTPS encryption only, so the build needs no export compliance answer.
- `[VERIFIED]` Build `1.0 (1)` uploaded on 27 Oct at 15:11. It crashed on launch: `ClassLoader::lookup_vm_options` called a null `JIMAGE_*` pointer.
- `[VERIFIED]` Cause: the JVM finds its class-library natives by name with `dlsym`. A Release archive strips them. `-Wl,-all_load` and `-dead_strip` remove the unreferenced natives, and `STRIP_STYLE = all` (`strip -u -r`) removes them again from the export table. A Debug build keeps them, which is why the device builds passed.
- `[IMPLEMENTED]` Fix in `project.yml`: add `-Wl,-export_dynamic` to `OTHER_LDFLAGS`, and set `STRIP_STYLE` to `non-global`. The Release archive now exports `JIMAGE_*`, 606 `Java_*` and 203 `JVM_*` symbols.
- `[VERIFIED]` Build `1.0 (2)` runs on the iPhone 11 with the release-testing signature and shows the owner library. The JVM starts, loads the Webtoons extension JAR and opens the Library.
- `[VERIFIED]` Build `1.0 (2)` on the owner's iPhone 15 aborted twice: `SIGABRT` from `report_should_not_call` in `os::Posix::ucontext_get_pc`, called by `JVM_handle_bsd_signal`. One abort came with the app idle in `mach_msg`, one during a Core Animation commit.
- `[VERIFIED]` Cause: `os_cpu/bsd_zero` is the CPU port of the Zero build, and it defines `ucontext_get_pc`, `ucontext_set_pc` and `fetch_frame_from_context` as `ShouldNotCallThis`. `signals_posix.cpp:600` calls `ucontext_get_pc` for every signal the VM handles, before the SIGPIPE check. So any signal, a socket SIGPIPE included, kills the app.
- `[IMPLEMENTED]` `scripts/build-runtime.sh` now patches `os_bsd_zero.cpp` for `__APPLE__ && AARCH64` to read `uc_mcontext->__ss.__pc`, `__sp` and `__fp`. The Zero `frame` has no three-argument constructor, so the frame uses `frame()` with `set_sp` and `set_pc`. The script also reuses an existing host JDK image, because a new Xcode removes the SDK the old host configure recorded.
- `[VERIFIED]` Runtime rebuilt: `Vendor/OpenJDK.xcframework/ios-arm64/libdevice.a` is 28,285,592 bytes from 27 Oct 15:55, and `Runtime/lib/lib/modules` is rebuilt by jlink.
- `[VERIFIED]` Build `1.0 (3)` on the owner's iPhone 15 aborted when a failed-download notification was opened: `NSAssertionHandler` inside `-[UIApplication _performBlockAfterCATransactionCommitSynchronizes:]`, under the state-restoration commit, on a Swift concurrency thread. The main thread was idle in `mach_msg`.
- `[VERIFIED]` Cause: the notification response callback walked `UIApplication.shared.connectedScenes` and started navigation inside UIKit's transaction and state-restoration commit for the app transition that the tap causes.
- `[IMPLEMENTED]` The callback now only records the destination. `YKNotificationRouter` (main actor) holds a weak reference to the live `SceneDelegate`; `SceneDelegate.queueNotification` appends the destination and drains on the next main-queue block. The callback never touches UIKit and never navigates inside the delivery. A DEBUG argument `-YoushikiNotificationRoute` exercises the route.
- `[VERIFIED]` Build `1.0 (5)` on the iPhone 11: the debug route opened `YKDownloadsViewController` at 6.2 s, and the release build launches with the JVM and the owner library.
- `[VERIFIED]` Build `1.0 (6)` carries the 28 Oct change set: 42 Swift files across library, reader, settings and Browse. `ui-lint` exits 0, the archive exports `JIMAGE_*` 5 and `Java_*` 606, and the History screen renders with the owner data on the iPhone 11. Evidence: `evidence/2026-10-28-testflight-build-6/`.
- `[VERIFIED]` The owner reports that the new build lands in the internal TestFlight group by itself. The group has automatic distribution on, so a processed build needs no manual assignment.
- `[OPEN]` Builds `1.0 (1)` and `1.0 (2)` stay selectable in that group until the owner expires them. They crash.
- `[VERIFIED]` 14 Dec: build `1.0 (9)`, `59df045e-94aa-4ce8-bec4-b725b1cdca05`, is `VALID` and `IN_BETA_TESTING` for the internal group. It adds selectable app icons (Settings → Appearance → Display → App icon; eight alternates) and the uncommitted working tree since build 8. `[UNVERIFIED]` on a device: the iPhone 11 was `unavailable`. No `.pen` frame exists for the icon row and sheet. Evidence: `evidence/2026-12-14-testflight-build-9/`, `evidence/2026-12-14-app-icons/`.
- `[VERIFIED]` 14 Dec: build `1.0 (10)`, `1b02c631-3e11-4e53-b102-ac8b9c42cd0b`, is `VALID` and `IN_BETA_TESTING` for the internal group. It carries the combined UI fix pass (reader tall-page and next-chapter fixes included). `[UNVERIFIED]` on a device: host checks only (Debug build, `ui-lint` clean, `ReaderBehaviorCheck` 235). Evidence: `evidence/2026-12-14-testflight-build-10/`, `evidence/2026-12-14-ui-fix-pass/`.
- `[VERIFIED]` 14 Dec: build `1.0 (11)`, `28b624c5-3085-49b0-8c89-27e4d8c540dc`, is `VALID` and `IN_BETA_TESTING` for the internal group. It is build 10 plus the Gallery preview fix. `[UNVERIFIED]` here: no device install by the upload worker. Not an App Store approval. Evidence: `evidence/2026-12-14-testflight-build-11/`, `evidence/2026-12-14-gallery-fix/`.
- `[PLANNED]` External testing needs Beta App Review. Guideline 2.5.2 covers the extension code that runs in the JVM. Internal testing needs no review.

Evidence: `evidence/2026-10-27-testflight/`.

---

## Current owner request — full Mihon parity, 22 Oct 2026

The owner asks Youshiki to look and work like the connected Android Mihon app.
This request replaces the older MVP scope limits for features that Mihon includes.
The sections below this plan keep historical gate records. They do not limit this request.

### Reference and preservation

- `[VERIFIED]` The connected Pixel 10 runs `app.mihon`, Stable `v0.21.2`, dated `10/13/26 1:22 AM`.
- `[VERIFIED]` Its bottom bar has Library, Updates, History, Browse and More.
- `[VERIFIED]` The owner uses Catppuccin, a four-column library and a right-to-left default reader.
- `[VERIFIED]` The reader resumed One Piece, Chapter 1100, page 2 of 20 during inspection.
- `[VERIFIED]` Its manga detail shows metadata, genres, library state, release timing, tracking, WebView and chapter actions.
- `[VERIFIED]` Its source screen has Popular, Latest, Filter, display controls and search.
- `[VERIFIED]` The exact source tag is available read-only at `/tmp/mihon-0.21.2`.
- `[VERIFIED]` The older reference checkout is `0.19.7`. Do not use its defaults for this task.
- `[IMPLEMENTED]` The canvas has 50 new parity frames in section `bKXl0`. The design is not behavior proof.
- Preserve every existing owner library entry, chapter position, extension APK, signer and source setting.
- Never copy Android credentials into the app bundle. Never reset either phone.
- Import a real Mihon backup with a preview and a merge. Do not replace existing iOS data without consent.

Evidence: `evidence/2026-10-22-mihon-parity/`.
Design map: `design/INDEX.md`. Shared code contract: `local://youshiki-parity-contract.md`.
Full source inventories: `agent://MihonCoreMap`, `agent://MihonReaderSettingsMap` and `agent://YoushikiParityGapMap`.

### Platform rules

1. Keep the Mihon content, choices, states and data behavior. Use custom UIKit controls from the HouseUI kit.
2. Keep iOS keyboards, permissions, authentication, file pickers and share sheets native.
3. Use appear, foreground, writes and explicit update actions instead of Android pull-to-refresh.
4. Let iOS schedule background work. Persist each queue so a suspension cannot lose progress.
5. State public iOS API limits honestly. Do not claim screenshot prevention or guaranteed background execution.

The hidden system navigation bar, working swipe-back and root-only custom bottom bar remain mandatory.
The iOS app does not use Android package installers, Shizuku or battery exemption intents.
Their app-level jobs map to signed APK import, the private extension registry and iOS background settings.
Android-only hardware controls need a documented iOS action or a clear platform limit.
No telemetry, new dependency, widget, watch app, AI, Live Activity or backend enters this scope.

### Execution plan and estimates

These are engineering estimates in hours. They are not measured elapsed times.

| Work package | Hours | Depends on | Acceptance IDs |
|---|---:|---|---|
| Inspect devices and map current code | 6 | Connected phones | P01–P03 |
| Design and shared UIKit controls | 18 | Reference | P04–P09 |
| Data, preferences, image and cache services | 24 | Shared contracts | P10–P16 |
| Library, categories and query language | 30 | Data and design | P17–P29 |
| Browse, source search, filters and preferences | 24 | Engine catalogue operations | P30–P39 |
| Extensions, trust, stores and APK import | 24 | Engine import operations | P40–P49 |
| Manga detail, chapters, notes and migration | 32 | Data, images and browse | P50–P64 |
| Reader and every reader setting | 48 | Data, images and downloads | P65–P83 |
| Downloads and background reconciliation | 32 | Engine image operations | P84–P94 |
| History, updates, release schedule and statistics | 24 | Progress and chapter sync | P95–P103 |
| More, full settings and security | 30 | Shared controls and services | P104–P114 |
| Mihon backup, CSV, restore and local source | 36 | Stable source IDs and data | P115–P123 |
| Tracking login, binding, edit, sync and retry | 64 | Provider access and secure credentials | P124–P130 |
| Device comparison, errors, accessibility and records | 40 | Integrated product | P131–P138 |
| Total | 532 | Independent slices run in parallel | All |

Step 1 maps the real reference. Step 2 fixes the design and contracts.
Step 3 runs independent code slices with one owner per path.
Step 4 runs the integrated app and every acceptance path on the iPhone 11.
Step 5 records actual results and exact owner-only blockers.
No package passes because a button exists, a design renders or a build compiles.

### Flat parity acceptance list

Each unchecked row remains `[PLANNED]` until the audit names a code path and observed check.
The exact source inventories define the options and edge rules inside each row.

| ID | Required behavior |
|---|---|
| P01 | Read the installed Android version and record actual root screens. |
| P02 | Record actual themes, reader controls, source actions and manga actions. |
| P03 | Map every current Youshiki path and preserve the working extension repair. |
| P04 | Add editable design frames for every feature family without changing unrelated designs. |
| P05 | Match the actual Catppuccin palette, typography, covers and spacing. |
| P06 | Show Library, Updates, History, Browse and More with correct badges. |
| P07 | Keep independent navigation stacks and functional root re-taps within the house rules. |
| P08 | Follow an interactive pop and restore the bottom bar after a cancelled pop. |
| P09 | Use shared accessible custom controls and edge-attached sheets. |
| P10 | Decode old library data without loss and use one shared actor for its writes. |
| P11 | Persist manga metadata, chapter lists, progress, notes, categories, history and updates. |
| P12 | Persist app and source preferences with valid defaults and bounds. |
| P13 | Open a saved manga after cold launch without visiting Browse first. |
| P14 | Fetch real covers through the source client and show them in every relevant screen. |
| P15 | Bound decoded images and cache files and clear only the requested cache. |
| P16 | Preserve data after corrupt input, write failure, interrupted work and container path changes. |
| P17 | Open library entries and resume the next unread chapter. |
| P18 | Support compact grid, comfortable grid, cover-only grid and list. |
| P19 | Save portrait and landscape columns, including Auto and large-text layouts. |
| P20 | Show accurate unread, download, language, local and resume badges. |
| P21 | Support all ten library sorts, direction, ties and stable random ordering. |
| P22 | Support every tri-state library filter and their AND rules. |
| P23 | Apply downloaded-only mode without claiming uncached content exists. |
| P24 | Create, rename, delete and reorder categories without changing unrelated assignments. |
| P25 | Support category tabs, counts, defaults, per-category sort and mixed assignments. |
| P26 | Support the current library query grammar, fields, dates, numbers, quotes and boolean operators. |
| P27 | Support selection, range selection, select all and invert. |
| P28 | Apply bulk category, read, bookmark, download, migration and removal actions correctly. |
| P29 | Show distinct empty, filtered, search-error and file-error states. |
| P30 | Separate Browse Sources and Extensions, with Migrate on the More screen as Mihon has it. Migrate moved out of the Browse pill row on 27 Oct (`evidence/2026-10-27-komikku/more-with-migrate.png`). |
| P31 | Apply source language, content, enabled, pinned and last-used settings. |
| P32 | Search across eligible sources with per-source loading, results, error and cancellation states. |
| P33 | Apply global-search pinned/all and results-only choices. |
| P34 | Fetch real Popular and Latest listings from each source. |
| P35 | Search a source with pagination, deduplication and correct has-next-page behavior. |
| P36 | Support catalogue display modes and hide-in-library filtering. |
| P37 | Render, reset, edit and apply every supported source filter type. |
| P38 | Render real source preferences and persist accepted values through its own preference store. |
| P39 | Open a source website without bypassing a login, paywall or challenge. |
| P40 | List installed, untrusted, failed, updateable and available extensions accurately. |
| P41 | Search extensions by the current comma-separated name, source, URL and ID rules. |
| P42 | Add, refresh, inspect and remove extension stores with explicit signer information. |
| P43 | Import an unchanged APK from Files and show metadata before code load. |
| P44 | Require explicit package and signer trust before conversion and execution. |
| P45 | Report real import phases and preserve the old version after failure. |
| P46 | Reject a signer change, unsupported library, unsafe archive and version downgrade. |
| P47 | Update one or all matching-signer extensions without losing source settings. |
| P48 | Enable sources, package incognito and source preferences from extension details. |
| P49 | Confirm removal or trust revocation and preserve other packages and library data. |
| P50 | Show real covers, author, artist, status, source, genres and expandable description. |
| P51 | Add to the library with duplicate and category rules and confirm removal. |
| P52 | Show actual next-update state and save a custom release interval. |
| P53 | Support cover view, save, share, custom cover and custom-cover removal. |
| P54 | Edit and persist notes with formatting actions and no silent write loss. |
| P55 | Show chapter number/name, scanlator, upload date, progress, read and bookmark state. |
| P56 | Support read, downloaded, bookmark and scanlator filters. |
| P57 | Support source, chapter-number, upload-date and alphabetical chapter sorts. |
| P58 | Support chapter display defaults, reset and apply-to-library choices. |
| P59 | Show actual missing-chapter gaps without inventing chapter rows. |
| P60 | Support chapter selection, select all, invert and mark previous read. |
| P61 | Apply configured chapter swipe actions and download state actions. |
| P62 | Support next 1, 5, 10, 25, unread and bookmarked bulk downloads. |
| P63 | Share or copy source URLs and search titles, authors and genres. |
| P64 | Migrate selected titles with source selection, flags, progress matching and confirmation. |
| P65 | Resolve per-title Default to the global reader setting. |
| P66 | Read left-to-right, right-to-left and vertical paged modes. |
| P67 | Read long strips and long strips with gaps. |
| P68 | Preserve the current chapter and page during mode and size changes. |
| P69 | Support pinch, double tap, pan, scale type and zoom-start choices. |
| P70 | Apply all tap-zone layouts and horizontal/vertical inversion choices. |
| P71 | Show and hide reader chrome, seek pages, change chapters and select a chapter. |
| P72 | Show correct page counters and actual loading, error and retry states. |
| P73 | Save position, completion and real reading time and resume after cold launch. |
| P74 | Apply incognito, duplicate, skip-read and skip-filtered rules. |
| P75 | Show previous/next chapter transitions and correct boundaries. |
| P76 | Bound prefetch and decoded pages and respond to memory pressure. |
| P77 | Apply rotation, fullscreen, safe-area, background and keep-screen-on choices. |
| P78 | Apply crop borders, side padding, landscape zoom, spread split and spread rotation. |
| P79 | Apply brightness, color blend, grayscale and inversion controls. |
| P80 | Apply page animation, flash and tap-zone hint settings. |
| P81 | Support page save/share and custom-cover page actions. |
| P82 | Use downloaded or cached pages without a network call. |
| P83 | Expose accessible page and chapter actions without claiming OCR or page text. |
| P84 | Persist a real chapter download queue and real page counts. |
| P85 | Start, prioritize, reorder, pause, resume, retry and cancel queued work. |
| P86 | Enforce network, Wi-Fi, storage and concurrency settings. |
| P87 | Keep partial files private and publish complete chapters only after all files exist. |
| P88 | Recover the queue after process death and report missing or corrupt files. |
| P89 | Produce directory or CBZ downloads with real ComicInfo metadata. |
| P90 | Apply tall-image splitting and file-name policy. |
| P91 | Apply delete-after-read, bookmarks and excluded-category rules. |
| P92 | Apply new-chapter downloads, category rules and reader download-ahead. |
| P93 | Keep downloaded chapters after cache clear and cold offline launch. |
| P94 | Reconcile background work with expiration and foreground resume. |
| P95 | Group history by actual read date with search, resume and detail actions. |
| P96 | Confirm one-title or all-history removal without deleting reader progress. |
| P97 | Sync library chapters by URL and preserve read/bookmark state through source changes. |
| P98 | Record real updates, unseen counts, filters and chapter selection actions. |
| P99 | Apply manual, category and scheduled update restrictions. |
| P100 | Show actual last-update results, skipped reasons and per-source failures. |
| P101 | Show the upcoming release schedule from real stored release data. |
| P102 | Show statistics from real library, chapter, download, tracker and history state. |
| P103 | Refresh metadata and covers only through the requested actions and settings. |
| P104 | Match More actions, queue state, downloaded-only and incognito modes. |
| P105 | Implement every settings group and its searchable title/subtitle paths. |
| P106 | Apply all appearance, date, time, language and tablet-layout settings. |
| P107 | Connect Library, Reader, Downloads and Browse settings to actual behavior. |
| P108 | Connect Data, Tracking, Security and Advanced settings to actual behavior. |
| P109 | Protect credentials in Keychain and require authentication for protected changes. |
| P110 | Apply biometric lock delay and cover private content during app switching and capture. |
| P111 | State the iOS screenshot limit and never claim Android FLAG_SECURE behavior. |
| P112 | Apply notification privacy and user permission choices. |
| P113 | Show real diagnostics, runtime results, logs and safe clear/reset actions. |
| P114 | Show accurate app version, licenses, privacy, help and update information. |
| P115 | Read and write real gzip/protobuf Mihon .tachibk backups. |
| P116 | Preview missing sources and trackers and restore selected options by merge. |
| P117 | Preserve categories, chapter state, history, notes, viewer flags and tracking records. |
| P118 | Merge public app/source preferences and extension stores without importing credentials by default. |
| P119 | Run manual and scheduled backups with durable files and bounded retention. |
| P120 | Export correctly quoted CRLF CSV with the selected metadata columns. |
| P121 | Import local directories and supported comic archives with safe bounds and page order. |
| P122 | Read local-source metadata and covers and show local titles in the same library and reader. |
| P123 | Expose storage selection, space use, cache clear and download storage without data loss. |
| P124 | Implement each of the twelve v0.21.2 tracking providers with its actual authentication method. |
| P125 | Search and bind tracking records and edit their supported fields. |
| P126 | Respect provider status, score, dates, privacy and total-chapter rules. |
| P127 | Sync completed reading and configured mark-read actions with real authenticated responses. |
| P128 | Persist and retry failed tracking changes without losing the local state. |
| P129 | Bind Komga, Kavita and Suwayomi only to matching real source/server records. |
| P130 | Authenticate logout or account changes safely and remove only the selected credentials. |
| P131 | Build with Swift 6, strict concurrency, the correct team and zero warnings. |
| P132 | Run the storage, codec, engine and new behavior checks. |
| P133 | Exercise Weeb Central and NHentai.to search on the final iPhone build. |
| P134 | Compare actual Android and iOS screens, controls, states and gestures. |
| P135 | Exercise persistence, error paths and a cold offline reader. |
| P136 | Exercise light/dark, largest text, VoiceOver and Reduce Motion on the actual surface. |
| P137 | Keep evidence for measured results and name every unexercised or blocked criterion. |
| P138 | Update PLAN, AUDIT and AGENTS to match the final tested code. |

### Shared implementation decisions

Use the existing Foundation JSON writer and one shared actor per data file.
Keep `library.json` schema 1. Put chapter state and metadata in a separate versioned reading store.
Use Foundation UserDefaults for public app preferences and Keychain for credentials.
Keep the existing JNI queue and actual extension clients. Add typed native records, not a second source implementation.
Use ImageIO for native image decode and zlib/protobuf wire reading for the existing backup format.
A new archive codec or tracker dependency needs the owner's approval before it enters the app.
Store persistent file references relative to the data root. A signed reinstall changes the container path.
Preserve source-relative manga URLs and opaque page request values.
Use source stable IDs for Mihon restore. Keep current package-and-index IDs for existing saved iOS entries.
Each code owner reads its complete v0.21.2 source inventory. No owner can drop an option as “later”.
Workers skip builds and device actions. The parent owns the integrated gates and final result.

### Integration checkpoint — 23 Oct 2026

Step 4 of 5 remains blocked. The code is integrated, but full parity does not pass yet.
The latest strict Swift 6 device build and UIKit lint pass. The signed install keeps the app data.
The latest app launch and UI runner launch fail the iOS developer-trust check while the phone is offline.
Restore the iPhone network before another launch. Trust the personal Developer App in Settings if iOS requests it.
Never uninstall the app to repair trust.

| Acceptance area | Code and observed proof | Remaining device proof |
|---|---|---|
| P01–P09 reference, design and shell | Mihon v0.21.2 reference, 50 new canvas frames, five native roots, push/pop and root-only bar | Every interactive cancellation and final visual comparison |
| P10–P16 data, preferences and images | Reading-store recovery, real page/cover decode, cache checks and owner-data merge | Every preference on the actual surface |
| P17–P29 Library | 24 real entries, title query, numeric downloaded/unread badges and preserved prior favorites | The final Continue fix, remaining category, selection, sort and filter paths |
| P30–P39 sources | Weeb Central actual UI search plus both source API searches and filter trees | Final NHentai.to surface, global search and remaining source settings |
| P40–P49 extensions | Original APKs remain, signed fixture and source HTTP checks pass | Every store, install, update, revocation and removal surface |
| P50–P64 details and chapters | Real detail, 1,196 chapters, restored progress and shared chapter-action checks | Remaining actions, migration and error surfaces |
| P65–P83 reader | All five modes, correct RTL tap movement, centered pages, seek controls and double-tap zoom on the iPhone | Pinch on hardware, every setting, final tint and accessibility |
| P84–P94 downloads | 529 actual device archives and manifests match exact paths, bytes and chapter IDs | Native rescan after three case corrections, cold offline read, queue and policy surfaces |
| P95–P103 history and updates | Actual imported History, real Statistics and empty Updates surface, 24 update assertions | Final downloaded total, schedules and completed update results |
| P104–P114 settings and security | Settings code, preference checks, lock/privacy checks and actual More surface | Every settings group, owner authentication and OS-owned permission paths |
| P115–P123 backup and local files | Two actual Files previews and merge restores, production backup checks and archive checks | Remaining exports, automatic backup and local-reader surfaces |
| P124–P130 tracking | Twelve adapters, bounded real HTTP checks, credential and state checks | Real provider accounts, client registrations and private servers |
| P131–P137 acceptance and evidence | Strict build, UIKit lint, host checks, source API smoke and recorded device screens | Light mode, largest text, VoiceOver, Reduce Motion, offline and remaining errors |
| P138 records | PLAN, AUDIT, AGENTS and evidence describe observed results and blockers | Update these records after the blocked checks run |

The actual backup merges 23 Android favorites without removing either prior iOS favorite.
The result has 24 favorites, 427 metadata records, 14,605 chapters, 1,804 history records and 14,586 progress records.
Nine recovered chapter URLs come from the original ComicInfo metadata. The metadata-only restore adds no favorites.
All prior chapter identities remain. Temporary reader progress, history and per-manga mode changes are removed.
The Incognito preference file again contains `false`. Its next runtime surface check remains open.

The iPhone holds 529 complete CBZ files with 4,154,359,259 archive bytes.
Their manifests cover 12,356 source-page positions and 12,357 image files, including one split page.
The host CRC and image-byte checks pass. Device file checks match every exact path, size and chapter identity.
Five incomplete Android folders remain separate in `Documents/Mihon-incomplete`. They are not complete downloads.
The last native scan reports 526 before three path-case corrections. A native result of 529 remains unverified.
Android disconnected before its remaining queue states could be checked.

The reader host check now passes 125 checks. The chapter update check passes 24 assertions.
The actual source API smoke returns five Weeb Central results and 24 NHentai.to results.
The current JVM archive still needs the iOS 26.2 device override. The source project keeps its fixed iOS 18 target.
Two legacy JVM notices remain. A compiler-warning-free build does not mean a warning-free JVM run.

Evidence: `evidence/2026-10-22-mihon-parity/device-data-check.json`, `ios-api-smoke-published-downloads.txt`,
`ios-api-smoke-reader-modes.txt`, `observations.txt` and the actual `ios-*.png` screens in that directory.
The owner must restore network and developer trust before the remaining iPhone checks.
The owner must reconnect Android for its incomplete queue comparison.
Private tracking checks require the owner's accounts, provider client registrations and server access.
Physical iOS automation does not support a pinch gesture. The owner must check that gesture on the phone.
Save the updated `.pen` file with Cmd+S.

### Integration checkpoint — 24 Oct 2026

`[VERIFIED]` The iPhone 11 accepted signed installs again with network restored. Team `JVVUN7BSSF`, data preserved, no uninstall.
`[VERIFIED]` The strict device build passes with warnings as errors, and `ui-lint` is clean before every install.
`[VERIFIED]` The source catalogue now shows real titles again. The compact, comfortable and list modes all render real Weeb Central data.
`[VERIFIED]` Global search opens a real result row and the source header. The blocking overlay is gone.
`[VERIFIED]` The source menu hides Source settings for a non-configurable source and keeps the three real switches for a configurable one. One toggle round-tripped and was restored.
`[VERIFIED]` A cancelled and an applied source-filter sheet both leave the pushed catalogue with its hidden bottom bar and its results.
`[VERIFIED]` At accessibility XXXL the source catalogue uses two columns, list rows size from their text, and every verified input grows: global 58, source 58, Library 51, filter author 54.5, extension 51 and category name 54.5 pt. Both pill rows measure 71 pt.
`[VERIFIED]` The shared value rows put the value under the title, the shared toggle measures 51 × 31 pt, and the Settings value row keeps its full tap target. Pressing that value area opened Edit categories on the phone.
`[VERIFIED]` The native self-check keeps 13 PASS lines, 529 published downloads, 13 sources and 24 Library entries, and still decodes 20 local pages without a source HTTP call.
`[IMPLEMENTED]` The source language list now resolves `zh-Hans` and `zh-Hant` through `Locale.localizedString(forIdentifier:)`. The host mapping gives "Chinese, Simplified" and "Chinese, Traditional". Its device label is `[UNVERIFIED]`.
`[DESIGN]` `VptVA` (source accessibility layout) and `f5RvXP` (value row) are on the canvas. The owner still needs Cmd+S.

`[BLOCKED]` The iPhone 11 disconnected during the run. The host now lists a different iPhone (`E5E3C6AD-…`).
Two small restorations need the gate device: pin Weeb Central again so `yk.pinned_catalogues` is back to its two IDs, and delete `Runtime/shared_prefs/source_2522335540328470744.json`, which this check created with the default `showAuthorsNotes: false`.
The display-mode check added `yk.pref_display_mode_catalogue = COMPACT_GRID`, equal to the previous default, and `yk.hidden_catalogues = []`. The Updates badge counter changed from 1 to 0. The Incognito surface reads Off; its file readback is open.
Still open: the native 529 rescan, the cold offline reader on this build, category and selection paths at normal size, dark-mode and light-mode review of every changed row, VoiceOver, Reduce Motion, hardware pinch, private tracking accounts, the Android queue comparison, the iPad run and the full P01–P138 list.
A design frame is not behaviour proof. The device checks above are the proof.
Evidence: `evidence/2026-10-22-mihon-parity/ios-harness-a11y-checks.txt`, `ios-harness-settings-native-probe.txt`, `ios-harness-controls-native-probe.txt` and the named `ios-*.png` screens.

### Integration checkpoint — 26 Oct 2026
`[VERIFIED]` Library category pan: left and right move one category, the grid follows the finger, a diagonal pan switches without scrolling the new grid, and a vertical drag scrolls without a switch.
`[VERIFIED]` Browse pans Sources ↔ Extensions · 30 in both directions with a crossfade.
`[VERIFIED]` The Display sheet's Show category tabs switch hides and shows the pills and survives a cold relaunch in both states.
`[VERIFIED]` Strict device build passes with 0 Swift warnings and `ui-lint` exit 0.
Evidence: `evidence/2026-10-26-engine-repair/pan-lib-*.png`, `pan-browse-*.png`, `pan-toggle-off-relaunch.png`, `pan-toggle-on-relaunch.png`.
`[IMPLEMENTED]` Reduce Motion guards cover the category pan, the Browse crossfade and the reader toast, flash, double-tap zoom and offset scrolls.
`[VERIFIED]` Light mode renders on the Library, Browse, Settings hub and Appearance. The Appearance note now reads `The default is Catppuccin dark.` Evidence: `evidence/2026-10-26-engine-repair/light-review-*.png`.
`[VERIFIED]` The Display sheet matches Mihon: four modes (Compact grid, Comfortable grid, Cover-only grid, List), `Items per row`, `Overlay` with five toggles in Mihon order, `Tabs` with two. Settings and source search use the same labels. Evidence: `evidence/2026-10-26-engine-repair/display-*.png`.
`[VERIFIED]` The Filter tab lists Downloaded, Unread, Started, Bookmarked, Completed and the Sort tab lists the nine Mihon keys in Mihon order with the labels `Last update check` and `Unread count`. Evidence: `filter-mihon-order.png`, `sort-mihon-order2.png`.
`[VERIFIED]` The library overflow starts with Update library, Update category, Open random entry in Mihon order. Evidence: `library-overflow-mihon.png`.
`[VERIFIED]` The Updates toolbar carries Filter, Upcoming, Update library and More, and the bar updates in place so the safe-area inset holds at 100 pt. Evidence: `updates-toolbar-mihon3.png`.

## Current search repair — 22 Oct 2026

`[VERIFIED]` Both installed extensions failed when `com.squareup.zstd.JniZstdKt` could not initialize on `darwin/aarch64`.
The engine now uses `engine/src/main/java/okhttp3/CompressionInterceptor.java` to negotiate only codecs that the runtime can load.
Brotli and gzip work. The replacement keeps the existing OkHttp ABI, caller headers, cookies and TLS checks.
It does not change either extension APK.

- Weeb Central 1.6.25 returned 5 results in each of two searches. One Piece was present.
- NHentai.to 1.6.10 returned 24 results in each of two neutral-query searches.
- Both normal search screens showed those results on the iPhone 11.
- One Piece was added through its bookmark button. Library showed it immediately and after a cold launch.
- The saved library file survived the relaunch unchanged. The installed extension index also stayed byte-identical.
- The library store now reads the file on each action. Screen-local caches cannot hide another screen's write.
- Bookmark writes run one at a time. Read or write failures no longer silently clear the displayed library or bookmark state.

Evidence: `evidence/2026-10-22-search-repair/result.txt`, `device-probe.txt`, the library JSON copies and the screenshots in that directory.
Checks: `scripts/check-storage.sh`, `ENGINE_JAR=Java/YoushikiEngine.jar scripts/check-http-compression.sh`, the module gate and ui-lint pass.
The signed check build uses `IPHONEOS_DEPLOYMENT_TARGET=26.2` to match the existing JVM archive on iOS 26.5.
The final build has no compiler or linker warnings. `project.yml` stays unchanged. This does not prove support below iOS 26.2.


## Sources of truth

| Item | Location | State |
|---|---|---|
| Product decisions | `local://youshiki-contract.md` | Fixed. Read it first. |
| Supplied method | `local://paste-1.md` | Input. The plan refines it. |
| Design file | `youshiki.pen` (repo root), frame ids in `design/INDEX.md` | 95 original owner frames remain. The parity section adds 50 frames and shared component previews. Use Pencil MCP only. The owner must save with Cmd+S. |
| Local Mihon reference | `/tmp/mihon-0.21.2` | Read-only source for the connected Android Mihon v0.21.2 behavior and extension ABI. The older checkout is not the current reference. |
| Latest Mihon release | `https://github.com/mihonapp/mihon/releases/tag/v0.21.2` (13 Oct 2026), commit `9612d955db3165e1578fdf9ff19ca9b7762c4a46` | Pinned latest. Its extension API is 1.6. |
| Extension ABI, old | `https://github.com/tachiyomiorg/extensions-lib` tags `1.4.4` and `1.5` | Compile-time stub library for 1.4/1.5 APKs. |
| Extension ABI, current | Mihon `source-api/src/main/kotlin/eu/kanade/tachiyomi/source/` at `v0.21.2` | 1.6 API. |
| Runtime | `https://github.com/openjdk-mobile/ios-tools` commit `2f0a489b48cdb13901185be051004f7a9c23bf14`; artifacts listed in the contract | Static `OpenJDK.xcframework`, `java_bundle-device`. |
| Gate 0 evidence | `evidence/iphone11-runtime-probe.txt`, `evidence/iphone11-runtime-probe.png` | `[VERIFIED]` 6/6. |
| APK conversion | `de.femtopedia.dex2jar:dex-translator:2.4.38` | Apache-2.0 fork. `[VERIFIED]` java.base only. |
| APK manifest | `net.dongliu:apk-parser:2.6.10` | Apache-2.0. Needs `java.xml` for resource lookup. |
| APK signer | `com.android.tools.build:apksig:9.4.0` | Apache-2.0. `[VERIFIED]` java.base only. |
| Dependency versions | Suwayomi `v2.4.2366` `gradle/libs.versions.toml` | Reference only. Verify each artifact before use. |
| Apple rules | `https://developer.apple.com/app-store/review/guidelines/` | Checked 22 Oct 2026. Section 2.5.2 and 4.7 apply. |
| Probe build | `scripts/build-probe.sh`, `engine/probe/` | Parent-owned diagnostic. Do not edit. |

### Facts checked on 2026-10-22

1. `[VERIFIED]` Gate 0 passes on the physical iPhone 11. The first run passed 6/6 on the upstream snapshot; the current source-built runtime passes 10/10, adding `java.logging`, `java.xml`, `jdk.unsupported` and `jdk.zipfs` checks (see fact 34). Evidence is `evidence/iphone11-runtime-probe.txt`.
2. `[VERIFIED]` The runtime booted with `java.base` and reports `MODULES="java.base"` in `Runtime/java_bundle-device/release`. The app bundle layout is `<App>.app/lib/lib/modules`, and `java.home` is `<App>.app/lib`. The parent added `conf/security/java.security`, `conf/security/policy`, `conf/net.properties` and `cacerts`.
3. `[VERIFIED]` The class probe reports `ClassNotFoundException` for `java.util.logging.Logger`, `javax.xml.parsers.DocumentBuilderFactory`, `java.util.prefs.Preferences` and `java.awt.image.BufferedImage`. It reports `sun.security.ec.SunEC` as available.
4. `[VERIFIED]` The workspace has no product UI. `Youshiki/App.swift` sets `RuntimeProbeViewController` as the root. `Youshiki/RuntimeBridge.m` creates one JVM and runs the probe. There are no screens, stores, tests, engine APIs or APK fixtures in the workspace.
5. `[VERIFIED]` `project.yml` sets bundle id `app.farees.youshiki`, team `JVVUN7BSSF`, iOS 18.0, Swift 6 with complete concurrency, device family 1 and 2, no storyboards, and links `Vendor/OpenJDK.xcframework`.
6. `[VERIFIED]` The local Mihon checkout is at commit `ed3b5305` (8 Apr 2026). Its `ExtensionLoader` accepts lib versions 1.4 to 1.5 and uses metadata keys `tachiyomi.extension.class`, `tachiyomi.extension.factory`, `tachiyomi.extension.nsfw`.
7. `[VERIFIED]` Mihon `v0.21.2` (13 Oct 2026) accepts lib versions `1.4` and `1.6` (`SUPPORTED_LIB_VERSIONS`). It reads `tachiyomix.name`, `tachiyomix.extensionLib` and `tachiyomix.contentWarning` when present. Its release note says this is the last major release that supports Tachiyomi 1.4 extensions.
8. `[VERIFIED]` The pinned 1.6 `Source` interface has `getPopularManga`, `getLatestUpdates`, `getSearchManga`, `getMangaUpdate` and `getPageList`. It no longer has `getMangaDetails` or `getChapterList`. Its `HttpSource` keeps the old `fetch*` bridges and protected `*Request`/`*Parse` methods.
9. `[VERIFIED]` apksig 9.4.0 verifies all four archived 1.4 APKs. They share signer SHA-256 `7ce04da7773d41b489f4693a366c36bcd0a11fc39b547168553c285bd7348e23` (CN=Javier Tomás). Trust is per package plus signer, so this does not trust one package when another is imported.
10. `[VERIFIED]` An archived unchanged 1.4.13 Kavita APK (`tachiyomi-all.kavita-v1.4.13.apk`, SHA-256 `ba0e7b69ad3bedef41437a5ea2eaaf5f33c1e7ec78cd9fcd35ef1732c1622983`) declares `tachiyomi.extension`, source class `.KavitaFactory`, version name `1.4.13`, and one `classes.dex`. Its bytecode overrides `fetchMangaDetails`, `fetchPageList`, `fetchPopularManga`, `fetchSearchManga`, `fetchLatestUpdates` and the `*Parse` methods. It does not override `getMangaDetails` or `getChapterList`. It references `Source`, `SourceFactory`, `HttpSource`, `ConfigurableSource`, `UnmeteredSource`, `NetworkHelper`, `InjektKt` and `androidx.preference.*`.
11. `[VERIFIED]` Current Keiyoushi extensions declare lib version `1.6` and use `compileOnly` for OkHttp, Okio, Jsoup, injekt, coroutines, serialization and QuickJS. The app must supply these classes at runtime. Extensions do not bundle them.
12. `[VERIFIED]` `jdeps` on the pinned jars gives this module use:
    - `dex-translator-2.4.38`: `java.base`.
    - `apksig-9.4.0`: `java.base`.
    - `okhttp-jvm-5.5.0`: `java.base`, `java.logging`.
    - `okio-jvm-3.18.2`: `java.base`, `java.logging`.
    - `rxjava-1.3.8`: `java.base`, `jdk.unsupported`.
    - `kotlinx-coroutines-core-jvm-1.11.0`: `java.base`, `java.instrument`, `jdk.unsupported`.
    - `jsoup-1.23.2`: `java.base`, `java.xml`, but only `org.jsoup.helper.W3CDom` uses `javax.xml`.
    - `apk-parser-2.6.10`: `java.base`, `java.xml`, in `ResourceFetcher`.
13. `[VERIFIED]` `de.femtopedia.dex2jar:dex-translator` is the artifact behind the Suwayomi pin `dex2jar = "2.4.38"`. The plain `com.googlecode.dex2jar` group has no Central release.
14. `[VERIFIED]` `Dex2jar.to(Path)` writes a ZIP only when a ZIP `FileSystemProvider` exists. It writes class files directly when the path is an existing directory. `jdk.zipfs` is not in `java.base`.
15. `[VERIFIED]` This Mac has Xcode 26.3 (build 17C529), XcodeGen, JDK 27, no `kotlinc`, and 69 GiB free. The low-disk note in the contract no longer applies.
16. `[VERIFIED]` The iPhone 11 UDID is `00008030-001524113E51402E`, iOS 26.5, wired and booted. The parent reports that `agent-device` works with this UDID and a fresh state directory, and does not recognize the CoreDevice ID.
17. `[VERIFIED]` No fixture is committed. The Keiyoushi store gives a pinned download path for each extension. Four archived 1.4 APKs (Kavita, Komga, Lanraragi, Tachidesk) were checked outside the workspace. They prove the 1.4 ABI. Kavita and Komga can run against a local test content server; all four need source settings.
18. `[PLANNED]` App Store acceptance is unresolved. A signed developer build was the only distribution target for the MVP. Build `1.0 (1)` now uploads to TestFlight for the app record `Komikku`; see the TestFlight distribution section.
19. `[VERIFIED]` `scripts/bootstrap-runtime.sh` downloads the pinned upstream snapshot, its `java.base` image and the host security configuration. The app runs on that snapshot today.
20. `[VERIFIED]` `scripts/build-runtime.sh` builds a coherent runtime from `openjdk/mobile` commit `c1ed06aaef34c8dccf71e236d1ffa20918a77cfb` (Java 28 dev), the `ios-tools` `2f0a489...` symbol keeper and SHA-256 pinned libffi. The iOS arm64 Zero device build and the matching macOS `jdk-image` build both succeed with Xcode 26.3 and host JDK 27. The image adds `java.logging`, `java.xml`, `java.prefs`, `java.instrument`, `java.management`, `java.naming` and `jdk.unsupported`. Device proof is the open step.
21. `[VERIFIED]` The upstream module-image workflow jlinks `java.base` only by default.
22. `[OPEN]` `jdeps` says RxJava 1.3.8 and kotlinx-coroutines 1.11.0 reference `jdk.unsupported`, and coroutines references `java.instrument`. A reference is not proof of a hard runtime need: coroutines uses `java.instrument` for debug probes only. Both modules are now in the image. Prove the core path with a device class probe before you claim it.
23. `[VERIFIED]` The Keiyoushi store index at `https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.pb` (SHA-256 `ae9a4ee3e404173b6f7cbb363a4020a9d1a431d31a885765f0ed8ac4658ce33c`) is a **gzip** stream around a protobuf message. It lists 1444 extensions and 2432 sources, and every extension declares lib `1.6`. `Youshiki/Store/ExtensionIndex.swift` decodes it: top level `1` name, `2` badge, `3` signing-key SHA-256, `101` store body; extension `1` name, `2` package, `3` APK record (`1` APK URL, `2` icon URL, `501` JAR URL), `4` lib version, `5` version code, `6` version name, `7` content warning (1 safe, 2 mixed, 3 nsfw), `8` sources (`1` id, `2` name, `3` language, `4` base URL).
24. `[VERIFIED]` A physical-device run of the app fetched the live store in 0.19 s and decoded it without the JVM: 1444 extensions, 2432 sources, fingerprint `9add655a78e96c4e…`. The check runs only with launch argument `-YoushikiStoreCheck` in a DEBUG build.
25. `[VERIFIED]` Each store release also publishes a JVM-bytecode JAR (field `501`). Komga: APK SHA-256 `0fd95b938742d7f203281350c7f901098425b6fe5eafab873411e2430bd693b9`, JAR SHA-256 `9f1b4a05113f33d4de7f5177dded79419ef33e5d91c3ce38a3e55b609c522013`. The JAR is unsigned, so trust must come from the APK signer and the store fingerprint. Use the JAR only as conversion reference.
26. `[VERIFIED]` The Komga JAR holds both `A.class` and `a.class`. Extraction collides on the case-insensitive filesystem of iOS. Load classes from the JAR in place and never unpack it to disk.
27. `[VERIFIED]` Suwayomi `v2.4.2366` bundles a lib-1.6 API: `HttpSource.headersBuilder()`, `getNetwork()`, `OkHttpExtensionsKt.await/awaitSuccess(Call, Continuation)`, `SMangaUpdate(manga, chapters)`, `Page(index, url, imageUrl, Uri)` with a `StateFlow` progress, and `CatalogueSource.getMangaUpdate`. The converted Komga classes name 20 `eu.kanade.tachiyomi` API classes and every one exists in the jar. Method-level coverage must be proved by execution, not by a static diff: inherited members and Kotlin synthetic constructors make a `javap` diff unreliable. This is the engine's API base.
28. `[VERIFIED]` Store entry for Komga: version name `1.6.74`, code `106074`, warning safe, three sources with a user-set server URL. It is the safe self-hosted fixture; MangaDex is warning `2`. Sample content for a local Komga server must be public domain.
29. `[VERIFIED]` `net.dongliu:apk-parser:2.6.10` reads the Komga manifest on the host: package `eu.kanade.tachiyomi.extension.all.komga`, label `Tachiyomi: Komga`, version name `1.6.74`, version code `106074`, lib `1.6`. Markers are `<uses-feature android:name="tachiyomi.extension"/>` plus meta-data `tachiyomix.name`, `tachiyomi.extension.class` = `keiyoushi.source.Generated`, `tachiyomi.extension.nsfw` = `0`, `tachiyomix.contentWarning` = `0`, `tachiyomix.extensionLib` = `{4:1070386381}`. Read the factory class name from the manifest and never assume a package.
30. `[VERIFIED]` `Dex2jar.from("classes.dex").to(Path)` (`de.femtopedia.dex2jar:dex-translator:2.4.38`) converts the Komga dex to 102 classes with names preserved: `keiyoushi.source.Generated implements eu.kanade.tachiyomi.source.SourceFactory` with `createSources()`, `eu.kanade.tachiyomi.extension.all.komga.Komga`, and 100 helper classes in the **default package**. Default-package classes are legal in DEX and on the JVM but cannot be named from Java source; the engine loads them only by reflection. Evidence: `evidence/gate2-host-conversion.txt`.
31. `[VERIFIED]` A ZIP output needs `jdk.zipfs`; a class-directory output loses names that differ only by case. The runtime image therefore includes `jdk.zipfs` and the engine converts into a ZIP that it loads in place, never into an extracted directory.
32. `[VERIFIED]` The published `-v1.6.74.jar` is a separate JVM build (94 extension classes plus 13 `keiyoushi` helpers), not the output of the APK conversion. Never compare against it or trust it.
33. `[VERIFIED]` apksig 9.4.0 comes from `dl.google.com/dl/android/maven2`, not Maven Central (Central stops at 2.3.0). The Komga APK verifies with the APK Signature Scheme v2 only; its signer certificate SHA-256 is `9add655a78e96c4ec7a53ef89dccb557cb5d767489fac5e785d671a5a75d4da2` (CN=AntsyLich, O=WorkshopOfAntsyLich) and matches store index field `3`. Trust rule for store installs: verify the APK signer, compare with the index fingerprint, then convert that APK. Evidence: `evidence/gate2-host-conversion.txt`.
34. `[VERIFIED]` The source build boots on the iPhone 11: `Java 28-internal-adhoc.farees.openjdk-mobile`, and Gate 0 now has 10 checks, all passing on 22 Oct 2026, including `java.logging`, `java.xml` (real XML parse), `jdk.unsupported` (`sun.misc.Unsafe`), `jdk.zipfs` (create a jar filesystem), and HTTPS with the configured providers. Evidence: `evidence/iphone11-runtime-probe.txt`.
35. `[VERIFIED]` Facts a rebuild must keep:
    - The port derives `java.home` as `<app>/lib`, so modules live at `<app>/lib/lib/modules` and time zone data at `<app>/lib/lib/tzdb.dat`.
    - `src/java.base/share/conf/security/java.security` is a template with `security.provider.tbd`. Copy the configured file from the built host image instead, or no crypto provider registers and HTTPS plus SHA-1 fail.
    - `java.prefs` is dropped: the iOS `libprefs.a` only ships `MacOSXPreferencesFile` natives while the classes call `FileSystemPreferences`. The Android compatibility layer owns preferences.
    - iOS is `__APPLE__ && AARCH64`, so `MACOS_AARCH64_ONLY` code calls W^X hooks that only `os_cpu/bsd_aarch64` (macOS build) defines. `scripts/build-runtime.sh` appends no-op definitions for iOS.
    - The pinned `symbol_keeper.cpp` names a JNI function this source removed. The script generates a keeper from the built archives instead, for `Java_*`, `JVM_*`, `JIMAGE_*` and `ZIP_*`, which is what makes `os::lookup_function("JIMAGE_Open")` resolve.
    - `libjava.a` also holds launcher objects and `libjli.a` holds both unix and macOS `java_md` objects, so the static merge prunes `java.o`, `java_md_macosx.o` from libjava and `java_md.o`, `java_md_common.o`, `java.o`, `args.o` from libjli. The app links with `-liconv`, `-Wl,-u,_loadfunctions` and `-Wl,-all_load`.
36. `[VERIFIED]` The live store now lists 1420 extensions and 2393 sources, still all lib `1.6`, same signing fingerprint. Store index protobuf field `7` is a content warning (1 safe, 2 mixed, 3 nsfw); the manifest's `tachiyomix.extensionLib` value `{4:1070386381}` is a resource reference, not a version string.
37. `[VERIFIED]` On the iPhone 11 the engine jar installs the unchanged pinned Webtoons APK, loads its 7 sources and runs a search through JNI. Evidence: `evidence/iphone11-device-engine-install.txt`. The search returned 0 results on the phone while the same query returns 15 on the Mac, so the network answer differs per environment and is the next thing to measure; the extension itself links and executes.
38. `[VERIFIED]` Two device-only fixes made this work and must survive any runtime rebuild:
    - The converted classes are major version 52, and HotSpot still resolves the type-checking verifier helper `VerifyClassForMajorVersion` by name at first use. A static build must link `libverify.a` and keep that symbol; without it every extension class fails with the opaque `VerifyError: Could not link verifier`.
    - The extension class loader must take `Engine.class.getClassLoader()` as its parent. With the platform loader as parent, the API classes are invisible and verification fails the same way.
39. `[VERIFIED]` The Android surface must cover classes that only appear in catch blocks. A missing `android.content.ActivityNotFoundException` alone broke verification of the Webtoons extension; the jar now ships it under `engine/src/main/java/android/content/`.
46. `[VERIFIED]` Trust gate on the iPhone 11: `install` with a wrong signer returns `SecurityException: APK signer mismatch` before the converter runs. The same command with the pinned signer installs Webtoons 1.6.2, and the chain search -> details -> chapters -> pages -> image passes. The device probe first missed the results because it read `manga` instead of `mangas`; fixed. Report: `evidence/iphone11-runtime-probe.txt`.
47. `[VERIFIED]` iPhone 11 baseline timings from the device probe, warm page cache: install 1841 ms (51 classes converted), listSources 4 ms, search 1306 ms, details 537 ms, chapters 554 ms, pages 841 ms, image 474 ms.
48. `[VERIFIED]` Token contrast on the dark palette: text on background 17.5:1, text on surface 16.1:1, muted on surface 6.3:1, accent on background 10.0:1. All pass AA for body text.
49. `[VERIFIED]` Offline read is not supported yet. `Engine.image` always fetches from the source. Page files already exist under `<work>/Pages/<sha>.img`, but nothing reads them without a network call. A cache-first read is the next step. Airplane mode was not exercised: the device offers no CLI switch for the radios.

45. `[VERIFIED]` At the largest accessibility text size (AX5) the Library empty state clipped its action title and the three bar labels ran together. Fixed: the action title wraps, and bar labels use `UIFontMetrics` capped at 14 pt. Re-checked on the phone at AX5: no clipping, no overlap.
43. `[VERIFIED]` The full journey runs on the iPhone 11 with the unchanged Webtoons 1.6.2 extension: Browse source -> search "tower of god" (15 results) -> detail (652 chapters, SIU, Completed) -> Start reading (ch. 0, 8 pages) -> page image renders. Evidence: `evidence/device/search.png`, `detail.png`, `reader.png`. Search shows no filter button until the engine exposes the filter list to Swift. Covers are empty blocks until the image store loads thumbnails.
44. `[VERIFIED]` The reader picks the first chapter by chapter number, not by list position. Webtoons lists newest first, so a list-position rule would open chapter 650 instead of chapter 0.

41. `[VERIFIED]` The app shell runs on the iPhone 11: three tabs (Library, Browse, Settings), the custom bottom bar, the Library empty state, 7 live Webtoons sources and the diagnostics card. The Browse tab first failed after a reinstall because the extension index stored absolute container paths, and the container UUID changes on install. Fixed with relative paths plus a canonical `Extensions/<package>/<versionCode>/extension.jar` lookup (`Engine.extensionJar`). Build has 0 Swift warnings.
42. `[VERIFIED]` `youshiki.pen` on disk is 96 bytes until the owner presses Cmd+S. Six frames exist in the editor. The iOS frames are 393 × 852. The shell shows three tabs now: History and Settings rows appear with the reader, so the design gains a History frame then.

40. `[VERIFIED]` The owner created `youshiki.pen`. It holds six frames: iOS Library empty (`bHEX3`), iOS Library (`G9sJT`), Browse (`b0btf4`), Manga detail (`mIqvi`), Reader (`usypz`) and the 1280 × 800 macOS Library (`IxJ1F`). Colors are tokens `bg surface raised text muted border accent`. Exports are `evidence/design/<node>.png` at 2x. Index: `design/INDEX.md`.

### Host conversion check (22 Oct 2026)

`[VERIFIED]` I converted the Kavita 1.4.13 `classes.dex` on the Mac with `de.femtopedia.dex2jar:dex-translator:2.4.38` and JDK 27.

- Command class: `com.googlecode.dex2jar.tools.Dex2jarCmd`.
- Input: 268,992 bytes, one DEX.
- Output: 221 `.class` files, exit 0.
- `javap` shows `Kavita extends eu.kanade.tachiyomi.source.online.HttpSource implements ConfigurableSource, UnmeteredSource`.
- `javap` shows overrides: `fetchPopularManga(int)`, `fetchSearchManga(int, String, FilterList)`, `fetchLatestUpdates(int)`, `fetchMangaDetails(SManga)`, `fetchPageList(SChapter)`, `getClient()`, `getFilterList()`, all `*Request` and `*Parse` methods, and `setupPreferenceScreen(PreferenceScreen)`.
- `javap` shows no `getMangaDetails`, `getChapterList`, `getPopularManga` or `getMangaUpdate` override. The 1.6 defaults call the overridden `fetch*` methods.

This proves the conversion tool and the 1.4 call path on the host. It does not prove device conversion. Gate 2 still must run it on the phone.

---

## 0. Targets and fixed decisions

### 0.1 Platform

| Item | Value |
|---|---|
| Device targets | iPhone and iPad, universal |
| Minimum OS | iOS 18.0 |
| Language | Swift 6, strict concurrency, zero warnings |
| UI framework | UIKit. No SwiftUI in the app target. |
| Bundle id | `app.farees.youshiki` |
| Signing | Automatic, team `JVVUN7BSSF`, owner account |
| Project generator | XcodeGen from `project.yml` |
| Version control | None. No git command in this folder. |
| Build target | Physical iPhone 11 only. The Simulator is not a gate. |
| Engine | OpenJDK Mobile Zero, static `libdevice.a`, JNI |
| Extension ABI | Mihon 1.6 `source-api` runtime, with the pinned 1.4 `fetch*` compatibility path |
| APK conversion | DEX to JVM class translation with dex2jar 2.4.38 |
| Storage | Atomic versioned JSON, Foundation Codable |

### 0.2 House rules

These are fixed. They are not options.

1. UIKit for the app. SwiftUI only for a future watch app or widget, and neither exists.
2. Custom chrome only. No `UITabBarController`, `UITab`, `hidesBottomBarWhenPushed`, visible navigation bar, `UIBarButtonItem`, Liquid Glass, `UISheetPresentationController`, `UISwitch`, `UIMenu`, context menu, `UIAlertController`, `UISearchController`, `UIRefreshControl` or `UISegmentedControl`.
3. OS surfaces stay system: keyboard, document picker, share sheet, permission prompts. Mark each with `// ui-lint:allow <rule> <reason>` when the linter flags it.
4. Root screens have a large leading title and one trailing action. Pushed screens have a back button and a title. Swipe-back works. The system navigation bar stays hidden.
5. The bottom bar is the app's own view. It shows on a tab root only. It slides out on push and follows an interactive pop. A re-tap on the current tab pops to that tab's root.
6. Bottom sheets touch the left, right and bottom edges. Only the top corners are round. Grabber is 8 pt from the top and 5 pt high, then 20 pt to the content. Bottom padding is 12 pt above the safe area. Height fits content up to 90% of the screen, or full height. Drag down, scrim tap and the VoiceOver escape gesture dismiss a non-modal sheet. Footer buttons stay above the keyboard.
7. No overscroll and no scroll indicators. Call `disableOverscroll()` on every scroll view, table, collection view or text view. No pull-to-refresh. Reload on appear, on foreground and after a write.
8. The toggle is 51 × 31 pt in every layout. Filters are pills. A selected state is a soft tint, not a solid block. A control never overlaps its text.
9. Every icon-only control is at least 44 × 44 pt and has an `accessibilityLabel`. Every screen supports Dynamic Type, VoiceOver, dark mode and Reduce Motion.
10. Real data only. No dummy rows or invented values in a device build. Demo data sits behind a DEBUG launch argument. Empty states are honest.
11. A selection change updates only the views that changed.
12. Interactive transitions follow the finger in both directions. An image grows inside its container.
13. Fix a shared component, then search for every other site of the same pattern.
14. Design first: change the `.pen` file, then the code. Ask the owner to save (Cmd+S) after each design change.
15. No git. Zip only when the owner asks.
16. Signing team is `JVVUN7BSSF`. Never use `NH8DK39JPV`.
17. No Live Activity, Dynamic Island UI or duplicate system surface.
18. No API key in the app bundle. No AI calls in the MVP.
19. Estimates are in hours. Progress is "step N of M".

### 0.3 Product scope

In scope for the MVP:

- Install an unchanged extension APK from the Files picker.
- Inspect it, show its signer, ask for explicit trust, convert every DEX, load its sources.
- Browse a source: popular, latest, search, filters.
- Open manga details and chapters.
- Read pages in LTR pager, RTL pager, vertical pager and webtoon mode.
- Save reading progress per manga and per chapter, resume, and show history.
- Add and remove library entries. Sort and filter the library.
- Cache covers, page images and chapter metadata for offline reading.
- Remove an extension and revoke trust.
- iPhone and iPad layouts.
- Diagnostics that show the real Gate 0 result.

The owner's full-parity request now includes tracking, backup import/export, local sources, background downloads and extension stores.
Their acceptance criteria appear in the current parity plan above.

Still out of scope:

- Widgets, watch app, App Intents, Siri, Live Activity and Dynamic Island.
- AI, OCR and translation.
- A local HTTP server or a second UI framework.
- A second UI framework.

### 0.4 Users

| User group | What they see |
|---|---|
| First launch, no extension | Library empty state. It explains that sources come from APK files the user supplies. One button opens Browse. |
| User with one extension | Library is empty until the user adds a manga. Browse lists the source. |
| User who moves from Mihon | Preview a real backup, show missing sources and trackers, and merge selected data without resetting the iOS library. |
| Offline user | Library, history, downloaded chapters and cached metadata work. Source browse shows an offline state with a retry button. |
| User with a slow phone | The same UI. No skeletons. A spinner appears only after 150 ms. |
| Low-vision user | Dynamic Type up to the largest accessibility size. Grid drops to two columns. Reader controls stay 44 pt. |
| VoiceOver user | Every control has a label. Reader images announce "Page N of M" only. The app does not invent page text. |
| User who does not trust extensions | Import shows the package, version, signer SHA-256 and a plain warning before any class loads. Trust is optional and revocable. |
| User under 18 or avoiding adult content | The import sheet shows the extension content warning when the manifest has one. A setting hides adult sources. The MVP does not verify age. |
| iPad user | The same navigation. Wider grid, capped readable width, full-screen reader. |
| User with a broken extension | The extension row shows a plain error reason. Other extensions keep working. |

### 0.5 Definition of MVP

The MVP is done only when all of these are true:

1. Gate 0 evidence still passes on the current build.
2. Gate 1: the desktop runner executes one unchanged APK from search to image bytes. The same APK SHA-256 is used on the phone.
3. Gate 2: the phone imports the APK, converts every DEX, shows the signer, loads the sources, rejects a downgrade, rejects a signer change, and keeps the old version on failure.
4. Gate 3: three unchanged APKs complete search, details, chapters, pages and image fetch on the iPhone 11. At least one is a 1.4 APK. One of the three also completes on iPad.
5. The reader supports LTR, RTL, vertical and webtoon with saved progress.
6. Library, history and offline reading work after a cold launch with airplane mode on.
7. ui-lint is clean. The build has zero warnings. The named tests pass.
8. `PLAN.md`, `AUDIT.md` and `AGENTS.md` match the code.

No step in this list is done today.

---

## 1. UI framework and migration

### 1.1 Decision

Use UIKit, programmatic layout, no storyboards. Use the HouseUI kit from `skill://ios-house-ui`, copied into `Youshiki/DesignSystem/` and renamed from `House` to `YK`. Keep the kit's behavior and numbers. Change only names and tokens.

Do not use SwiftUI in the app. Do not add a third-party UI package.

### 1.2 Current state

`Youshiki/App.swift` contains `AppDelegate`, `SceneDelegate` and `RuntimeProbeViewController`. The probe is the root. It uses system colors and a system button. It is a diagnostic, not the product.

`Youshiki/RuntimeBridge.m` owns the JVM and the probe call. It is parent-owned. Do not edit it for product work.

### 1.3 Migration path

1. Copy the HouseUI files into `Youshiki/DesignSystem/`. Rename types to `YK*`.
2. Add `Youshiki/Product/AppShell/YKAppShell.swift`. It creates the window, the tab shell and the four root screens.
3. Add `Youshiki/Product/Diagnostics/RuntimeDiagnosticsViewController.swift`. Move the probe UI there, behind Settings → Diagnostics.
4. Change `SceneDelegate` to use `YKAppShell` as root. Keep the probe reachable from Diagnostics.
5. Keep `-YoushikiProbe` as a launch argument. It runs the probe and writes `runtime-probe.txt`. It does not change the root.
6. Delete the old `RuntimeProbeViewController` from `App.swift` after the diagnostics screen works. Do this in one change, with the probe evidence still reachable.

The parent owns the JVM bridge and the probe until Gate 0 is retired. Coordinate before you change `App.swift` or the bridge.

### 1.4 Navigation container

Use `YKNavigationController` from the kit. It hides the system bar and keeps the interactive pop gesture.

- Tab roots: Library, Browse, History, Settings.
- Pushed screens: Source browse, Manga detail, Extension detail, Downloads, Diagnostics, About.
- The reader is a full-screen presentation, not a push. It has its own chrome and its own dismiss rule.

### 1.5 SwiftJava decision

SwiftJava is not the runtime bridge.

- The SwiftJava README describes binding macros and a generator. It is not a JVM.
- Its FFM path is Java to Swift. It does not accelerate the Zero interpreter.
- The current `Package.swift` declares macOS 13 and a dynamic default. Do not claim iOS support or no support without a build. A source or build check must prove it.
- JNI through `YKEngineBridge` is the baseline. Gate 0 proved it.
- Re-evaluate SwiftJava only after a successful iOS build and the same engine calls. Benchmark only after that. Do not invent a speed claim.

Primary link: `https://github.com/swiftlang/swift-java`.

---

## 2. Architecture

### 2.1 Layers

```mermaid
flowchart TD
    App["AppDelegate / SceneDelegate"] --> Context["YKAppContext · MainActor"]
    Context --> Shell["YKAppShellViewController / YKTabShell"]
    Shell --> Navigation["Five YKNavigationController stacks"]
    Navigation --> Screens["Custom UIKit screens and sheets"]
    Screens --> Stores["Actor-owned reading and Library stores"]
    Screens --> API["YKEngineAPI / EngineGate actor"]
    API --> Client["EngineClient enum / worker queues"]
    Client --> Bridge["YKEngine.call / RuntimeBridge / JNI"]
    Bridge --> JVM["Embedded JVM / trusted APK classes / source HTTP"]
```

The app uses one `YK*` HouseUI kit in `DesignSystem`. It does not add another UI framework or service container.
`AppDelegate` creates one `YKAppContext`. `SceneDelegate` passes that context to the shell.
The stores own user data. Extension code runs only inside the embedded JVM.

### 2.2 Files

Current paths:

```text
Youshiki/
  App.swift                         AppDelegate and SceneDelegate
  DesignSystem/                     YK* HouseUI components, fonts and themes
  Product/AppShell/                 Five-tab shell
  Product/Library/                  Library, categories and cover cells
  Product/Browse/                   Source list and source rows
  Product/Search/                   Source catalogue and search
  Product/Store/                    Extension management
  Product/Detail/                   Manga metadata and chapter actions
  Product/Reader/                   Custom reader and reading modes
  Product/History/                  History
  Product/Updates/                  Updates and release schedule
  Product/Downloads/                Download queue
  Product/Settings/                 More, settings and diagnostics
  Product/Statistics/               Real Library and reading statistics
  Product/Backup/                   Backup and restore
  Product/LocalSource/              Local archive access
  Product/Tracking/                 Provider authentication and HTTP
  Product/Security/                 App lock and capture privacy
  Store/                            Shared state, persistence and services
    YKAppContext.swift
    LibraryStore.swift
    YKReadingStore.swift
    YKCredentialStore.swift
    YKImageLoader.swift
    YKDownloadManager.swift
  Engine/
    EngineClient.swift
    YKEngineAPI.swift
  RuntimeBridge.h/.m                Native JVM bridge
  Policy/YoushikiPolicy.swift       Resource limits and timeouts
engine/                            JVM facade and compatibility code
scripts/                           Existing build and runnable checks
```

The local development harness is linked from `/Users/farees/Downloads/ios-harness`.
It supplies skills, commands and UI checks. Its private files do not enter the app bundle.

### 2.3 Layer rules

- A screen uses the passed context, stores and typed service APIs. It does not call JNI.
- Each store owns its file. Writes use atomic replacement.
- `EngineClient` schedules engine calls off the main actor through `YKEngine.call`.
- The native runtime bridge owns JNI access.
- The engine returns bounded JSON and local file paths. Image bytes do not cross JNI.
- Source HTTP stays inside the extension client. It keeps the source headers, cookies and TLS behavior.
- Native code decodes the returned image file off the main actor.
- An extension cannot load before package and signer trust succeeds.

### 2.4 Concurrency

| Work | Owner | Rule |
|---|---|---|
| UI and shared service state | `@MainActor` | No blocking JNI, archive work or image decode. |
| Source preparation | `YKEngineAPI.EngineGate` actor | Concurrent callers share one cold preparation task. |
| Engine metadata | `EngineClient` enum | One serial `DispatchQueue`. |
| Engine images | `EngineClient` enum | A bounded `OperationQueue` uses the actual download concurrency setting. |
| Image memory cache and requests | `YKImageLoader`, main actor | File work and ImageIO decode run on workers. |
| Reading, Library and credentials | Store actors | Each actor serializes its own state and writes. Secrets use Keychain. |
| Downloads | `YKDownloadManager`, main actor | Persist the queue. Use the system background window, then pause safely. |
| Import and backup | Existing service workers | Keep validation and atomic file replacement. Never reset owner data. |

Cancellation stops queued work and rejects late results. It does not promise to interrupt an in-flight JNI call.
UI work resumes on the main actor after an awaited result.

### 2.5 Data flow

Browse:

1. UI asks `ExtensionStore` for loaded sources.
2. UI calls `EngineClient.search(sourceId:page:query:filters:)`.
3. Engine runs the source method on a coroutine worker.
4. Engine returns JSON.
5. UI decodes DTOs and renders.

Reader:

1. UI calls `pages(sourceId:chapterUrl:)`.
2. UI asks `ImageLoader` for each visible page.
3. `ImageLoader` calls `fetchImage(pageSessionId:index:token:)`.
4. The engine builds the exact source request, fetches with the extension's OkHttp client, and writes the bytes to a cache file with an atomic rename.
5. The engine returns the file path, content type, byte count and SHA-256. Bytes do not cross JNI.
6. `ImageIO` downsamples from the file. The reader shows the image.
7. Progress is written to `HistoryStore` after the page settles.

### 2.6 Persistence

Use Foundation Codable and one JSON file per domain.

| File | Owner | Contents |
|---|---|---|
| `Application Support/Youshiki/library.json` | `LibraryStore` | Entries, sort, filter, categories off. |
| `Application Support/Youshiki/history.json` | `HistoryStore` | Read progress and history rows. |
| `Application Support/Youshiki/extensions.json` | `ExtensionStore` | Installed packages, signer hashes, trust, source ids. |
| `Application Support/Youshiki/downloads.json` | `DownloadStore` | Chapter download records and cache index. |
| `Application Support/Youshiki/settings.json` | `SettingsStore` | Reader defaults, content filter, onboarding flag. |
| `Library/Caches/Youshiki/Covers/` | `ImageLoader` | Downsampled covers. Excluded from backup. |
| `Library/Caches/Youshiki/Pages/` | `DownloadStore` | Page bytes. Excluded from backup. |
| `Application Support/Youshiki/Extensions/` | `ExtensionStore` | Original APKs and converted JARs. |

Rules:

- Every file has `schemaVersion: Int`. A newer version than the app supports is a hard error, not a silent reset.
- Write with `Data.write(to:options:.atomic)`.
- Keep one previous copy named `<file>.bak` for recovery.
- A decode failure shows an error with "Reset library" (destructive, confirmed) and never wipes data automatically.
- Library ceiling: 5,000 entries. History ceiling: 10,000 rows. Measured on device before any SQLite migration. Do not add a database now.
- Exclude caches from iCloud backup. Keep user data in Application Support.

### 2.7 Networking

- Source calls and image byte fetches use OkHttp inside the engine. The engine owns cookies, redirects, headers, timeouts and TLS validation.
- Native `URLSession` is a fallback only after a measured JVM TLS failure on a real device. The owner must approve it. Prove the failure, keep the same headers and cookies, and do not create a second cookie store.
- `URLSessionConfiguration.httpShouldHandleCookies = false` when the approved fallback exists. Do not let two cookie stores diverge.
- TLS validation stays on. Never add a trust-all manager. Never disable hostname checks.
- `NWPathMonitor` supplies the offline state. It does not block a call by itself; the call decides.
- No hidden retry loop. One manual retry per failed user action. A page image may retry once after re-resolving its request.
- Cloudflare WebView challenges are not supported in the MVP. Show a plain error.

### 2.8 Images

- `ImageLoader` has an `NSCache<NSString, UIImage>` memory cache and a disk cache. It asks the engine for bytes and reads the returned file.
- Disk names never use a raw URL. Use SHA-256 of `sourceId + "\n" + finalRequestURL` for covers, and `<sourceId>/<mangaHash>/<chapterHash>/<index>.img` for pages. `mangaHash` and `chapterHash` are SHA-256 of the source-relative URLs.
- Covers and pages use the same engine fetch path. The engine keeps headers, cookies and TLS in one place.
- Downsample with `CGImageSourceCreateThumbnailAtIndex`. Never decode a 20,000 px webtoon page at full size.
- Cover target is 600 px on the long edge. Page target is the view size times the screen scale, capped at 4,096 px.
- Cancel a fetch when its cell leaves the prefetch window.
- Reader cache limit and cover cache limit are in `YoushikiPolicy`.

### 2.9 Dependency injection

Use the existing `@MainActor YKAppContext` from `Store/YKAppContext.swift`.
`AppDelegate` creates it once with `AppPaths`. `SceneDelegate` passes it to the shell.
The context holds Library, reading, preferences, images and downloads. It also owns the shared lazy services.
Pass the same context to feature screens. Do not add `AppEnvironment`, another service locator or a second UI kit.
Keep feature-specific state in its screen, model or existing service.

---

## 3. Feature matrix

| Capability | How the app detects it | MVP behavior | When absent |
|---|---|---|---|
| Extension package | Manifest `uses-feature` contains `tachiyomi.extension` | Import allowed | Reject with "This APK is not a Tachiyomi extension". |
| Extension API 1.4 and 1.6 | `tachiyomix.extensionLib` if present, else `versionName.substringBeforeLast('.')` | Accept 1.4 and 1.6. 1.5 is experimental and needs a passing fixture. | Reject with the declared version and the supported list. |
| Source class | Metadata `tachiyomi.extension.class` | Instantiate each class | Reject the extension with "No source class declared". |
| Source factory | Metadata `tachiyomi.extension.factory` | Instantiate and call `createSources()` | No factory path. |
| Popular | `source` is `CatalogueSource` | Show Popular pill | Hide the pill. |
| Latest | `CatalogueSource.supportsLatest` | Show Latest pill | Hide the pill. |
| Search | `CatalogueSource` | Show search field | Hide search. |
| Filters | `getFilterList()` returns items | Show filter button and sheet | Hide the button. |
| Configurable source | `source is ConfigurableSource` | Show "Source settings" | Hide the row. |
| Source preferences model | `setupPreferenceScreen` populates a screen | Render supported preference types | Show "This source needs settings this build cannot show" and do not call the source. |
| Page image URL | `pages()` returns pages with `url` or `imageUrl` | Resolve a request | Show a page error. |
| Image request headers | Engine builds the source image request | Engine fetches the bytes and returns a file path | The source's default headers apply. Do not build an image URL in Swift. |
| Cloudflare challenge | HTTP 403 plus challenge HTML | Error "This source needs a browser challenge; not supported" | Not applicable. |
| JavaScript (QuickJS) | Extension references `app.cash.quickjs.*` and the class is absent | Source load error names the missing class | Do not pretend the source works. |
| Bitmap processing | Extension references `android.graphics.Bitmap` | Load error names the missing class | Do not fake page images. |
| WebView login | Extension references `android.webkit.WebView` | Load error names the missing class | Do not fake a session. |
| Content warning | `tachiyomix.contentWarning` or `tachiyomi.extension.nsfw` | Show a badge and apply the user's content filter | Treat as safe only when no field exists. |
| Multiple sources per extension | Several class names or a factory | List all sources | Not applicable. |
| Source removed | Stored source id has no loaded source | Library rows become stubs and show "Source not installed" | Keep data, disable open. |
| Suwayomi API | None | Not built | Do not claim compatibility. The engine op names are stable, so a future adapter is possible. |

The engine must not "fix" a source by rewriting bytecode or patching methods. If a class is missing, the source fails and the app says which class is missing.

---

## 4. Core engine

### 4.1 States

```
Uninitialized
  └─ boot() ──> Booting ──> Ready
                     └────> Failed(reason)
Ready ──> Degraded(moduleMissing)   // a call needs an absent class
Ready ──> ShuttingDown ──> Uninitialized
```

`Degraded` is a display state, not a sandbox. It means one call failed with `NoClassDefFoundError` or `ClassNotFoundException`. Other sources keep working.

Import state machine:

```
Received
  └─ inspect ──> Inspected
        ├─ not extension ──> Rejected
        ├─ unsupported lib ──> Rejected
        ├─ unsigned/bad signature ──> Rejected
        └─ ok ──> AwaitingTrust
AwaitingTrust
  ├─ user cancels ──> Discarded (delete staging)
  └─ user trusts ──> Converting
Converting
  ├─ cancel ──> Abandoned (worker finishes, staging deleted)
  ├─ error ──> Failed (installed version untouched)
  └─ done ──> Publishing
Publishing
  ├─ error ──> RolledBack (old version stays active)
  └─ done ──> Loaded
```

Rules:

- `inspect` reads the ZIP, manifest and signer. It does not load a class.
- `convert` translates every `classes*.dex`. It does not load a class.
- `load` runs only after an explicit trust action. The engine re-verifies the APK signer and compares it with `trustedSignerSha256[]` before it creates the class loader. A mismatch is `signer_changed`; no class loads.
- A failed publish restores the previous `extensions.json` entry and the previous JAR directory.
- A signer change never overwrites the installed version. The user must remove the old package first.
- No downgrade: `versionCode < installed.versionCode` is rejected.

### 4.2 JNI surface

One Objective-C class, one C function table. Exact names:

```objc
// YKEngineBridge.h
FOUNDATION_EXPORT NSString * _Nullable YKEngineCall(NSString *op,
                                                   NSString *argsJSON,
                                                   NSError * _Nullable *error);
FOUNDATION_EXPORT BOOL YKEngineCancel(NSString *token);
FOUNDATION_EXPORT void YKEngineShutdown(void);
```

`YKJVM` creates the VM once. `YKEngineCall` attaches the current thread, pushes a local frame (64 refs), calls `app/youshiki/Engine.dispatch(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;`, clears any pending exception, pops the frame, detaches if it attached, and returns a JSON string.

Java side:

```java
public final class Engine {
    public static synchronized String dispatch(String op, String argsJson);
    public static synchronized boolean cancel(String token);
}
```

Rules:

- All Java exceptions are caught at `dispatch`. No `Throwable` crosses JNI.
- Strings use UTF-16 JNI calls. Gate 0 proved supplementary characters survive.
- Response limit is 8 MiB. A larger response returns `response_too_large`.
- `dispatch` never calls back into Swift. Progress is polled with `importStatus(token)`.
- The VM lives for the app process. Do not create a second VM.
- `java.home` points to `<App>.app/lib`. The class path contains only `YoushikiEngine.jar`. Extension JARs load through a class loader, not the class path.

### 4.3 Engine ops

All ops use one request envelope and one response envelope.

Request:

```json
{"op":"search","token":"C1F0...","args":{"sourceId":"123456789","page":1,"query":"","filters":{}}}
```

Success:

```json
{"ok":true,"token":"C1F0...","data":{}}
```

Failure:

```json
{"ok":false,"token":"C1F0...","error":{"code":"source_call_failed","message":"...","detail":"...","retryable":true}}
```

| op | args | data |
|---|---|---|
| `boot` | `{}` | `runtime`, `modules`, `maxHeapMiB`, `classAvailability` |
| `inspectApk` | `path` | `packageName`, `label`, `versionName`, `versionCode`, `libVersion`, `signerSha256[]`, `contentWarning`, `sourceClasses[]`, `problems[]` |
| `convertApk` | `path`, `sha256`, `stagingDir` | `jarPath`, `dexCount`, `classCount`, `bytes`, `durationMs`, `warnings[]` |
| `importStatus` | `token` | `phase`, `dexIndex`, `dexCount`, `message` |
| `loadExtension` | `packageName`, `jarPath`, `apkPath`, `trustedSignerSha256[]` | `sources[]` |
| `unloadExtension` | `packageName` | `{}` |
| `listSources` | `{}` | `sources[]` |
| `popular` | `sourceId`, `page` | `mangas[]`, `hasNextPage` |
| `latest` | `sourceId`, `page` | `mangas[]`, `hasNextPage` |
| `search` | `sourceId`, `page`, `query`, `filters` | `mangas[]`, `hasNextPage` |
| `filters` | `sourceId` | `items[]` |
| `details` | `sourceId`, `mangaUrl` | `manga` |
| `chapters` | `sourceId`, `mangaUrl` | `chapters[]` |
| `pages` | `sourceId`, `chapterUrl` | `pages[]`, `pageSessionId` |
| `imageRequest` | `pageSessionId`, `index` | `url`, `method`, `headers[]`, `cookies[]` (diagnostics and an approved native fallback) |
| `fetchImage` | `pageSessionId`, `index`, `token`, `destinationPath` | `path`, `contentType`, `bytes`, `sha256`, `fromCache` |
| `sourcePreferences` | `sourceId` | `items[]` |
| `setSourcePreference` | `sourceId`, `key`, `value` | `{}` |
| `diagnostics` | `{}` | `report` |

DTO rules:

- Source ids are decimal strings. Never parse them into a JS number.
- Manga and chapter URLs stay exactly as the source returned them. Do not normalize.
- `thumbnailUrl` is absolute when the engine can build it, else `null`.
- Every list has a stable order from the source. The app sorts only where the user asks.
- `dateUpload` is milliseconds since epoch.
- `chapterNumber` is a float. Preserve `-1` when the source does not know it.
- `fetchImage` is the only way to fetch image bytes. It uses the exact `Page` object from the `pages` call, so extension-specific image logic still applies. Never build an image URL in Swift from a pattern. `imageRequest` is for diagnostics and for an owner-approved native fallback; it does not fetch bytes.
- `pageSessionId` names an LRU cache of `List<Page>` in the engine. The cache holds at most 8 chapters or 2,000 pages, whichever comes first. An expired id returns `page_session_expired`; the app calls `pages` again.

#### Filter DTO

```json
{"path":"0/2","type":"select","name":"Genre","state":0,"values":["All","Action"]}
```

Types: `header`, `separator`, `text`, `select`, `checkbox`, `tristate`, `group`, `sort`.

- `path` is the index path in `getFilterList()`. The UI sends `{path: value}`.
- On search, the engine calls `getFilterList()` again, applies values by path, then calls `search`.
- If a path no longer exists, ignore it. Do not crash.
- Group children use `path` values such as `3/0`.

#### Error codes

`not_booted`, `boot_failed`, `bad_request`, `extension_not_installed`, `extension_unsupported_lib`, `extension_invalid`, `signature_invalid`, `signer_changed`, `version_downgrade`, `conversion_failed`, `conversion_timeout`, `source_not_found`, `source_id_collision`, `source_call_failed`, `source_needs_settings`, `page_session_expired`, `image_too_large`, `missing_class`, `network_tls_failed`, `network_http_error`, `cloudflare_challenge`, `cancelled`, `timeout`, `out_of_memory`, `response_too_large`, `internal_error`.

`missing_class` includes the exact class name in `detail`. `network_tls_failed` keeps the original exception text but strips the URL query.

### 4.4 APK inspection

Read the APK as a ZIP with `java.util.zip.ZipFile`.

1. Check the file size and entry count against policy.
2. Require `AndroidManifest.xml`. Parse it. Do not use `DocumentBuilderFactory`.
3. Require `uses-feature` name `tachiyomi.extension`.
4. Read `package`, `versionCode`, `versionName`, `application@label` (fallback to package name), and `meta-data`.
5. Compute lib version: `tachiyomix.extensionLib` if present and non-zero, else `versionName.substringBeforeLast('.')`.
6. Reject a lib version outside 1.4 and 1.6. A 1.5 APK is test-only until a fixture passes the full flow.
7. Read the content warning: `tachiyomix.contentWarning` (1 = mixed, 2 = adult), else `tachiyomi.extension.nsfw == 1`.
8. Read `tachiyomi.extension.class` and split on `;`. A class that starts with `.` gets the package prefix.
9. Verify the APK signature with apksig. Require `result.isVerified` and at least one signer certificate. Use `getSignerCertificates()` as the signer set; this matches `PackageInfo.signatures`. Hash the leaf certificate of each signer with SHA-256. Do not hash the CA chain. Sort and deduplicate.
10. Return the inspection. Load nothing.

Manifest parsing options, in order:

- Use `apk-parser`'s `BinaryXmlParser` only. Do not use `ApkFile` or `ResourceFetcher`, because `ResourceFetcher` references `javax.xml`.
- If the parent adds `java.xml` to the runtime, `ApkFile` becomes allowed after a module check.
- If neither works, write `AxmlReader` in Kotlin. Scope: string pool, resource map, start/end element, attributes with string/int/bool/reference types. No resource resolution. Estimate 8 h.

Do not add `java.desktop` for any reason. AWT is not part of this engine.

### 4.5 Signature trust

- Trust key is `packageName` plus the full signer certificate set, hashed with SHA-256. For multiple signers, every signer hash must be trusted and the full set must stay unchanged.
- Store the hashes in `extensions.json`. Store the label, version code and source ids with them.
- Trust is per package and signer, not per version.
- The engine enforces trust. `loadExtension` receives the trusted signer set, verifies the APK again and refuses a mismatch. The UI preference alone is not enough.
- First install: show the trust sheet. The user must tap "Trust and load". No default trust.
- Upgrade: if the signer set is unchanged, keep trust. Show the new version. Load after conversion. If the set changes in any way, treat it as a signer change.
- Signer change: refuse. Show both hashes. Tell the user to remove the old extension first.
- Downgrade: refuse. Show installed and incoming version codes.
- Revoke trust: unload the sources, delete the converted JAR, keep or delete the APK per the user's choice. Do not keep loading a revoked extension.
- No repository preload. No remote index. No automatic update check.

Class loaders are not a sandbox. A trusted extension can read the app container, open sockets, start threads and call `System.exit`. The UI must say this in plain words before trust.

### 4.6 Conversion

Input: one APK and its expected SHA-256. Output: one JAR and a metadata record.

Steps:

1. Verify the APK SHA-256 against the expected value.
2. List `classes.dex` and every `classesN.dex` that exists. Accept gaps in the numbering. Require at least one DEX.
3. For each DEX:
   - Check entry size, uncompressed size and compression ratio against policy.
   - Extract to `staging/dex/<name>`.
   - Run `Dex2jar.from(file).withExceptionHandler(handler).to(staging/classes/<dexIndex>)`.
   - `to` gets an existing directory. This avoids the missing `jdk.zipfs` provider.
4. Collect `.class` files. Reject duplicate class names across DEX files.
5. Repack with `java.util.zip.ZipOutputStream`: `.class` files plus `META-INF/YOUSHIKI-CONVERSION.json`. Do not copy `META-INF/*.RSA`, `*.SF` or `*.MF` from the APK.
6. Write the JAR to a temp path, `fsync`, then rename into the versioned directory.
7. Write `conversion.json` with APK SHA-256, converter version, DEX count, class count, warnings and timestamps.
8. Delete the staging directory on every exit path.

Rules:

- This is bytecode translation. Do not decompile to Java and recompile. Do not edit class files.
- Keep the original APK. Assets and resources are read from it. The JAR contains classes only.
- Cache key: APK SHA-256 plus converter version. A repeat import reuses the JAR only if the record matches.
- Conversion is bounded by policy. If it times out, the import fails and the installed version stays.
- dex2jar's exception handler collects failures. A class that fails to translate is a warning if the rest of the extension can load; the extension load then reports any missing class. Do not silently drop a class without a warning in the record.

Exact library call:

```kotlin
Dex2jar.from(dexFile)
    .withExceptionHandler(handler)
    .to(existingOutputDirectory.toPath())
```

Do not call `topoLogicalSort()`: the fork's source has that transform commented out. Do not call `reUseReg()` or `optimizeSynchronized()` unless a measured failure needs it.

### 4.7 Class loading

- Parent loader: the engine loader that holds `YoushikiEngine.jar`.
- Platform loader: `ClassLoader.getPlatformClassLoader()`.
- Extension loader: `YKDelegateLastClassLoader(jarUrl, parent = engineLoader)`.
- Lookup order: already loaded → platform → extension JAR → engine parent. This matches Mihon's `DelegateLastClassLoaderCompat` at `app/src/main/java/mihon/data/dalvik/DelegateLastClassLoaderCompat.kt` in `v0.21.2`.
- One loader per installed extension version. A new version gets a new loader. Keep the old loader until in-flight calls finish, then drop it.
- No class retransformation. No `defineClass` of a patched class.
- Source instances are created with `Class.forName(name, false, loader).getDeclaredConstructor().newInstance()`.
- Accept `Source` or `SourceFactory`. Any other type fails the extension.
- A source factory that throws fails the extension. Do not keep a partial source list.
- Check source id collisions across all loaded extensions. A collision fails the new extension with `source_id_collision`.

### 4.8 Compatibility layer

The engine compiles a vendored copy of Mihon `v0.21.2` `source-api`. This is the compatibility layer, not extension source. No extension is rewritten.

The vendored files:

```
eu/kanade/tachiyomi/source/Source.kt
eu/kanade/tachiyomi/source/CatalogueSource.kt
eu/kanade/tachiyomi/source/ConfigurableSource.kt
eu/kanade/tachiyomi/source/SourceFactory.kt
eu/kanade/tachiyomi/source/UnmeteredSource.kt
eu/kanade/tachiyomi/source/model/*.kt
eu/kanade/tachiyomi/source/online/HttpSource.kt
eu/kanade/tachiyomi/source/online/ParsedHttpSource.kt
eu/kanade/tachiyomi/source/online/ResolvableSource.kt
eu/kanade/tachiyomi/util/JsoupExtensions.kt
```

ABI evidence:

| Symbol | Exact source | Use |
|---|---|---|
| `Source.getPopularManga`, `getLatestUpdates`, `getSearchManga`, `getMangaUpdate`, `getPageList` | `v0.21.2` `source-api/src/main/kotlin/eu/kanade/tachiyomi/source/Source.kt` | Runtime interface. |
| `CatalogueSource.getMangaUpdate` default | `v0.21.2` `source-api/src/main/kotlin/eu/kanade/tachiyomi/source/CatalogueSource.kt` | Calls `fetchMangaDetails` and `fetchChapterList`. |
| `HttpSource.fetchPopularManga` / `fetchSearchManga` / `fetchLatestUpdates` / `fetchMangaDetails` / `fetchChapterList` / `fetchPageList` | `v0.21.2` `source-api/src/main/kotlin/eu/kanade/tachiyomi/source/online/HttpSource.kt` | Calls the protected `*Request` and `*Parse` methods. |
| `Source.fetchMangaDetails` / `fetchChapterList` / `fetchPageList` | `tachiyomiorg/extensions-lib` `1.5` `library/src/main/java/eu/kanade/tachiyomi/source/Source.kt` | Old API that 1.4/1.5 extensions compile against. |
| `CatalogueSource.fetchPopularManga` / `fetchSearchManga` / `fetchLatestUpdates` | extensions-lib `1.5` `.../source/CatalogueSource.kt` | Old abstract bridge methods. |
| `HttpSource.popularMangaRequest` / `popularMangaParse` and the other pairs | extensions-lib `1.5` `.../source/online/HttpSource.kt` | The methods a 1.4 extension overrides. |
| `ReadingMode` values | local `app/src/main/java/eu/kanade/tachiyomi/ui/reader/setting/ReadingMode.kt` | LTR, RTL, vertical, webtoon. |

Changes to the vendored files:

1. Remove database-only imports and references. These source files should need none.
2. Replace `tachiyomi.core.common.util.lang.awaitSingle` with an engine function of the same package and signature.
3. Replace the `androidx.preference` typealias with the engine's own stub package.
4. Keep every protected `*Request` and `*Parse` method in `HttpSource`. A 1.4 extension overrides these and the `fetch*` bridge methods, not the 1.6 suspend methods. The Kavita 1.4.13 bytecode is the evidence: it overrides `fetchMangaDetails`, `fetchPageList`, `fetchPopularManga`, `fetchSearchManga`, `fetchLatestUpdates` and the `*Parse` methods, and it has zero `getMangaDetails` or `getChapterList` references.
5. Do not invent a bridge. The bridge is the pinned 1.6 `CatalogueSource` default (`getPopularManga` calls `fetchPopularManga`, and so on) plus the pinned `HttpSource` `fetch*` methods (`fetchPopularManga` calls `popularMangaRequest` and `popularMangaParse`). Suwayomi's bridge code is not an authority. Use it only if `javap` on a fixture proves the exact call path. No speculative `Source.getMangaDetails` shim, no method rewrite.
6. Keep `source-api`'s `-jvm-default` behavior. Compile with Kotlin `2.4.10` and `-jvm-default=enable` so the JAR has default methods and `DefaultImpls` compatibility classes.
7. Add one engine-only public method to `HttpSource`:

```kotlin
fun youshikiImageRequest(page: Page): YoushikiImageRequest
```

It calls `imageRequest(page)`, or `getImageUrl(page)` plus `GET(headers)`, and returns the final URL, method, headers and cookies. It never returns the body.

Pinned engine jars:

| Jar | Version | Module references (jdeps) | Note |
|---|---|---|---|
| `org.jetbrains.kotlin:kotlin-stdlib` | 2.4.10 | `java.base` | Parent loader. |
| `com.squareup.okhttp3:okhttp-jvm` | 5.5.0 | `java.base`, `java.logging` | Extensions-lib 1.5 compiled against 5.0.0-alpha.11. Prove binary compatibility with a fixture. |
| `com.squareup.okio:okio-jvm` | 3.18.2 | `java.base`, `java.logging` | OkHttp dependency. |
| `org.jsoup:jsoup` | 1.23.2 | `java.base`, `java.xml` only for `W3CDom` | HTML parsing does not call `W3CDom`. |
| `io.reactivex:rxjava` | 1.3.8 | `java.base`, `jdk.unsupported` | Fetch bridges return `Observable`. |
| `org.jetbrains.kotlinx:kotlinx-coroutines-core-jvm` | 1.11.0 | `java.base`, `jdk.unsupported`; `java.instrument` for debug probes | Prove the core path. |
| `org.jetbrains.kotlinx:kotlinx-serialization-json-jvm` | 1.11.0 | `java.base` | Extension JSON models. |
| `org.jetbrains.kotlinx:kotlinx-serialization-core-jvm` | 1.11.0 | `java.base` | Serialization runtime. |
| `uy.kohesive.injekt:injekt-core` | 1.16.1 | `java.base` | `Injekt.get<Context>()`, `injectLazy()`. |
| `de.femtopedia.dex2jar:dex-translator` | 2.4.38 | `java.base` | Conversion. |
| `com.android.tools.build:apksig` | 9.4.0 | `java.base` | Signer verification. |
| `net.dongliu:apk-parser` | 2.6.10 | `java.base`, `java.xml` in `ResourceFetcher` | Use `BinaryXmlParser` only, or add `java.xml`. |

A `jdeps` reference is not proof of a hard runtime need. Prove each one with a class probe on the phone.

Engine-supplied classes that extensions link against:

| Package | Classes | Notes |
|---|---|---|
| `eu.kanade.tachiyomi.network` | `NetworkHelper`, `GET`, `POST`, `PUT`, `DELETE`, `HEAD`, `asObservableSuccess`, `awaitSuccess`, `newCachelessCallWithProgress`, `ProgressListener` | Real implementations. `NetworkHelper` keeps the 1.5 `client`/`cloudflareClient` fields and the 1.6 `nonCloudflareClient`/`defaultUserAgentProvider()` members, plus a `(Context)` constructor. |
| `eu.kanade.tachiyomi.util.lang` | `awaitSingle` for RxJava 1 | Cancels the Rx subscription on coroutine cancel. |
| `tachiyomi.core.common.util.lang` | `awaitSingle` alias | Keep the ABI the pinned files import. |
| `uy.kohesive.injekt` | the real `injekt-core` plus a root scope | Register `Context`, `Application` and `NetworkHelper`. The pinned `ConfigurableSource` asks for `Context`; the 1.4 fixtures ask for `Application`. |
| `android.*` | stubs listed in 4.9 | No Android runtime. |
| `androidx.preference.*` | stubs listed in 4.9 | Model only. |
| `okhttp3`, `okio`, `org.jsoup`, `rx`, `kotlinx.*` | pinned jars | Provided, never bundled by extensions. |

The Kotlin standard library version is 2.4.10. The engine's `kotlin-stdlib` must be on the extension parent loader. Do not add it to each extension JAR.

### 4.9 Android stub set

The four archived 1.4 fixtures reference this exact set:

```
android.app.Application
android.content.Context
android.content.SharedPreferences
android.content.SharedPreferences$Editor
android.net.Uri
android.net.Uri$Builder
android.text.Editable
android.text.TextWatcher
android.util.Base64
android.util.Log
android.view.View
android.widget.Button
android.widget.EditText
android.widget.Toast
androidx.preference.CheckBoxPreference
androidx.preference.EditTextPreference
androidx.preference.EditTextPreference$OnBindEditTextListener
androidx.preference.MultiSelectListPreference
androidx.preference.Preference
androidx.preference.Preference$OnPreferenceChangeListener
androidx.preference.PreferenceScreen
```

Add other classes only when a fixture's `javap` or a load error proves the need. Each stub must:

- Have the exact package, class name and method descriptors the extension links against.
- Back `SharedPreferences` with a JSON file per source key (`source_<id>`).
- Make `Toast` emit an engine event, not a fake UI.
- Throw `UnsupportedOperationException` with a clear message for a method the engine does not implement. Do not return a fake value.

`androidx.preference.PreferenceScreen` is a model tree. The source preference screen renders these types:

- `PreferenceCategory`
- `Preference` (info row)
- `EditTextPreference`
- `ListPreference`
- `MultiSelectListPreference`
- `CheckBoxPreference`
- `SwitchPreferenceCompat`

The renderer calls `OnPreferenceChangeListener` and rejects the change if it returns false. `OnBindEditTextListener` runs before the field is shown; the renderer copies `inputType`, `hint` and `text` from the stub.

### 4.10 Network and image requests

`NetworkHelper` owns one `OkHttpClient`:

- Cookie jar backed by `cookies.json` (domain, path, name, value, secure, expires).
- Connect timeout, read timeout and call timeout from policy.
- User agent from policy.
- No logging interceptor unless `java.logging` is present and a debug flag is on.
- Redirects follow OkHttp defaults.
- TLS uses the runtime trust store. Never call `trustAllCerts`.

Image request serialization:

```json
{"url":"https://example.com/01.jpg",
 "method":"GET",
 "headers":[["Referer","https://example.com/manga/1"],["User-Agent","..."]],
 "cookies":[{"name":"sid","value":"...","domain":"example.com","path":"/","secure":true,"expiresAt":0}]}
```

Java fetch rules:

- Build the request through `HttpSource.youshikiImageRequest(page)`. Do not assemble a URL in Swift.
- Use the extension's client, so headers, cookies, redirects and TLS are the same as a source call.
- Write to a temp file in the same directory, `fsync`, then rename. A failed or cancelled fetch deletes the temp file.
- Cache bytes only after a 200 response with an image content type or a decodable image.
- Reject a non-HTTP(S) scheme with `unsupported_scheme`. Do not follow a redirect to a non-HTTP(S) scheme.
- Return the file path, content type, byte count and SHA-256. Do not return a byte array.
- `destinationPath` must resolve under the cache root passed at boot (`-Dyoushiki.cache`). Resolve symlinks, reject `..` and reject a path outside the root with `bad_request`.
- Reject an image larger than `maximumImageBytes` with `image_too_large`. Delete the temp file.

Native fallback rules, only after an owner-approved TLS repair:

- Set `httpShouldHandleCookies = false`.
- Set every header and every cookie explicitly.
- Use the same scheme and redirect rules.
- Never relax certificate or hostname validation.

### 4.11 Desktop runner (Gate 1)

The same engine JAR runs on the Mac JVM. It is a test tool, not a server.

Command:

```sh
./scripts/build-desktop-engine.sh
java -cp "engine/build/libs/*" app.youshiki.desktop.DesktopRunner \
  --apk fixtures/<name>.apk \
  --source <sourceId> \
  --query "<query>" \
  --out build/gate1/<name>.json
```

It prints one JSON object per step: `inspect`, `load`, `search`, `details`, `chapters`, `pages`, `fetchImage`. `fetchImage` writes a file and records its SHA-256. It does not rewrite the APK. It does not use a server substitute.

Gate 1 passes when one unchanged APK completes all steps on the desktop with a real network response. The JSON is the golden file for the device run.

### 4.12 Suwayomi compatibility

Not built in the MVP.

The engine op names and DTOs are the seam. A post-MVP adapter can expose a Suwayomi-compatible GraphQL subset on the desktop runner. It must call the same engine ops and the same unchanged APK. It must not become an engine backend or a source substitute. Do not claim Suwayomi compatibility until a real Suwayomi client connects and the response matches.

A network API inside the iOS app is not planned. It would add a listening socket, authentication and a second lifecycle to a reader app.

---

## 5. Offline, failure and policy

### 5.1 Connectivity model

| State | Detection | UI |
|---|---|---|
| Online | `NWPathMonitor` says satisfied and the last call succeeded | Normal. |
| Unknown | First 300 ms after launch, or monitor not ready | Normal. Do not show a banner. |
| Offline | Monitor says unsatisfied | Show an inline "Offline" note on Browse and Detail. Library, history and downloads stay usable. |
| Source unreachable | A call fails with a network error while the monitor is satisfied | Show the error in place. Keep cached data. |

Rules:

- Do not clear cached data when offline.
- Do not start a source call while offline. Return `offline` immediately and show a retry.
- A manga detail screen shows cached details and chapters when offline. A chapter with no downloaded pages shows "Not downloaded".
- The reader checks local pages first. It calls `fetchImage` only for missing pages and only when online.

### 5.2 Failure copy

| Failure | User text | Action |
|---|---|---|
| `network_tls_failed` | "Secure connection failed." | Retry. Show the host only in Diagnostics. |
| `network_http_error` | "The source returned HTTP 403." | Retry. |
| `cloudflare_challenge` | "This source needs a browser check. This build cannot show it." | Close. |
| `source_needs_settings` | "Set up this source first." | Open source settings, if available. |
| `missing_class` | "This extension needs <class>, which this build does not provide." | Remove extension. |
| `conversion_failed` | "The APK could not be converted. The installed version is unchanged." | Show detail in a sheet. |
| `signature_invalid` | "The APK signature is not valid. Nothing was installed." | Close. |
| `signer_changed` | "The new APK uses a different signing key. Remove the old extension first." | Close. |
| `version_downgrade` | "The installed version is newer." | Close. |
| `extension_unsupported_lib` | "This extension needs library 1.7. This build supports 1.4 and 1.6." | Close. |
| `out_of_memory` | "The phone ran out of memory. Close other apps and retry." | Retry. |
| `cancelled` | No error. | None. |

No error text includes a stack trace. Diagnostics may show a redacted stack.

### 5.3 Policy type

One type holds every number. Code reads it. Do not hardcode a number in a view.

```swift
import Foundation
import CoreGraphics

enum YoushikiPolicy {
    // Library
    static let libraryEntryLimit = 5_000
    static let historyEntryLimit = 10_000
    static let gridCompactColumns = 3
    static let gridRegularPortraitColumns = 5
    static let gridRegularLandscapeColumns = 7
    static let gridCellMinimumWidth: CGFloat = 140
    static let contentMaximumWidth: CGFloat = 1_200
    static let readableMaximumWidth: CGFloat = 700
    static let coverCacheLimitBytes = 128 * 1024 * 1024
    static let coverMaximumPixel = 600

    // Engine
    static let engineHeapMiB = 256
    static let engineStackKiB = 1_024
    static let engineBootTimeout: TimeInterval = 20
    static let engineCallTimeout: TimeInterval = 60
    static let engineSearchTimeout: TimeInterval = 90
    static let engineImportPollInterval: TimeInterval = 0.25
    static let engineResponseLimitBytes = 8 * 1024 * 1024
    static let engineWorkerCount = 2
    static let engineImageWorkerCount = 2

    // Import and trust
    static let supportedLibraryVersions: Set<Double> = [1.4, 1.6]
    static let maximumAPKBytes = 64 * 1024 * 1024
    static let maximumZipEntries = 20_000
    static let maximumUncompressedBytes = 256 * 1024 * 1024
    static let maximumDEXBytes = 32 * 1024 * 1024
    static let maximumClassCount = 60_000
    static let maximumCompressionRatio = 100
    static let conversionTimeout: TimeInterval = 300
    static let maximumExtensionCount = 50

    // Network
    static let connectTimeout: TimeInterval = 20
    static let readTimeout: TimeInterval = 30
    static let callTimeout: TimeInterval = 120
    static let imageRequestTimeout: TimeInterval = 60
    static let pageSessionChapterLimit = 8
    static let pageSessionPageLimit = 2_000
    static let maximumImageBytes = 32 * 1024 * 1024
    static let maximumRedirects = 10
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    // Reader
    static let prefetchPageCount = 3
    static let pageCacheLimitBytes = 512 * 1024 * 1024
    static let pageMaximumPixel = 4_096
    static let webtoonPageGap: CGFloat = 8
    static let pageTransitionDuration: TimeInterval = 0.25
    static let chromeFadeDuration: TimeInterval = 0.18
    static let doubleTapZoomScale: CGFloat = 2.0
    static let maximumZoomScale: CGFloat = 4.0
    static let tapZoneFraction: CGFloat = 0.33
    static let progressSaveDebounce: TimeInterval = 0.5
    static let downloadChapterConcurrency = 2

    // UI
    static let bottomBarHeight: CGFloat = 56
    static let minimumHitTarget: CGFloat = 44
    static let toggleWidth: CGFloat = 51
    static let toggleHeight: CGFloat = 31
    static let sheetTopCornerRadius: CGFloat = 20
    static let sheetGrabberTopInset: CGFloat = 8
    static let sheetGrabberHeight: CGFloat = 5
    static let sheetGrabberToContent: CGFloat = 20
    static let sheetBottomPadding: CGFloat = 12
    static let sheetMaximumHeightFraction: CGFloat = 0.9
    static let sheetPresentationDuration: TimeInterval = 0.32
    static let bottomBarAnimationDuration: TimeInterval = 0.22
    static let spinnerDelay: TimeInterval = 0.15
    static let toastDuration: TimeInterval = 2.0
}
```

Policy tests assert these relations:

- `maximumDEXBytes < maximumAPKBytes`.
- `maximumUncompressedBytes < maximumAPKBytes * 8`.
- `coverCacheLimitBytes + pageCacheLimitBytes < 1 GiB`.
- `sheetMaximumHeightFraction` is at most 0.9 and at least 0.5.
- `minimumHitTarget` is at least 44.
- `toggleWidth / toggleHeight` equals 51 / 31 within 0.01.
- Every timeout is positive and below 600 s.
- `prefetchPageCount` is at least 2 and at most 5.
- `pageSessionChapterLimit` is at least 1 and at most 32.
- `pageSessionPageLimit` is at least 100.
- `maximumImageBytes` is at least 4 MiB and at most 128 MiB.

All performance numbers in section 12 are targets, not measurements. Change a target only with a measured number and a date.

---

## 6. Screens, navigation and gestures

### 6.1 Navigation map

```
YKAppShell
├─ Library (tab root) ──push──> Manga detail ──present──> Reader
│                                      └─push──> Downloads (filtered)
├─ Browse (tab root)
│   ├─ Sources ──push──> Source browse ──push──> Manga detail
│   ├─ Extensions ──push──> Extension detail
│   └─ Import sheet
├─ History (tab root) ──push──> Manga detail
└─ Settings (tab root)
    ├─ Reader defaults
    ├─ Content filter
    ├─ Storage and downloads
    ├─ Extensions and trust
    ├─ Diagnostics
    └─ About and licenses
```

Sheets: filters, reader settings, import, trust explainer, source settings, confirmations, errors with detail. Sheets never sit in front of a navigation step.

### 6.2 Reference apps

- Mihon (local source read in `../SekaiManga/ref/mihon`): grid library with unread badges, a separate Browse for sources and extensions, chapter list with read state, paged and webtoon readers.
- TachiyomiSY: same lineage as Mihon. Its UI was not inspected in this workspace.
- Tachimanga (iOS): the supplied method describes its APK import flow: manifest, compatibility check, DEX conversion, assets, load source. Its UI was not inspected in this workspace.

Local Mihon reference paths (commit `ed3b5305`, 8 Apr 2026):

| Behavior | Path |
|---|---|
| Library grid and tabs | `app/src/main/java/eu/kanade/tachiyomi/ui/library/LibraryTab.kt` |
| Library display modes | `domain/src/main/java/tachiyomi/domain/library/model/LibraryDisplayMode.kt` |
| Source browse and filters | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/source/browse/BrowseSourceScreen.kt` |
| Manga detail and chapter list | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/MangaScreen.kt` |
| Reading modes | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/setting/ReadingMode.kt` |
| Paged viewers | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/pager/PagerViewers.kt` |
| Webtoon viewer | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/webtoon/WebtoonViewer.kt` |
| Extension load and metadata | `app/src/main/java/eu/kanade/tachiyomi/extension/util/ExtensionLoader.kt` |
| Source API | `source-api/src/commonMain/kotlin/eu/kanade/tachiyomi/source/` (local 1.5 layout) |

The pinned `v0.21.2` paths differ: `source-api/src/main/kotlin/...`, lib versions `[1.4, 1.6]`, and `DelegateLastClassLoaderCompat`. Use the pinned path for the API and the local path for UI behavior.

Better approach for Youshiki:

- Show the signer and the exact compatibility result before any code runs. Mihon shows an untrusted extension, but the trust decision is easier to understand with a hash and a plain sentence.
- Keep source browse and extension management on separate pills. Do not mix them in one list.
- Show a real progress phase during conversion. A single spinner hides the slowest step.
- Keep the reader chrome minimal and never claim text that is not there.

| Journey | Reference | Better approach |
|---|---|---|
| Library | Mihon grid with unread badges; Tachimanga (iOS, UI not inspected) | Grid with a downloaded dot and an honest empty state. No fake rows while loading. |
| Import | Mihon extension manager; the Tachimanga flow described in the supplied method | Show package, version, lib version, signer hash and conversion phases before load. |
| Reader | Mihon paged and webtoon viewers; TachiyomiSY shares the lineage | Per-page error and retry, progress bar, no invented page text. |
| Offline | Mihon downloads | Mark a chapter "Incomplete" until every page is present. Never call a partial chapter downloaded. |

### 6.3 Library

Frames: `bHEX3` (empty) and `G9sJT` (with titles). See `design/INDEX.md` for every node id.

| State | UI | Actions |
|---|---|---|
| First launch, no extension | Large title "Library". Empty art-free message: "Add a source to start." One "Browse sources" button. | Open Browse. |
| Loading | Centered spinner after 150 ms. No skeleton rows. | None. |
| Empty, sources exist | "Your library is empty." "Find a title in Browse." | Open Browse. |
| Populated | Grid. Each cell: cover, title (max 3 lines), source badge, unread count, downloaded dot. | Tap opens detail. Long press opens a custom menu anchored to the cell: Open, Mark read, Remove. |
| Filtered empty | "Nothing matches this filter." | Clear filter. |
| Offline | Same grid. Small "Offline" note at the top. Covers from cache. | Open downloaded entries. |
| Store error | "Library data could not be read." | Retry, or Reset with confirmation. |
| Largest text | 2 columns. Title 4 lines. Count badge moves below the title. | Same. |
| VoiceOver | Cell label: "<title>, <n> unread, <source>, downloaded". Custom actions: Open, Mark read, Remove. | Same. |
| Reduce Motion | No cover zoom on open. Crossfade only. | Same. |

Toolbar: large leading title, trailing `YKIconButton` for sort/filter. The bottom bar shows Library, Browse, History, Settings. The bar hides while a detail screen is pushed and returns with the interactive pop.

Sort options: Title, Last read, Date added, Unread first. Filter: All, Downloaded, Unread.

### 6.4 Browse

Two pills at the top: Sources and Extensions. A custom search field filters the current list.

Sources, grouped by language:

| State | UI | Actions |
|---|---|---|
| No extensions | "No sources installed." | Import extension. |
| Loading | Spinner. | None. |
| Loaded | Rows: source name, language, count of library entries. | Tap opens source browse. |
| Search no result | "No source matches." | Clear search. |
| Disabled by content filter | Hidden. A note says "Some sources are hidden by your content setting." | Open setting. |

Extensions:

| State | UI | Actions |
|---|---|---|
| Empty | "No extensions installed." | Import APK. |
| Installed | Row: name, version, lib version, source count, trust state, error badge. | Open detail. |
| Untrusted | Row with "Not trusted". | Open detail, trust. |
| Unsupported | Row with "Library 1.7". | Open detail. |
| Import running | A sheet with phase, DEX index, elapsed time and Cancel. | Cancel before publish. |
| Import failed | Sheet with reason and detail. | Close, retry. |

Extension detail:

- Name, package, version name, version code, lib version, source classes, signer SHA-256 (monospace, copy action), APK SHA-256, installed at, content warning.
- Buttons: Trust and load (first install), Update (new APK imported from Files), Remove, Revoke trust.
- States: loaded, untrusted, unsupported lib, signature invalid, load failed with the exact missing class, signer changed, source id collision.

Import sheet sequence:

1. Files picker. OS-owned surface. The harness does not require an allow marker for it.
2. Row: file name and size.
3. Row: package, label, version, lib version, signer hash.
4. Warning text: "Extensions are code from outside this app. A trusted extension can read this app's files and use the network. Trust only code you got from a source you trust."
5. Primary button: "Trust and import". Secondary: Cancel.
6. Progress: Inspect, Convert DEX n of m, Publish, Load sources.
7. Result: sources list, or the failure.

### 6.5 Source browse

| State | UI | Actions |
|---|---|---|
| Loading first page | Spinner. Title stays. | Back. |
| Loaded | Pills Latest and Popular (only when supported), search field, filter button, list/grid of covers. | Tap manga. Scroll loads the next page. |
| Empty | "No titles on this page." | Retry. |
| Search empty | "No result for <query>." | Clear. |
| End of list | No footer. Do not show a fake row. | None. |
| Error | Inline error with source name and reason. | Retry. |
| Needs settings | "Set up <source> first." | Open source settings. |
| Offline | "You are offline. Browse needs a connection." | Retry when online. |
| Filters active | Filter button shows a dot. | Open filter sheet. |

Filter sheet: dynamic list, one control per filter type. Text field for Text, pills for Select, toggle for CheckBox, three-state pills for TriState, sort control for Sort. Apply and Reset. The sheet height fits content up to 90%.

### 6.6 Manga detail

| State | UI | Actions |
|---|---|---|
| Loading | Header spinner, chapter list spinner. | Back. |
| Loaded, not in library | Cover, title, author/artist, status, description, genre pills. Button "Add to library". | Add. |
| Loaded, in library | Button "In library". Unread count in the chapter header. | Remove with confirmation. |
| Chapters loading | Spinner under the header. | None. |
| Chapters loaded | Continue button, chapter rows with number, name, date, scanlator, read state, downloaded state. | Tap opens reader. Long press opens menu: Mark read/unread, Download, Delete download. |
| Chapters empty | "This source lists no chapters." | Refresh. |
| Details error, cache exists | Cached header plus "Could not refresh." | Retry. |
| Offline, cache exists | Cached header and chapters. Downloaded rows enabled. | Open downloaded chapter. |
| Source removed | "The source for this entry is not installed." | Remove entry. |
| Largest text | Cover 40% width; metadata stacks. Chapter rows grow. | Same. |

Chapter sort: source order, number ascending, number descending, date. Filter: all, unread, downloaded.

### 6.7 Reader

Entry: full-screen presentation. No bottom bar. Custom top chrome and bottom progress chrome. Chrome fades out after 3 s of no touch. A center tap toggles chrome. Edge taps turn pages in paged modes. In webtoon mode, edge taps do nothing; tap center toggles chrome.

Modes:

| Mode | Behavior |
|---|---|
| LTR pager | Horizontal paging, page 1 at the left. Next page is a left swipe. |
| RTL pager | Horizontal paging, page 1 at the right. Next page is a right swipe. |
| Vertical pager | Vertical paging, one page per screen. |
| Webtoon | Continuous vertical scroll, 8 pt gap between pages. |

Mihon also has `CONTINUOUS_VERTICAL` (no gaps). The MVP ships Webtoon with gaps. The no-gap variant is post-MVP. The local enum is `app/src/main/java/eu/kanade/tachiyomi/ui/reader/setting/ReadingMode.kt`.

Not in the MVP: dual-page spread, crop borders, page transitions, volume-key paging, missing-chapter markers.

| State | UI | Actions |
|---|---|---|
| Chapter loading | Center spinner, chapter title in chrome. | Back. |
| Page queued | Neutral background, page number. | None. |
| Page loading | Small spinner in the page area. | Tap retry after 10 s. |
| Page loaded | Image, fit width by default. | Pinch zoom, double tap 2×. |
| Page error | Page-sized message with the reason. | Retry. |
| Chapter end | Transition panel: "End of chapter", next chapter button. | Next or back. |
| Next chapter loading | Transition panel stays. | Cancel. |
| Offline, missing page | "Not downloaded." | Retry when online. |
| No pages | "This chapter has no pages." | Back. |
| Restored progress | Opens at the saved page, chrome shows "Page n of m". | Same. |
| Largest text | Chrome labels wrap. Page image unaffected. | Same. |
| VoiceOver | Image label "Page n of m". Custom actions: Next page, Previous page, Chapter list, Reading mode. | Same. |
| Reduce Motion | No page slide animation. Instant page change. | Same. |

Gestures and thresholds:

- Edge tap zone is 33% of the width on each side in paged modes. Center is the middle 34%.
- Horizontal swipe must pass 20% of the width or have velocity above 300 pt/s to turn a page. The page follows the finger below that; it snaps back.
- Double tap toggles between fit width and 2× at the tap point. Pinch range is 1× to 4×.
- A drag down from the top 44 pt closes the reader only when the page is not zoomed and not scrolled. The reader follows the finger. If the drag is less than 25% of the height, it restores. This rule does not apply while the webtoon is scrolled away from the top.
- No long-press context menu. A long press does nothing.

Reader settings sheet:

- Mode pills: LTR, RTL, Vertical, Webtoon.
- Fit: Width, Height, Original.
- Background: Black, Dark gray, White.
- Page number toggle.
- Keep screen on toggle (default on while the reader is visible).
- These defaults apply to new chapters. A per-manga mode overrides the default.

Reading progress:

- Save `chapterUrl`, `pageIndex` and `updatedAt` after 0.5 s of rest, on chapter change, on background and on dismiss.
- Mark a chapter read when the last page is shown for 1 s, or when the user taps "Mark read".
- Resume opens the saved page. If the chapter is gone, open the first unread chapter.

### 6.8 History

| State | UI | Actions |
|---|---|---|
| Empty | "Nothing read yet." | Open Library. |
| Populated | Rows grouped by day: cover, title, chapter, page, time. | Tap resumes. Long press: Remove, Open detail. |
| Cleared | Empty state. | None. |
| Largest text | Rows grow; time moves below the title. | Same. |

Header trailing action: Clear history. It uses a custom confirmation sheet.

### 6.9 Source preferences

One pushed screen per configurable source. The engine calls `setupPreferenceScreen` on a stub tree, then returns a preference DTO list.

| State | UI | Actions |
|---|---|---|
| Loading | Spinner. | Back. |
| No settings | "This source has no settings." | Back. |
| Loaded | Rows by type: text, list, multi-select, toggle, info, category. Values from `SharedPreferences`. | Edit. Save writes through the engine. |
| Validation error | Inline error under the field. The old value stays. | Fix, retry. |
| Save failure | Inline error. The field keeps the typed value. | Retry. |
| Unknown type | Row shows "Unsupported setting: <type>". The rest of the screen works. | None. |
| Source removed | "This source is no longer installed." | Back. |

Do not render an Android view. Read the stub fields and use `YKPreferenceRow`.

Downloads: there is no global Downloads screen in the MVP. A chapter's download state is on its row in Manga detail. Storage totals and "Clear downloads" are in Settings → Storage. A global queue screen is post-MVP.

### 6.10 Settings

Sections:

1. Reader defaults (mode, fit, background, page number).
2. Library (sort, filter, columns on iPad).
3. Content (show adult sources; default off; requires confirmation).
4. Storage (cover cache, page cache, clear caches; downloads size).
5. Extensions and trust (count, revoke all, remove all; both destructive and confirmed).
6. Diagnostics (Gate 0 result, runtime version, module list, class availability, copy report).
7. About (version, licenses, source rights, privacy).

| State | UI |
|---|---|
| Clearing cache | Row spinner; other rows disabled. |
| Clear error | Inline error and Retry. |
| No extensions | Extension section shows "None installed". |
| Diagnostics running | Probe button disabled; "Running". |
| Diagnostics done | Text report and "Copy". |

### 6.11 Onboarding and trust explainer

One full-height sheet on first launch after an import attempt, or from Settings → About:

- What an extension is: an APK with code written for Tachiyomi.
- What the app does: reads the manifest, verifies the signature, converts the DEX and runs the code in an embedded JVM.
- What the app does not do: sandbox the code, guarantee the site, or grant content rights.
- What the user must decide: trust the signer.
- Buttons: "I understand" and "Read more" (opens About).

Store the acknowledgement in `settings.json`. Do not block the library on it.

### 6.12 iPad

- `UITraitCollection.horizontalSizeClass == .regular` selects the regular grid columns.
- Content is centered with `contentMaximumWidth`. Lists use `readableMaximumWidth`.
- Sheets span the screen width and inset their content to `readableMaximumWidth`.
- The reader fills the window. Paged pages center with fit height when the window is landscape.
- On multitasking resize, the grid invalidates its layout and the reader refits the current page. Do not reload data.
- Keyboard: left/right arrows turn pages in paged modes; Escape closes chrome then the reader. Space toggles chrome. These are additive to touch.
- No split view in the MVP. A future two-pane detail is planned, not built. The app is still universal and usable on iPad.

### 6.13 Haptics

- Light impact on page snap and on sheet open.
- Success notification on a completed import.
- Warning notification on a rejected import.
- No haptics in the reader page turn when Reduce Motion is on? Haptics are independent; keep light impact.

---

## 7. Graphics and animation

There is no Metal renderer and no custom shader. Use Core Animation and UIKit.

| Animation | Duration | Curve | Reduce Motion |
|---|---|---|---|
| Bottom bar slide | 0.22 s | ease-in-out | Crossfade 0.15 s |
| Sheet present | 0.32 s | spring, damping 0.86 | Crossfade 0.15 s |
| Reader chrome fade | 0.18 s | ease-out | Instant |
| Page snap | 0.25 s | ease-out | Instant |
| Cover fade-in | 0.15 s | ease-out | Instant |
| Push/pop | system interactive transition | follow finger | Crossfade |

Frame budget: 16.7 ms at 60 Hz on the iPhone 11. The reader must not decode images on the main thread. The library must not load full covers into memory. Blur is limited to the sheet scrim; no live blur behind moving content.

The reader image grows inside its page container. It never draws outside the container. Zoom transforms the image view, not the window.

---

## 8. Design system

### 8.1 Status

`youshiki.pen` exists at the repo root; node ids are in `design/INDEX.md`. Tokens are the file variables `bg surface raised text muted border accent`. Change a color in the `.pen` first, then in the token file.

Provisional tokens live in `Youshiki/DesignSystem/YKTokens.swift`:

```swift
enum YKColor {
    static let background = UIColor { trait in
        trait.userInterfaceStyle == .dark ? UIColor(white: 0.07, alpha: 1) : UIColor(white: 0.98, alpha: 1)
    }
    static let surface = UIColor { trait in
        trait.userInterfaceStyle == .dark ? UIColor(white: 0.12, alpha: 1) : .white
    }
    static let textPrimary = UIColor.label
    static let textSecondary = UIColor.secondaryLabel
    static let accent = UIColor { trait in
        trait.userInterfaceStyle == .dark ? UIColor(red: 0.55, green: 0.78, blue: 0.95, alpha: 1)
                                          : UIColor(red: 0.10, green: 0.38, blue: 0.62, alpha: 1)
    }
    static let separator = UIColor.separator
    static let readerBackground = UIColor.black
}

enum YKFont {
    static func title() -> UIFont { scaled(.largeTitle, weight: .bold) }
    static func section() -> UIFont { scaled(.title3, weight: .semibold) }
    static func body() -> UIFont { scaled(.body, weight: .regular) }
    static func caption() -> UIFont { scaled(.caption1, weight: .regular) }
    static func mono() -> UIFont { UIFont.monospacedSystemFont(ofSize: 13, weight: .regular) }

    private static func scaled(_ style: UIFont.TextStyle, weight: UIFont.Weight) -> UIFont {
        let font = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: style).pointSize, weight: weight)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: font)
    }
}
```

Spacing: 4, 8, 12, 16, 20, 24, 32. Radius: 8 for controls, 12 for cards, 20 for sheet top corners. These are provisional until the `.pen` variables exist.

### 8.2 Components

Use the kit. Do not reimplement:

- `YKTopBar(style: .root/.pushed)`, `YKIconButton`
- `YKNavigationController`
- `YKTabShell`, `YKBottomBar`
- `YKToggle` (51 × 31)
- `YKPills`
- `YKChoiceRow`
- `YKSheetController`, `YKResultSheetController`
- `YKMenu`, `YKDropdownButton`
- `YKAlert`
- `UIScrollView.disableOverscroll()`

App-specific components:

- `YKLibraryCell`
- `YKChapterRow`
- `YKSourceRow`
- `YKExtensionRow`
- `YKReaderTopBar`, `YKReaderProgressBar`
- `YKFilterControl` (maps filter DTO types to the kit controls)
- `YKPreferenceRow` (maps preference stubs to kit controls)
- `YKEmptyState`

### 8.3 Mapping from the design file

When the owner creates the `.pen` file:

1. Read the variables with `Print(GetVariables())`.
2. Replace provisional tokens with the variables. Keep the variable names in comments.
3. Map each planned frame name to a node id. Add the ids to this section and to the screen LLD blocks.
4. Save the `.pen` file before code changes. Ask the owner to press Cmd+S.

Do not use the unrelated `../nusic/design/nusic.pen`.

---

## 9. watchOS, widgets, Siri and Live Activities

None. Do not add:

- A watch app.
- A widget or Control Center control.
- App Intents, Siri phrases, Spotlight entities.
- A Live Activity or Dynamic Island UI.
- A share extension or a notification service extension.

The only system surfaces are the document picker, the keyboard, the share sheet for a copied report, and permission prompts.

---

## 10. Accessibility, localization and privacy

### 10.1 Accessibility

- Every icon-only button has an `accessibilityLabel` and a 44 × 44 pt frame.
- Every screen supports Dynamic Type through `UIFontMetrics` and `adjustsFontForContentSizeCategory`. Test at the largest accessibility size.
- VoiceOver order matches visual order. Sheets move focus to their title and restore focus on dismiss.
- Reader images announce only "Page n of m". The app has no page text. Do not add a fake label such as "Manga page with dialogue".
- Reader custom actions: Next page, Previous page, Chapter list, Reading mode, Toggle chrome.
- Library custom actions: Open, Mark read, Remove.
- Contrast: text uses `label`/`secondaryLabel` or a measured pair. The accent on background must reach 4.5:1 for body text.
- Reduce Motion: use the crossfade table in section 7.
- Reduce Transparency: replace the sheet scrim with a solid color.
- Bold Text: rely on system fonts.
- Switch Control: every action is a real control, not a gesture only.
- Voice Control: visible labels match accessibility labels.

### 10.2 Localization

- MVP UI language: English.
- All user strings live in `Localizable.xcstrings`. No string literals in views.
- Source names, manga titles and chapter names are content. Never translate them.
- The UI does not mirror for RTL languages in the MVP. The reader supports RTL page order independently of UI direction.
- Date and number formatting use `Date.FormatStyle` and `Number.FormatStyle`.
- All images that carry meaning have a label. Decorative images have no label.

### 10.3 Privacy

What leaves the device:

- HTTP requests to the source site the user chose.
- Image requests to the source's image host.
- Nothing else.

What stays on device:

- Library, history, extensions, cookies and caches.
- Diagnostics reports. They are written to the app container and shared only when the user taps Copy.

No analytics, no crash reporting SDK, no account, no telemetry, no AI. App Privacy answer for the MVP: "Data Not Collected". This is true only while no diagnostic upload exists.

App Review notes draft:

> Youshiki is a manga reader. It does not include any manga source or content. The user supplies an extension APK that they obtained elsewhere. The app verifies the APK signature, shows the signer, and asks for explicit trust before it runs the extension code in an embedded Java runtime. The app includes no store, no catalog and no downloaded executable content. All content is fetched by the user's chosen extension from the site the user chooses.

### 10.4 Content rights

- The app ships no manga, no cover and no source index.
- The onboarding text says the user must have the right to access the content.
- The app does not bypass a paywall, a login or a technical protection measure.
- A source that needs a WebView challenge is not supported, not bypassed.

---

## 11. Edge cases

Each item gives the expected behavior.

1. **APK is not a ZIP.** Reject before conversion: "This file is not a valid APK." No file is installed.
2. **APK is a ZIP but has no manifest.** Reject: "This APK has no AndroidManifest.xml."
3. **APK lacks `tachiyomi.extension`.** Reject: "This is not a Tachiyomi extension."
4. **Manifest is binary AXML with an unknown chunk.** Reject with `manifest_parse_failed`. Do not guess.
5. **Version name has no dot.** Lib version is null. Reject with the version name shown.
6. **Lib version is 1.3 or 1.7.** Reject and list 1.4–1.6.
7. **Lib version 1.5.** Reject by default, because the pinned release does not list it. Add it only after a 1.5 fixture passes the full flow. Do not add a speculative shim for it.
7b. **A 1.4 extension calls `getMangaDetails` or `getChapterList` directly.** The 1.6 interface does not have those methods. The call fails with `NoSuchMethodError`. Report `missing_method` with the class and method. Do not add a shim unless a fixture proves the call path and the plan is updated.
8. **Two `classes.dex` entries with the same name.** Reject as a malformed ZIP.
9. **Multi-DEX with a duplicate class.** Reject the conversion. Do not choose one.
10. **DEX entry expands beyond the limit.** Reject with `zip_bomb`.
11. **ZIP entry path contains `..` or an absolute path.** Reject. Never write outside staging.
12. **Compression ratio is above 100:1.** Reject with `zip_bomb`.
13. **APK is larger than 64 MiB.** Reject before reading the manifest.
14. **Disk fills during conversion.** Fail the import, delete staging, keep the installed version. Show the free-space requirement.
15. **Conversion times out at 300 s.** Mark abandoned, keep the old version. Offer "Try again" once.
16. **User cancels conversion.** Mark abandoned. The worker may run to the end. Delete staging. Never publish.
17. **App goes to background during conversion.** Continue while the system allows. If suspended, resume the worker when foregrounded. The import token survives. Do not claim background completion.
18. **JVM fails to boot.** Show `boot_failed` with the JNI result. Library and history still work. No extension runs.
19. **A class needs `java.util.logging`.** If the module is absent, the call fails with `missing_class` and names it. Do not ship a fake logger.
20. **A class needs `javax.xml`.** Same. Do not add `java.desktop`.
21. **TLS handshake fails.** Show `network_tls_failed`. Do not retry with a permissive socket factory.
22. **Certificate is expired.** Same failure. Do not cache a bypass.
23. **HTTP 403 with a Cloudflare challenge.** Show `cloudflare_challenge`. Do not open a hidden WebView.
24. **HTTP 429.** Show "Rate limited. Wait and retry." One manual retry.
25. **HTTP 5xx.** Show "The source is unavailable." One manual retry.
26. **Redirect to a login page.** The source call returns the login HTML. The parse fails with `source_call_failed`. The message says the source may need a session.
27. **Cookie expires mid-chapter.** The image request returns 403. Re-resolve the request once. If it still fails, show a page error.
28. **Image URL is relative.** The engine resolves it with the source base URL before returning the request.
29. **Image URL is `data:`.** Return `unsupported_scheme`. Do not decode it in the engine.
30. **Image URL is `intent://`.** Return `unsupported_scheme`.
31. **Image is a WebP or GIF.** Decode with ImageIO. If the frame is animated, show the first frame. Do not claim animation.
32. **Image is corrupt.** Show a page error with Retry. Do not show a placeholder as content.
33. **Page list is empty.** Show "This chapter has no pages."
34. **Page list has 500 pages.** Keep the reader usable. Prefetch only 3. The page number overlay is required.
35. **A webtoon page is 30,000 px tall.** Downsample to 4,096 px on the long edge for display; keep the original bytes in cache. Do not allocate the full bitmap.
36. **Memory warning in the reader.** Drop decoded images outside the visible ±1 window, then the memory cache. Keep disk cache.
37. **App is killed while reading.** The last debounced progress is on disk. Reopening resumes there. At most 0.5 s of progress is lost.
38. **Chapter URL changes in the source.** Resume by chapter URL fails. Match by chapter name and number, then page 0. Tell the user.
39. **Chapter name is empty.** Show "Chapter <n>" or "Oneshot" when the number is -1.
40. **Chapter number is duplicated.** Keep both rows. Do not merge.
41. **Manga URL is relative.** Keep it. The source methods build the request.
42. **Manga title has supplementary Unicode.** Preserve it end to end. Gate 0 proved UTF-16 JNI.
43. **Source id collides with an installed source.** Reject the new extension with `source_id_collision`. Do not replace the old source.
44. **Extension has two source classes and one throws.** Fail the whole extension. Do not show half a source list.
45. **Extension has no source class metadata.** Reject.
46. **Extension's factory returns an empty list.** Load the extension with zero sources and show "No sources". Do not call it a failure.
47. **Extension calls `System.exit`.** The app process ends. This is a trust consequence; the trust sheet says so. On next launch the extension is marked "crashed last run" but stays installed.
48. **Extension starts a non-daemon thread.** The JVM keeps the thread. The app can still exit. Log a warning in Diagnostics.
49. **Extension calls `Thread.stop`.** No engine guard exists. It only affects its own threads.
50. **User imports the same APK again.** Hash matches. Reuse the converted JAR. Do not rewrite trust.
51. **User imports a newer version.** Convert and load the new version. If load fails, keep the old version active and report the error.
52. **User imports an older version.** Reject with `version_downgrade`. Keep the installed version.
53. **User imports a same-version APK with a different signer.** Reject with `signer_changed`.
54. **User imports a same-version APK with the same signer but different bytes.** Accept as a reinstall after conversion. Keep trust by signer.
55. **User revokes trust while a source call runs.** Cancel its tokens. Drop its loader after the calls return. The library keeps entries as stubs.
56. **User removes an extension.** Delete its JAR and APK. Keep library entries as stubs. Keep downloads readable? No: page bytes stay but the source is gone; show them as local only if the chapter record exists. In the MVP, delete its download records with the extension.
57. **Library entry's source is gone.** Show "Source not installed". Disable Open. Allow Remove.
58. **Library reaches 5,000 entries.** Refuse the next add with a clear message. Do not silently drop the oldest.
59. **History reaches 10,000 rows.** Drop the oldest rows at launch. State the limit in Settings.
60. **JSON file is corrupt.** Try `.bak`. If both fail, show the reset option. Never wipe silently.
61. **JSON schema is newer than the app.** Refuse to write. Show "This library was made by a newer Youshiki." Do not downgrade.
62. **Two library writes race.** The store actor serializes them. The last writer wins. The UI updates from the store, not from its local copy.
63. **A selection change happens while a sheet is open.** Only the changed cell updates. The screen behind the sheet does not reload.
64. **iPad window resizes during the reader.** Refit the current page. Do not change the page index.
65. **Rotation during a page turn.** Finish the turn, then relayout. Do not reset zoom without a reason.
66. **Largest Dynamic Type in the chapter list.** The row grows; the read state stays visible; the continue button stays above the home indicator.
67. **VoiceOver reads a manga cover.** The cell label is the title; the cover is not a separate element.
68. **Reduce Motion with a sheet.** Crossfade. Focus still moves.
69. **Offline while a download runs.** Pause the chapter. Keep completed pages. Resume from the next missing page when online.
70. **Download chapter has a failed page.** Mark the chapter "Incomplete". Do not mark it downloaded.
71. **Delete a downloaded chapter while reading it.** Keep the open pages in memory. Mark the chapter not downloaded. Do not crash.
72. **Cache is cleared while the reader is open.** Current decoded pages stay. The next page refetches. Show a small "Cache cleared" notice.
73. **Storage is nearly full.** Warn at 500 MiB free. Refuse a download below 200 MiB. Do not fail silently.
74. **Clock changes while reading.** `Date` is not used for progress ordering. Use a monotonic clock for durations. History timestamps may jump; sort by stored order.
75. **The user opens a deep link from another app.** No deep links in the MVP. The app opens Library.
76. **The user shares a report.** The share sheet is an OS surface. The report contains no cookies and no full URLs with query strings.
77. **The source returns a huge description.** Truncate the display at 2,000 characters with "More". Keep the full value in the store? No: store the truncated value to bound JSON. State the limit.
78. **The source returns HTML in a title.** Render as plain text. Do not interpret HTML.
79. **The source returns an invalid date.** Show "Unknown date". Do not show 1970.
80. **The source changes its filter list between screens.** Ignore stale paths. Apply matching paths only.

---

## 12. Performance and observability

### 12.1 Targets

These are targets. They are not measured. Replace a target with a measured value and a date when a device run exists.

| Metric | Target | Measured |
|---|---|---|
| Cold launch to Library first frame, no engine call | ≤ 1.0 s | not measured |
| Engine boot, no network | ≤ 1.5 s | not measured (Gate 0 total 3.13 s includes HTTPS and payload work) |
| First source call after boot | ≤ 3.0 s plus network | not measured |
| Import of a 1 MiB DEX on device | ≤ 30 s | not measured |
| Import of a 5 MiB multi-DEX APK | ≤ 120 s | not measured |
| Library scroll | 55 fps or better on iPhone 11 | not measured |
| Reader page turn, cached image | ≤ 100 ms to first frame | not measured |
| Reader memory, 20 pages cached | ≤ 350 MiB app total | not measured |
| App memory with JVM idle | ≤ 250 MiB | not measured |
| Search first page, network excluded | ≤ 500 ms parse | not measured |
| Store load, 5,000 entries | ≤ 300 ms | not measured |

Memory budget:

- JVM heap cap: 256 MiB.
- Decoded image cache: 96 MiB (inside the 128 MiB cover limit? No: separate. The reader uses the page cache limit on disk and an in-memory cap of 96 MiB).
- Disk page cache: 512 MiB. Cover disk cache: 128 MiB.
- If the app receives a memory warning, drop decoded images first, then the cover memory cache. Never drop user data.

### 12.2 Observability

Use `Logger(subsystem: "app.farees.youshiki", category:)` and `OSSignposter`.

Categories: `app`, `store`, `engine`, `import`, `reader`, `network`, `ui`.

Signposts:

- `EngineCall` with op name and duration. No URL, no query, no title.
- `Import` with phase and DEX index.
- `ReaderPage` with page index and source (cache or network).
- `StoreWrite` with file name and bytes.

Rules:

- Never log a cookie, an authorization header, a full URL with a query, or a manga title.
- Log the host only.
- Diagnostics collects the last 200 log lines from an in-memory ring buffer. The buffer is cleared on launch.
- The Diagnostics report includes: app version, iOS version, device model, JVM version, runtime modules, class availability results, last probe result, extension count, library count.
- Do not add MetricKit, Crashlytics or any SDK in the MVP.

---

## 13. Tests and gates

### 13.1 Test suites

Swift Testing, in `YoushikiTests/`:

| Suite | Tests |
|---|---|
| `PolicyTests` | The relations in section 5.3. |
| `JSONFileTests` | Atomic write, `.bak` recovery, schema too new, corrupt file. |
| `LibraryStoreTests` | Add, remove, sort, filter, 5,000 limit, duplicate entry. |
| `HistoryStoreTests` | Progress save, resume, 10,000 trim, delete one, clear all. |
| `ExtensionStoreTests` | Trust by package and signer, signer change, downgrade, revoke, source id collision. |
| `ReaderProgressTests` | Page save debounce, chapter end mark, missing chapter fallback. |
| `URLResolutionTests` | Relative image URL, absolute URL, unsupported scheme, redirect scheme. |
| `ImageCacheTests` | Downsample target, memory warning eviction, cancel on reuse. |
| `ImportStateTests` | Every transition in 4.1, including cancel and rollback. |
| `FilterStateTests` | Path apply, stale path ignore, tri-state values. |

Engine tests, JUnit 5 in `engine/test/`:

| Suite | Tests |
|---|---|
| `AxmlReaderTest` | Fixture manifests, string pool, attributes, malformed chunk. |
| `SignerTest` | Known APK signer hashes, unsigned APK, tampered APK. |
| `ConversionTest` | One-DEX fixture, synthetic multi-DEX, duplicate class, zip bomb bounds. |
| `ClassLoaderTest` | Delegate-last order, parent API visibility, duplicate source id. |
| `FilterCodecTest` | DTO round trip. |
| `ImageRequestTest` | Headers, cookies, relative URL, unsupported scheme. |

UI journeys on device:

1. First launch → empty library → Browse → import → trust → source list.
2. Source → search → details → chapters → pages → image → back.
3. Library add → cold launch → open → resume at page.
4. Airplane mode → library → downloaded chapter → page.
5. Import upgrade → rollback on a broken JAR.
6. Signer change → rejected, old version still works.
7. iPad → grid → reader → rotate.
8. VoiceOver pass on Library, Detail and Reader.
9. Largest Dynamic Type on all root screens.
10. Reduce Motion on sheet and page turn.

### 13.2 Fixtures

No fixture is in the workspace. Openly distributed unchanged APK revisions are valid fixtures. A local test content server with public-domain pages is valid source content. The extension still runs on the device; the server is not an engine backend and it does not replace extension execution.

Investigate every reachable fixture before you ask the owner for more. Record for each:

- Where it came from and its license.
- File name, size, SHA-256.
- Package, version name, version code, lib version.
- Signer SHA-256.
- Source ids and names.
- The exact flow used (query, manga, chapter).
- The expected page count and image content type.
- Content rights note. The owner confirms the right to use the test content.

Fixture classes:

1. **Legacy 1.4.** Required. At least one 1.4 APK must complete the full flow. This is the compatibility gate. The four archived 1.4 APKs below are reachable.
2. **Current 1.6.** Recommended. A current HTML/JSON extension proves the 1.6 engine path. It does not replace the 1.4 gate.
3. **Content-server 1.4.** Kavita or Komga against a local test server is acceptable for the full flow, with public-domain pages. This tests JSON APIs, headers and source settings. It is not a substitute for running the extension on device.

The archived 1.4 APKs checked outside the workspace come from `https://github.com/tachiyomiorg/extensions/tree/repo/apk`.

| Fixture | SHA-256 | Signer SHA-256 | Limit |
|---|---|---|---|
| Kavita 1.4.13 | `ba0e7b69ad3bedef41437a5ea2eaaf5f33c1e7ec78cd9fcd35ef1732c1622983` | `7ce04da7773d41b489f4693a366c36bcd0a11fc39b547168553c285bd7348e23` | Needs source settings and a local test Kavita server. |
| Komga 1.4.50 | `078e87636e2293aabb415ecbe762cec965b396da33ff4daff6f8d0c36d67ea0a` | `7ce04da7773d41b489f4693a366c36bcd0a11fc39b547168553c285bd7348e23` | Needs source settings and a local test Komga server. |
| Lanraragi 1.4.15 | `cbc89c106ac3654b7a9ef8b037a2f20ddcf95313728b16810369950e4b9cb1fd` | `7ce04da7773d41b489f4693a366c36bcd0a11fc39b547168553c285bd7348e23` | Needs source settings and a local test Lanraragi server. |
| Tachidesk 1.4.12 | `b9234c3429212af3266394ab7cf502223c00dbb64b7fdb4f71e46200efe0e58e` | `7ce04da7773d41b489f4693a366c36bcd0a11fc39b547168553c285bd7348e23` | Needs a local Suwayomi/Tachidesk test server. |

They prove the 1.4 ABI. They do not satisfy the MVP flow gate unless their servers and settings work.

### 13.3 Gates

**Gate 0 — runtime.** `[VERIFIED]` 6/6 on 22 Oct 2026. Keep the evidence with the build. Re-run after any runtime, bridge or Xcode change that touches the JVM.

**Gate 1 — desktop, unchanged source.** `[VERIFIED]` 22 Oct 2026 for one fixture.
Pass when one unchanged APK completes `inspect → load → search → details → chapters → pages → fetchImage` on the Mac JVM with a live response. Save the JSON and image hash. This is the reference for the device run.

Result for `tachiyomi-all.webtoons-v1.6.2.apk` (SHA-256 `8a9842dc5db97f9d3939a35eb819b154d5805a5338f5e35706d62bd3f0476079`): signer verified, 51 DEX classes converted, search `tower of god` returned 15 results, details `Tower of God: Urek Mazino` by `SIU`, 67 chapters, 130 pages, image HTTP 200 with 156,395 bytes and SHA-256 `1889d8ab88c1a21a1ef83e31f3a03386559084631f2c80f95ada8e8892a6fe01`. Request headers and the cookie jar were kept. Evidence: `local://extension-compat-findings.md`, `engine/compat/`, `scripts/compat-run.sh`.

Two facts from that run change the engine design:

1. dex2jar 2.4.38 drops the constructor owner when R8 merges constructors: DEX `new-instance Lb0; invoke-direct Ljava/lang/Object;-><init>()V` becomes `NEW java/lang/Object` and the JVM verifier rejects the later `putfield`. The same defect turns abstract `Filter$Select` into a directly instantiated class and throws `InstantiationError` in `getFilterList`. `engine/compat/src/dev/youshiki/compat/DexRepair.java` adds a synthetic constructor and rewrites the pair in the converted JAR only. The DEX and the source stay unchanged. For this fixture it patched 11 of 168 sites.
2. The converted JAR, not the APK, is what the class loader reads. Keep the APK for trust and re-conversion; the JAR is cache.

**Gate 2 — device import and trust.** `[PLANNED]`
Pass when the same APK SHA-256 on the phone:
1. Shows the manifest fields and signer hash.
2. Converts every DEX on device.
3. Loads the declared sources only after trust.
4. Rejects a downgrade.
5. Rejects a signer change.
6. Keeps the old version when conversion or load fails.
7. Removes the extension and revokes trust.

**Gate 3 — device full flow, three fixtures.** `[PLANNED]`
Pass when three unchanged APKs each complete search → details → chapters → pages → image on the iPhone 11. At least one fixture must be a 1.4 APK. One fixture also completes on iPad. A current 1.6 fixture may cover the engine path but does not replace the 1.4 fixture. Compare each step with its Gate 1 JSON. A mismatch in page count, chapter count or image hash is a failure until explained.

**Gate per change.**
- Build succeeds on the device target.
- Zero warnings.
- Named tests pass.
- ui-lint clean on touched files.
- The changed screen runs on the phone.
- `PLAN.md` and the `.pen` file are in step.
- No new system chrome, no dummy data.

**No gate is satisfied by a Simulator run or a code reading.**

### 13.4 Device workflow

Use this exact sequence. Do not use `simctl`.

1. **Preflight.** Phone unlocked, Developer Mode on, DDI mounted, cable connected. Confirm the UDID `00008030-001524113E51402E`. Confirm team `JVVUN7BSSF`. Confirm at least 1 GiB free in the app container. Read `evidence/iphone11-runtime-probe.txt`.
2. **Generate.** `xcodegen generate`.
3. **Build.** `xcodebuild -project Youshiki.xcodeproj -scheme Youshiki -configuration Debug -destination 'id=00008030-001524113E51402E' -derivedDataPath build/dd -allowProvisioningUpdates build`. Read the warnings. Stop on any warning.
4. **Install.** `xcrun devicectl device install app --device 00008030-001524113E51402E build/dd/Build/Products/Debug-iphoneos/Youshiki.app`.
5. **Launch with console.** `xcrun devicectl device process launch --console --device 00008030-001524113E51402E app.farees.youshiki`. Keep the console output with the run.
6. **Gate 0 regression.** Launch with `-YoushikiProbe` when the change touches the runtime, the bridge or the JVM. Save the new `runtime-probe.txt` and screenshot to `evidence/`. Do not overwrite old evidence.
7. **Fixture.** Record the APK SHA-256 on the Mac. Put the same file in the phone's Files app. Import it through the document picker. Confirm the SHA-256 that the app shows.
8. **Gate 2.** Run the import, trust, upgrade, downgrade, signer-change and rollback steps. Capture a screenshot at each failure state.
9. **Gate 3.** Run the full flow for each fixture. Use the same query, manga and chapter as the Gate 1 JSON. Record page count, chapter count and the first image SHA-256.
10. **Accessibility and layout.** Run the same screens in dark mode, largest text, VoiceOver and Reduce Motion. Run on iPad for one fixture.
11. **Evidence.** Copy the app report, screenshots and console log to `evidence/<date>-<gate>/`. Add the build id, device, OS, fixture SHA-256 and result. Update `AUDIT.md`.
12. **Stop.** If a gate fails, keep the evidence and report the failure. Do not edit the plan to match a failure.

Screenshots and UI actions may use `agent-device` with the UDID and a fresh state directory. The CoreDevice ID is not accepted by that tool.

---

## 16. macOS

Decision: the same UIKit codebase ships to iPhone, iPad and Apple Silicon Macs. The Mac path is staged, and each stage has a different cost.

### 16.1 Stage 1 — Designed for iPad (default)

The iPad build runs unmodified on Apple Silicon Macs. It needs no new target and no new runtime.

- Requirements: the iPad layout must be correct at 1024 × 768 up to 2,560 px wide, with pointer, keyboard and window resize. The wide frame `IxJ1F` is that layout.
- `UIDevice.current.userInterfaceIdiom == .mac` is not a thing; detect a Mac host with `ProcessInfo.processInfo.isiOSAppOnMac` when behaviour must differ.
- The app uses `UISupportedInterfaceOrientations_iPad` and a resizable window. The grid column count follows width, not the device: 3 compact, 5 regular portrait, 7 regular landscape, 6 in a Mac window (`YoushikiPolicy` owns these).
- Pointer: enable `UIDevice.current.userInterfaceIdiom` hover effects only where a control already has a selected state. Do not add a second navigation model.
- Menus and keyboard shortcuts are not part of stage 1; the app has no `UIMenu` (house rule 2).
- Gate: the app launches on a Mac, the library scrolls with a trackpad, the reader pages with arrow keys when the window is focused, and no control needs a right-click.

### 16.2 Stage 2 — native macOS app (later)

A real AppKit app needs its own JVM. The iOS `libdevice.a` is a static arm64 iOS archive; it does not link into a macOS target.

- Runtime: build the same `openjdk/mobile` source for `macos-aarch64` with the Zero interpreter, or use the desktop `libjvm.dylib` from that build. `scripts/build-runtime.sh` already produces a macOS `jdk-image`; stage 2 reuses it.
- Engine: the jar is platform-neutral Java. The same `app.youshiki.Engine` facade works unchanged; only the JNI bridge and the module image path differ.
- UI: AppKit with the same tokens and the `IxJ1F` layout. `NavigationSplitView` is SwiftUI and is not allowed by the house rules; use `NSSplitViewController` and a custom source list.
- Storage: the same JSON files under `~/Library/Application Support/Youshiki`.
- Cost: 40–60 h after the iOS MVP, mostly AppKit shell, menu commands, window state and the Mac build of the runtime.
- Gate: one unchanged APK completes the full flow in the Mac app, with the same image hash as the iPhone run.

### 16.3 Not planned

- Mac Catalyst: it adds a target and a second ABI without removing any of the AppKit work, and the static JVM slice does not match Catalyst.
- A Mac App Store build: distribution is unresolved, as on iOS.

## 14. Milestones

Hours are estimates. They assume one experienced engineer with the device and the runtime already booting. Parallel units are safe to run at the same time only when their files do not overlap.

| # | Milestone | Hours | Result | Depends on |
|---|---|---:|---|---|
| M0 | Plan, audit, AGENTS | 6 | This file, `AUDIT.md`, `AGENTS.md` | none |
| M1 | Gate 0 evidence and module decision | 8 | 6/6 evidence; device proof for every added module (`java.logging`, `java.xml`, `jdk.unsupported`, `java.instrument` only if measured) | parent |
| M2 | Engine skeleton and desktop harness | 24 | `Engine.dispatch` boots, returns `boot` JSON, desktop runner runs | M1 |
| M3 | Compatibility layer and one fixture on desktop | 48 | Vendored 1.6 API compiles; Kavita 1.4.13 loads on Mac; source list and details work | M2 |
| M4 | APK inspection and signer verification | 24 | Manifest fields and signer hash on desktop; unsigned and tampered APK rejected | M2 |
| M5 | DEX conversion on desktop and phone | 40 | Multi-DEX APK converts on device; class count and warnings match | M4 |
| M6 | Trust, install, upgrade and rollback | 32 | Gate 2 state machine; no class load before trust | M5 |
| M7 | UIKit shell, HouseUI, tokens | 32 | Four tabs, bottom bar, sheets, diagnostics moved; ui-lint clean | none |
| M8 | Library and JSON stores | 28 | Add/remove/sort/filter; cold launch; 5,000-entry test | M7 |
| M9 | Browse, sources, extension list | 32 | Source grid, search, pagination, filters, extension detail | M3, M7 |
| M10 | Manga detail and chapter list | 28 | Details, chapters, continue, library state, offline cache | M8, M9 |
| M11 | Paged reader (LTR, RTL, vertical) | 40 | Pages load with headers; progress and resume | M10 |
| M12 | Webtoon and offline downloads | 36 | Webtoon mode, downloaded chapters, airplane-mode read | M11 |
| M13 | Import and trust UI | 24 | Files picker, inspect sheet, progress, error states | M6, M7 |
| M14 | Source preferences | 24 | Stub preference tree renders; Kavita/Komga settings usable | M13 |
| M15 | History and settings | 20 | History, clear, reader defaults, cache clear, revoke all | M8 |
| M16 | iPad, accessibility, polish | 24 | Adaptive grid, keyboard, VoiceOver, largest text, Reduce Motion | M12 |
| M17 | Three-fixture device gate and evidence | 32 | Gate 3 evidence for iPhone and iPad | all |
| M18 | Suwayomi adapter, post-MVP | 24 | A desktop adapter answers the Suwayomi GraphQL subset from the same engine | M17 |

Total: about **532 h** to M18, or **508 h** to the MVP gate M17. The range is 470–570 h if the module decision is cheap and the fixtures behave.

Parallel slices:

- **Slice A (engine):** M2 → M3 → M4 → M5 → M6. One owner.
- **Slice B (UI shell):** M7 → M8 → M10/M15 after the engine DTOs are frozen. One owner.
- **Slice C (browse/import):** M9 → M13 → M14. Starts when M7 and the inspect DTO are ready.
- **Slice D (reader):** M11 → M12. Starts when `pages` and `fetchImage` return real results. Can prototype with a DEBUG-only local fixture, never in a release build.
- **Slice E (device/runtime):** M1 and the device half of M5/M17. Parent owns the runtime and the bridge.
- **Slice F (design):** the `.pen` file and token mapping. Blocked until the owner creates and saves it. Can run in parallel with A–D.

Do not run two slices in the same file. The UI shell owns `App.swift` after the parent retires the probe.

Reporting: "step N of M" with the milestone number and the observable result.

---

## 15. AGENTS.md rules

`AGENTS.md` is the durable rule file. It is canonical for commands and file ownership. This section lists the rules that must not be lost.

1. Read `PLAN.md`, `AUDIT.md` and `AGENTS.md` before editing. Read `local://youshiki-contract.md` before a design change.
2. UIKit only. House rules are fixed. No system chrome, no Liquid Glass, no third-party UI.
3. Swift 6, strict concurrency, zero warnings. No storyboards.
4. Team `JVVUN7BSSF`. Build on the iPhone 11. No Simulator gate.
5. No git. No branch, commit, stash or init. Zip only on request.
6. The engine runs unchanged extension bytecode. Do not decompile and recompile. Do not patch a class. Do not add a server substitute.
7. Trust is explicit package plus signer. No class loads before trust. Do not call a class loader a sandbox.
8. Keep TLS validation. Never add a trust-all manager, a hostname bypass or an HTTP fallback.
9. No extension repository preload and no remote extension index.
10. Real data only. No dummy rows, fake times or invented source output.
11. All numbers live in `YoushikiPolicy`. A number in a view is a bug.
12. Measure before you claim. Mark unmeasured numbers as targets.
13. The target API is Mihon 1.6 `source-api` with the pinned 1.4 `fetch*` path. Do not mix in the local 1.5 API as a second source of truth. Do not add a speculative bridge shim.
14. Do not add a dependency without the owner's yes. The approved runtime jars are pinned in the plan.
15. Do not add `java.desktop`. Do not use AWT, Swing or `java.util.prefs`.
16. Do not edit parent-owned files: `Youshiki/RuntimeBridge.*`, `engine/probe/*`, `scripts/build-probe.sh`, `Java/ProbePayload.jar`, `Vendor/*`, `Runtime/*`. Coordinate first.
17. Do not touch `../SekaiManga` or `../nusic/design/nusic.pen`.
18. Update the docs when a decision changes. A code-only change is incomplete.
19. Run the gate for the change: build, tests, ui-lint, phone check.
20. If a source needs a WebView, JS or Bitmap and the class is absent, fail honestly. Do not fake it.
21. No App Store approval claim. Distribution is a separate decision.
22. App Review notes and privacy answers must match the code.
23. Report progress as "step N of M" and time in hours.