# AGENTS.md — Youshiki

Read this file, `PLAN.md`, `AUDIT.md` and `local://youshiki-contract.md` before you edit anything.

This file holds durable rules. It does not hold status. Status lives in `PLAN.md` and `AUDIT.md`.

---

## Current owner scope

The owner now requests full parity with the connected Android Mihon Stable v0.21.2.
The current section in PLAN.md defines P01–P138 and replaces the older MVP exclusions.
The 26 Oct section defines T01–T20 for the Tachimanga clone, MMKV, per-manga reader settings and iPhone Duo.
Tracking, backup restore, local sources, background downloads and extension stores are now requested features.
Use `/tmp/mihon-0.21.2` as the read-only behavior reference. The older checkout is 0.19.7.
Use `local://youshiki-parity-contract.md` for shared types, service APIs and file ownership.
Use `design/INDEX.md` for the new parity frames and corrected namespaced Mihon colors.
The parent owns the plan, App.swift, project.yml, policy, integration and all device checks.
Workers skip builds, tests, linters, formatters and device actions during implementation.
Each worker owns only its assigned paths. It reports unmet criteria without calling the slice complete.
The iOS house rules still apply. Document an iOS platform limit instead of faking the Android behavior.
No owner data reset, new dependency, runtime replacement, signing change or new app backend is authorized.

### Local ios-harness

- The owner supplied `/Users/farees/Downloads/ios-harness`. The documented `omp install` link is enabled.
- Use its `ios-house-ui`, `ios-lld-plan`, `pen-design-loop` and `ios-device-loop` rules.
- Keep the existing `YK*` kit. It is the app's HouseUI implementation, not a second framework.
- Use `YKAppContext` from `AppDelegate`. Pass it through the shell to screens.
- Use `YKViewController` and `primaryScrollView` for top-bar layout and scroll tracking.
- Use `YKSheet`, custom rows, pills, toggles and buttons for app chrome.
- UIKit layout primitives are allowed. OS-owned keyboard, share, file, photo, authentication and permission surfaces stay native.
- Do not copy private harness files into the app, its bundle or this repository.
- Run `node /Users/farees/Downloads/ios-harness/skills/ios-house-ui/scripts/ui-lint.mjs Youshiki` before the device build.

## 1. What this app is

Youshiki is a manga reader for iPhone and iPad. It installs an unchanged Tachiyomi extension APK that the user supplies. It converts the APK DEX bytecode to JVM classes on the device and runs it in an embedded OpenJDK Mobile Zero VM. A UIKit app talks to the VM through JNI.

The app ships no manga, no source index and no extension repository.

The MVP is not done. Do not call it done.

---

## 2. Fixed decisions

| Item | Value |
|---|---|
| Platforms | iPhone and iPad, iOS 18.0+ |
| UI | UIKit, programmatic, no storyboards, custom chrome |
| Language | Swift 6, strict concurrency, zero warnings |
| Bundle id | `app.farees.youshiki` |
| Team | `JVVUN7BSSF` |
| Device gate | iPhone 11, UDID `00008030-001524113E51402E` |
| Project | XcodeGen from `project.yml` |
| Engine | OpenJDK Mobile Zero, static library, JNI |
| Extension ABI | Mihon `v0.21.2` 1.6 `source-api`, with the pinned 1.4 `fetch*` path |
| Conversion | dex2jar 2.4.38, DEX to JVM classes, on device |
| Storage | Atomic versioned JSON, Foundation Codable |
| Version control | git, local only. The owner asked for `git init` and a first commit `init: MVP` on 30 Oct 2026. No push, no remote. |

Do not change a fixed decision without the owner's written yes.

---

## 3. File ownership

