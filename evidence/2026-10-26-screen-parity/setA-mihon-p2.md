# Mihon 0.21.3 — set A, pass 2: verdicts and final requirements

Device RMX3081, serial `bf948460`, `app.mihon` 0.21.3, window 1080 × 2158 px, 480 dpi.
Every screen opened twice inside this pass. Evidence `/tmp/ref/p2/*.png|.xml`.
Verdicts: `confirmed` = the pass 1 row holds; `corrected:` = new value; `missing:` = absent or not observable.
No download started, no chapter marked read, no library entry added or removed, no category changed.

## 1. Library — against `mihon-01-library.md`

- confirmed: `Library` 139,206; `Search` 708,206; `Filter` 852,206; `More options` 996,206; overflow `Update library` / `Update category` / `Open random entry` at 647,240 · 670,384 · 693,528; bottom nav 5 tabs at 108…972,2129, `Browse` badge `12`.
- confirmed: cell tap = detail, long press = selection (`Cancel` 84,206, count 179,206, `Select all` 852,206, `Select inverse` 996,206, bottom bar `Set categories` 128 · `Mark as read` 335 · `Mark as unread` 541 · `Download` 747 · `More` 953,2141, nav bar hidden); a second cell adds; `Select inverse` at 0 ends selection; `More` = `Migrate` + `Delete` only.
- confirmed: the sheet opens on the `Filter` tab; rows `Downloaded` / `Unread` / `Started` / `Bookmarked` / `Completed`; `Sort` 9 rows with `Last read` marked `↓`; `Display` chips `Compact grid` (filled) / `Comfortable grid` / `Cover-only grid` / `List`, `Items per row` 4, overlay `Downloaded chapters` ✓ `Unread chapters` ✓ `Local source` ✓ `Language` ☐ `Continue reading button` ✓, `Tabs`: `Show category tabs` ✓ `Show number of items` ☐.
- confirmed: 4 of 6 tabs at y=374; swipe right = previous category, swipe left = next, no wrap at either end; the category (`gallery`) and the display mode survive a cold start.
- corrected: the compact cell is 249 × 362 with the title on the cover. The comfortable cell is 249 × 484 with the title below the cover. Pass 1 gave 249 × 484 for both modes.
- corrected: `Select all` counts the current view only — `gallery` 49, `hanga` 66, `ech` 24, `catch up` 13, library total 214. Pass 1's "66 in `gallery`" is the `hanga` pill.
- corrected: the count pill sits to the **right** of the tab name (`catch up 1`, `ech 4`, `hanga 1`, `gallery 0` for `cla`); the pill is drawn only when `Show number of items` is on.
- corrected: the search toolbar holds back + field + `Reset` 708,206 + `Filter` 852,206 + `More options` 996,206. Pass 1 listed three actions and no `Reset`.
- corrected: the no-result face is random per visit — `Σ(ಠ_ಠ)` in pass 1, `(⋟﹏⋞)` and `( ՞ਊ ՞)` today. The text `No results found` and the row `Search for "<q>" globally` are stable.
- missing: the last row of every tab is unreachable. `Completed` renders at [216,2151][403,2158] — 7 px — and the tab body does not scroll (two swipes moved nothing). `Sort` → `Random` and `Display` → `Show number of items` clip the same way. The clipped row still accepts a tap.
- new: the bulk `Download` action opens a dropdown, not a dialog: `Next chapter`, `Next 5 chapters`, `Next 10 chapters`, `Next 25 chapters`, `Unread`, `Bookmarked` (y 1198…1918, pitch 144). No option was chosen.
- confirmed by source and the empty frame: the sheet has no apply button; each row applies live.
- not run, owner data: `Update library`, `Update category`, `Mark as read`, `Mark as unread`, bulk `Download`.

## 2. Updates and Upcoming — against `mihon-02-updates.md`

