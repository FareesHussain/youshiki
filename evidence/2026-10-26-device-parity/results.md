# Device parity check — 26 Oct 2026

Owner request: compare the added chapters and every library/chapter setting on Tachimanga and Mihon,
make Youshiki behave the same, check every extension, save to gallery, custom cover art, and verify a
backup restore in Youshiki.

Devices: iPhone 11 `00008030-001524113E51402E` (Youshiki, Tachimanga 5.2), Android `RMX3081`
(Mihon 0.21.3, 12 extensions).

## Backup and restore — PASS

- Mihon manual backup: `app.mihon_2026-10-26_17-09.tachibk`, 862,438 bytes, SHA-256 in `mihon-backup.sha256`.
- Youshiki restore preview: 214 library entries, 24,613 chapters, 2,204 history, 0 tracking,
  6 categories, 14 sources, 29 settings, 1 store. Missing sources listed before the restore.
- Restore result: 220 library entries, 32,775 chapters, 32,763 progress rows, 4,004 history rows,
  6 categories (`up to date`, `binge`, `catch up`, `ech`, `hanga`, `gallery`).
- Source split: 104 Weeb Central, 4 Kiutaku, 112 `stub#…` entries for the 12 missing extensions.
- The restore merges and never erases: 6 entries in the prior library were not in the backup and stay.
- Youshiki manual backup written: `app.farees.youshiki_2026-10-26_17-11-10-manual.tachibk`, 507 KB.

## Extensions — PARTIAL

Installed and loaded: Weeb Central, Kiutaku, NHentai.to, Webtoons.com, League of Legends,
AllPornComic, Coomer, HentaiXDickgirl, Junmeitu (9).

- `[BLOCKED]` MangaDex 1.6.0 fails to load:
  `java.lang.VerifyError: Bad <init> method call` at `x.<init>(ILjava/lang/String;)V`,
  target `keiyoushi.source.Generated`. A DEX-to-JVM conversion/stack-map defect. Evidence:
  `03-mangadex-load-failure.png`.
- `[BUG]` Local APK import: the trust sheet's primary button is not tappable or in the
  accessibility tree when the sheet content is tall. The button sits at y ≈ 867, inside the
  home-indicator band; Cancel at y ≈ 795 also does not respond. The store install path works.
  Evidence: `04-apk-trust-sheet.png`.
- `[FIXED]` A restored `stub#…` entry threw
  `java.lang.NumberFormatException: For input string: "8547397037512613554"`.
  `Engine.resolve` now rejects `stub` with `source not installed` and parses the index safely.
  Engine jar rebuilt (13,280 classes, module gate PASS) and installed.
- Not installed after the batch stalled: OSOSEDKI, PlaymateHunter, 8Muses, Mitaku, Kemono.

## Save to gallery — PASS after two fixes

- First attempt crashed: `EXC_BREAKPOINT`/`SIGTRAP` in `_swift_task_checkIsolatedSwift`, from the
  `PHPhotoLibrary.performChanges` closure inheriting MainActor isolation and running on the Photos
  queue. Log: `save-image-crash-175454.ips`.
- Fix 1: `nonisolated private static func addPhoto(fileURL:)` owns the change block.
- Then `PHPhotosErrorDomain 3302` for the original page file (WebP). Fix 2: `exportedFile` always
  re-encodes to JPEG (watermark stays optional).
- Verified: the page is in Photos (93 → 95 assets; two test saves of RaW Hero Chapter 5).
  `05-save-image.png`.

## Custom cover art — PASS

- Reader long-press → `Set as cover` changed the detail and library cover and showed the
  custom-cover badge (`06-custom-cover-badge.png`).
- Cover sheet → `Remove custom cover` → `Remove` restored the source cover (`07-cover-restored.png`).

## Added chapters — PARTIAL

- Mihon Updates: "Library last updated: 3 hours ago", 11 rows under Today
  (Reincarnation Coliseum 43, 42; Rakujitsu no Pathos 135 to 129; …).
- Tachimanga Updates: empty library, "No recent chapters".
- Youshiki Updates: "Not updated yet" after the restore; the restore does not create update rows.
  The empty-state Refresh tap did not start the updater within 25 s and the header did not change.
  `08-updates-empty.png`. Open item.

## Library and chapter configuration

- Category names, entry counts, chapter totals, read progress and history counts match the backup.
- The 6 category pills render; the library shows the merged entries with unread/download badges.
- Per-entry chapter read state is present for the restored entries.
- Open: the Updates list needs a successful library refresh; the 112 stub entries need the missing
  extensions (or a migrate/remove step).

## Files changed

- `engine/src/main/java/app/youshiki/Engine.java` — stub source guard and safe index parse.
- `Youshiki/Product/Reader/YKReaderViewController.swift` — nonisolated photo save and JPEG export.
- Build: `BUILD SUCCEEDED`, 0 compiler warnings; engine module gate PASS; installed on the iPhone 11.

## Youshiki backup round trip — PASS

- Export: `app.farees.youshiki_2026-10-26_17-11-10-manual.tachibk`, 495 KB (507 KB in the app list).
- Restore preview: 25 library entries, 14,617 chapters, 1,806 history, 0 tracking, 0 categories,
  21 sources, 30 settings, 1 store.
- Restore completed with 30 app settings merged. After the merge: 220 entries, 32,940 chapters,
  4,031 history, 6 categories. The older snapshot adds chapters and history; it never erases the
  Mihon-restored categories or entries.
- `[BUG]` The completion dialog repeats "Webtoons.com has account settings. …" four times.

## Tachimanga extensions

- Tachimanga uses extension repositories, not APK files: 1 repository, Keiyoushi
  (`https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.pb`), one NSFW visibility
  switch and Source Settings. Mihon has 12 APK extensions; Youshiki has 9 APKs from the same
  Keiyoushi signer.

## Library and chapter configuration — PASS at the data level

- Per-manga chapter settings restored: 1,132 `mangaOptions` entries, each with `chapterFlags`,
  `updateStrategy`, `backupChapters`, `viewerFlags`, `nextUpdate`; 778 `initialized`; 2 with explicit
  `chapters.sort`, `chapters.display` and `chapters.filter.*`; notes and excluded scanlators present.
- Library categories: the 6 Mihon categories and their names survive both restores.
- 30 app settings merged; the restore note says network settings apply on the next launch.
- Read state: 32,940 progress rows and 4,031 history rows. Tracking: 0 in the backup and 0 after the
  restore. Downloads stay device-local: a Mihon backup carries no downloaded files.
- `[LIMIT]` The library sort/filter and per-manga chapter dialogs were not re-opened on the device
  after the merge; the comparison uses the restored store data.