| Path | Owner | Rule |
|---|---|---|
| `PLAN.md`, `AUDIT.md`, `AGENTS.md` | Plan owner | Update when a decision or gate changes. |
| `Youshiki/RuntimeBridge.*`, `Youshiki/App.swift` (probe parts) | Parent | Do not edit until the parent hands off. |
| `engine/probe/*`, `scripts/build-probe.sh`, `Java/ProbePayload.jar` | Parent | Diagnostic only. Do not edit. |
| `Vendor/*`, `Runtime/*` | Parent | Runtime artifacts. Do not replace without a device proof. |
| `Youshiki/Product/*`, `Youshiki/DesignSystem/*`, `Youshiki/Store/*` | UI owner | One owner per file. |
| `engine/src/*`, `engine/compat/*`, `scripts/build-engine.sh` | Engine owner | One owner per file. |
| `fixtures/*` | Test owner | Record SHA-256, signer, source and license. |
| `evidence/*` | Whoever ran the gate | Append only. Never edit an old result. |
| `youshiki.pen` (repo root) | Owner and parent design session | Use Pencil MCP only. Preserve owner frames. Ask the owner to save with Cmd+S. Frame ids: `design/INDEX.md`. |

Do not touch `../SekaiManga` or `../nusic/design/nusic.pen`.

---

## 4. Hard rules

### 4.1 UI

1. Use the HouseUI kit, renamed `YK*`. Do not reimplement a kit component.
2. No `UITabBarController`, `UITab`, `hidesBottomBarWhenPushed`, visible navigation bar, `UIBarButtonItem`, Liquid Glass, `UISheetPresentationController`, `UISwitch`, `UIMenu`, context menu, `UIAlertController`, `UISearchController`, `UIRefreshControl` or `UISegmentedControl`.
3. OS surfaces stay system: keyboard, document picker, share sheet, permission prompts. Mark each with `// ui-lint:allow <rule> <reason>` when flagged.
4. Root screens: large leading title, one trailing action. Pushed screens: back button and title. Swipe-back works.
5. Bottom bar shows on a tab root only. It slides out on push and follows the interactive pop. Re-tap pops to the tab root.
6. Sheets touch the left, right and bottom edges. Only top corners are round. Grabber 8 pt from the top, 5 pt high, then 20 pt to content. 12 pt bottom padding. Height fits content up to 90%, or full height.
7. No overscroll and no scroll indicators. Call `disableOverscroll()`. No pull-to-refresh. Reload on appear, on foreground and after a write.
8. Toggle is 51 × 31 pt. Filters are pills. A selected state is a soft tint, not a solid block.
9. 44 × 44 pt hit targets. `accessibilityLabel` on every icon-only control. Dynamic Type, VoiceOver, dark mode and Reduce Motion on every screen.
10. Real data only. No dummy rows, invented values or fake times in a device build. Demo data only behind a DEBUG launch argument.
11. A selection change updates only the views that changed. It never reloads the screen or the screen behind a sheet.
12. Interactive transitions follow the finger. An image grows inside its container.
13. Fix a shared component, then search for every other site of the same pattern.
14. Design first. Change the `.pen` file, then the code. Ask the owner to save with Cmd+S.

### 4.2 Engine

15. Keep the original extension APK unchanged. Existing verified DEX compatibility repairs remain part of conversion. Do not decompile to Java or replace a source.
16. Trust is explicit package plus signer SHA-256. No class loads before trust. A class loader is not a sandbox. Say "trusted code".
17. Keep TLS validation. No trust-all manager, no hostname bypass, no HTTP fallback.
18. One JVM per process. One class loader per extension version. Delegate-last lookup: platform, extension JAR, engine parent.
19. The owner explicitly requested Keiyoushi and extension-store parity. Show the store signer and require trust before new extension code loads.
20. The extension ABI is pinned Mihon `v0.21.2` 1.6 `source-api` with the pinned 1.4 `fetch*` path. Do not use the local 1.5 `source-api` as the runtime API.
21. Do not add a speculative bridge shim. A compatibility method exists only when `javap` on a fixture and the pinned source show the exact call path.
22. Keep every protected `*Request` and `*Parse` method. A 1.4 extension overrides those.
23. Compile the engine with Kotlin 2.4.10, JVM target 17, `-jvm-default=enable`.
24. Convert every `classes*.dex`. Write class files to a directory first. Do not call `Dex2jar.to()` with a JAR path on device; `jdk.zipfs` is absent.
25. Repack with `java.util.zip.ZipOutputStream`. Do not copy the APK signature files into the converted JAR.
26. Keep the original APK. Read assets from it. The JAR holds classes only.
27. A signer change is rejected. A downgrade is rejected. A failed publish keeps the old version.
28. Images never cross JNI. The engine fetches image bytes with the extension's OkHttp client and returns a file path, content type, size and SHA-256. Native `URLSession` is only a fallback after a measured JVM TLS failure and the owner's yes.
29. No JNI call on the main thread.
30. All Java exceptions are caught at `dispatch`. No `Throwable` crosses JNI.

