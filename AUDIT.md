# Youshiki — audit and derailment gates

Status date: 2026-10-23.
This audit compares `PLAN.md` with what exists in the workspace. It does not approve the MVP.
**Full Mihon v0.21.2 parity is not complete. The earlier source-search repair remains verified.**

Status words: `[VERIFIED]`, `[IMPLEMENTED]`, `[PLANNED]`, `[BLOCKED]`, `[UNVERIFIED]`.

---

## Verification record — 28 Oct 2026

- `[VERIFIED]` One dated record of every host-side gate: `evidence/2026-10-28-verification/`, with
  26 checks, the settings audit, `ui-lint`, the device build, the engine module gate and HTTP
  compression, each with its raw log.
- `[UNVERIFIED]` That record holds no device result, by design: the phone is locked.

## New row defaults matched to the table — 28 Oct 2026

- `[VERIFIED]` `PreferencesBehaviorCheck` caught two wrong defaults in the new rows and one duplicate
  key. Fixed: `reader.skipFiltered` now defaults true, the orientation row defaults to 8 (Free), the
  Wi-Fi row reuses the existing `YKPref.loadAheadWiFiOnly` constant instead of a new one, and every
  key in the eight new rows is registered in the defaults table, so a backup carries it.
- `[VERIFIED]` Build, 26 checks, `ui-lint` green after the fix.
- `[VERIFIED]` A new source audit, `scripts/check-settings-defaults.py`, compares all 51 typed catalog
  rows with the registered table and checks that every key read with an explicit default agrees across
  call sites (75 keys, constant lists resolved first). **0 problems.** `scripts/run-checks.py` runs it.
- `[VERIFIED]` It found one latent divergence: `library_update_manga_restriction` was spelled twice, once
  as `YKLibraryKey.defaultMangaRestrictions` and once as a literal list in
  `YKMangaDetailViewController`. The values matched, but a future change to the constant would have
  left the detail sheet on the old list. The literal now uses the constant.

## Simulator is not an option — 28 Oct 2026

- `[VERIFIED]` A simulator build fails before compiling: `no library for this platform was found in
  Vendor/OpenJDK.xcframework`. The runtime ships device slices only, so no screen can be checked in the
  Simulator, and the pending UI pass must run on the iPhone 11.
- `[VERIFIED]` This matches the earlier note that the Duo simulator has no JVM slice.

## Full-source parity audit — 28 Oct 2026

- `[VERIFIED]` A second pass over the full restored v0.21.2 source counts **51 screens**: 40 present,
  8 partial, 3 missing, every settings group present. Present includes the reader, the detail, all
  browse and migration screens, stats, tracking login, the web view and every settings page.
  Partial at the time of the pass: Migrate search (per-title search screen), Track info (delete from
  tracker on unbind), Download queue (sort menu), Onboarding (stepped flow), Web view (toolbar), Deep
  link (manga links), Clear database (per-source list), Debug (worker info, backup schema).
  Missing: App update (iOS has no in-app APK install; About states the limit), Crash screen, App
  migrating (no legacy Android store to migrate).
- `[IMPLEMENTED]` Download queue drag reorder wired to the existing `YKDownloadManager.reorder`.
- `[IMPLEMENTED]` Seven reader toggles and one choice row (default orientation) for keys the reader
  already honoured. `YKSettingOptions.orientations` gained Mihon's Default entry, so the per-manga
  sheet offers it too; `PreferencesBehaviorCheck` pins the new list.
- `[VERIFIED]` Build, `ui-lint` clean, 26 host checks pass after all of these changes.
- `[VERIFIED]` The new UI items run on the unlocked iPhone 11: the reader rows and Advanced
  (Show reading mode, Double tap animation speed), the Feed checklist and its bulk bar, the Sponsor Me
  button and the history Page line. `evidence/2026-10-28-verification/device-pass.md`.
- `[BLOCKED]` Deep link needs a universal-link domain; volume keys and per-manga folders do not exist
  on iOS.

Closed from that second pass:

- `[VERIFIED]` **Clear database** is now the per-source screen with the keep-read toggle, seen on the
  iPhone 11 (`evidence/2026-10-28-verification/`).
- `[VERIFIED]` **Web view** gains back, forward, share, open in browser, clear cookies and five
  challenge markers; the toolbar and the menu are seen on the phone on a live Cloudflare page.
- `[VERIFIED]` **Debug** gains Background work (queue counts, update job, pending BGTaskScheduler
  requests) and Backup format; seen on the phone.
- `[IMPLEMENTED]` **Migrate search** gains Mihon's per-title manual query: the candidate menu holds
  "Search with another query", which opens `YKMigrationSearchSheet` over the target sources and
  returns the picked manga.
- `[IMPLEMENTED]` **Track info** gains "Also remove from %1$@": `YKTrackingService.unbind(_:alsoDelete:)`
  calls the provider's `delete` before the local removal, and the confirm is now a sheet with that
  toggle.
- `[IMPLEMENTED]` **Download queue** gains the four sort entries under the More menu; each reorders
  the whole queue through `YKDownloadManager.reorder`.
- `[VERIFIED]` **Onboarding** is Mihon's four-step flow (theme, storage, permissions, guides) with
  Back, Next/Finish and Skip, seen on the iPhone 11 through a Debug launch hook. A fresh install with
  an empty library sees it once; Advanced › Onboarding guide opens it again; the old guide screen is
  gone (`evidence/2026-10-29-onboarding/`).
- `[VERIFIED]` **Crash screen** is Mihon's "Whoops!" for the next launch: a stale `session_active`
  flag marks the early exit, the shell shows the note once, and it names the iOS crash-log path with
  a Copy action. Seen on the iPhone 11.
- Still partial: Deep link.

## Engine gates on the shipped jar — 28 Oct 2026

- `[VERIFIED]` `scripts/compat-check-modules.sh Java/YoushikiEngine.jar`: 17,171 classes,
  **PASS: no forbidden runtime module references**.
- `[VERIFIED]` `scripts/check-http-compression.sh` with the same jar: gzip decoded, br decoded, zstd
  not offered, repeated calls ok, caller headers kept.

## Category and Browse swipe — 28 Oct 2026

- `[IMPLEMENTED]` Library: the pill row hides from `display_category_tabs`, and a horizontal pan moves
  between categories with both pages following the finger (`handleCategoryPan`, 8 pt start, 30 %
  commit, 500 pt/s fling, Reduce Motion respected).
- `[IMPLEMENTED]` Browse: the same rule turns the four tabs (`installTabSwipes`, `handleTabPan`).
- `[VERIFIED]` The finger behaviour runs on the unlocked iPhone 11 (28 Oct): a swipe on the library
  page moves to the next category and a swipe on the Browse page moves to the next tab. Evidence:
  `evidence/2026-10-28-tab-swipe-proof/README.md` and `evidence/2026-10-28-verification/device-pass.md`.

## Coomer and Kemono network cause — 28 Oct 2026

- `[VERIFIED]` A retry stops at the same stage, and `curl` proves the cause is outside the engine:
  `kemono.su` does not resolve here, `coomer.st` answers 200, its page image answers 302 to
  `n4.coomer.st`, and that node gives no response in 30 s.
- `[VERIFIED]` No conversion change is justified by either failure.

## Statistics tracker card audit — 28 Oct 2026

- `[IMPLEMENTED]` Statistics now shows Mihon's tracker row: tracked titles, mean score, titles in a
  global update. The rule lives in `YKStatisticsSummary` (Foundation only).
- `[VERIFIED]` `YKUpdateRules` moved out of `YKLibraryUpdater.swift` into its own file, so a host check
  can compile it. The app build stays green.
- `[VERIFIED]` `tests/StatisticsSummaryCheck.swift` passes; suite total 26 checks, 0 failed.
- `[VERIFIED]` The card renders on the iPhone 11: Tracked entries 0, Mean score —, In global update
  221, above a reading-time card of 138h 53m. The scan, the chapter sums and the tracker rule now
  run on a detached task: the console shows fetch 0.000 s, compute 1.411 s, render 1.211 s, so the
  screen draws in about 2.6 s and the main thread stays free.
  `evidence/2026-10-28-verification/device-pass.md`.

## Mihon gap close-out audit — 28 Oct 2026

- `[IMPLEMENTED]` Clear database is now Mihon's screen (`YKClearDatabaseViewController`): one row per
  source with its non-library count, Select all / Select inverse, a Delete count, the keep-read
  toggle and the history warning. The per-source drop lives in
  `YKReadingState.dropNonLibrary(sources:keeping:keepRead:)`. Reindex downloads stays one row.
- `[VERIFIED]` `tests/ReadingStateCheck.swift` proves the clear-database rule, including a chapter
  known only to history. The first implementation failed that case and the check caught it.
- `[VERIFIED]` Build, `ui-lint` and the suite (25 checks) are green after the change.
- `[VERIFIED]` The Clear database screen renders on the iPhone 11 with 32 sources and real counts,
  and its confirm sheet shows the keep-read toggle; the delete was not run (owner data).
  `evidence/2026-10-28-verification/device-pass.md`. Reindex downloads has not run yet.

## String-catalogue parity — 28 Oct 2026

- `[VERIFIED]` Mihon's English `strings.xml` holds 942 keys. `Youshiki/Localization/en.lproj/Mihon.strings`
  holds **941** of them; the only absent key is `app_name`, which stays out by design: the build
  sets `INFOPLIST_KEY_CFBundleDisplayName: Komikku` in `project.yml`.
- `[VERIFIED]` All `pref_*`, `action_*`, `label_*` and `button_*` keys are present, so the settings and
  action vocabulary matches Mihon's. A string proves vocabulary, not behaviour.
- Source: `/tmp/mihon-ref/strings.xml` (the old `/tmp/mihon-0.21.2` checkout is gone from this machine).

## Build and lint, no device — 28 Oct 2026

- `[VERIFIED]` `xcodegen generate` then a clean `xcodebuild -destination 'generic/platform=iOS'`:
  **BUILD SUCCEEDED**, and the Swift compile emitted **no warning**. The only compiler-adjacent note is
  AppIntents metadata (the app declares none).
- `[VERIFIED]` 992 linker notes come from the prebuilt `libdevice.a`, built for iOS 27.2, linked into an
  app whose target is iOS 18.0. That is the runtime artifact, not app code; `PLAN.md` already records
  the matching iOS 26.2 device build and the unproved iOS 18 support.
- `[VERIFIED]` `ui-lint`: **clean**.
- `[UNVERIFIED]` This is compilation proof only. No gate passes without a device run.

## Host checks — 28 Oct 2026

- `[VERIFIED]` `python3 scripts/run-checks.py`: **26 passed, 0 failed, 2 skipped**. The two skips are
  `StorageCheck.swift` and `HttpCompressionCheck.java`; their own scripts run them and pass
  (`scripts/check-storage.sh` inside the suite, `scripts/check-http-compression.sh` by hand).
- `[VERIFIED]` The runner now reads a `/** ... */` header as well as `//`, joins a stacked
  build-then-run pair with `&&`, stops at prose, and puts the Homebrew JDK on `PATH` so a bare
  `javac` header works.
- `[VERIFIED]` Three engine checks named the desktop harness jar, which has no `android.widget`
  stubs; they now name `Java/YoushikiEngine.jar` and pass (`WidgetStubCheck` 10 checks,
  `EngineCatalogueCheck`, `EngineImageCheck`).
- `[VERIFIED]` New `tests/TabOrderCheck.swift` locks the tab rules the owner asked about: a hidden
  tab leaves the bar, Library and More cannot hide, the saved order holds, an unknown or duplicate id
  is ignored, Customize tabs lists shown tabs before hidden ones, and the Feed order adds, moves
  (clamped) and removes with no duplicate.
- `[VERIFIED]` Three checks had rotted after `YKText` moved to `Youshiki/Store/YKLocalization.swift`:
  `TagsCheck`, `LibraryQueryCheck` and `GridMetricsCheck` failed to compile. Their header commands now
  list that file, and all three pass.

## DexRepair audit — 28 Oct 2026

- `[VERIFIED]` NHentai.com 1.6.2 needs 26 repaired dex sites and completes search to image after the
  repair; PlaymateHunter 1.6.3 needs 5.
- `[VERIFIED]` None of the twelve installed extensions needs a repair; Kavita 1.4.13 needs none either.
- `[VERIFIED]` A wrong signer is rejected before conversion (`APK signer mismatch`).
- `[UNVERIFIED]` No synthetic APK exercises a third repair shape; the two real triggers cover the site
  the code implements.

## Extension matrix totals — 28 Oct 2026

- `[VERIFIED]` 7 of the 12 installed extensions complete search to image with dex2jar 2.4.38 and no
  repair; 5 stop with a named cause (media timeout, licensed 404, video chapter, parser drift,
  Cloudflare challenge).
- `[VERIFIED]` Partly on the phone: three store-installed extensions the harness never ran
  (CosplayTele, Elite Babes, Hentai Cosplay) draw their catalogue on the iPhone 11. The twelve above
  still lack a phone search-to-image run; the phone is unlocked now.

## Extension engine matrix audit — 28 Oct 2026

- `[VERIFIED]` Two installed extensions, both 1.4 (Weeb Central 1.4.21, MangaDex 1.4.209), run
  search to image on the desktop harness with the APKs unchanged and no dex repair.
- `[VERIFIED]` A licensed MangaDex title fails at `at-home` with 404 and the harness reports it.
- `[VERIFIED]` Both run on the phone through the library: Weeb Central holds 105 library entries and
  MangaDex 1. The desktop harness carried the search-to-image proof.

## Reader settings and Feed bar audit — 28 Oct 2026