- confirmed: `Updates` title; `Filter` 708,206; `View Upcoming Updates` 852,206; `Update library` 996,206; sub-header `Library last updated: Just now` → `4 minutes ago` at 348 (relative, follows the clock); `Today` header 445; row pitch 168 with title 428,558, unread dot 240,607, `Chapter 43` 349,607, download circle 972,580.
- confirmed: a long press starts selection with `Cancel` 84,206, count, `Select all`, `Select inverse` and exactly 3 bottom actions `Bookmark chapter` 196 · `Mark as read` 540 · `Download` 884,2141 — no `More`, no `Mark as unread`.
- confirmed: filter sheet has 2 tabs at y=1425 — `Filter` 270 (`Downloaded`, `Unread`, `Started`, `Bookmarked`, switch `Filter excluded scanlators`) and `Categories` 810 (note, `Default` + 6 user categories).
- confirmed: Upcoming shows `October 2026`, `Previous Month` 864,398 and `Next Month` 1008,398, weekday letters `M T W T F S S`, day cells, groups `In 7 days 1` / `07/11/2026 1` with the entry count pill.
- corrected: a tap on a calendar day scrolls the list up under the calendar (list moved 213 px); the calendar then sits at y=158. The month chevron needs the list at rest — the first tap at 1008,398 was lost, the second changed the header to `November 2026`.
- missing: the last row of both filter tabs is clipped — `Filter excluded scanlators` and `gallery` render at 2151/2154. The sheet does not scroll, the same defect as Library.
- not run, owner data: row tap (writes history), `Bookmark chapter`, `Mark as read`, `Download`, `Update library`, pull-to-refresh. Pass 1 holds for the pull gesture (B14) but this pass did not repeat it.

## 3. History — against `mihon-03-history.md`

- confirmed: `History` 142,206; `Search` 852,206; `Clear history` 996,206; day headers `Today` 353, `19/07/2026` 1031, `04/07/2026` 1421, `06/03/2026`; rows 1080 × 288 with cover `Cover` 128,548, title 511,515, subtitle `Ch. 1 - HH:MM` 356,581, `Delete` 960,548 on every row, `Add to library` 816,548 only when the entry is outside the library.
- confirmed: search mode = back 84,206 + field 468,206 + `Reset` 852,206 + `Clear history` 996,206; the row tooltip layouts hold (`Delete` opens the remove dialog, not re-confirmed this pass).
- confirmed: the query survives leaving the tab and coming back (`claire` still in the field on visit 2); `Reset` clears it and `Navigate up` restores the full list.
- corrected: the no-result face is random — `(¬_¬)` this pass, `˙ᯅ˙)` and `( ˙ ᴗ ˙ )` in pass 1. Text `No results found` is stable.
- missing: a long press on a row has no separate action (pass 1 saw the reader open); not repeated here — a reader open writes history.
- confirmed: the incognito banner and the blocked capture stay pass 1 findings; this pass ran incognito off.

## 4. Browse — against `mihon-04-browse.md`

- confirmed: `Browse` 112,206; text tabs `Sources` 180 / `Extensions` 502 (badge `12`) / `Migrate` 900 at y=374; Sources carries `Global search` 852,206 and `Filter` 996,206; `Last used` header 521; source row pitch 192 with name 304,646, language 278,695, listing `Latest` 798,668, `Pin`/`Unpin` 960,668.
- confirmed: source screen — back 84,206, title 343,206, `Search` 708, `Display mode` 852, `More options` 996; tabs `Popular` 192 / `Latest` 486 / `Filter` 757 at y=374; long press a cover opens `Set categories` (see §7).
- corrected: the source grid is **4 columns** in both modes — compact 249 × 362, comfortable 249 × 484 (pass 1 said 3 columns).
- corrected: `Display mode` is a radio list, not a check glyph: `Comfortable grid` 676,240 · `Compact grid` 647,384 (filled radio) · `List` 559,528. No `Cover-only grid` here.
- confirmed: global search — back 84,206, field 316,206, chips `Pinned` 187 / `All` 444 / `Has results` 761 at y=374. `Reset` appears only after a query.
- missing: global search with `Pinned` and no pinned source renders a blank body — 0 nodes below the chips, no empty-state text (pass 1 defect A46 holds).
- confirmed: Migrate — `Select a source to migrate from` 420,542, `Source migration guide` 996,206, rows 192 px with `Not installed` inline 470/437 and the count pill 1005.
- corrected: the two header controls on Migrate are `Alphabetically` 864,542 and `Ascending` 1008,542. Pass 1 called 1008 "jump to top".
- not run: pin, source filter rows, `Open in WebView`, any migrate row.

## 5. Extensions — against `mihon-05-extensions.md`