### 4.3 Modules and dependencies

31. `java.base` is the baseline. Every added module needs a class-probe proof on the phone.
32. Never add `java.desktop`. No AWT, Swing or `java.util.prefs`.
33. `java.logging` and `java.xml` are pending device proof. `jdk.unsupported` is a `jdeps` reference; prove the need. `java.instrument` is optional until a core-path probe proves otherwise.
34. `jdeps` output is a lead, not proof. A class probe on device is proof.
35. The approved jar list is in `PLAN.md`. Do not add a dependency without the owner's yes.
36. Run `scripts/check-engine-modules.sh` before you ship an engine jar. It fails on an unapproved module.

### 4.4 Data and trust

37. No dummy content, no fake source output, no invented pages.
38. Do not preload a library, history, extension or source.
39. No analytics, telemetry, Youshiki account or AI. Requested external tracking accounts use secure credentials and real provider APIs.
40. Do not log cookies, authorization headers, full query URLs or manga titles.
41. Do not wipe user data automatically. A corrupt file uses `.bak`; a reset needs confirmation.
42. Library limit 5,000. History limit 10,000. Measure before any database migration.
43. No App Store approval claim. Distribution is a separate decision.
44. The privacy answer and App Review notes must match the code.

### 4.5 Content

45. The app ships no content. The user must have the right to access it.
46. Do not bypass a paywall, login or technical protection measure.
47. A Cloudflare challenge offers the resolve path. The alert explains the check, "Open page" shows the system WebView at that page, and the cookie the check sets goes into the engine's jar before the request retries. No script injection, no solver and no forged header.
48. If a source needs a missing class, name the class and fail. Do not fake success.
49. The reader has no page text. Announce "Page n of m" only. Do not claim OCR or a transcript.

---

## 5. Extension compatibility

Target, in order:

1. **1.4** — required gate. Archived APKs are evidence. Kavita 1.4.13 bytecode overrides `fetchMangaDetails`, `fetchPageList`, `fetchPopularManga`, `fetchSearchManga`, `fetchLatestUpdates` and the `*Parse` methods.
2. **1.6** — pinned current API. May prove the engine path. Does not replace the 1.4 gate.
3. **1.5** — experimental. Reject by default. Add it only after a 1.5 fixture passes the full flow.

Bridge rules:

- The 1.6 `CatalogueSource` default calls `fetchPopularManga`/`fetchSearchManga`/`fetchLatestUpdates`. The 1.6 `HttpSource` `fetch*` methods call the protected `*Request`/`*Parse` methods.
- That is the whole 1.4 compatibility path. Do not add a `Source.getMangaDetails` shim, a method rewrite or a bytecode patch.
- Suwayomi's bridge code is a reference, not an authority. Use it only with `javap` proof on a fixture.

The engine also supplies the provided classes that extensions do not bundle: OkHttp, Okio, Jsoup, RxJava 1, kotlinx-coroutines, kotlinx-serialization, injekt, Kotlin stdlib and Android stubs.

HTTP compression must reflect runtime support. Installed extensions can request Brotli, gzip and native Zstandard through `okhttp3.CompressionInterceptor`.
The engine's compatibility replacement keeps that ABI and removes an algorithm from negotiation when its library cannot load.
Never advertise unsupported native Zstandard on iOS. Keep caller headers, TLS validation and cookies unchanged.
After an HTTP codec change, run `ENGINE_JAR=Java/YoushikiEngine.jar scripts/check-http-compression.sh` and check repeated searches on the phone.


---

## 6. Commands

Run from `/Users/farees/dev/indie/youshiki`.

### 6.1 Project and device