- `[VERIFIED]` The Android Reader list has two controls this app lacked: Show reading mode and Double
  tap animation speed. Both are added to Advanced.
- `[VERIFIED]` The Android Feed bar has three actions; the iOS bar had two.
- `[VERIFIED]` Both changes on the phone: Reader Advanced shows Show reading mode and Double tap
  animation speed; the Feed top bar shows the checklist and it opens the bulk bar.
  `reader-advanced2.png`, `feed-bulk2.png`.

## Detail and Extensions search audit — 28 Oct 2026

- `[VERIFIED]` The manga detail matches the Android screen except "See Recommendations" and the genre
  row scrollbar (the house rule bans scroll indicators).
- `[VERIFIED]` The captured search screen with "All" and "Has results" is the global search, not the
  Extensions list; the iOS global search already carries both pills.

## History, Updates and Feed detail audit — 28 Oct 2026

- `[VERIFIED]` Screen comparison against the Android app: Updates and the manga detail top bar match.
- `[VERIFIED]` On the phone: the history rows print "Page: n", the funnel opens the Filter sheet with
  the three checklists, the Feed cards print the title under the cover, and More ends with the
  Sponsor Me button. `evidence/2026-10-28-verification/device-pass.md`.

## Library filters and groups audit — 28 Oct 2026

- `[VERIFIED]` Lewd and Categories filters act on the phone; Reset restores the list.
- `[VERIFIED]` Group modes Categories, Sources, Status and Ungrouped each render on the phone.
- `[VERIFIED]` The Categories group renders over the whole library: the category tabs carry their
  counts (Default 12, up to date 9, binge 48, catch up 13) and the grid shows the selected category.
  `evidence/2026-10-28-verification/library-groups.png`.
- `[PLANNED]` Tracking-status grouping is absent by data model, and the page says so.

## More tab audit — 28 Oct 2026

- `[VERIFIED]` More matches the Android list row for row and in order (`evidence/2026-10-28-more-tab/`).
- `[VERIFIED]` Batch Add runs and reports; a stray test entry was removed and the library file is
  back to 221 entries.
- `[UNVERIFIED]` The Batch Add link path against a real source URL; the run used a query only.
- `[UNVERIFIED]` Komikku's E-Hentai-only batch semantics are replaced by the generic screen, by
  design.

## Browse Feed tab audit — 28 Oct 2026

- `[VERIFIED]` Four Browse tabs render and swipe on the iPhone 11.
- `[VERIFIED]` Feed add, load, header open, long-press menu, bulk selection, order and remove each ran
  on the phone with a screenshot under `evidence/2026-10-28-feed-tab/`.
- `[UNVERIFIED]` A feed row that has no saved search (Komikku shows one for a bare source).

## Category and listing swipe audit — round two, 28 Oct 2026

- `[VERIFIED]` Browse root tabs swipe both ways.
- `[VERIFIED]` Category page turns during selection.
- `[VERIFIED]` The Display sheet and its TABS switch are reachable.

## Category and listing swipe audit — 28 Oct 2026

- `[VERIFIED]` Both swipes turn the page on the phone.
- `[VERIFIED]` The tab row no longer hides during selection, an empty grid or a failed load.
- `[OPEN]` Vertical scrolling on both grids after the change has no device run.
- Evidence: `evidence/2026-10-28-category-swipe/`.

## Suggestions audit — 28 Oct 2026

- `[VERIFIED]` The strip appears on a real source and a tap opens the title.
- `[OPEN]` Long-press actions, and the keyword ceiling.
- Evidence: `evidence/2026-10-28-suggestions/`.

## Gallery continuity audit — 28 Oct 2026

- `[VERIFIED]` No chapter card inside the grid, and the grid clears the bar area.
- `[OPEN]` Neighbour load latency on Weeb Central, and the arrow scroll has no device run yet.
- Evidence: `evidence/2026-10-28-gallery-continuous/`.

## Cloudflare audit — 28 Oct 2026

- `[VERIFIED]` The engine names the blocked page, and the app turns that into an offer, not a dead end.
- `[VERIFIED]` A cookie written by the app reaches the jar the sources send.
- `[OPEN]` Device run of the alert and the WebView step, on a source that challenges.
- Evidence: `evidence/2026-10-28-cloudflare-resolve/`.

## Reader chrome audit — 28 Oct 2026

- `[VERIFIED]` The seek row matches Mihon: previous, total, bar, page, next. The action row has four buttons.
- `[VERIFIED]` The top bar matches the Mihon capture.
- `[OPEN]` Page ticks on the track, and a keep-screen action in place of rotation.
- Evidence: `evidence/2026-10-28-reader-chrome/`.

## Library card audit — 28 Oct 2026

- `[VERIFIED]` The unread and downloaded counters draw in Mihon's order with a divider, on a chip that reads over the cover.
- `[VERIFIED]` The owner's Unread chapters setting is back to off after the check.
- `[OPEN]` The divider shape, and a download count that follows the owner's restored records.
- Evidence: `evidence/2026-10-28-library-cards/`.

## Chapter header audit — 28 Oct 2026

- `[VERIFIED]` The header row holds the chapter count and one search action. The duplicated download and funnel buttons are gone.
- `[VERIFIED]` Genre chips and the floating pill match the Mihon metrics.
- `[OPEN]` The chapter search action is an app extra.
- Evidence: `evidence/2026-10-28-detail-parity/`.

## Manga detail audit — 28 Oct 2026

- `[VERIFIED]` The detail header, the action row, the chevron, the chapter row text and the floating start pill match the Mihon capture.
- `[VERIFIED]` The URL row, the global-search row and the full-width start button are removed.
- `[KEPT]` Add notes and the reading-time bar are deliberate extras with owner data.
- Evidence: `evidence/2026-10-28-detail-parity/`.

## Library pager detail audit — 28 Oct 2026

- `[VERIFIED]` The category pan fails on a vertical drag, so the grid scrolls and Browse still scrolls to its end.
- `[VERIFIED]` A category keeps its scroll offset across a swipe away and back.
- `[VERIFIED]` A tab tap slides the page on an adjacent tab.
- Evidence: `evidence/2026-10-28-library-pager-detail/`.

## Category tabs Mihon match audit — 28 Oct 2026

- `[VERIFIED]` The app has no per-category hide, as Mihon has none. The eye, the tab menu and the hidden key are gone.
- `[VERIFIED]` The title chip and the tab count chips show the same numbers as Mihon for `up to date`, `binge` and `catch up`.
- `[VERIFIED]` The display mode chips wrap, and the swipe still moves the category in both directions.
- The hide claims in `2026-10-28-category-tabs-swipe` are superseded.
- Evidence: `evidence/2026-10-28-category-tabs-mihon-match/`.

## Category tabs swipe audit — 28 Oct 2026

- `[VERIFIED]` The library grid swipes between categories in both directions, under a snapshot, and stops at the last tab.
- `[VERIFIED]` The tab names are whole; the row scrolls.
- `[VERIFIED]` Hide and unhide work from the tab menu and the Edit categories eye, and the hidden set survives a relaunch.
- Evidence: `evidence/2026-10-28-category-tabs-swipe/`.

## Updates and History audit — 28 Oct 2026

- `[VERIFIED]` Updates and History now match the Mihon rows: `* Chapter n`, a bare check, the italic update line, and `Ch. n - HH:mm` in History.
- `[VERIFIED]` The screens were captured on the iPhone 11 after the install. ui-lint exits 0 and the build has no Swift warning.
- `[VERIFIED]` The History clear action now uses Mihon's list-with-minus icon.
- Evidence: `evidence/2026-10-28-updates-history-parity/`.

## Category tabs re-check — 28 Oct 2026

- `[VERIFIED]` Hide from the tab menu removes the tab. The eye in Edit categories brings it back. Before the fix the eye left the row unchanged until a reload.
- `[VERIFIED]` The library swipe moves the tab in both directions. The Browse swipe moves Sources, Extensions and Migrate in both directions.
- `[VERIFIED]` `yk.hidden_categories` holds the ids in MMKV. A tab hidden before a relaunch stays hidden after it, and the eye shows the new state.
- `[VERIFIED]` The dead Hide row came from the Default tab: it has no category id, so the write returned early. The menu no longer offers Hide for Default, and the More menu carries "Edit categories".
- `[VERIFIED]` Ososedki 1.6 completes search to page on the desktop JVM (48 pages, image 170246 bytes).
- `[VERIFIED]` 8Muses details return no title and no chapters. Mihon on the Android phone does not list an 8Muses source at all (extension 1.6.1 installed, English on, absent from Sources and the source search), so the empty details are the extension against the site, not an engine fault.
- `[VERIFIED]` A source row tap opens the source, and the trailing circle toggles it (Coomer: opens, Off, On).
- `[VERIFIED]` Source rows show a library cover where the library has one (Kiutaku, Mitaku, NHentai).
- `[VERIFIED]` Engine calls run on a two-worker pool with a 25 s deadline. `scripts/check-engine-deadline.sh` proves the deadline: a 3 s call with a 1 s limit fails at 1.06 s.
- `[VERIFIED]` The deadline fires on the phone: `failed latest ... within 25 s.` and `within 6 s.` in the device trace, app responsive.
- `[VERIFIED]` A source row fetches a cover from its latest page when the library has none (3Hentai).
- `[VERIFIED]` Weeb Central loads Popular/Latest on the new lane.
- `[VERIFIED]` Kemono completes search, details and 49 chapters; its image host also times out.
- `[VERIFIED]` Coomer completes search, details and the page list on the desktop JVM; the first image host refuses the TCP connect.
- `[UNVERIFIED]` The `latest` stall on 3Hentai and Coomer from the iPhone trace. A thread dump on the host showed normal HTTP/2 blocking I/O, so the cause is open.
- `[PLANNED]` A thumbnail for every source. A cached per-source `latest` call was tried and removed: 3Hentai and Coomer never returned from it, and they block the serial engine queue.
- `[VERIFIED]` The engine trace now records `failed <method> <message>` for a failed call.
- `[VERIFIED]` The Extensions tab matches Mihon: real icon, name, store, language, version, `18+` badge, gear. The 26 Oct placeholder icon came from an empty icon catalog.
- `[VERIFIED]` Mihon's Extension info screen and `YKExtensionDetailViewController` carry the same fields and buttons: icon, package id, store, version, language, warning, Uninstall, App info, Incognito, source toggles.
- `[VERIFIED]` AllPornComic 1.6.58 fails without `Engine.keepUrl` (lateinit `SManga.url`) and completes search to page with it.
- `[VERIFIED]` Webtoons 1.6.2 completes search to page on the desktop JVM (126 pages, image 192504 bytes, sha256 `62279eef...27f8b`).
- `[VERIFIED]` More matches Mihon row for row, and More > Categories opens the editor that holds the eye.
- `[VERIFIED]` Browse on both phones: a pill-row drag does nothing, a page drag moves Sources to Extensions.
- `[VERIFIED]` Mihon on the Android phone: no hidden tabs, long press selects a tab with no menu, a wide tab row scrolls on a drag, a grid swipe does not change the category. Youshiki matches the first two.
- `[VERIFIED]` Library gestures match Mihon on the iPhone 11: a tab tap selects, a long press selects with no menu, a grid drag does nothing, a fitted tab-row drag does nothing. The library row also changes on a grid drag, in both directions.
- `[VERIFIED]` An 800 ms pan of 220 pt moves the library tab left and right. The earlier "right pan fails" note was a tool limit: a drag that ends outside the viewport is rejected.
- `[VERIFIED]` The system killed the app once at 03:28 for CPU (90 s of CPU in 128 s). The stack is `EngineClient.call` inside JNI. The kill looks like a dead gesture. `engineSlowCallSeconds` now logs a slow call by name.
- `[UNVERIFIED]` The mid-drag follow frame on this build. The 27 Oct run holds it for both screens.
- Evidence: `evidence/2026-10-28-category-tabs/`.

## MangaDex audit — 28 Oct 2026

- `[VERIFIED]` MangaDex 1.6.0 serves Popular/Latest, details and a 3-page chapter on the iPhone 11. `evidence/2026-10-28-mangadex-source/`.
- `[VERIFIED]` The source preference model builds for all 30+ MangaDex language sources. Before the fix it failed with VerifyError, then with `RuntimeException: Stub!`.
- `[VERIFIED]` `scripts/check-widget-stubs.sh` passes 10 checks and covers both failures.
- `[VERIFIED]` A source row in the extension sheet opens the source browse screen.
- `[UNVERIFIED]` The iPad run of Gate 3. No iPad is connected.
- `[BLOCKED]` MangaDex chapter reading with an account: the owner supplied no credentials, and the MangaDex 1.6 source exposes no login preference to drive. Unblocks with an owner account or a source that takes a login.

## Category tabs audit — 27 Oct 2026

The owner asked for category hide/unhide and left/right category swipes, as in Mihon, and the same for Browse.

- `[VERIFIED]` The category row shows an eye. The eye hides the `hanga` tab and keeps its entries. A second tap brings the tab back. `evidence/2026-10-27-category-tabs/`.
- `[VERIFIED]` A horizontal swipe moves the library tab `gallery` to `hanga`. A vertical drag scrolls and keeps the tab.
- `[IMPLEMENTED]` The swipe keeps the outgoing page as a snapshot and moves both pages with the finger.
- `[VERIFIED]` The Browse tab swipe moves Sources to Extensions. The pill, the underline and the top actions follow.
- `[IMPLEMENTED]` The hidden set is `yk.hidden_categories`, a string array. It changes no store file.

