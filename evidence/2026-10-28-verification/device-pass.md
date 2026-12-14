# Device pass on the unlocked iPhone 11 — 28 Oct 2026

- `[VERIFIED]` Reader settings: the rows Skip read chapters, Skip filtered chapters, Default
  orientation (Free), Load ahead on Wi-Fi only and Auto webtoon mode render on the phone.
  `device-reader-settings.png`.
- `[VERIFIED]` Statistics: the tracker card shows Tracked entries 0, Mean score —, In global update
  221. Reading time 138h 53m; Library 221 / 152 / 172; Chapters 33404 / 7275 / 582; the top entries
  list Hajime no Ippo 98h 47m. The screen computes for about 10 s over the 33k-chapter state before
  it draws. `device-statistics4.png`.
- `[VERIFIED]` The bottom bar shows on the tab roots and is absent on the pushed Settings and
  Statistics screens. `device-statistics3.png`, `device-statistics4.png`.
- `[IMPLEMENTED]` VoiceOver queue reorder: `YKDownloadsViewController.queueActions` gives every queued
  cell Move up / Move down, both call `YKDownloadManager.reorder(chapterIDs:)`. Keys
  `action_move_up` / `action_move_down` added to `Mihon.strings`. The queue held no job (582 complete,
  none queued), so the rotor itself is not exercised.
- The app display name on this build is Komikku (Version 1.0 (6), Mihon v0.21.2 API).

## Statistics load, measured (28 Oct, Debug build)

The load runs in three phases, printed to the console:

- `fetch=0.000` — the reading store's snapshot returns at once when the launch already loaded it.
- `compute=1.411` — the download scan, the 33k-chapter sums and the tracker rule, now on a detached
  task.
- `render=1.211` — the cards and the 172 title rows on the main thread.

The screen now draws in about 2.6 s instead of the earlier ~10 s first open, and the main thread is
free while the compute runs. `after-4s.png` holds the spinner, `after-9s.png` the drawn screen with
the same numbers.

## 28 Oct UI items, seen on the phone

- `[VERIFIED]` Reader Advanced shows **Show reading mode** and **Double tap animation speed** (0.50 s,
  with Reset), above the gesture rows. `reader-advanced2.png`.
- `[VERIFIED]` The reader rows below the fold render: Default orientation (Free), Skip read chapters,
  Skip filtered chapters (on), Load ahead on Wi-Fi only, Crop borders, Crop borders in Webtoon mode,
  Rotate wide pages, Invert page rotation, Watermark saved images, then the Advanced group.
  `reader-advanced.png`.
- `[VERIFIED]` More ends with a centred bordered **Sponsor Me** button under Help. `more-bottom.png`.
- `[VERIFIED]` History rows print "Page: n" for a chapter with progress ("Ch. 1 - 21:59 - Page: 3",
  "Page: 41" on the gallery rows). `history-top.png`.
- `[VERIFIED]` The History funnel opens the Filter sheet with the three checklists (Unfinished manga,
  Unfinished chapter, Non-library entries) and Reset. `history-filter.png`.
- `[VERIFIED]` The Feed top bar carries the **checklist** action ("Bulk selection mode"); it opens the
  bulk bar with the count 0, Select all, Select inverse, Add to library and Cancel. `feed-bulk2.png`.
  The cards draw the title under the cover. `browse-feed2.png`. A long press on a card opens the group
  menu (Move up, Move down, Remove from feed) instead of starting a selection: the table's recogniser
  wins over the card's. Keep as the app's own group action.
- `[VERIFIED]` Three store-installed extensions that the harness matrix does not cover load their
  catalogue on the phone: CosplayTele, Elite Babes, Hentai Cosplay. `source-cosplaytele.png`,
  `source-elitebabes.png`, `source-hentaicosplay.png`.
- CosplayTele's Popular titles keep HTML entities (`&#8211;`, `&#8220;`). The extension takes them
  from the WordPress REST field `title.rendered` (CosplayTele.kt, `getPopularManga`), so Android Mihon
  shows the same bytes. The Latest path uses `Jsoup .text()`, which decodes. No engine change.
- `[VERIFIED]` The library on the phone holds 221 entries over 9 source ids, and all 9 packages are
  installed (31 extension directories in the container): weebcentral, mitaku, nhentai, allporncomic,
  kiutaku, eightmuses, mangadex, ososedki. No stub row stays.

- `[VERIFIED]` The library with the **Categories** group shows the category tabs with their count chips
  (Default 12, up to date 9, binge 48, catch up 13) and the 12 Default entries in the grid. The tab
  row scrolls to the other categories. `library-groups.png`.

## Clear database screen (new, 28 Oct)

- `[VERIFIED]` Advanced › Clear database opens the per-source screen: 32 sources with their
  non-library counts (3Hentai 36 and 19 as two source instances, 8Muses 52, AllPornComic 63,
  Armageddon 4, Collected Curios 1, Coomer 26, CosplayTele 8, Elite Babes 14, …). Each row has a
  toggle; Select all / Select inverse sit above the list; the Delete button is disabled until a
  source is chosen. `clear-database-screen.png`.
- `[VERIFIED]` Select all turns every toggle on and the Delete button shows the count. Delete opens
  the confirm sheet: "Are you sure?", the keep-entries-with-read-chapters toggle (on), Cancel and
  Delete. The delete itself was **not** run: the owner's data stays.
  `clear-database-selected.png`, `clear-database-confirm.png`.
- `[VERIFIED]` `tests/ReadingStateCheck.swift` covers the new rule: a source filter drops only its
  unread manga, keepRead protects a manga with a read chapter or a history row, keepRead off drops
  the read manga and its history, and the all-source clear behaves as before. Suite: 26 passed,
  0 failed.

## Debug information, new sections (28 Oct)

- `[VERIFIED]` Advanced › Debug information now carries **Background work** and **Backup format**:
  "Stored runs: 6", "Requests held by the system: 1 · app.farees.youshiki.backup · 29 Oct 2026 at
  11:45 AM", and the wire format, field numbers, limits (67.1 MB compressed, 268.4 MB uncompressed,
  4 automatic files) and the newest .tachibk (507 KB, 26 Oct). `diagnostics-new4.png`.
- The screen also shows the real file sizes: reading.json 22.8 MB, Downloads 5.41 GB, Backups 507 KB.

## WebView toolbar (28 Oct)

- `[VERIFIED]` The reader menu's **Open in WebView** opens the app web view: the pushed top bar with
  the back, the title and one "…" action, and the bottom page bar with back and forward (both dim on
  the first page). `webview-toolbar.png`.
- `[VERIFIED]` The "…" menu holds Refresh, Share, Open in browser and Clear cookies, on a live
  Cloudflare Turnstile page. `webview-menu.png`.
- The Cloudflare help row did not show on that Turnstile page before the marker extension (now
  `cf-turnstile`, `challenges.cloudflare.com`, "Verify you are human", "Just a moment"); the row
  itself is not yet seen on a device.
- `[VERIFIED]` Downloads: "Recently Downloaded 582", Resume, "Concurrent downloads: 5", the empty
  queue state "No Downloads".