```sh
xcodegen generate

xcodebuild -project Youshiki.xcodeproj -scheme Youshiki -configuration Debug \
  -destination 'id=00008030-001524113E51402E' \
  -derivedDataPath build/dd -allowProvisioningUpdates build

xcrun devicectl device install app \
  --device 00008030-001524113E51402E \
  build/dd/Build/Products/Debug-iphoneos/Youshiki.app

xcrun devicectl device process launch --console \
  --device 00008030-001524113E51402E app.farees.youshiki
```

- Use the UDID. `agent-device` does not accept the CoreDevice ID.
- Do not use the Simulator for a gate.
- `devicectl` may need the phone unlocked.

### 6.2 Checks

```sh
node /Users/farees/.omp/plugins/node_modules/ios-harness/skills/ios-house-ui/scripts/ui-lint.mjs Youshiki

xcodebuild test -project Youshiki.xcodeproj -scheme Youshiki \
  -destination 'id=00008030-001524113E51402E'
```

- `ui-lint` exit 0 is required.
- The test target exists only after M7/M8. Until then, a change needs a device check.
- Zero warnings. A warning is a failure.

### 6.3 Engine

```sh
./scripts/compat-build-engine.sh Java/YoushikiEngine.jar   # engine jar for the app
./scripts/compat-check-modules.sh Java/YoushikiEngine.jar # module gate
./scripts/compat-run.sh                                    # desktop Gate 1 harness
```

- The engine jar is Java only. It needs no `kotlinc`.
- `compat-build-engine.sh` writes the jar the app bundles as `Java/YoushikiEngine.jar`. The app also bundles `Java/ProbeEngine.jar`, which holds `RuntimeProbe`; the VM classpath lists both.
- `compat-check-modules.sh` fails on a reference outside the runtime modules (no `java.desktop`, `java.sql`, `java.net.http`).
- `compat-run.sh` runs the desktop harness for one pinned APK.

### 6.4 Probe, runtime and device

```sh
./scripts/build-probe.sh          # Java/ProbeEngine.jar and Java/ProbePayload.jar
./scripts/build-runtime.sh        # device libdevice.a, module image, Vendor, Runtime
./scripts/check-storage.sh        # storage and policy check on the Mac
./scripts/install-device.sh probe # build, sign, install, run, fetch the report
```

- `build-runtime.sh` overwrites `Vendor/OpenJDK.xcframework` and `Runtime/lib`. It also patches the JDK source in `build/openjdk-mobile` for iOS (W^X hooks) and generates the native keeper. Never edit those generated files by hand.
- `install-device.sh` needs the iPhone 11 connected. Modes: `probe`, `store`, `plain`.

---

## 7. Gates

Run the gate for every change:

1. The `.pen` file changed first, for a UI change.
2. Build for the iPhone 11.
3. Zero warnings.
4. Named tests pass.
5. ui-lint clean.
6. The changed screen runs on the phone.
7. Airplane mode, if data or the reader changed.
8. `PLAN.md`, `AUDIT.md` and this file still match.
9. Evidence saved under `evidence/` with a date and build id.

Do not mark a gate passed without device evidence. Do not present a target as a measurement.

Full gates:

- **Gate 0:** 6/6 runtime probe on the phone. Re-run after a runtime, bridge or Xcode change.
- **Gate 1:** one unchanged APK completes search → details → chapters → pages → image on the desktop JVM. Save JSON and image hash.
- **Gate 2:** the same APK SHA-256 imports, converts every DEX, loads only after trust, rejects downgrade and signer change, and rolls back on failure.
- **Gate 3:** three unchanged APKs complete the full flow on the phone; at least one is 1.4; one also runs on iPad.

No gate passes on a Simulator run or a code reading.

---

## 8. Fixtures

- Openly distributed unchanged APK revisions are valid. Record the URL, license, SHA-256 and signer.
- A local test content server with public-domain pages is valid source content. It is not an engine backend. The extension still runs on the device.
- At least one fixture must be a 1.4 APK.
- A current 1.6 fixture may prove the engine path. It does not replace the 1.4 fixture.
- The archived 1.4 APKs (Kavita, Komga, Lanraragi, Tachidesk) are reachable. Kavita and Komga can run against a local test server. All need source settings.
- Do not commit a fixture without a rights note.
- Do not bundle a fixture in the app.

---

## 9. Numbers and measurement