- `[VERIFIED]` The swipe waits for an 8 pt drag before it locks a side, so a touch-down cannot pick the wrong neighbour. A swipe advances and returns.
- `[VERIFIED]` With the tab row hidden, the title is the category name and a swipe moves it. `LibraryViewModel.getToolbarTitle` is the rule.
- `[VERIFIED]` The Browse swipe keeps the outgoing page as a snapshot and moves both pages with the finger, Sources to Extensions to Migrate.

- `[VERIFIED]` The Add category button opens its sheet.
- `[VERIFIED]` The category row is a card and a tap on the row opens Rename category, as in `CategoryListItem.kt` v0.21.2.
- `[VERIFIED]` A long press on a library tab opens `Hide from library tabs` and `Edit categories`. Hide drops the tab; the Edit categories eye brings it back.
- `[VERIFIED]` A drag on the Browse tab row changes the tab. A drag on the library tab row changes the category while the row fits, and scrolls it while it overflows.
- `[VERIFIED]` `1.0 (4)` archives and exports to `build/export/Youshiki.ipa` for `app-store-connect`.
- `[VERIFIED]` The owner iPhone 15 runs `1.0 (5)` with the category eye, the card rows, the row tap and the swipes. The install kept the app data.
- `[VERIFIED]` Mihon 0.21.2 has no per-category hidden flag: `Category.kt` holds id, name, order and flags, and no hide string exists. The eye is the owner's requested addition; the only Mihon tab control is the global `Show category tabs`. The Swift build has no warnings. The remaining linker warnings come from the prebuilt `libdevice.a` (iOS 27.2) in an 18.0 target.

Open: a swipe on the pill row scrolls the row. It does not change the category, by design.
Open: no TestFlight upload. `asc` has no credentials on this Mac, so the owner uploads the ipa.

---

## Version honesty audit — 27 Oct 2026

The More card claimed `Youshiki` and `Mihon v0.21.3 parity`. The installed app is `Komikku`, the
extension API is pinned to Mihon `v0.21.2`, and parity is incomplete, so the row claimed a
measurement it did not have.

- `[VERIFIED]` `YKAppName.current` reads `CFBundleDisplayName`. The More card reads `Komikku` and
  `Version 1.0 (5) · Mihon v0.21.2 API`. `evidence/2026-10-27-version-honesty/`.
- `[VERIFIED]` All settings -> About reads `Komikku 1.0 (5)`.
- `[IMPLEMENTED]` The app lock copy, the notification redaction, the missing-storage screen, the
  diagnostics header and the share text use the same value.
- `[VERIFIED]` The on-disk folder `Youshiki/` and the tracking User-Agent keep their values: the
  first holds owner data, the second is a wire value.

Open: a build install can fail and still print a matched line if the check greps the output. Read
the install output, not a count.

---

## Cover backfill audit — 27 Oct 2026

The owner reported library entries without a cover.

- `[VERIFIED]` The owner iPhone 15 had **0** files in `Library/Caches/Youshiki/Covers` with 24 library entries. A restored library carries thumbnail URLs and no cover files, and `metadata.enriched` blocked the enrichment pass from fetching them.
- `[VERIFIED]` `startCoverBackfill` fetches the missing covers of the displayed tab, redraws one tile per arrival, cancels on reload and remembers a session failure.
- `[VERIFIED]` After one launch: the iPhone 15 holds 402 cover files, the iPhone 11 holds 1281, and every visible tile shows a cover. `evidence/2026-10-27-cover-backfill/`.

Open: the backfill covers the current tab only; a tab switch restarts it.

---

## Engine flow audit — 27 Oct 2026

- `[VERIFIED]` One installed Keiyoushi 1.6 extension runs the whole path on the iPhone 11: sources, popular with covers, details with 1196 chapters, page list and page images. The APK is unchanged and the classes come from the on-device conversion. `evidence/2026-10-27-engine-flow/`.
- `[VERIFIED]` Start reading opens the newest unread chapter (1180) and the reader keeps the page counter and the chrome title in step.
- `[VERIFIED]` The engine jar passes the module gate (17170 classes, no forbidden module) and `javap` shows the six 1.6 `fetch*` entry points and the protected 1.4 `*Request`/`*Parse` pairs. `evidence/2026-10-27-engine-api/`.
- `[VERIFIED]` Gate 1 on a 1.4 APK: Kavita 1.4.13 completes search, details, chapters, pages and image on the desktop JVM against a local mock server. `evidence/2026-10-27-gate1-kavita-1.4/`.
- `[UNVERIFIED]` Gate 3: three APKs, at least one 1.4, and an iPad run. Two APKs now complete the flow on the iPhone 11: Kavita 1.4.13 against the mock (`evidence/2026-10-27-kavita-1.4-device/`) and Weeb Central 1.6 against the live site (`evidence/2026-10-27-gate3-weeb-central/`).

---

## TestFlight launch crash audit — 27 Oct 2026

The owner created the App Store Connect record `Komikku` and asked for a TestFlight build.
Build `1.0 (1)` uploaded and crashed on launch on the owner's iPhone 15.

- `[VERIFIED]` The TestFlight crash report and a local `release-testing` repro give the same stack: `ClassLoader::lookup_vm_options` calls a null `JIMAGE_*` pointer from `JNI_CreateJavaVM`.
- `[VERIFIED]` The Release archive exported 0 JVM natives. `-all_load` plus `-dead_strip` removes them, and `STRIP_STYLE = all` removes the rest from the export table, so `dlsym` returns null. A Debug build keeps them, which is why the earlier device checks passed.
- `[IMPLEMENTED]` `project.yml` adds `-Wl,-export_dynamic` and sets `STRIP_STYLE` to `non-global`. The archive now exports `JIMAGE_*`, 606 `Java_*` and 203 `JVM_*` symbols.
- `[VERIFIED]` Build `1.0 (2)` runs on the iPhone 11 with the release-testing signature and shows the owner library. Uploaded at 15:38.
- `[VERIFIED]` Build `1.0 (2)` on the owner's iPhone 15 aborted in `os::Posix::ucontext_get_pc`, called by `JVM_handle_bsd_signal`. The Zero CPU port stubs that function with `ShouldNotCallThis`, and the handler calls it for every signal, so a socket SIGPIPE kills the app.
- `[IMPLEMENTED]` `scripts/build-runtime.sh` patches the Zero port to read the Darwin `__pc`, `__sp` and `__fp`. The runtime is rebuilt and `Vendor` plus `Runtime` hold the new library.
- `[VERIFIED]` Build `1.0 (3)` runs on the iPhone 11: JVM start, Weeb Central search, detail, home and reopen, no crash report over six minutes. Uploaded at 16:06.
- `[VERIFIED]` Build `1.0 (3)` on the owner's iPhone 15 aborted when a failed-download notification was opened. UIKit threw its assertion inside `-[UIApplication _performBlockAfterCATransactionCommitSynchronizes:]` under the state-restoration commit, on a Swift concurrency thread.
- `[IMPLEMENTED]` The notification callback now only records the destination through `YKNotificationRouter`, and the scene drains it on the next main-queue block. No UIKit access and no navigation inside the response delivery.
- `[VERIFIED]` Build `1.0 (5)` on the iPhone 11: the debug route opened the Downloads screen, and the release build launches. Uploaded after 23:37.
- `[VERIFIED]` Build `1.0 (6)` carries the 28 Oct UI change set (42 Swift files). `ui-lint` clean, archive and exports verified, the History screen renders with the owner data on the iPhone 11.
- `[VERIFIED]` The owner reports that a new build lands in the internal TestFlight group by itself: the group auto-distributes each processed build. Builds 1 and 2 are still selectable there until the owner expires them.
- `[OPEN]` The Release link prints 993 `libdevice.a` version warnings (built for iOS 26.2, linked at 18.0). The zero-warning gate is not met.

Evidence: `evidence/2026-10-27-testflight/`.

---

## Current Tachimanga clone audit — 26 Oct 2026

The owner replaced the Android-only reference with the installed Tachimanga app on the gate iPhone 11.
The same request adds iPhone Duo support, MMKV preferences, per-manga reader settings, more gestures and faster caching.
PLAN.md T01–T20 is the acceptance list. This section records only observed work.

### Reference

- `[VERIFIED]` Tachimanga `com.mangacrush.ios` v5.2 (525) is installed on the iPhone 11. Its More root has 15 entries: Premium Subscribed, General, Appearance, Library, Reader, Sync, Tracking, Extensions, Backup & Restore, Security, Reading Insights, Downloads, Share, Help, About.
- `[VERIFIED]` Its library has 0 entries. A detail screen was reached read-only from Browse → Kiutaku. Its reader is unreachable without writing reading progress. Reader behavior therefore uses Mihon as the reference.
- `[VERIFIED]` Mihon `0.21.3` is installed on the connected `RMX3081` Android device. 78 screenshots and dumps cover every screen. Cold launch: 1572, 1071 and 1137 ms over three runs.
- `[VERIFIED]` The Tachimanga UI/UX and timing comparison is in `evidence/2026-10-26-tachimanga-parity/tachimanga-comparison.md`, with final corrections in `tachimanga-comparison-final.md`. Tachimanga warm screen times are 0.39–0.48 s on the iPhone 11. Youshiki cold launch is 2.16–2.31 s to library content; screen times are unmeasured because the recorder exits.
- `[VERIFIED]` The Xcode toolchain is 27.2 with the iOS 27.2 SDK. The JVM archive is device-only, so the Duo simulator cannot run the app.

### Implemented this session

- `[VERIFIED]` MMKV 2.4.3 is the preference backend. On the iPhone 11 the one-time copy moved all 25 `yk.*` keys from UserDefaults, wrote the migration marker, and kept the owner library, 24 entries and the Catppuccin theme.
- `[SUPERSEDED]` A UI toggle ("Classic start button") written through MMKV survived a cold relaunch. The screen-parity pass later removed that toggle; the detail always shows the full-width Start/Continue reading action.
- `[IMPLEMENTED]` Per-manga reader settings: `All series` / `This series` scope, every reader key resolves series → global → default, a reset for the series keys only, and `viewerFlags` mode/orientation restore.
- `[IMPLEMENTED]` Reader extras: auto Webtoon by genre, swipe-right close, hold-to-scroll, auto scroll with speed and stop timer, limit zoom, pinch toggle, status bar, home-indicator auto-hide, status-bar tap to top, quick chapter actions.
- `[IMPLEMENTED]` Tabs: last tab, default tab, tab visibility, order and labels. Library and More stay visible.
- `[IMPLEMENTED]` The detail always shows the full-width Start/Continue reading action (the classic-start toggle is removed), and Help opens in an in-app Safari sheet.
- `[IMPLEMENTED]` iPhone Duo: safe-area top bar, 84 pt side rail at ≥ 700 pt, single-edge safe-area compensation, axis-aware slide, sheet width cap and fold placement, menu/alert fold flip, library and source-search even-column grids with a crease gap, readable-width settings rows.
- `[IMPLEMENTED]` Reading and library state now stay decoded in their actors. A failed write drops the cache; the atomic JSON write and recovery copies are unchanged.
- `[IMPLEMENTED]` Design frames `sB5rM` (Duo library + detail, 951 × 669) and `NGG7I` (reader settings, per-series scope) are on the canvas. Exports are in `evidence/design/`. The owner must save `youshiki.pen` with Cmd+S.

### Open and blocked

- `[VERIFIED]` Final build at 12:16 on 26 Oct: BUILD SUCCEEDED, 0 compiler warnings, `ui-lint: clean`, installed on the iPhone 11. Screenshots: `youshiki-final-library.png`, `youshiki-final-reader-settings.png`, `youshiki-final-customize-tabs.png`, `youshiki-default-tab-updates.png`, `youshiki-final-launch-library.png`.
- `[VERIFIED]` Cold launch on the final build: first frame 0.46–0.60 s; library content 2.16–2.31 s over three runs. Tachimanga window-to-content is 2.30 s on the same phone. `launch-timings.txt`.
- `[VERIFIED]` The reader settings sheet shows `All series` / `This series` and four tabs: Mode, General, Filter, Advanced. All four fit at the default text size.
- `[VERIFIED]` Customize tabs has a Reset in the header; Library and More stay locked. Default tab = Updates opened Updates after a cold relaunch.
- `[VERIFIED]` The reader check opened One Piece chapter 1100, then the restore returned `reading.json` byte for byte (SHA-256 `e51e5f3b…faf6c`).
- `[VERIFIED]` Screen times measured in-app on the iPhone 11: tab roots 33–77 ms, Browse source data 359 ms, manga detail 564 ms, reader 515 ms (touch handler to `viewDidAppear`). Tachimanga warm screens are 0.39–0.48 s. `evidence/2026-10-26-engine-repair/screen-timings.md`.
- `[BLOCKED]` A pose check on the iPhone Duo simulator. `Vendor/OpenJDK.xcframework` has one slice, `ios-arm64`; the simulator build fails with "no library for this platform was found". No iPad is connected, so the iPad device check did not run. `simulator-build.txt`.
- `[BLOCKED]` Tachimanga Sync and Premium. Sync needs a service backend; AGENTS.md forbids a new backend. Premium is a store product with no counterpart.
- `[BLOCKED]` iCloud Drive backups. That needs an iCloud entitlement and a signing-profile change, which needs the owner's written yes.
- `[NOT DONE BY RULE]` Reader scroll indicator (house rule 7), Liquid Glass bars (house rule 2), image watermark (the app adds none), OCR page text (AGENTS.md rule 49), storage-location picker (iOS sandbox).
- `[NOTE]` The comparison report flags raw localisation keys on the first row of three settings screens. The visible labels and the code's `accessibilityLabel` are correct; the dump reads the accessibility identifier for the first row. Treat it as an agent-device snapshot artifact, not a user-visible defect.
- `[DIFFERENT BY DESIGN]` Youshiki keeps one Settings entry with search; Tachimanga puts every group on More. Youshiki keeps the per-cover resume pill; Tachimanga has none. Youshiki keeps the 5-tab order of Mihon.