- confirmed: toolbar `Browse` 112,206 with `Search` 852,206 and `More options` 996,206 → `Filter` 569,240, `Extension stores` 664,384; banner `Updates pending` 542 with `Update all` 871,542; row pitch 202, name 307,665, repo `Keiyoushi` 313,714, `English • 1.4.2` 346,764, `18+` chip 514,764, `Settings` 792,715, `Update` 960,715 only where an update exists; nav badge `12` = pending updates.
- confirmed: extension filter is a per-language switch list, row pitch 172, `Multi` 388 · `English` 560 · `Abkhazian` 732, names localized (`Azərbaycan`, `Català`).
- confirmed: extension stores — title 381,206, `Refresh` 996,206, one row `Keiyoushi` 314,410, actions `Open in browser` 528,518 · `Copy to clipboard` 816,518 · `Delete` 960,518.
- confirmed: extension info — `Extension info` 352,206, `More options` 996,206 → `Enable all` / `Disable all` / `Clear cookies`; name 729, package 795, repo 850; stats `1.4.2`/`Version`, `English`/`Language`, `18+`/`Warning ⓘ` at 958; `Uninstall` 282,1149; `App info` 798,1149; `Incognito mode` switch 1307 with `Pause reading history for extension`; one switch per source from 1526.
- corrected: the info header card sits at 729, not 616 as pass 1 recorded (the card is drawn after the icon row).
- missing: the second store action at 672,518 is an icon button with **no** content-description (presumed store refresh). Not labelled for a screen reader.
- not run: `Update all`, `Update`, `Uninstall`, `App info`, `Delete`, `Clear cookies`, `Enable all`, `Disable all`, every switch, add store.

## 6. Manga detail — against `mihon-06-detail.md`

Entry `Claire's Career [Fenris Comix]`, `AllPornComic`, `Ongoing`, 4 chapters, chapters 2–4 downloaded, chapter 1 read.

- confirmed: back 84,206, `Download` 708,206, `Filter` 852,206, `More options` 996,206; cover `Cover` 198,575; title 714,473 up to 3 lines; `Unknown author` 601,589; `Fenris Comix` 567,641; `Ongoing • AllPornComic` 727 with the source as a link; `4 chapters` 155,1444; unread dot 60,1552; date 135,1619; row `Download` ring 1033,2140.
- corrected: the action strip is 4 cells at y=947 — `In library` 171 · `Soon` 417 · `Tracking` 663 · `WebView` 909. Cell 2 is the **next-update** cell (`Soon`, `N/A`, `N days`), not a tracker score.
- corrected: a tap on `In library` opens the remove confirm — `Are you sure?` / `You are about to remove "Claire's Career [Fenris Comix]" from your library.` / `Cancel` 615,1346 · `Remove` 841,1346. It does **not** open the category dialog. Cancelled.
- corrected: a long press on `In library` opens `Set categories` — the same dialog as the bulk and source paths (see §7).
- corrected: a tap on `Soon` opens the `Smart update` dialog (`New chapters predicted to be released …`, `Cancel` 655,1358 · `OK` 861,1358). Cancelled.
- confirmed: a tap on `Tracking` with no tracker logged in pushes Settings → Tracking (`Update progress after reading`, `Update progress when marked as read`, `Trackers`, MangaBaka / MyAnimeList / AniList / Kitsu / MangaUpdates).
- confirmed: `WebView` shows only for an http source; entry A (NHentai) has 3 cells.
- corrected: the description toggle reads `More` / `Less` at 540,1148 and flips even when the description is one line (no overflow needed).
- corrected: a **tap** on a genre pill opens a 2-item menu `Search` 120,1502 · `Copy to clipboard` 214,1646, not a direct search.
- corrected: genres are 11 outlined pills. With the description collapsed they are one clipping scroll row (`Garter Belt` cut at 1080). With it expanded they wrap to 3 lines (`Bald` … `Western`). Swipe left on the collapsed row scrolls it.
- confirmed: the chapter filter sheet has tabs `Filter` 156 / `Sort` 468 / `Display` 780 at y=1608 and a `⋮` at 1008,1608.
- confirmed: `Filter` rows `Downloaded` 1770, `Unread` 1902, `Bookmarked` 2034, `Scanlator` 2151 (clipped). No `Started`, no `Completed` here.
- confirmed: `Sort` = `By source` (marked `↓`), `By chapter number`, `By upload date`, `Alphabetically` (clipped at 2154).
- confirmed: `Display` = `Source title` (selected) and `Chapter number` (clipped at 2154).
- new: the sheet `⋮` menu holds `Set as default` 646,1608 and `Reset` 577,1752. Not tapped.
- confirmed: chapter long press starts selection — `Cancel`, count 1, `Select all`, `Select inverse`; bottom bar 4 slots.
- corrected: the bottom bar adapts to the selection. Chapter 3 (downloaded, unread) gives `Bookmark chapter` 117,2124 · `Mark as read` 375 · `Mark previous as read` 633 · `Delete` 891. Chapter 1 (read, not downloaded) gives 3 — `Bookmark chapter` · `Mark previous as read` · `Download` — with no `Mark as read`. The 4th slot is `Delete` for downloaded chapters and `Download` otherwise.
- confirmed: overflow = `Refresh` 591,240 · `Edit categories` 652,384 · `Migrate` 592,528 · `Share` 576,672 · `Notes` 577,816.
- new: `Edit categories` in the overflow opens the same `Set categories` dialog. `Edit` inside it closes the dialog and pushes `Edit categories`: rows with a drag handle, name, `Rename category` 768 and `Delete` 912, pitch 240, and an extended `Add` FAB. Nothing was renamed, deleted or created.
- missing: `WebView` not tapped — it loads the source page in a web view, outside the read-only rule (`unknown`).