- Resource limits and timeouts live in `YoushikiPolicy`. Keep the hardware calibration settings.
- Shared layout values live in `YKSpace` and the existing `YK*` components. `YKStyle` owns font scaling.
- Use the approved `.pen` metrics. Do not add a policy setting for each fixed layout value.
- A target is labelled TARGET. A measurement has a date, a device and an evidence path.
- Do not copy a target into a result field.
- Time estimates are in hours. Progress is "step N of M".

---

## 10. Docs

- `PLAN.md` is the design source of truth.
- `AUDIT.md` is the derailment check.
- `AGENTS.md` is this file.
- Use `[VERIFIED]`, `[IMPLEMENTED]`, `[PLANNED]`, `[BLOCKED]`, `[UNVERIFIED]`.
- A code change that changes a decision must update the docs in the same change.
- Do not create another design document. Extend these three.

---

## 11. Stop and ask

Ask the owner before you:

- Add a dependency or a jar.
- Add a module to the runtime.
- Change the extension ABI or add a bridge.
- Touch a parent-owned file.
- Preload a repository, index or fixture into the app.
- Change the signing team or bundle id.
- Submit to App Store or claim approval.
- Delete user data or add an automatic reset.
- Download more than about 100 MiB.
- Use the unrelated `nusic.pen` file.

Do not ask for information that the workspace, the docs or a tool can answer.

---

## 12. Current parent-owned state

As of 2026-10-24:

- The source-built JVM passes 10 runtime checks on the iPhone 11.
- Weeb Central and NHentai.to search pass. One Piece survives a cold launch in Library.
- The current parity plan contains P01–P138. It is not complete.
- The new parity design section contains 50 frames plus the source accessibility frame `VptVA` and the value-row frame `f5RvXP`. A design does not prove behavior. The owner still needs Cmd+S.
- Preserve the codec repair, signer-first import, original APKs and relative registry paths.
- The signed device check uses iOS 26.2 to match the existing JVM archive. iOS 18 support remains unproved.
- The real backup merge preserves both prior favorites. Final data has 24 favorites, 427 metadata records and 14,605 chapters.
- The reading store keeps 1,804 history records and 14,586 progress records. Temporary reader changes are removed.
- All 529 complete CBZ files and manifests exist on the iPhone. Exact paths, bytes and chapter IDs match.
- Five incomplete Android folders remain separate. Never label them complete or delete them as stale.
- All five reader modes, RTL tap movement, page centering, seek controls and double-tap zoom pass on actual pages.
- The reader host check passes 125 checks. Strict device build and UIKit lint pass.
- Developer trust returned on 24 Oct. Signed installs keep the owner data.
- The iPhone 11 disconnected during the 24 Oct run. The host lists another iPhone; reconnect the gate device before more checks.
- Two owner-data restorations need the iPhone 11: re-pin Weeb Central, and delete the source preference file the capability check created.
- The compact catalogue titles, the global-search tap overlay, the source-filter bar state, the accessibility grid and list heights, the input heights, the shared value rows and the shared toggle size are fixed and re-checked on the phone.
- The native 529 rescan, the cold offline reader on the current build, VoiceOver, Reduce Motion, hardware pinch and private tracking accounts remain open.
- The Incognito surface reads Off. Its file readback is open after the disconnect.
- Android disconnected before the incomplete queue comparison. Reconnect it for that check.

As of 2026-10-26 (Tachimanga clone, T01–T20):