Evidence: `evidence/2026-10-26-tachimanga-parity/` (comparison, inventories, device captures, MMKV check) and `evidence/design/`.

### Category hide and tab swipes — 27 Oct 2026

- `[IMPLEMENTED]` `YKCategory.hidden` (Mihon `FLAG_HIDDEN`); a hidden category makes no tab but keeps its entries.
- `[IMPLEMENTED]` Hide from a long press on a library tab, or from the Edit categories row menu with Show/Hide. The row shows `Hidden · N Library entries`.
- `[VERIFIED]` Hiding the active tab moves to the next valid tab; `reading.json` stores the flag; all categories are visible again.
- `[FIXED]` The Edit categories rows kept a stale subtitle; the snapshot now reconfigures the rows.
- `[VERIFIED]` Library category swipe and Browse Sources↔Extensions swipe both work on the iPhone 11, with fast flicks and slow 300 pt pans.
- `[PARITY]` mihonapp/mihon v0.21.2 has no category hide control (`CategoryListItem` = rename + delete) and its tabs carry `TabText(text, badgeCount)`. The app keeps hide as an addition, names the system tab `Default`, and shows counts in tabs when `Show number of items` is on.
- `[FIXED]` The tab row disappeared after a top-bar swap (library search, selection, Browse tab): the bar height was not re-applied to the safe area, so the header sat under the bar. `installTopBar` now runs `applyTopBarInset` after laying out the new bar. Verified after a search open and close: tabs visible, swipe gallery → hanga.
- `[PARITY]` Library Filter, Sort and Display sheets match `LibrarySettingsDialog.kt`: five filter tri-states, ten sort options, four display modes, columns row, five overlay toggles, two tab toggles, three empty-state messages with Mihon's keys.
- `[IMPLEMENTED]` Chapter settings sheet: added the missing Display tab (Source title / Chapter number, live and per manga), set Mihon's filter order, and made a missing chapter number fall back to the source title instead of `Chapter ?`. Verified on the iPhone 11.
- `[PARITY]` Detail action row matches `MangaInfoHeader.kt` (in library, next update days with the N/A and Soon cases, tracking, WebView). The reader sheet holds Mihon's custom filter set (brightness, RGBA colour filter, blend mode, grayscale, invert) in its Advanced section, with a working render path.
- `[FIXED]` Downloads: DEAD Tube "take. 92" failed with "The downloaded files do not match the page list." Cause: `existingPage` matched a leftover `025.part` with a JPEG header, counted the page as finished, and skipped its fetch, so pages 25–29 never reached the staged set. The reuse check now requires an image extension. The error also names the missing and extra page numbers. Retry published the chapter; Recently Downloaded went 578 → 579. `evidence/2026-10-27-categories/download-retry-fixed.png`.
- `[PARITY]` History screen against `HistoryScreen.kt`: search, clear ranges (last hour, today, today and yesterday, all time), date headers, cover → detail, resume, delete, favourite, and Mihon's two empty-state keys. The app also has a selection mode.
- `[PARITY]` Updates screen against `UpdatesScreen.kt`: title `label_recent_updates`, filter, view upcoming, update library, last-updated header, select all and invert, and both empty states. The filtered empty state now uses `error_no_match`.
- `[PARITY]` Browse: `SourcesScreen.kt` rows (icon, name, language, Latest, pin) and `BrowseSourceToolbar.kt` (display mode, open in web view, source settings) are all present.
- `[VERIFIED]` Extensions: Mihon's "Private" and "Orphaned" pills need the origin store and the live store index per extension. The registry stores neither, so the pills stay out rather than carry a schema change for a label.
- `[VERIFIED]` `compat-check-modules.sh Java/YoushikiEngine.jar`: 17170 classes, no forbidden runtime module reference.
- `[PARITY]` Reader bars against `ReaderTopBar.kt` and `ReaderBottomBar.kt`: back, title and chapter subtitle, bookmark, and the four bottom controls (viewer, rotation, crop, settings). "Open in web view" joined the reader overflow, with a fallback to the title page when the chapter URL is not absolute.
- `[FIXED]` A source may return a relative chapter or title path, so the reader's web items never appeared. The reader now resolves both against the source site from the registry. Verified on a network chapter: Open in browser, Open in WebView and Share chapter with the resolved link (`reader-menu-web-items.png`).
- `[VERIFIED]` Limit: a downloaded chapter's stored record carries no source URL, so the two web items stay hidden there.
- `[VERIFIED]` `ReaderBehaviorCheck`: 134 checks passed.
- `[IMPLEMENTED]` Statistics now carries Mihon's `StatsScreenContent` cards: library count, completed entries, started, local, and the chapter totals (total, read, downloaded), with Mihon's labels and keys. The tracker card stays out because no tracking service is signed in. Verified on the iPhone 11 with real data.
- `[VERIFIED]` Statistics load takes about 7 s on a 33k-chapter store; the spinner covers it.
- `[FIXED]` Category hide is gone for 1:1 with Mihon 0.21.2: the model field, the tab long-press menu, the Show/Hide rows, the Hidden subtitle, the lock setting and the Security row all left the code. An old `hidden` key in `reading.json` is ignored, so no category disappears. Verified on the phone: 7 categories, plain counts, a row menu with Rename and Delete only, no Security row.
- `[VERIFIED]` Swipes on the 27 Oct build: the library pans Default -> up to date and back, the category strip scrolls independently, and Browse pans Sources -> Extensions -> Sources.
- `[VERIFIED]` Light mode on the 27 Oct build: Appearance, Theme mode = Light renders the Appearance page and the Library with Catppuccin Latte surfaces, readable badges and the same control sizes. Theme mode is back to Dark. Dynamic Type at accessibility sizes, VoiceOver and Reduce Motion still need a pass.
- `[IMPLEMENTED]` Komikku K07 sort tags: free-text tags per library entry (`reading.json`, additive decode), an entry overflow editor, and a TAGS chip row on the library Filter page. Host checks `TagsCheck` and `SourceReconnectCheck` pass; the device showed one tagged entry as the only remaining library row. A Mihon `.tachibk` has no tag field, so a backup carries tags only in `reading.json`.
- `[FIXED]` The library settings sheet's pill rows took no touches, so Filter, Sort and Display could not be reached. A pill row now sits in a fixed-height holder; all three pages switch on the phone.
- `[IMPLEMENTED]` Komikku K03 page previews: the entry overflow menu opens a sheet with up to nine numbered thumbnails of the top chapter, through the engine page list and the image loader. It runs on demand, so a local title and an unopened sheet cost nothing. Verified on Baki The Grappler chapter #371, 17 pages.
- `[VERIFIED]` Extension sweep on the 27 Oct build: global search "one piece" answers from 27 installed sources. MetaRT Hunter and Playmate Hunter no longer die in `GlobalConfigManager`; the replacement `CloudflareInterceptor` reports the Cloudflare check as an IOException (the iOS rule: no challenge solving). Xasiat Albums answers HTTP 404 from its own server. Host gates pass: `compat-check-modules`, `check-http-compression`.
- `[IMPLEMENTED]` Komikku K06 source categories: the owner groups sources in a new screen behind the Sources filter. Two preference arrays hold the groups and their members, so a preference backup carries them. Browse groups by category while a group exists and returns to the language sections when none does. Verified with one group on the phone, then removed.
- `[IMPLEMENTED]` Komikku K09 library update errors: the Updates status header opens a screen that lists every failed title with its reason. A tap retries one title; a swipe opens the entry. A run with no failures keeps the header on the run report. The 27 Oct run had no failures, so the rows were checked with the DEBUG launch argument `-YKUpdateErrorsDemo`.
- `[VERIFIED]` Categories match Mihon 0.21.2 with no hide control (the owner chose "no hide at all; swipes only"): a long press on a library tab opens nothing (`no-hide-longpress.png`), the Categories row menu holds Rename category and Delete category (`no-hide-row-menu.png`), and Security and privacy has no hidden-category row (`no-hide-security.png`). `YKCategory.hidden` and `hidden_categories_lock` are gone; a file that still holds the key decodes with it ignored.
- `[VERIFIED]` Against Mihon 0.21.3 on the connected phone (`adb`, `mihon-0213-browse.png`): Browse holds three swipeable pages, Sources | Extensions - 30 | Migrate, spread as text tabs with an underline (`browse-three-tabs.png`). The Migrate page hosts the migration list inline (From Weeb Central, 104 entries, title checkboxes; `browse-migrate-tab.png`), and More also carries a Migrate row (`more-with-migrate.png`).
- `[VERIFIED]` The library category row is Mihon's tab row, not capsules: text tabs, the chosen category bold with a 3 pt underline, spread as equal widths when they fit and scrollable when they do not (`library-tabs-style.png` against `mihon-0213-library.png`). `YKPills` has a `.tab` style; filter pills keep the pill style.
- `[VERIFIED]` The library categories swipe left and right on the final build: a pan moves Default -> up to date -> binge -> hanga (`final-swipe-pan.png`), a fling moves on to gallery (`final-swipe-fling.png`), and the selected pill scrolls into view. Browse pans Sources -> Extensions - 30 (`final-browse-extensions.png`) and back to Sources.
- `[IMPLEMENTED]` Komikku K04 auto theme colour: an accent from the cover (`CIAreaAverage`, clamped) washes the detail header, with an Appearance toggle (`auto_theme_color`, default on). Verified on Baki The Grappler: red wash on, neutral with the toggle off. The reader is not recoloured.
- `[IMPLEMENTED]` Komikku K05 panorama cover: a tap on the cover art opens a full-screen viewer with Close, Share, pinch and double-tap zoom; the sheet keeps Save to Files, Share, Custom cover and Remove custom cover. Pinch is unverified by tooling.
- `[IMPLEMENTED]` Komikku K01 saved searches and K02 bulk favourite, verified on the iPhone 11 (save, run, delete, persistence; selection, count, add with In library 220 → 222, cleanup back to 220). K02 lacks the duplicate scan, the category dialog and the progress banner. `evidence/2026-10-27-komikku/`.
Evidence: `evidence/2026-10-27-categories/`.

### Launch caching — 27 Oct 2026

- `[VERIFIED]` No repeated whole-file decode at launch: the reading store decodes once per process, the library store keeps a stamped entry cache, the reader keeps its page lists in memory.
- `[VERIFIED]` Images are already LRU: two `NSCache` stores with byte cost limits, plus a bounded effect cache.
- `[DECISION]` No new cache. The read paths are already memoised.
- `[BLOCKED]` Instruments `App Launch` produced no trace bundle in two runs and hung for 300 s; the `devicectl --console` fallback hung for 240 s. The in-app launch numbers (0.46–0.60 s first frame, 2.16–2.31 s content) stand. `launch-attempt.txt`.
Evidence: `evidence/2026-10-27-reader-menus/final-checks.txt`.

### Reader menus and download policy — 27 Oct 2026

- `[IMPLEMENTED]` The More and Rotation menus hang from their own buttons (`YKReaderChromeView.anchorView`); the page long-press menu opens at the finger through the new `viewerDidLongPress(_:at:)` point.
- `[VERIFIED]` Device: all three placements seen on the iPhone 11.
- `[VERIFIED]` Gallery mode joins chapters: take. 25 page 40 / 40 → take. 26 page 1 / 41 with one swipe, no tap. It prefetches the next chapter's first three pages.
- `[IMPLEMENTED]` `YKReaderDownloadPolicy.ahead` and `.slotTarget` hold the download-ahead and delete-slot rules; the reader calls them. `ReaderBehaviorCheck` 134 checks pass.
- `[UNVERIFIED]` The device end-to-end for download-ahead and slot delete. The selection rule is checked on the host; the enqueue path is the bulk path.
Evidence: `evidence/2026-10-27-reader-menus/`.

### Chapter sort default — 27 Oct 2026

- `[IMPLEMENTED]` Shipped default is chapter number, descending (latest first). The flags, the defaults struct, both `readDefaults` sites and the reader feed default follow. A stored per-title choice wins.
- `[VERIFIED]` Only 2 of 1,104 titles have a stored `chapters.sort`; no migration.
- `[VERIFIED]` Device: Mushoku Tensei opens at Chapter 123 → 122; Sort shows `By chapter number ↓`.
- `[VERIFIED]` `ChapterActionsCheck` pins the default and passes.
Evidence: `evidence/2026-10-27-chapter-sort/`.

### Download queue check — 27 Oct 2026

- `[VERIFIED]` DEAD Tube bulk: 47 chapters queued from take. 63; Recently Downloaded 529 → 561; 18 stayed queued; the row showed the live percentage.
- `[VERIFIED]` The queue pauses when the app leaves the foreground. The Resume pill and the overflow `Resume all` both restore `Downloading 1 of 18`.
- `[VERIFIED]` The three stale failed records were removed with the row menu's Cancel; the queue then held live jobs only.
- `[VERIFIED]` Tokyo Ghoul:re needs no download: select all shows 181 selected, the download action is hidden and Delete shows, so all chapters are downloaded already.
- `[IMPLEMENTED]` Background work uses `beginBackgroundTask` plus a `BGProcessingTaskRequest`. iOS can suspend the app; the banner states the limit.
Evidence: `evidence/2026-10-26-engine-repair/queue-resumed.png`, `failed-records-cleared.png`, `tokyo-select-all.png`.