## 7. Category dialog — against `mihon-07-categories-and-download.md`

- confirmed: the source long-press path opens `Set categories` with no intermediate "add?" step; the in-detail path (library long press **and** overflow → `Edit categories`) opens the identical component.
- confirmed: title 335,624; 6 rows at 788…1508 with a checkbox at 132 and the name; `Edit` 219,1724 · `Cancel` 679,1724 · `OK` 861,1724; no `Default` row; no `New category` row.
- confirmed: the box states carry the entry's categories — `hanga` checked for this entry, all boxes empty in the source path.
- corrected: the card is 960 px wide at 60…1020 and 6 categories fit without scroll, so the card height is content-driven at 1359 px.
- confirmed: `Cancel` leaves the library unchanged — `214 In library` after every cancel.

## 8. Downloaded state and queue — against §8 of `mihon-07` and `mihon-device-inventory` 3.12

- confirmed: a downloaded chapter draws a filled circle with a check at 1033,<row centre>; chapter 1 (not downloaded) draws the thin outline ring `Download`.
- corrected: the check circle carries **no** content-description and no clickable node — a screen reader sees nothing on a downloaded row. Only the idle ring announces `Download`.
- new: a tap on the downloaded circle opens a one-item menu `Delete` 584,1500. Dismissed; the chapter stays.
- corrected: the ring has no `Start` menu. An idle ring starts on tap and on long press (pinned source 0.21.2, `ChapterDownloadIndicator.kt:86-110`). The 3-action menu belongs to the queued state (`Start downloading now`, `Cancel`, `:166-180`).
- confirmed: the bulk `Download` menu (library and detail) has 6 rows — `Next chapter`, `Next 5 chapters`, `Next 10 chapters`, `Next 25 chapters`, `Unread`, `Bookmarked`.
- confirmed: the queue is empty — `(⋟﹏⋞)` face and `No downloads` 540,1383, title `Download queue` 393,206. Pass 1's face was `˙ᯅ˙)`.
- missing: no queue row, no queued or downloading ring, no progress bar and no queue actions. The queue toolbar hides `Sort`, `Cancel all` and the pause/resume FAB while the list is empty (pinned source `DownloadQueueScreen.kt:122,196,230`), and this pass may not queue a download.
- confirmed: downloaded totals agree — Statistics `3304 Downloaded`, disk `3304` `.cbz` files, unchanged at the end.

## Restored owner state

- Library: category `gallery`, compact grid, 4 columns, filters off (Filter icon untinted), sort `Last read ↓`, `Show category tabs` ✓, `Show number of items` ☐. Display mode was switched to comfortable and back on the source screen; `Show number of items` was turned on to read the pills and off again.
- Statistics: `214 In library`, `19739` chapters, `4559 Read`, `3304 Downloaded`, `0` tracked.
- Categories: 6 (`up to date`, `binge`, `catch up`, `ech`, `hanga`, `gallery`).
- History: `Today` 2 rows (12:50, 12:19), `19/07/2026`, `04/07/2026`, `06/03/2026` `Claire's Career Ch. 1 - 12:57`. No new row, no deleted row.
- Extensions: 12 updates pending, one store `Keiyoushi`. Downloads on disk: 3304 files, unchanged.