- MMKV 2.4.3 is the preference backend. The typed copy from UserDefaults kept all 25 `yk.*` keys and the owner library.
- The final build passes with zero compiler warnings and `ui-lint: clean`, and it is installed on the iPhone 11.
- Cold launch: first frame 0.46–0.60 s; library content 2.16–2.31 s. Tachimanga window-to-content is 2.30 s on the same phone.
- Per-manga reader settings, reader extras, tab visibility/order/labels, Default tab, Customize tabs Reset and Help are in the build. The screen-parity pass removed the classic-start toggle; the detail always shows the full-width Start/Continue reading action.
- The reader check restored `reading.json` byte for byte after it opened One Piece chapter 1100.
- 27 Oct: library categories hide and unhide (Mihon `FLAG_HIDDEN`), the implicit tab is named `Default`, and `Show number of items` adds a count bubble to each tab. The category tab row vanished after a top-bar swap (library search, selection, Browse tab) because the new bar's height was not re-applied to the safe area; `installTopBar` now re-applies it. Verified: after a search open and close the tabs stay, and a slow pan moves gallery → hanga. `evidence/2026-10-27-categories/`.
- 28 Oct: the 27 Oct note is wrong about `FLAG_HIDDEN`. Mihon 0.21.3 has no per-category hide. Edit categories is a handle, a name, a pencil and a trash can. The Display tab has only Show category tabs and Show number of items. The app removed the hidden set and the eye. A swipe on the library page or the Browse page moves the tab. The title and every tab carry their count chip. `evidence/2026-10-28-category-tabs-mihon-match/`.
- 27 Oct: reader menus hang from their buttons and the page long-press menu opens at the finger. Gallery mode joins chapters in one strip (take. 25 page 40 → take. 26 page 1). `YKReaderDownloadPolicy` holds the download-ahead and delete-slot rules; `ReaderBehaviorCheck` has 134 checks. `evidence/2026-10-27-reader-menus/`.
- 27 Oct: the chapter list default is By chapter number, descending: the latest chapter is at the top (Mushoku Tensei opens at Chapter 123 → 122). A stored per-title sort still wins. `evidence/2026-10-27-chapter-sort/`.
- 27 Oct: the download queue works end to end. DEAD Tube queued 47 chapters from chapter 63; Recently Downloaded went 529 → 566; Resume and `Resume all` restore the queue after a foreground pause; the row menu retries or cancels a job; the three stale failed records are gone. Tokyo Ghoul:re needs no download: all 181 chapters are downloaded already. `evidence/2026-10-26-engine-repair/final-checks-27oct.txt`.
- Missing by rule or limit: Sync and Premium (no backend), iCloud Drive backup (entitlement), a Duo pose check (no simulator JVM) and a continuous horizontal reader mode (Tachimanga only; Mihon's modes are covered). Screen times are measured in-app: tab roots 33–77 ms, Browse source data 359 ms, detail 564 ms, reader 515 ms (`evidence/2026-10-26-engine-repair/screen-timings.md`). An Instruments `App Launch` trace fails on this host: two runs produced no bundle and the tool hung for 300 s; the in-app launch numbers stay valid (`evidence/2026-10-27-reader-menus/launch-attempt.txt`).
- Evidence: `evidence/2026-10-26-tachimanga-parity/`.

As of 2026-10-28 (MangaDex 1.6 engine repair):

- MangaDex 1.6.0 completes catalogue, details, chapters and a page on the iPhone 11.
- `android.widget.EditText` now extends `TextView`, and the engine owns a working
  `android.widget.TextView`. The android stubs threw `Stub!` and broke every source preference dialog.
- A source row in the extension detail sheet opens the source browse screen.
- `./scripts/check-widget-stubs.sh` holds both repairs.
- Gate 3 has three APKs on the phone: Weeb Central 1.6, Kavita 1.4.13, MangaDex 1.6.0. The iPad run is open.
- Evidence: `evidence/2026-10-28-mangadex-source/`.

As of 2026-10-29 (user pass: Feed, categories, RTL, speed):

- The Feed matches the Komikku Android reference. Its rows are the feed's **sources**, not saved searches: each section shows the source name, its language and the source's latest catalogue. The add sheet is the Komikku dialog: a search field, a circle row per source, and more than one source per pick. The old saved-search rows migrate to their sources on the first load.
- The manga's **Edit Category** uses radios: one category per manga. **Add manga to...** keeps the tri-state checkbox rows.
- A reading-mode card applies on the first pick and closes. No Cancel button stays.
- The Browse sources paint from the saved listing in `sources.json`, and the engine listing is read once per session. A tab switch or a foreground return is instant. An extension install or removal clears that cache.
- RTL reader: at the last page a left swipe opens the **next** chapter in the reading order, not the previous one.
- A chapter row shows a 30 pt progress ring during a download, and the download queue sheet sorts by start time or size.
- Zero warnings, `ui-lint: clean`, 26 host checks pass. Evidence: `evidence/2026-10-29-user-pass/`.

As of 2026-10-29 (user report 2: detail, WebView, sources, menu, gallery):

- The manga detail opens in under half a second from the library. It reads the source base URL from `sources.json`, and it asks for the listing the session already prepared instead of re-enumerating 31 extensions on every open.
- The WebView action sits on the first frame, because the saved listing holds the source base URL.
- A menu card starts at its anchor's leading edge. A trailing button (download, sort) now opens its card on the right side.
- The gallery grid keeps its slots when a page size arrives late, and it decodes tiles at 2.5× the screen width. The grid no longer re-packs mid-scroll and the scroll no longer drops frames.
- Extension icons are saved under `extension-icons/`, so the source rows keep their icons on a low network.
- The queued download failure from the 29 Oct pass is closed; see the 30 Oct section.

As of 2026-10-30 (download path encoding):

- `java.nio.file` on the iOS runtime encodes paths as US-ASCII: `sun.jnu.encoding` reads UTF-8, but `jdk.internal.util.StaticProperty` captures the platform value before the VM runs and `System.setProperty` cannot change it. `-Dsun.jnu.encoding` is ignored. A folder such as `Sweetie Fox – Chel` fails with `InvalidPathException`.
- `java.io.File` would write a wrong name instead of failing, so the engine must never receive a non-ASCII user path.
- Download folders now follow `Disallow non-ASCII filenames` for the source and manga name too, and that setting defaults to ON. The non-ASCII scalars become hex, as Mihon does. The chapter name already used the rule.
- The queued Kiutaku job then downloaded 20 of 20 pages, and every one of the 584 jobs is complete. Evidence: `evidence/2026-10-30-download-encoding/`.

As of 2026-10-30 (library first frame):

- The library painted nothing for about 5 s at launch because one `load` awaited four checks: the 9 MB `reading.json` decode, 584 manifest verifications, the job list and the entry list. Titles and covers now paint from the entry list alone, at 0.5 s, and the counts arrive behind that frame.
- `downloadedChapterIDs` reads the reconciled job rows instead of re-verifying 584 manifests on every library load. An empty queue still scans the disk, which is how a restored data folder finds its downloads.
- 11 of 12 covers show by 1.7 s. The twelfth title has no cover from its source.
- Evidence: `evidence/2026-10-30-library-first-frame/`.

As of 2026-10-26 (engine repair):

- The engine jar is rebuilt with `DexRepair`'s super-constructor rewrite, the provided libraries kept whole (`kotlin/`, `kotlinx/`, `okio/`, `org/jsoup/`, `rx/`, `injekt/`) and the Android platform stubs from the closure (`android/`, so Application, Context, SharedPreferences, Uri, LruCache and TextView resolve for extensions). It has 17,170 classes and final SHA-256 `9fdf719e04c39cbd9565f87e5693e36fc2337a4ef56aed39455bbae72b193f28`. The rewrite covers `Object.<init>` and a grandparent `<init>` (Mitaku 1.6.4), zero-argument calls only.
- The reconnect migration (`YKSourceReconnect` plus the launch hook) ran on the iPhone 11: library 112 stub rows across 7 source ids → 43 across 2; Mitaku 117 and OSOSEDKI 140 reading keys moved; 16 of 19 download manifests moved. After the extension batch (30 packages, Cursed NHentai 1.4.62 included) the next launch moved all 43 library rows and 16 of the 17 reading stub sources; 4 SilentQuill mangas stay a missing source. `YKDownloadReconcile` rebuilt 529 complete download jobs from the manifests; Recently Downloaded lists the groups with covers.
- MangaDex 1.6.0 now installs through the engine and searches on the iPhone 11 (20 + 20 results, 1,329 ms / 186 ms) and completes the host flow search → details → chapters → pages → image. The old MangaDex block is closed.
- The local APK trust sheet waits for the document picker to leave the screen; `YKSheetController.present` defers behind a dismissing controller. Device-verified: the tall sheet's Update button accepted the tap, and MangaDex is Trusted 1.6.0. `Install from file` is in the Extensions overflow. Updates Refresh runs and the header uses `now` / `1 second ago`.
- `agent-device` accepts the CoreDevice UDID `00008030-001524113E51402E`; snapshots time out on the extension list, so use screenshots and point taps (414 × 896 pt).
- `compat-run.sh` compiles the full engine source set. Host work directories go under `evidence/`, not `/tmp`: the host cleared `/tmp` once this session, including the read-only `/tmp/mihon-0.21.2` reference.
- Evidence: `evidence/2026-10-26-engine-repair/`.
- 30 Oct: the fullscreen gallery preview follows the Photos viewer rules. A page swipe never lifts the page: the dismiss drag starts only on the dominant axis, right on the first page, left on the last page, or down from any page. A page pinches and double-taps to zoom and pans while zoomed; the pager is off while a page is zoomed. `ReaderBehaviorCheck` has 165 checks. Device-verified on the iPhone 11 with Frieren chapter 1: a turned page renders, zoom in and out, left at page 39 and right at page 1 close the preview, down closes, and a tap toggles the bar.
- 30 Oct: MangaDex covers were blank. `Engine.cover` called `HttpSource.getImage` with an empty `Page.url`, and MangaDex 1.6 reads its at-home tuple from that field, so `imageRequest` threw before any request. Covers now fetch their absolute URL directly with the extension's client and headers (`fetchCover`); pages keep the old path. Device-verified: the Tokon Shimai tile and detail, the MangaDex Popular feed and an uncached Weeb Central feed all show covers. `Java/YoushikiEngine.jar` is rebuilt (17,171 classes, SHA-256 `88cef83f…`).
- 30 Oct: TestFlight build `1.0 (7)` is in App Store Connect, build `f2df79f8-7d9f-4484-a657-54ae514cb416`, `IN_BETA_TESTING` for the `INTERNAL` group. The team now has the distribution certificate `X3X84UX2Z3` and the profile `3WG2BNP52H` (`Youshiki App Store`). The key, the `.p12` and the password stay in `~/.secrets/youshiki-signing/`, not in the repository. Evidence: `evidence/2026-10-30-testflight-build-7/`.
- 30 Oct: TestFlight build `1.0 (8)`, `0bc87711-bc6b-4c3f-81a4-2a6f92c2c380`, is `VALID` and `IN_BETA_TESTING`. It carries the download, gallery and reader fixes above. The export needs the Apple WWDR and Root CA certificates inside the temporary keychain; the login keychain builds no chain for the distribution identity. Evidence: `evidence/2026-10-30-testflight-build-8/`.

- 30 Oct: the reader chapter order now matches Mihon exactly. `ReaderViewModel.loadChapterList` sorts with `getChapterSort(manga, sortDescending = false)`: ascending by number, date or name, and the order the source returned for SOURCE. The Detail list direction never reaches the reader. Proven on the Pixel 10 with Mihon 0.21.2: chapter 162 ends with "Next: Chapter 162.2" while the list shows 162.2 above 162. `ReaderBehaviorCheck` has 167 checks. Evidence: `evidence/2026-10-30-ui-fixes/android-mihon-next-chapter.png`.
- 30 Oct: `YKReaderPagerSlot` mirrors the reading order in a right-to-left mode, the same way `PagerViewerAdapter` reverses its list. A right swipe advances and a left tap reads forward. Proven on Mihon right to left: a right swipe on page 6/6 opened chapter 162.2 page 1/15. Evidence: `evidence/2026-10-30-ui-fixes/android-mihon-rtl-right-swipe-advances.png`.
- 30 Oct: downloads follow `Downloader.launchSourceJob`. Up to `download_parallel_source_limit` sources run at once, and every queued chapter of a source runs together through one `YKDownloadPageGate` of `download_parallel_page_limit` page slots. The queue row shows `done/total · percent`. The whole queue writes progress at most twice a second.
- 30 Oct: gallery fixes. The fullscreen preview opens the tapped page of its own chapter. The grid keeps a page's slot for the whole session, so a neighbour chapter or a late image size never moves a cell. The preview fits a page unless a pinch or a double tap zoomed it. A slow drag closes the preview at either end.
- 30 Oct: the chapter download ring takes the button bounds before it draws, so the spin and the progress arc turn about the icon, not the button corner.

Read `PLAN.md` and `AUDIT.md` for the current gaps.