### Screen parity audit — 26 Oct 2026

The owner asked for two Tachimanga passes, the same Mihon check, and the fixes for every difference.
Findings and device captures: `evidence/2026-10-26-screen-parity/`.

- `[VERIFIED]` Kiutaku detail cover shows the listing image before and after the fetch. `device/07-detail-cover.png`.
- `[VERIFIED]` RTL slider direction and chapter arrows are correct on real pages. `device/10`, `device/11`, `device/12`.
- `[VERIFIED]` Add to Library shows category toggles and the dynamic commit label. `device/09-categories.png`.
- `[IMPLEMENTED]` Download control uses a 26 pt progress ring; host download checks pass. A 3-page chapter completes before a frame capture.
- `[VERIFIED]` Reader settings sheet scrolls to Advanced. `device/14-reader-sheet-scrolled.png`.
- `[IMPLEMENTED]` Detail header spacing, one-line titles, full-width Start/Continue reading, live library sheet tabs, full-screen search, Updates gear card, History incognito and time, Downloads banner and Recently Downloaded, Settings hub.
- `[VERIFIED]` Classic bottom toolbar shows reading mode, orientation, crop and settings; bookmark stays in the top bar. The preview uses the same rows.
- `[LIMIT]` Continuous LTR/RTL page layout is absent; the pager has no free-scroll axis. Stated, not faked.
- `[VERIFIED]` App-side screen times measured: tab roots 33–77 ms, Browse source data 359 ms, detail 564 ms, reader 515 ms. `evidence/2026-10-26-engine-repair/screen-timings.md`.
- `[VERIFIED]` Build succeeded with 0 warnings, ui-lint clean, owner data restored byte for byte.

### Device parity check — 26 Oct 2026

- `[VERIFIED]` Mihon backup 862,438 bytes restored in Youshiki: 214 entries, 24,613 chapters, 2,204 history, 6 categories. Merge result: 220 entries, 32,775 chapters, 4,004 history, 112 `stub#…` entries.
- `[VERIFIED]` Save image: crash root cause `_swift_task_checkIsolatedSwift` in the Photos change block; fixed with a nonisolated helper. WebP export failed with PHPhotosError 3302; fixed by JPEG re-encode. The page is in Photos.
- `[VERIFIED]` Custom cover set and removed; badge and source-cover restore work.
- `[IMPLEMENTED]` `Engine.resolve` guards `stub#` sources and large IDs; engine jar rebuilt and installed.
- `[BLOCKED]` MangaDex 1.6.0 `VerifyError: Bad <init> method call` in `keiyoushi.source.Generated`; conversion defect.
- `[BUG]` Local APK import trust sheet footer is not hit-testable; store installs work. 9 extensions installed.
- `[OPEN]` Updates is empty after the restore and the Refresh tap did not start the updater.
- `[OPEN]` 112 missing-source entries; 5 extensions not installed.

### Engine repair — 26 Oct 2026

This subsection supersedes the MangaDex block and the trust-sheet bug in the check above.
`[VERIFIED]` Host: MangaDex 1.6.0 search → details → chapter → 5 pages → image (320,806 bytes, SHA-256 `87b100d5…`) with the repaired engine. `evidence/2026-10-26-engine-repair/report.json`.
`[VERIFIED]` `DexRepair` now rewrites a constructor's `Object.<init>` super call to the direct superclass and adds a missing no-arg constructor. MangaDex 1.6.0 repair: `dexSites=636 patchedSites=79 patchedClasses=66 ctorsAdded=62`.
`[VERIFIED]` The engine jar keeps the provided libraries whole: 14,280 classes, `EnumsKt` present, final SHA-256 `1ca59726…`. The old closure dropped the serialization entry point that only extension code uses.
`[VERIFIED]` Mitaku 1.6.4 exposed a grandparent super call (`Generated.<init>` → `h.<init>` with `Generated extends o extends h`). `DexRepair` rewrites any zero-argument constructor call on `this` whose owner is neither the class nor its direct superclass and adds the direct superclass constructor. Mitaku host: `70/3/2/3`, search 2, 1 chapter, image 172,369 bytes. MangaDex re-run with the final repair: unchanged `79/66/62`, same image SHA.
`[VERIFIED]` Store installs on the iPhone 11: 8Muses 1.6.1, Mitaku 1.6.4, Kemono 1.6.1, OSOSEDKI 1.6.0, Playmate Hunter 1.6.3. Extensions · 15, all Trusted.
`[VERIFIED]` Device: 10/10 runtime probe; MangaDex installs in 8,877 ms, the source lists, and searches return 20 + 20 in 1,329 / 186 ms. `console-probe-mangadex.log`.
`[VERIFIED]` Local APK import on the phone: picker → tall trust sheet → the **Update** button tap → MangaDex Keiyoushi · All · 1.6.0 · **Trusted**. `agent-device-trust-sheet.png`, `agent-device-mangadex-row.png`.
`[VERIFIED]` Install from file is in the Extensions overflow always; the local import row stays the store-unreadable fallback.
`[VERIFIED]` Updates Refresh runs (216 / 3 skipped and failed, then 217 / 3); the header reads `1 second ago` after `.named` replaced `in 0 seconds`.
`[IMPLEMENTED]` The local APK trust sheet presents after the document picker leaves; no sheet lands under a dismissing controller.
`[IMPLEMENTED]` `agent-device` drives the iPhone 11 in a foreground session (`open --relaunch --foreground`); refs work on Updates, More, Downloads and Recently Downloaded. The extension list falls back to the tree snapshot backend; checks there use screenshots.
`[VERIFIED]` The reconnect migration is implemented (`YKSourceReconnect`, download manifests, launch hook) and passed five consecutive host runs. Device: library 112 → 43 stub rows; Mitaku/OSOSEDKI reading keys moved; 16 of 19 download manifests moved. After the extension batch (30 packages, Cursed NHentai 1.4.62 included) the launch reconnect moved all 43 rows and 16 of the 17 reading stub sources; 4 SilentQuill mangas stay a missing source (their id is not in the installed 1.6.2 build, and the old 1.4.34 APK is gone from the releases). `YKDownloadReconcile` rebuilt 529 complete download jobs from the manifests; Recently Downloaded lists the groups. The 217 skipped are the update strategy (complete/unread), not a source failure.
`[VERIFIED]` Extension installs failed on device with `NoClassDefFoundError: android/util/LruCache`; the engine jar now ships the Android platform stubs from the closure (`android/` prefix, 17,170 classes, module gate passes) and prints the full cause chain. nHentai.com 1.6.2, NHentai.xxx 1.6.11 and Hentai Cosplay 1.6.0 install and load; their sources and covers work. The extension and source icons now use the store `iconURL` through `YKExtensionIcons`.
`[NOTE]` The host cleared `/tmp`, including the read-only `/tmp/mihon-0.21.2` reference; recorded Mihon evidence stands.
Evidence: `evidence/2026-10-26-engine-repair/`.

## Current category and tab check — 26 Oct 2026

- `[VERIFIED]` The library settings dialog uses Mihon's TabRow: Filter | Sort | Display centred with the underline under the chosen tab (`library-settings-tabs.png` against `mihon-0213-library-settings.png`). The filter rows now match Mihon's plain rows with square checkboxes (`library-filter-plain-rows.png`); the Sources value row and the Reset button in that sheet keep the card.
- `[VERIFIED]` The library overflow matches Mihon 0.21.3 (`mihon-0213-library-overflow.png`): Update library, Update category, Open random entry. Select and Updates summary are gone; a long press on a cover shows "1 Selected", and the update report lives on the Updates screen.
- `[VERIFIED]` The library tab row and the cover badges match Mihon 0.21.3 portrait (`mihon-0213-library-portrait.png`): centred tabs, the chosen one bold with an underline across its slot, and a white unread badge with dark text (`library-badges-mihon.png`). The continue-reading disc follows Mihon: a theme-ink circle at the bottom right of a tile with downloaded chapters (`library-play-button.png`).
- `[VERIFIED]` Browse source rows match Mihon 0.21.3 portrait (`mihon-0213-browse-portrait.png`): icon, name, language, a plain-text Latest and the pin (`browse-latest-restored.png`). A previous note claimed Mihon had no Latest; the portrait screen disproves it, and the control is back in Mihon's plain shape.
- `[VERIFIED]` Edit categories matches Mihon 0.21.3 on the phone: a drag handle, the name, a pencil and a trash can per row, no counts, no Default row, no overflow menu, and a floating Add (`categories-mihon-rows.png` against `mihon-0213-categories.png`). The pencil opens Rename category with the name filled; the Add pill opens Add category empty.
- `[VERIFIED]` Gallery reading mode is a photo grid, not a strip: three columns, each page at its own aspect ratio, 2 pt gaps, no chapter separator (`gallery-grid.png`, iPhone 11, 17 pages, counter followed the scroll to 7 / 17). `YKReaderStripView.gridColumns` does the packing; a transition item takes no cell. A multi-chapter grid pass is still open.
`[VERIFIED]` The Library pans between categories: left moved ech → hanga → gallery and right moved back; the grid follows the finger and one selection lands per gesture. A diagonal pan switches and does not scroll the new grid. A vertical drag scrolls without a switch.
`[VERIFIED]` Browse pans between Sources and Extensions · 30 in both directions with a crossfade and in-sync pills.
`[VERIFIED]` The Display sheet's Show category tabs switch hides and shows the pills, and the choice survives a cold relaunch in both states (off → hidden, on → visible). AX switch value 1 → 0 → 1.
`[VERIFIED]` Strict device build passes with 0 Swift warnings and `ui-lint` exit 0.
Evidence: `evidence/2026-10-26-engine-repair/pan-lib-*.png`, `pan-browse-*.png`, `pan-toggle-off-relaunch.png`, `pan-toggle-on-relaunch.png`.

## Current motion and theme check — 26 Oct 2026

`[IMPLEMENTED]` The category pan, the Browse crossfade and the reader toast, flash, double-tap zoom and offset scrolls now read `YKMotion.reduceMotion`. The reader flash is skipped under Reduce Motion. Device proof for Reduce Motion needs the owner's system setting.
`[VERIFIED]` Light mode renders legibly on the Library, Browse, the Settings hub and Appearance on the iPhone 11. The Appearance note read `The owner default is Catppuccin dark.` and now reads `The default is Catppuccin dark.`; checked on the device after install.
`[VERIFIED]` Strict device build with 0 Swift warnings and `ui-lint` exit 0. The owner state is restored: Catppuccin dark, gallery category, category tabs visible.
Evidence: `evidence/2026-10-26-engine-repair/light-review-library.png`, `light-review-browse.png`, `light-review-settings.png`, `light-review-appearance.png`, `light-review-copy-fixed.png`, `light-review-final-state.png`.

## Current library display parity — 26 Oct 2026

`[VERIFIED]` The Display sheet carries Mihon's four modes in Mihon order — Compact grid, Comfortable grid, Cover-only grid, List — under `Display mode`, then `Items per row`, `Overlay` (Downloaded chapters, Unread chapters, Local source, Language, Continue reading button) and `Tabs` (Show category tabs, Show number of items). Compact grid puts the title on the cover; Comfortable grid puts it below the cover; both checked on the iPhone 11 and the owner's Compact grid is restored.
`[VERIFIED]` The Settings Display mode options, the library mode names and the source-search mode names carry the same Mihon labels. A stored legacy descriptive list maps to List.
`[VERIFIED]` The Filter tab lists Downloaded, Unread, Started, Bookmarked and Completed in Mihon order, then the app's Sources row. The Sort tab lists Alphabetical, Total chapters, Last read, Last update check, Unread count, Latest chapter, Chapter fetch date, Date added, Random (and Tracker score with a signed-in tracker) in Mihon order.
`[VERIFIED]` The library overflow opens with Mihon's three rows in Mihon order: Update library, Update category, Open random entry. The Select (the VoiceOver path into selection) and Updates summary rows follow them.
`[VERIFIED]` Strict build, 0 Swift warnings, `ui-lint` exit 0.
Evidence: `evidence/2026-10-26-engine-repair/display-sheet-mihon.png`, `display-comfortable-grid.png`, `display-compact-restored.png`, `display-list-pill.png`, `filter-mihon-order.png`, `sort-mihon-order2.png`, `library-overflow-mihon.png`.

## Current Updates toolbar parity — 26 Oct 2026

`[VERIFIED]` The Updates toolbar carries Mihon's four actions — Filter (filled while a filter is on), Upcoming, Update library (Cancel while running) and More — and the overflow holds Select, Updates settings and Updates summary. Verified on the iPhone 11.
`[VERIFIED]` The bar updates in place. A rebuild on each change collapsed the safe-area inset to 52 pt and clipped the "Library last updated" line. The in-place update holds the safe top at 100 pt, the table inset at 100 pt and the full header, checked with a stderr layout trace.
`[VERIFIED]` Strict build, 0 Swift warnings, `ui-lint` exit 0.
Evidence: `evidence/2026-10-26-engine-repair/updates-toolbar-mihon.png` (before, clipped), `updates-toolbar-mihon3.png` (after).

## Current parity audit — 23 Oct 2026

The owner replaced the narrow MVP scope with full parity against the connected Pixel 10.
PLAN.md P01–P138 now defines the complete acceptance list.
The exact source reference is `/tmp/mihon-0.21.2`, not the older `0.19.7` checkout.
Device screenshots in `evidence/2026-10-22-mihon-parity/` record the observed Android behavior.
The new canvas section `bKXl0` holds 50 design frames. The owner must save the `.pen` file.