## Final requirements for Youshiki

1. The Library root MUST show a large leading title and three trailing actions: search, filter, overflow. The filter icon MUST tint while any filter is on.
2. The filter sheet MUST have the tabs `Filter` / `Sort` / `Display`, MUST apply every change live, and MUST scroll so the last row of every tab is reachable. Mihon fails this on this device: `Completed`, `Random` and `Show number of items` sit at 7 px.
3. A filter row MUST cycle off → exclude → include and MUST show the state in place.
4. The sort tab MUST mark the active sort with a direction arrow; a second tap on the active row MUST flip the direction.
5. The count pill MUST sit at the trailing side of the tab name and MUST be optional. `Select all` MUST select the current view only (49 of 214 in `gallery`).
6. A long press on a library cell MUST start selection, hide the bottom bar and show 5 actions: `Set categories`, `Mark as read`, `Mark as unread`, `Download`, `More`.
7. A horizontal swipe on the grid MUST move one category in the swipe direction and MUST stop at both ends.
8. Updates MUST list one row per new chapter and MUST state `Library last updated: <relative>` in a sub-header that follows the clock.
9. Updates selection MUST hold 3 actions only: `Bookmark chapter`, `Mark as read`, `Download`.
10. The Upcoming calendar MUST page by month with `Previous Month` / `Next Month`, MUST group entries under a relative or dated header with a count pill, and a day tap MUST scroll the list to that group.
11. History MUST group rows under day headers, show `Ch. N - HH:MM` (time only when there is no number), and put `Delete` on every row and `Add to library` only on entries outside the library.
12. A History search query MUST survive leaving and returning to the tab. Every empty state MUST show a face and `No results found`, and the face MAY vary per visit.
13. Browse MUST switch its trailing actions per tab: `Global search` + `Filter` on Sources, `Search` + overflow on Extensions, the guide on Migrate.
14. The source screen MUST show `Popular` / `Latest` and `Filter` only when the source has filters, a `Search`, a `Display mode` radio list and an overflow with `Open in WebView`.
15. Global search MUST show `Pinned` / `All` / `Has results` and MUST show an honest empty state. Mihon leaves a blank body when `Pinned` has no pinned source.
16. Migrate MUST mark `Not installed`, show the entry count per source, and expose both sort controls (`Alphabetically`, `Ascending`) with the right labels.
17. The Extensions tab MUST list installed extensions with repo, `Language • version` and a warning chip, `Settings` always and `Update` only when an update exists, plus an `Updates pending` banner with `Update all`.
18. Every icon-only control MUST carry an accessibility label. Two Mihon controls fail: the downloaded chapter check and the second extension-store action.
19. The detail action strip MUST hold 4 cells: library, next update, tracking, web view. Cell 2 MUST read `Soon` / `N/A` / `N days` and open the smart-update dialog. `WebView` MUST hide when the source has no web view.
20. A tap on the library cell MUST offer removal with the entry name spelled out; a long press MUST open `Set categories`. Both MUST be reachable, and removal MUST NOT act without confirmation.
21. The description MUST clamp and MUST offer `More` / `Less` even for a one-line description. The genre row MUST be scrollable while clamped and MUST wrap while expanded.
22. A genre tap MUST offer `Search` and `Copy to clipboard`.
23. A chapter long press MUST start selection with `Bookmark chapter`, `Mark previous as read` and one of `Mark as read` / nothing by read state, plus `Download` or `Delete` by download state.
24. The chapter sheets MUST hold `Filter` (`Downloaded`, `Unread`, `Bookmarked`, `Scanlator`), `Sort` (`By source ↓`, `By chapter number`, `By upload date`, `Alphabetically`), `Display` (`Source title`, `Chapter number`) and a header menu with `Set as default` and `Reset`.
25. The category dialog MUST list the user categories with checkboxes, never `Default`, and MUST offer `Edit`, `Cancel`, `OK`. The same component MUST serve the source long press, the library-cell long press, the detail overflow and the bulk selection. `Edit` MUST push the manager, which needs rename, delete, drag reorder and an `Add` action.
26. A downloaded chapter MUST show a filled check, MUST announce its state to a screen reader, and a tap MUST offer `Delete` with confirmation.
27. The download queue MUST be reachable from More, MUST show a face and `No downloads` when empty, and MUST hide its sort, `Cancel all` and pause/resume controls while empty.