`[IMPLEMENTED]` The native code now includes the five-tab shell, Library, Browse, detail, reader, downloads, history and updates.
It also includes full settings groups, security, backup, local archives and all twelve tracking adapters.
Implementation is not device proof. P01–P138 still requires the observed checks below.

`[VERIFIED]` Host checks pass for reading-state recovery, image caching, Library queries, chapter actions, backup and storage.
The reader check passes 125 checks. The chapter update check passes 24 assertions.
Trust checks use a real signed fixture and cover revocation, signer sets, content policy and failed-install recovery.
The source-client check uses real loopback HTTP to check authentication, interceptors, cookies, methods, origins, redirects and byte limits.
The engine module gate passes with 13,280 classes. No new dependency entered the build.
Evidence: `evidence/2026-10-22-mihon-parity/observations.txt`.

`[IMPLEMENTED]` Enhanced Komga and Suwayomi requests now use the extension's authenticated JVM client.
The bridge refuses redirects and returns at most 1 MiB of server JSON. The source must use its final server URL.
Native diagnostics exports at most 200 native timing entries from 15 minutes. It excludes request data and JVM-internal logs.
The project keeps its fixed iOS 18 target. This device build uses a 26.2 override for the existing JVM archive.
The check device runs iOS 26.5. The current archive does not prove iOS 18 support.

`[VERIFIED]` Earlier signed iPhone 11 builds run and keep the original APKs. The latest strict build and install pass.
The device API smoke checks both searches, filter trees, popular/latest, real page/cover decoding, caches and the unchanged Library.
It also checks isolated download recovery, manifest-only download counts, category/tracker merges and calendar-day history grouping.
Actual surfaces cover all five roots, Weeb Central search, details, real backup previews, History, Statistics and Library count badges.
All five reader modes, correct RTL tap movement, centered pages, seek controls and double-tap zoom pass on real One Piece pages.
Evidence: `ios-api-smoke-published-downloads.txt`, `ios-api-smoke-reader-modes.txt` and the `ios-*.png` files in the parity evidence directory.

`[IMPLEMENTED]` Native tracker HTTP streams a bounded body and refuses API redirects. Its real loopback check passes.
Kavita keeps each request's server/key/token pair and rejects a tracking URL from another server or API path.
Komga and Kavita reject malformed server JSON instead of changing a tracking status.
Backup category preferences use category IDs, not colliding category orders.
An older backup raises tracking progress without replacing the current remote identity, status or score.
An account-capable source needs a manual source-settings restore because the backup does not carry its server credentials.

`[VERIFIED]` The real Android backup merge and metadata-only restore give 24 Library entries and 427 metadata records.
The reading store holds 14,605 chapters, 1,804 history records and 14,586 progress records.
Both prior iOS Library entries and every prior chapter identity survive. A normal cold launch preserves the initial 24-entry merge.
Nine recovered chapter URLs come from the original ComicInfo metadata. The patch adds no favorites or owner progress.
The parent removes the temporary reader progress, history and per-manga mode changes after the device checks.
The owner Incognito preference again contains `false` on disk. Its runtime UI check remains open.

`[VERIFIED]` The stable Android file snapshot contains 601 files and 4,175,632,444 bytes.
The iPhone now holds 529 complete native CBZ archives and 529 manifests.
Device checks match every case-sensitive path, archive byte size and reading-store chapter identity.
The archives contain 12,356 source-page positions and 12,357 image files, including one split page.
Host CRC and image-byte checks pass. The complete native archive bytes total 4,154,359,259.
Three manifests needed path-case corrections. Exact device-file readback proves those corrections.
Five incomplete folders, 71 files and 20,345,358 bytes remain separate in `Documents/Mihon-incomplete`.
No Android file changes. No incomplete folder counts as a complete chapter.
Evidence: `device-data-check.json` in the parity evidence directory. Owner backups, images and state remain outside the repository.

`[BLOCKED]` During the radio-off check, iOS rejects the UI runner because its Developer App certificate is not trusted.
The latest installed Youshiki build also fails launch with `FBSOpenApplicationServiceErrorDomain` and a `Security` trust error.
This blocks the app as well as the runner. The earlier statement that only the runner is blocked is no longer correct.
The personal signing team is `JVVUN7BSSF`. The runner profile expires on 2027-09-24, not during this check.
The last observed network state is Airplane Mode on and Wi-Fi off.
The owner must restore network and device trust. Do not uninstall the app or remove its data.
The last native download scan returns 526 before the three case corrections.
A native count of 529, the new cold-offline probe and the actual cold offline reader remain unverified.

`[UNVERIFIED]` The final Library Continue and shared tint fixes compile, but the trust error prevents their final surface checks.
Light mode, largest text, VoiceOver, Reduce Motion, remaining error paths and private tracking accounts still need device proof.
Real tracking checks need owner accounts, provider client registrations and private server access.
Physical iOS automation cannot synthesize pinch. The owner must check that gesture on hardware.
Android disconnected before the five incomplete download queue states could be compared.
The owner must save the updated `.pen` file with Cmd+S. Full P01–P138 parity remains open.


## Current parity audit — 24 Oct 2026

`[VERIFIED]` Developer trust returned and the iPhone 11 accepted signed installs with the owner data intact. No uninstall and no data reset.
`[VERIFIED]` Six screen faults found on the phone are fixed and re-checked on it: missing compact titles, the overlay that blocked global-search result and source taps, the bottom bar that reappeared after a source-filter dismissal, the catalogued grid and list heights at accessibility sizes, the fixed-height inputs that clipped their text, and the shared value rows that squeezed their titles and stretched the toggle to 117 pt.
`[VERIFIED]` The Settings value row consumed taps on its value label: pressing it did nothing. The row now passes an explicit hit test at XXXL in the native check, and the same press opened Edit categories on the phone.
`[VERIFIED]` Source capabilities are now read before the source menu is built. A non-configurable source has no Source settings row; a configurable source keeps its real switches, and one toggle round-tripped through the engine store and was restored.
`[VERIFIED]` Measured on the device at accessibility XXXL: global search 58, source search 58, Library search 51, filter author 54.5, extension search 51 and category name 54.5 pt; both pill rows 71 pt; the shared toggle 51 × 31 pt.
`[VERIFIED]` The native self-check reports 13 PASS lines, 529 published downloads, 13 sources and 24 Library entries, and decodes 20 local pages with no source HTTP call and no change to the owner library.
`[IMPLEMENTED]` Source language names resolve the full identifier, so `zh-Hans` and `zh-Hant` no longer both read "Chinese". The host resolves "Chinese, Simplified" and "Chinese, Traditional"; the device label is unverified.

`[BLOCKED]` The iPhone 11 disconnected during the run; the host now lists another iPhone. These checks cannot continue until the gate device is back.
Two owner-data restorations need that device: re-pin Weeb Central and delete the source preference file this check created with the default value.
The display-mode check added the default `COMPACT_GRID` value, an empty hidden-catalogue list, and reset the Updates badge counter.
`[UNVERIFIED]` The dark-mode and light-mode normal-size review of every changed row, the category and selection paths at normal size, VoiceOver, Reduce Motion, hardware pinch, the native 529 rescan, the cold offline reader on this build, private tracking accounts, the Android queue comparison and the iPad run.
`[UNVERIFIED]` The source language label change on a device surface.
The owner must save the updated `.pen` file with Cmd+S. Full P01–P138 parity remains open.

Evidence: `evidence/2026-10-22-mihon-parity/ios-harness-a11y-checks.txt` and the `ios-*.png` screens named there.


## Current search repair check — 22 Oct 2026

`[VERIFIED]` The native Zstandard loader caused both reported search failures. The shared HTTP interceptor now offers only available codecs.
The parent checked real gzip and Brotli responses, repeated requests, caller headers, library persistence and failed-write preservation.
The iPhone 11 returned 5 Weeb Central results and 24 NHentai.to results in each of two searches.
Both search screens also showed real results. One Piece from Weeb Central now appears in Library after a cold launch.
The original installed extension index remains byte-identical. No APK reinstall or data reset occurred.

Evidence: `evidence/2026-10-22-search-repair/`.
The module gate, storage check, HTTP compression check, ui-lint and signed device build pass.
The check build targets iOS 26.2 to match the existing JVM archive. No warning was suppressed.
Standalone SourceKit lacks the Xcode build settings. The signed Xcode target supplies the type-check proof.
This check does not close the older full-MVP, offline, iPad or reader-mode gates below.


## 1. Roles and records

| Role | Owner | Scope | Record |
|---|---|---|---|
| Runtime and device | Parent agent (`Main`) | OpenJDK build, Xcode project, `Youshiki/RuntimeBridge.*`, `engine/probe/*`, device install and evidence | `evidence/` and device files |
| Plan and audit | `PlanAndMihon` | `PLAN.md`, `AUDIT.md`, `AGENTS.md` | This folder |
| Engine | Next engine owner | `engine/` product code, `scripts/build-engine.sh` | Gate 1 and 2 JSON |
| UI | Next UI owner | `Youshiki/Product/`, `Youshiki/DesignSystem/`, `Youshiki/Store/` | Device screenshots and ui-lint |
| Reviewer | Separate session | Runs this audit and the gates. Does not edit code. | Review report in `evidence/` |

Rules:

- One owner per file. Coordinate before editing another owner's file.
- No git. No branch, commit, stash or init.
- Every claim has an evidence path. A claim without evidence is `[UNVERIFIED]`.
- A build is not evidence unless it ran on the iPhone 11.
- A Simulator run is not a gate.

---

## 2. Tripwires

Stop and review when any of these appears.

| # | Tripwire | Why it matters | Action |
|---|---|---|---|
| T1 | Warnings increase | Swift 6 strict concurrency fails later | Fix before merge. Zero warnings. |
| T2 | A banned system component appears | Violates house rules | Replace with `YK*` kit. Run ui-lint. |
| T3 | A dummy row, fake time or invented source output ships | Violates real-data rule | Remove. Use a DEBUG launch argument only. |
| T4 | A policy number appears in a view | Numbers drift | Move it to `YoushikiPolicy`. |
| T5 | A feature has no test and no device check | Unverified shipping | Add one or mark it planned. |
| T6 | The local 1.5 `source-api` is treated as the runtime API | Mixes two ABIs | Use pinned 1.6 `source-api` with the pinned 1.4 `fetch*` path. No speculative shims. |
| T7 | Someone calls `Dex2jar.to(Path)` with a class directory | Names that differ only by case collide on the iOS filesystem | Convert with `Dex2jar.from(dex).to(path.jar)` and the `jdk.zipfs` module, then load the ZIP in place. |
| T8 | Someone adds `java.desktop` | Large, unwanted AWT | Stop. Use native image code. |
| T9 | TLS verification is relaxed | Security and review failure | Never. No trust-all manager, no hostname bypass. |
| T10 | A class loader is called a sandbox | False security claim | Say "trusted code". Update UI copy and docs. |
| T11 | An extension repository is preloaded | Contract violation and trust bypass | Remove. The user imports a file. |
| T12 | An APK is loaded or converted before trust | Trust bypass | Inspect and convert only. Load after trust. |
| T13 | A missing Android class is stubbed with a fake success | Silent wrong behavior | Throw `UnsupportedOperationException` and name the class. |
| T14 | An image byte array crosses JNI | Memory spike and copy cost | Fetch in Java, write a file, return the path. |
| T15 | A JNI call runs on the main thread | UI hang | Use `EngineClient`. |
| T16 | App Store approval is claimed | False claim | Say "unresolved". |
| T17 | A new dependency appears without the owner's yes | License and size risk | Ask. Update the plan. |
| T18 | `PLAN.md` changes but the code does not, or the reverse | Docs drift | Update both in the same change. |
| T19 | A measurement is copied from this plan as if measured | False evidence | Label target vs measured. Date every measurement. |
| T20 | The `.pen` file is edited by an agent, or `nusic.pen` is touched | Owner-owned design file | Only the owner edits in pen.dev. Ask for Cmd+S. |
| T21 | The probe root is replaced before Diagnostics works | Loses Gate 0 access | Move the probe first. Then change root. |
| T22 | Module availability is claimed from a failed `jimage` | Unproven | Prove with a class probe on device. |
| T23 | An extension is decompiled and recompiled, or its source is edited | Breaks the unchanged-APK contract | Stop. DEX to JVM classes only. |
| T24 | A server or backend runs the extension instead of the device | Contract violation | Stop. The desktop runner is a test harness. |
| T25 | A target is called measured | False evidence | Date and measure on device. |

---

## 3. Gate 0 — runtime

### 3.1 Current result

`[VERIFIED]` 22 Oct 2026, iPhone 11, UDID `00008030-001524113E51402E`, iOS 26.5.

Evidence:

- `evidence/iphone11-runtime-probe.txt`
- `evidence/iphone11-runtime-probe.png`

Result: 6 passed, 0 failed. Native time 3.13 s. HTTPS GET `example.com` returned 200 in 3.014 s.

Checks passed:

1. Copy an external JAR into the writable container.
2. Read it as a ZIP.
3. Load a class from it, with reflection.
4. Round-trip Unicode, including `📖`.
5. Start and join a worker thread.
6. HTTPS GET with the real trust store.

Compatibility prerequisites recorded in the same report:

| Class | Result |
|---|---|
| `java.util.logging.Logger` | `ClassNotFoundException` |
| `javax.xml.parsers.DocumentBuilderFactory` | `ClassNotFoundException` |
| `java.util.prefs.Preferences` | `ClassNotFoundException` |
| `java.awt.image.BufferedImage` | `ClassNotFoundException` |
| `sun.security.ec.SunEC` | available |

### 3.2 Open module work

`[IN PROGRESS]` The parent builds a coherent runtime at `openjdk/mobile` commit `c1ed06aaef34c8dccf71e236d1ffa20918a77cfb` (Java 28 dev), with the `ios-tools` `2f0a489...` symbol keeper and the pinned `libffi` archive. `configure` for iOS arm64 Zero succeeded. `gmake static-libs-image java.logging-java java.xml-java` is running.

`[OPEN]` `jdeps` says:

- OkHttp 5.5.0 and Okio 3.18.2 need `java.logging`.
- apk-parser 2.6.10 needs `java.xml`.
- RxJava 1.3.8 needs `jdk.unsupported`.
- kotlinx-coroutines 1.11.0 references `jdk.unsupported` and `java.instrument`.

The current gmake targets do not include `jdk.unsupported` or `java.instrument`. Do not claim RxJava or coroutines work on device until a class probe proves it.

Exit condition for Gate 0 on the new runtime:

1. The original 6/6 still pass on the phone.
2. A class probe proves every module the engine uses.
3. The evidence file is updated with the new JVM version and date.

### 3.3 What Gate 0 does not prove

- It does not prove an extension APK loads.
- It does not prove dex2jar conversion.
- It does not prove OkHttp, Okio, Jsoup, RxJava, injekt or kotlinx.
- It does not prove the reader, library or UI.
- It does not prove App Store acceptance.

---

## 4. Gate 1 — plan to code

The desktop harness exists and passes Gate 1 for one fixture. The iOS product layer is only partly built: storage, policy, the engine client and the JNI call surface exist; there are no screens. This table maps each plan section to its files and marks the gap.

| PLAN section | Expected code or artifact | Status | Gap |
|---|---|---|---|
| 0 Targets | `project.yml`, `AGENTS.md` | `[IMPLEMENTED]` project config; docs this task | Product target settings already correct. No app icon or asset catalog. |
| 1 UI framework | `Youshiki/DesignSystem/YK*`, `Youshiki/Product/AppShell/YKAppShell.swift` | `[PLANNED]` | No kit, no shell. Probe is root. |
| 2 Architecture | `Youshiki/Store/*`, `Youshiki/Engine/*` | `[IMPLEMENTED]` storage, policy, `EngineClient`, `YKEngine` JNI call | No image loader, no download store, no history store, no shell. |
| 3 Feature matrix | `Youshiki/Engine/EngineModels.swift`, `ExtensionStore.swift` | `[PLANNED]` | Store index parsing is implemented (`Store/ExtensionIndex.swift`, `Store/ExtensionStore.swift`); capability detection is not. |
| 4 Core engine | `engine/compat/*`, `engine/src/main/java/app/youshiki/Engine.java`, `scripts/build-engine.sh` | `[IMPLEMENTED]` desktop harness, conversion and `DexRepair`; `[PLANNED]` JNI facade | No `Engine` facade in the jar yet; no device run. |
| 5 Offline and policy | `Youshiki/Policy/YoushikiPolicy.swift`, `Youshiki/Store/JSONFile.swift` | `[IMPLEMENTED]` policy and versioned atomic JSON | No caches, no offline page store, no retry policy in code. |
| 6 Screens | `Youshiki/Product/**` | `[IMPLEMENTED]` shell, Library, Browse, search, detail, reader, Diagnostics | No library add flow, no filters, no downloads, no covers. |
| 7 Graphics | animation constants in kit | `[PLANNED]` | No reader, no animations. |
| 8 Design system | `Youshiki/DesignSystem/YKTokens.swift` | `[IMPLEMENTED]` | Seven `.pen` frames; tokens match the variables; shell, detail and reader match. The `.pen` file is not saved to disk yet. |
| 9 Widgets etc. | none | `[VERIFIED]` absent | Keep absent. |
| 10 Accessibility, privacy | labels, `PrivacyInfo.xcprivacy` | `[PARTIAL]` | Every control has a label; AX5 layout checked and fixed; contrast measured (muted/surface 6.3:1). Missing: privacy manifest, VoiceOver run through the reader, Reduce Motion check. |
| 11 Edge cases | tests and code paths | `[PARTIAL]` | Trust refusal, empty search, no chapters, no pages and load failures have UI or probe evidence. Downloads, offline read and library states are open. |
| 12 Performance | signposts, measurements | `[PARTIAL]` | Device timings: search 1.3 s, details 0.54 s, chapters 0.55 s, pages 0.84 s, image 0.47 s on iPhone 11. No Instruments profile yet. |
| 13 Tests | `tests/StorageCheck.swift`, `scripts/check-storage.sh`, `scripts/compat-run.sh` | `[IMPLEMENTED]` two runnable checks | No Swift Testing suites, no fixtures in the tree. |
| 14 Milestones | evidence per milestone | `[PLANNED]` | M0 is this task. M1 in progress. |
| 15 AGENTS | `AGENTS.md` | `[IMPLEMENTED]` this task | Review after each milestone. |

Gate 1 passes for one fixture on the desktop (see PLAN.md section 13.3). It does not pass for a 1.4 fixture, and nothing has run on the phone yet.

---

## Parity matrix against Mihon 0.21.3 on the phone — 27 Oct 2026

The connected Android phone (`adb`, `app.mihon` 0.21.3) is the reference. Each row names the Mihon screenshot in `evidence/2026-10-27-komikku/` and our own. "Measured" means a device screenshot on the iPhone 11; anything else is open.

| Screen | Mihon reference | Our check | Status |
|---|---|---|---|
| Library grid | `mihon-0213-library-portrait.png` | `library-badges-mihon.png`, `library-play-button.png` | Measured: category TabRow, two badges, play disc, overflow of three items |
| Library settings dialog | `mihon-0213-library-settings.png` | `library-settings-tabs.png`, `library-filter-plain-rows.png` | Measured: Filter/Sort/Display TabRow and plain checkbox rows. Sort and Display pages not yet measured |
| Edit categories | `mihon-0213-categories.png` | `categories-mihon-rows.png` | Measured: handle, name, pencil, trash, floating Add, no hide |
| Browse sources | `mihon-0213-browse.png`, `mihon-0213-browse-portrait.png` | `browse-three-tabs.png`, `browse-latest-restored.png` | Measured: three pages as tabs, Latest and pin per row, Last used / Pinned / Multi |
| Browse extensions | none yet | none | Open: no Mihon capture |
| Source screen | `mihon-0213-source-menu.png` (overflow) | none | Partly: overflow checked, the list itself not measured |
| Global search | none yet | `evidence/2026-10-27-komikku/cloudflare-honest-error.png` | Open: no Mihon capture of the same query |
| Manga detail | none yet | none | Open |
| Reader | none yet | `gallery-grid.png` | Gallery grid measured against the owner's description, not a Mihon capture |
| Updates | `mihon-0213-updates.png` | `updates-screen.png` | Measured: three actions, no header chevron, title-case sections, "• Chapter" second line, theme-ink checks. Open: italic header, no Skipped line |
| History | `mihon-0213-history.png` | `history-screen.png` | Measured: two round bar buttons, title-case sections, one chapter line with the clock time. A constraint crash found in the same pass is fixed |
| More | `mihon-0213-more.png` | `more-mihon-rows.png` | Measured: same rows and order, no gear, no row chevron, icons in the title ink, no Migrate row |
| Settings list | none yet | none | Open |
| Security settings | none yet | `no-hide-security.png` | Partly: no hidden-category row |
| Migration | supported by Browse Migrate | `browse-migrate-tab.png` | Partly: inline page measured, Mihon's own Migrate tab not captured |
| Downloads | none yet | none | Open |
| Statistics, Tracking, Backup, Local source, Extensions store | none yet | before this pass | Open |

Rule for the next pass: capture the Mihon screen first, then ours, then the table row. A row without both screenshots stays open.

## 5. Current gaps

### 5.1 Record, 23 Oct 2026 — superseded

This table is history. It says the app has no product UI, reader, library or engine surface, and
that is no longer true. Read 5.2 for the open items on 27 Oct 2026.

Severity: **S1** blocks the MVP, **S2** blocks a gate or a store-quality claim, **S3** polish or risk.

| # | Severity | Gap | Evidence | Owner | Exit condition |
|---|---|---|---|---|---|
| G1 | S1 | No product UI. The app root is `RuntimeProbeViewController`. | `Youshiki/App.swift` | UI | `YKAppShell` is root; probe moved to Diagnostics; device screenshot. |
| G2 | S1 | No engine op surface in the app jar. `YoushikiEngine.jar` contains only `RuntimeProbe`. | `Java/YoushikiEngine.jar` listing, `engine/probe/RuntimeProbe.java` | Engine | `app.youshiki.Engine` is in the jar and returns `ok:true` JSON on the phone. |
| G3 | S1 | No in-app APK inspection or conversion. Host conversion passes for Komga 1.6.74 (102 classes) and for the Webtoons Gate 1 fixture; apksig verifies both and the store key. | `evidence/gate2-host-conversion.txt`, `engine/compat/` | Engine | Gate 2 passes on device. |
| G4 | S1 | No trust store or extension registry. | No `extensions.json`, no `ExtensionStore` | Engine + UI | Trust, upgrade, signer change and revoke work on device. |
| G5 | S1 | No source compatibility layer. | No vendored `source-api` | Engine | Kavita 1.4.13 loads on desktop and returns a source list; the same 1.4 fixture passes on device. |
| G6 | S1 | No fixtures in the workspace, but the Keiyoushi store gives pinned download URLs and an index the app can parse. Gate 1 used the Webtoons fixture by URL and hash. | `scripts/compat-fixture.sh`, `Store/ExtensionIndex.swift` | Owner + engine | Three unchanged APKs with SHA-256, signer and rights note. At least one is a 1.4 APK. |
| G7 | S1 | No reader. | No `Reader` files | UI | LTR, RTL, vertical, webtoon with saved progress on the phone. |
| G8 | S1 | No library, history or offline store. | No `Store` files | UI | Cold launch in airplane mode shows library, history and downloaded pages. |
| G9 | S2 | The `.pen` exists but the Swift token file and the UIKit shell do not. | `youshiki.pen`, `design/INDEX.md` | UI | `YKTokens` matches the variables; the shell matches the frames. |
| G10 | S2 | Module set is not device-proven for OkHttp, RxJava, coroutines or apk-parser. | Gate 0 class probe + `jdeps` | Parent | Class probe proves every needed class; 6/6 still passes. `java.instrument` is optional until a core-path probe proves otherwise. |
| G11 | S2 | `jdk.unsupported` is not in the current build targets, but RxJava and coroutines reference it. A reference is not proof of a hard need. | `jdeps` | Parent | Parent includes the module classes; a core-path device probe proves the need or the fallback. |
| G12 | S2 | `apk-parser` needs `java.xml` through `ResourceFetcher`. | `jdeps` + class reference | Engine | Use `BinaryXmlParser` only, or add `java.xml` and prove it. |
| G13 | S2 | No tests. | Workspace scan | Engine + UI | Named suites from PLAN section 13 exist and pass. |
| G14 | S2 | No ui-lint run on product UI. | No product UI | UI | `ui-lint` exits 0. |
| G15 | S2 | No app icon or asset catalog. | No `.xcassets` | UI | App icon present at required sizes. |
| G16 | S2 | No privacy manifest. Required-reason APIs are not audited. | No `PrivacyInfo.xcprivacy` | UI | Manifest reviewed; App Privacy answers match. |
| G17 | S2 | No localization catalog. | No `Localizable.xcstrings` | UI | All user strings come from the catalog. |
| G18 | S2 | No accessibility audit on device. | None | UI | VoiceOver, largest text, Reduce Motion pass on Library, Detail and Reader. |
| G19 | S2 | iPad layout not implemented. | None | UI | Adaptive grid, sheets, reader on iPad. |
| G20 | S3 | Probe uses system colors and a system button. | `Youshiki/App.swift` | Parent/UI | Probe moves to Diagnostics with kit controls, or stays diagnostic-only. |
| G21 | S3 | Probe heap is `-Xmx128m`; policy plans 256 MiB. | `Youshiki/RuntimeBridge.m` | Parent | Engine bridge sets the policy value and a device test proves it. |
| G22 | S3 | `YoushikiEngine.jar` name is shared by the probe and the future engine. | `project.yml`, `build-probe.sh` | Parent + engine | One owner, one jar. Keep the probe reachable. |
| G23 | S3 | Contract says ~1 GiB free disk; measured 69 GiB. | Parent report | Docs | This audit and PLAN say 69 GiB. |
| G24 | S3 | App Store acceptance is unresolved. | Apple 2.5.2/4.7 | Owner | A separate decision with a written risk note. |
| G25 | S3 | No export-compliance answer for encryption. | None | Owner | Answer uses the standard HTTPS exemption after review. |
| G26 | S3 | No content-rights note for fixtures. | None | Owner | A rights note per fixture. Public-domain test pages are acceptable for the content server. |
| G27 | S3 | M1 estimate is 8 h, but the source build is open-ended. | Parent report | Parent | Record actual hours and result. |
| G28 | S3 | `PLAN.md` milestone total is 508 h, an estimate, not a schedule. | `PLAN.md` section 14 | Owner | Re-estimate after M3 and M5. |

### 5.2 Open items, 27 Oct 2026

What is closed, with current evidence: a product UI, the shell and tabs, the library with its
categories, the reader with five modes, history, downloads, the engine surface, the extension store
with trust, the tracker rows, the settings surface (24 sections) and the category work.
Closed items with a device check: library swipes and category hide, the Browse swipe, the cover
backfill, the version row and the app name.

| # | Severity | Gap | Evidence now | Exit condition |
|---|---|---|---|---|
| A1 | S1 | Gate 3 is not current. Three unchanged APKs, one at 1.4, one on iPad. | Last records are dated 24 Oct and older | A fresh run with APK hashes and screen captures |
| A2 | S1 | No TestFlight build of the current code. `asc` has no credentials on this Mac. | `build/export/Youshiki.ipa`, `1.0 (5)` | `asc auth login`, then an upload and a TestFlight install |
| A3 | S2 | No iPad device check of the current layout. `TARGETED_DEVICE_FAMILY` is `1,2` and the code adapts. | `project.yml` | One check on an iPad |
| A14 | S2 | A 1.4 extension must finish a catalogue load on the phone. | `ClosureBuilder`, `Engine.pages`, `EngineSupport.factoryName`, `Engine.releaseExtension` | Verified on the iPhone 11 against the mock: search, details, chapters and the page image all load. `evidence/2026-10-27-kavita-1.4-device/` | Recorded on 27 Oct |
| A15 | S2 | A source menu must open without waiting for the engine, and bulk add must ask for categories. | `YKSourceSearchViewController`, `YKLibraryCategorySheet` | Verified on the iPhone 11, `evidence/2026-10-27-bulk-category/` | Recorded on 27 Oct |
| A13 | S3 | The source screen must swipe between Popular and Latest like tabs. | `YKSourceSearchViewController` | Verified on the iPhone 11, `evidence/2026-10-27-source-listing-swipe/` | Recorded on 27 Oct |
| A12 | S3 | Category tabs must swipe, scroll, hide and unhide, and Browse must swipe the same way. | `YKPills`, `YKLibraryViewController` | Verified on the iPhone 11, `evidence/2026-10-27-category-tabs/` | Recorded on 27 Oct |
| A11 | S3 | Gallery mode must be a grid, and a tap must open a fullscreen preview with a progress bar and page swipes. | `YKGalleryPreviewController`, `singleChapter` | Verified on the iPhone 11, `evidence/2026-10-27-gallery-preview/` | Recorded on 27 Oct |
| A4 | S2 | No recorded VoiceOver, Reduce Motion or Dynamic Type pass on Library, Detail and Reader. **Partly measured:** every category-row control is 44 × 44 or larger and carries the category name, and an earlier merge that read "Hide in library" as the row name is fixed. | `evidence/2026-10-27-accessibility-targets/` | A recorded focus-order pass on the phone |
| A5 | S2 | **Closed.** The app ships 47 locale folders with Mihon's Apache-2.0 tables (`Mihon.strings` + `Mihon.stringsdict`). Lookup is by Android id or by English source text, with an English fallback, so a new string with no Mihon counterpart shows English. | `Youshiki/Localization/` (50 source folders, 47 shipped), `build/export/Youshiki.ipa` (136 entries), `YKLocalization.text` | Met |
| A6 | S2 | No XCTest target. `scripts/run-checks.py` runs the standalone checks: **15 pass, 0 fail**; six `tests/*.java` still run from `scripts/compat-*`. | `scripts/run-checks.py`, `evidence/2026-10-27-check-runner/` | Met for the Swift checks |
| A7 | S2 | `libdevice.a` is built for iOS 27.2 and links into an 18.0 target, so every build prints linker warnings. | `xcodebuild` output | A runtime rebuild at the target version |
| A8 | S3 | The `.pen` file has no frame for the category eye, the tab menu or the cover backfill. | `design/INDEX.md` | An owner design session and Cmd+S |
| A9 | S3 | Apple 2.5.2 and 4.7 acceptance and the encryption answer are unresolved. | None | An owner decision with a written risk note |
| A10 | S3 | The category eye and its tab menu are owner-requested extras. Mihon 0.21.2 has no per-category hidden flag. | `Category.kt` at v0.21.2 | Documented divergence, kept by owner request |

---

## 6. Gate per change

Run these in order. Do not skip a failed step.

1. **Design.** If the change alters a screen, the `.pen` file changed first and the owner saved it. If not, stop.
2. **Build.** `xcodegen generate`, then build for the iPhone 11. No Simulator.
3. **Warnings.** Zero warnings in the build log. A warning is a failure.
4. **Tests.** The named suites pass. A new behavior has a new test or a device check.
5. **ui-lint.** Clean on touched app files. An OS-owned surface has a reason marker.
6. **Device.** Install and run on the iPhone 11. Check the changed screen in light and dark mode, largest text, VoiceOver and Reduce Motion.
7. **Offline.** If the change touches data or the reader, check airplane mode.
8. **Docs.** `PLAN.md`, `AUDIT.md` and `AGENTS.md` match the change.
9. **Evidence.** Save the report or screenshot under `evidence/` with a date and the build id.

A change that cannot run step 2 is not done. A change that changes a number in code but not in `YoushikiPolicy` is not done.

---

## 7. Device gates

| Gate | Method | Pass condition |
|---|---|---|
| Gate 0 regression | Run the probe after any runtime, bridge or Xcode change | 6/6, no new failure |
| Install and launch | `devicectl` install, launch with `--console` | App reaches Library first frame, no crash |
| Airplane mode | Disable Wi-Fi and cellular | Library, history, downloaded chapter and cached metadata work |
| Foreground return | Background 5 min, return | No reload flash, reader keeps progress |
| Memory warning | Simulate via Xcode or a large chapter | App drops decoded images and stays alive |
| Import rollback | Import a broken JAR over a working extension | Old version still loads, error shown |
| Signer change | Import a differently signed APK | Rejected, old version still loads |
| Reader modes | Open one chapter in LTR, RTL, vertical, webtoon | Page order, progress and resume correct |
| iPad | Run the same flow on iPad | Grid, sheets and reader fit; rotation keeps the page |
| VoiceOver | Full pass on Library, Detail, Reader | Labels, order, custom actions, no fake page text |
| Largest text | Accessibility XXXL | No truncation of headings or controls; 44 pt targets |
| Reduce Motion | Enable in Settings | Crossfades, no page slide |
| ui-lint | Run the linter | Exit 0 |
| Performance | Signposts and Instruments on iPhone 11 | Targets in PLAN section 12 measured and recorded |

`agent-device` works with UDID `00008030-001524113E51402E` and a fresh state directory. It does not accept the CoreDevice ID. Use the UDID.

---

## 8. Product, legal and store

| Item | State | Risk | Required action |
|---|---|---|---|
| App Store guideline 2.5.2 | Unresolved | Downloaded code and interpreted code restrictions may reject the app | Keep the direct developer build as the MVP target. Write a decision note before any submission. |
| App Store guideline 4.7 | Unresolved | It is not a blanket exemption for plug-ins | Do not cite it as approval. Review with the current text. |
| Extension code trust | Designed | Extensions are not sandboxed | The trust sheet names the risk in plain words. |
| Extension licenses | Not inventoried | Some extensions may carry GPL or other terms | Inventory each fixture's license and notice. |
| OpenJDK license | Known | GPLv2 with Classpath Exception | Ship the notices and source offer required by the license. Review before distribution. |
| dex2jar, apksig, apk-parser, OkHttp, Okio, Jsoup, RxJava, kotlinx | Apache-2.0 or MIT | Notice file required | Generate one notices file from the pinned jars. |
| Content rights | Not confirmed | The app must not ship or endorse content | Owner confirms rights per fixture. The app ships no content. |
| Privacy labels | Not written | A wrong answer is a review failure | "Data Not Collected" only while no upload exists. |
| Privacy manifest | Missing | Required-reason API rejection | Audit APIs and add `PrivacyInfo.xcprivacy`. |
| Name availability | Unverified | The store name may be taken | Check before submission. Do not claim the name. |
| Export compliance | Unverified | Encryption question | Use the standard HTTPS exemption after review. |
| Age rating | Unverified | Adult sources exist | Answer the questionnaire from the content filter behavior. |
| Third-party SDK | None | No SDK privacy manifest needed | Keep it that way. |

---

## 9. Schedule and scope

| Milestone | Estimate | Actual | Note |
|---|---:|---:|---|
| M0 docs | 6 h | not recorded | This task |
| M1 runtime/modules | 8 h | in progress | Source build is open-ended; re-estimate after the first device run |
| M2 engine skeleton | 24 h | 0 | Not started |
| M3 compatibility + first fixture | 48 h | 0 | Depends on M1 and a fixture |
| M4 inspection/signature | 24 h | 0 | Can run beside M3 after M2 |
| M5 conversion | 40 h | 0 | Device timing unknown |
| M6 trust/install | 32 h | 0 | Needs M4 and M5 |
| M7 UI shell | 32 h | 0 | Blocked on design tokens for final visuals, not on structure |
| M8 stores | 28 h | 0 | Can start after M7 |
| M9 browse | 32 h | 0 | Needs M3 |
| M10 detail | 28 h | 0 | Needs M8, M9 |
| M11 paged reader | 40 h | 0 | Needs M10 |
| M12 webtoon/offline | 36 h | 0 | Needs M11 |
| M13 import UI | 24 h | 0 | Needs M6, M7 |
| M14 source preferences | 24 h | 0 | Needed by the archived Kavita/Komga fixtures and by many 1.4 sources |
| M15 history/settings | 20 h | 0 | Needs M8 |
| M16 iPad/a11y | 24 h | 0 | Needs M12 |
| M17 three-fixture gate | 32 h | 0 | Needs all |

Total estimate: 508 h to the MVP gate M17. A post-MVP Suwayomi adapter is a separate 24 h slice (M18) and is not counted. This is not a delivery date. It is a sum of engineering estimates.

Scope control:

- Do not add tracking, cloud, widgets, watch, AI, OCR or a source repository to recover schedule.
- Do not replace the engine with a server to recover schedule. That fails the contract.
- Do not convert on a desktop and call it on-device import. Gate 2 requires on-device conversion.
- If the fixture supply fails, the MVP gate fails. Report it; do not substitute a synthetic source and call it done.

---

## 10. Reviewer prompt

Run this in a separate session. Do not edit code during the review.

```
You are the reviewer for Youshiki. Read PLAN.md, AUDIT.md, AGENTS.md and
local://youshiki-contract.md. Do not trust the documents; check the workspace.

1. List every file under Youshiki/, engine/, scripts/, fixtures/ and evidence/.
2. For each PLAN.md section 0-15, state IMPLEMENTED, PARTIAL or ABSENT, with a file path.
3. Run `node scripts/ui-lint.mjs Youshiki` from the ios-house-ui skill folder. Report the exit code.
4. Build for the iPhone 11 UDID 00008030-001524113E51402E. Report warnings and errors.
5. Run the named tests. Report pass/fail counts.
6. Read evidence/iphone11-runtime-probe.txt. Confirm 6/6 and the date.
7. Check the four class-availability results. Check that no plan text claims a module works
   without a device class probe.
8. Check the App Store and privacy claims. Flag any approval claim.
9. Check dummy data, banned app chrome, resource limits outside YoushikiPolicy, shared geometry outside the YK kit, and TLS bypasses.
10. Check that the extension ABI is the pinned 1.6 source-api with the pinned 1.4 fetch* path,
    not the local 1.5 source-api and not a speculative bridge shim.
11. Check that no class loads before explicit trust.
12. Check that conversion is dex2jar bytecode translation, not decompile and recompile.
13. Report the three highest risks with evidence paths.
14. Do not fix anything. Write the report to evidence/review-<date>.md.

Fail the review if the MVP is called done, if a gate is claimed without device evidence,
or if a security control is relaxed.
```

Reviewer fail conditions:

- MVP claimed without Gate 3.
- A signer or downgrade check missing.
- A class load before trust.
- A TLS bypass.
- A system component from the ban list.
- A dummy row in a device build.
- A resource limit outside `YoushikiPolicy`, or a duplicate shared layout value outside the approved `YK*` components.
- An unmeasured performance number presented as measured.
- A `.pen` file changed outside Pencil MCP, or an owner frame lost during a design change.

## 14 Dec 2026 — app icons and TestFlight build 9

- `[IMPLEMENTED]` Selectable app icon: row `appearance.appIcon`, `YKAppIcon`, `YKAppIconSheet`; eight alternates in `project.yml` `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`. `ui-lint` clean; Debug build succeeds with no new warning.
- `[UNVERIFIED]` The icon switch on the iPhone 11: the phone was `unavailable`. Derailment: AGENTS.md §4.1.14 asks for a `.pen` frame first; none was added.
- `[VERIFIED]` Build `1.0 (9)` `VALID`, `IN_BETA_TESTING`. `scripts/tf-export.sh` replaces the lost `/tmp/tf8-export.sh`. Not an App Store approval.


## 14 Dec 2026 — TestFlight build 10

- `[VERIFIED]` Build `1.0 (10)` `VALID`, `IN_BETA_TESTING`, id `1b02c631-3e11-4e53-b102-ac8b9c42cd0b`. Same process and `scripts/tf-export.sh` as build 9. Not an App Store approval.
- `[UNVERIFIED]` The UI fix pass, the reader tall-page fix and the next-chapter fix are host-verified only; no device install of build 10 was run by the upload worker.


## 14 Dec 2026 — TestFlight build 11

- `[VERIFIED]` Build `1.0 (11)` `VALID`, `IN_BETA_TESTING`, id `28b624c5-3085-49b0-8c89-27e4d8c540dc`. Same process and `scripts/tf-export.sh` as build 10. Not an App Store approval.
- `[UNVERIFIED]` The Gallery preview fix is in the build; the upload worker ran no device install. See `evidence/2026-12-14-gallery-fix/`.

Evidence: `evidence/2026-12-14-testflight-build-11/`.
