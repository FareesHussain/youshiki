Komikku parity, first wave, 27 Oct 2026 (iPhone 11, build with zero Swift warnings, ui-lint clean)

K01 Saved searches (Komikku SavedSearchItem, save_search strings)
  Reference: /tmp/komikku-tree.json; scout report on SavedSearchItem, the saved_search table and
  the browse screen model. Stored per source as one JSON string in preferences
  ("saved_searches.<sourceID>"), name plus query. Komikku also stores the filter JSON; this app
  restores the source defaults instead and names are unique per source.
  Device:
   1. Search "one piece" on 3Hentai, open the source menu: "Save current search query?".
   2. The sheet has the query, the hint "My search name", Save and Cancel; a blank or taken name
      shows "Invalid saved search name" and keeps the sheet open.
   3. Save: the chip "one piece" joins Popular / Latest / Filter. save-search-sheet.png.
   4. Tap Popular, then the chip: the chip is selected and the query runs again.
      saved-search-chip-run.png.
   5. Long press the chip: "Delete saved search query?" with Komikku's message, Cancel and Delete.
      saved-search-delete.png.
   6. Relaunch the app: the chip is still there. saved-search-persisted.png.

K02 Bulk favourite (Komikku BulkFavoriteScreenModel, BulkSelectionToolbar, BulkFavoriteDialogs)
  The bar replaces the listing pills: count, Select all, Select inverse, Add to library, Close.
  Selected covers get a checkmark and a tint. Add uses the library default category; an entry
  already in the library is skipped (Komikku only writes its categories). The duplicate scan,
  the category dialog and the progress banner are not built yet; the run exits selection when done.
  Device:
   1. Source menu, "Bulk selection mode": the selection bar replaces the pills. bulk-enter.png.
   2. Two covers: count 2, both checked, Add enabled. bulk-two-selected.png.
   3. Add: the bar closes and the pills return. bulk-added.png.
   4. Statistics: In library 220 -> 222, so both entries were written.
      library-count-restored.png shows 220 after the two test entries were removed through the
      detail's Remove from library action.
  Residue: the reading store keeps the two cached chapter lists (Total 32771 vs 32769) with no
  library entry. Harmless; the next chapter prune drops them.

K05 Panorama cover (Komikku MangaCoverDialog: full cover, Close, Share, Save, Edit)
  Reference: kp-CoverDialog.kt. The app's cover sheet already carried Save to Files, Share,
  Custom cover and Remove custom cover, so the missing part was the full cover view.
  Added: a tap on the cover in the sheet opens YKCoverViewerController, a black full-screen canvas
  with Close and Share, pinch zoom and a double tap zoom.
  Device: Baki The Grappler -> cover -> tap the art -> the whole cover on black with Close and Share;
  Close returns to the sheet. cover-viewer.png.
  Unverified by tooling: the pinch gesture and the double tap zoom; agent-device cannot pinch, and
  its double tap left the scale unchanged.

K04 Auto theme colour (Komikku's cover-based entry theme)
  Reference: the Komikku feature list ("Auto theme color based on each entry's cover") and the
  PaletteScreen path in the tree. Implemented as one accent taken from the cover with
  YKCoverPalette (CIAreaAverage, then the hue kept and saturation and brightness clamped) and a
  wash behind the detail header at 16% alpha. Preference "auto_theme_color", default on, with a
  row in Appearance (Auto theme colour).
  Device: Baki The Grappler, red cover: the header carries a red wash (auto-theme-color.png).
  Toggle off in Appearance, reopen the same entry: neutral header (auto-theme-off.png,
  auto-theme-off-detail.png). Toggle restored to on.
  Limit: the wash covers the header only, not the reader and not the whole surface set the Komikku
  entry view recolours.

K10 Hidden categories behind an owner check (Komikku hidden categories + biometric lock)
  Reference: kategoriya BiometricTimesScreen and the category screen. Komikku asks the owner before
  a hidden category shows again, optionally inside lock time windows.
  The app already had category hiding. Added: Security and privacy -> "Lock hidden categories"
  (hidden_categories_lock, default off) and a device-owner check (LocalAuthentication
  .deviceOwnerAuthentication) when a hidden category is shown again from Edit categories.
  Device: row present and working (hidden-category-lock-row.png, hidden-category-lock-on.png);
  a test category "Test lock" was created, hidden ("Hidden . 0 Library entries",
  hidden-category-hidden.png) and shown again. The reveal ran without a prompt because this iPhone
  has no passcode, so iOS has nothing to ask; the code allows the reveal in that case.
  The test category and the toggle are back to their original state.
  Not built: the Komikku lock time windows (a list of times the lock applies).

K09 Library update errors screen
  Reference: kategoriya LibraryUpdateErrorScreen. Komikku lists every title the last library update
  could not refresh, with the reason, and offers an action on each row.
  Added: YKUpdateErrorsViewController. The Updates status header opens it when the last run had
  failures; otherwise the header keeps opening the run report sheet. A row tap retries that title
  alone through YKLibraryUpdater.update(mangaIDs: manual:). A left swipe offers Open, which pushes
  the manga detail. With no failures the screen shows the empty state.
  Device: the real 27 Oct run finished with 0 failures (Skipped: 219), so the row layout and the
  swipe action were checked with two rows behind the DEBUG launch argument -YKUpdateErrorsDemo
  (update-errors-screen.png, update-errors-swipe.png). The production build shows no demo rows.
  The retry path is the same call the library run uses for one title.

K06 Source categories
  Reference: kategoriya SourceCategoryScreen / SourceCategoryMigration. Komikku lets the owner group
  sources, and the groups replace the language sections on the sources list.
  Added: YKSourceCategories.swift. Two preference arrays hold the state (browse.source_categories and
  browse.source_category_links), so the normal preference backup carries it. Screens: Source
  categories (create, rename, delete, a row menu) and one category's member list (every source with a
  checkmark and its language). Door: a "Source categories" row at the end of the Sources filter
  screen. Browse groups by category when any exists: Last used, Pinned, one section per category,
  then Uncategorized. With no category the language sections return.
  Device: created "Test group", checked "3Hentai Multi"; Browse showed TEST GROUP with that source and
  UNCATEGORIZED for the rest (source-categories-browse.png). The member list and the row menu are in
  source-categories-members.png and the empty state in source-categories-empty.png. The group is now
  deleted and Browse shows MULTI again, so the owner's data is unchanged.
  The lists anchor under the top bar and set contentInsetAdjustmentBehavior = .never: the bar already
  supplies the inset.

E12 Cloudflare interceptor replacement (27 Oct 2026)
  Symptom: MetaRT Hunter and Playmate Hunter answered "java.io.IOException: canceled due to
  java.lang.NoClassDefFoundError: Could not initialize class xyz.nulldev.ts.config.GlobalConfigManager".
  Cause: the engine client added the Suwayomi CloudflareInterceptor. That class resolves a check with
  a WebView and a FlareSolverr fallback and reads suwayomi.tachidesk.server.ServerConfig, whose
  GlobalConfigManager initializer has no usable root on iOS, so it throws once and the JVM marks the
  class erroneous for the process. The iPhone has no WebView path at all, so the original behavior
  cannot run here.
  Fix: engine/src/main/java/eu/kanade/tachiyomi/network/interceptor/CloudflareInterceptor.java
  replaces that class with the same public ABI (constructor, intercept, Companion.getCOOKIE_NAMES).
  A 403/503 from a Cloudflare server, or a cf-mitigated: challenge header, becomes an IOException
  that names the check. The build script now compiles the network/interceptor sources.
  Host: /tmp/playmate.apk (Playmate Hunter 1.6.3, SHA-256 58da69ff…) fails with the new message at
  CloudflareInterceptor.java:57 and no ServerConfig error. Jar 2826b76a…, classes=17170,
  compat-check-modules PASS, check-http-compression PASS (gzip and br decode, zstd not offered).
  Device: global search "one piece" returns results from 27 sources and 4 failures; MetaRT Hunter and
  Playmate Hunter both read "The source server answered with a Cloudflare check (403). The app does
  not solve a WebView challenge." (cloudflare-honest-error.png). Weeb Central and 3Hentai still return
  results, so no regression. Xasiat Albums answers HTTP 404 from its own server.

K03 Page previews
  Reference: kategoriya PagePreviewDialog and the entry screen preview strip. Komikku paints the
  first pages of a chapter inline; this app opens the same list on demand, so no request runs until
  the owner asks for it.
  Added: YKPagePreviewsSheet (Product/Detail). The entry overflow menu has "Page previews" for a
  non-local entry with at least one chapter. The sheet asks the engine for that chapter's page list,
  shows "First 9 of N pages" and paints up to nine page thumbnails through YKImageLoader with
  kind .page (480 px). Each thumbnail carries its page number and an accessibility label.
  Device: Baki The Grappler, chapter #371 (17 pages) - nine thumbnails load, count line correct,
  Done closes the sheet (page-previews.png). No engine call runs for a local title.

K07 Sort tags
  Reference: kategoriya sort tags (`setTags`, the tag filter in the library sheet). Komikku puts
  free-text tags on a library entry and filters the library by them.
  Added: YKReadingState.tags (manga ID to ordered tag names, additive and decodeIfPresent, so an old
  reading.json loads). YKSourceReconnect rekeys the tags with the manga; a collision unions them.
  YKLibraryItem.tags and YKLibraryFilterState.tags hold the value and the filter ("any selected tag").
  YKTagsSheet (entry overflow, "Edit tags") lists every tag in use, toggles one, and takes a new name.
  The library Filter page shows a TAGS chip row: All plus one pill per tag.
  Host checks: tests/TagsCheck.swift PASS (old file decodes, tags round-trip, the filter keeps the
  union) and tests/SourceReconnectCheck.swift PASS with the tag rekey and the collision union.
  Device: tagged Baki The Grappler "favourite", saw it persist after a sheet close and reopen
  (tags-saved.png); the Filter page showed TAGS (tags-filter.png) and the Default tab then held only
  Baki while the other eleven titles left (tags-library-filtered.png). The tag is removed again and
  the Filter page has no TAGS section, so the owner's data is unchanged.
  Limit: a Mihon .tachibk backup has no tag field, so tags travel only in reading.json.
  Also fixed: the library settings sheet's pill rows took no touches (Filter, Sort and Display could
  not be reached). A pill now sits in a fixed-height holder, and all three pages of the sheet switch.

P136 Light mode check (27 Oct build)
  Appearance -> Theme mode -> Light repaints the whole app: the Appearance page turns light with
  Catppuccin Latte surfaces (light-appearance.png) and the Library shows the same grid, pills, unread
  badges and bottom bar in light (light-library.png). "Pure black dark mode" hides in light mode, as
  it should. Theme mode is back to Dark and the two toggles are back to their earlier values
  (Pure black off, Auto theme colour on).
  Not exercised today: Dynamic Type at accessibility sizes, VoiceOver and Reduce Motion. The 26 Oct
  native check recorded the control sizes at XXXL; the last three still need a device pass.

Categories: no hide, swipes on Library and Browse (27 Oct 2026, third pass)
  The owner chose "No hide at all; swipes only" as Mihon 0.21.2 parity.
  An interim build kept Hide/Show with the lock. That is removed again:
  `YKCategory.hidden`, the tab long press, the Show/Hide rows, the "Hidden" row subtitle and dim,
  `hidden_categories_lock` and its Security row. A reading.json that still holds a `hidden` key
  decodes with it ignored, and the next write drops the key. K10 is withdrawn: nothing to lock.
  Device, 20:57 build, zero warnings, ui-lint clean:
   1. Long press a library tab: no menu (no-hide-longpress.png).
   2. More -> Categories: 7 rows, plain counts, no Hidden label; a row menu holds Rename category
      and Delete category only (no-hide-row-menu.png).
   3. Settings -> Security and privacy: Require unlock, Incognito mode, Secure screen, Lock type,
      Hide notification content, Telemetry. No hidden-category row (no-hide-security.png).
   4. Library: a pan moves Default -> up to date -> binge -> hanga (final-swipe-pan.png) and a
      fling moves on to gallery (final-swipe-fling.png); the selected pill scrolls into view.
   5. Browse: a pan moves Sources -> Extensions - 30 (final-browse-extensions.png) and a pan back
      returns to Sources with the globe and filter actions (browse-back-final check).
  Earlier sections of this file that describe the interim hide build are history, not the current
  behaviour.

Browse and More parity: Migrate moved (27 Oct 2026, 21:03 build)
  Mihon `BrowseTab` holds two pages, Sources and Extensions, and Migrate sits on the More screen.
  Change: the Browse pill row drops Migrate (`updatePills` sets two titles, the select handler loses
  case 2, `openMigration` is deleted), and More gains a "Migrate" row between Statistics and
  Data and storage that pushes `YKMigrationViewController(context:mangas: [])`.
  Device, zero warnings, ui-lint clean:
   1. Browse shows Sources | Extensions - 30 only (browse-two-pills.png); a pan moves both ways.
   2. More shows Download queue, Categories, Statistics, Migrate, Data and storage, Settings
      (more-with-migrate.png).
   3. The Migrate row opens Migration: From Weeb Central, 104 entries in the library, and the
      checked title list (migrate-screen.png).

Tab rows and the Migrate page match Mihon 0.21.3 (27 Oct 2026, 21:15 build)
  The connected Android phone answered the reference question: adb sees bf948460 with app.mihon
  versionName 0.21.3. Its screenshots are the proof in this folder:
    mihon-0213-library.png  text tabs (catch up | ech | hanga | gallery) with the chosen tab bold
                            and a white underline; no capsules anywhere.
    mihon-0213-browse.png   three tabs, Sources | Extensions | Migrate, spread across the width,
                            each with an underline when chosen.
  Change: YKPills gained a `.tab` style (Mihon TabRow): no capsule, 15 pt label, chosen tab bold in
  textPrimary with a 3 pt underline under its label; tabs spread as equal widths when they fit and
  scroll when they do not. The library categories and the Browse pages use it; filter pills keep
  the pill style. Browse holds three swipeable pages again, and the Migrate page hosts
  YKMigrationViewController inline (new showsTopBar: false).
  Device (iPhone 11), zero warnings, ui-lint clean:
   1. Library: text tabs, chosen tab underlined, row scrolls to the chosen pill
      (library-tabs-style.png), matching mihon-0213-library.png.
   2. Browse: Sources | Extensions - 30 | Migrate spread over the width (browse-three-tabs.png),
      matching mihon-0213-browse.png.
   3. Tap Migrate, or swipe left from Extensions: the migration list shows inline, From Weeb
      Central, 104 entries, and the title checkboxes (browse-migrate-tab.png).
   4. Swipe right from Migrate returns to Extensions, then to Sources.
  Note: the reference is 0.21.3, the version on the owner's phone. PLAN pinned 0.21.2 before this
  check; any P row that differs is resolved against the phone.
  Known delta: the Migrate page draws its title rows as bordered cards. Mihon uses plain rows with
  a divider. Left as is for now.

Gallery reading mode is a three-column photo grid (27 Oct 2026, 21:24 build)
  The owner: gallery is a 3-column grid like the Instagram explore page, every page keeps its own
  aspect ratio, and no next-chapter separator appears.
  Change: `YKReaderStripView.gridColumns` (3 for gallery, 1 otherwise). `layoutGrid()` packs the
  pages to the shortest column, cell height = column width x the page ratio from `viewerNaturalSize`
  (fallback 1.4), 2 pt gaps, no outer margin. `.transition` items get a zero-size frame and no cell,
  so no separator row exists. `topItemIndex()` skips zero-height items and only stops early on the
  single-column strip, because masonry frames are not ordered by y. Pinch is off in the grid.
  Device, iPhone 11, zero warnings, ui-lint clean:
   1. Hana Bunny - Jane Doe, 17 pages, gallery mode: three columns, mixed ratios, no separator
      (gallery-grid.png).
   2. Scroll: chrome hides and the counter follows to 7 / 17.
  Open: a multi-chapter title in gallery to show the chapter end on the phone. The grid has no
  cell for a transition, so a separator cannot render.

Edit categories matches Mihon 0.21.3 (27 Oct 2026, 21:36 build)
  Reference: the connected Android phone, app.mihon 0.21.3. Its More -> Edit categories screenshot
  (mihon-0213-categories.png) has per row a drag handle, the name, a pencil and a trash can. No
  counts, no folder icon, no overflow menu, no Default row, no Add row. A floating "Add" button
  sits at the bottom right, and the top bar has back and the title only.
  Change: YKCategoryCell is that row (drag handle, 16 pt name, pencil and trash at 44 x 44 with
  accessibility labels, bare background). The count read, the folder icon, the "..." menu, the
  Default row and the in-list Add row are removed; a floating "Add" pill opens the create sheet;
  the top bar has no plus. A row tap does nothing, the pencil renames, as in Mihon.
  Device, iPhone 11, zero warnings, ui-lint clean:
   1. Edit categories: handle, name, pencil, trash per row, floating Add (categories-mihon-rows.png).
   2. The pencil opens Rename category with the field filled ("binge") (categories-pencil-rename
      check in the session log).
   3. The floating Add opens Add category with an empty field.
  Also fixed: the More header read "Mihon v0.21.2 parity"; the reference is 0.21.3.
  Note: our Add pill uses textPrimary ink; Mihon uses white on black.

Source rows carry the pin only (27 Oct 2026, 21:41 build)
  Reference: Mihon 0.21.3 on the connected phone. A Browse source row is icon, name, language and
  a pin at the right, with no Latest control (mihon-0213-browse.png). The source screen overflow
  holds one item, "Open in WebView" (mihon-0213-source-menu.png), so 0.21.3 has no Latest listing at
  all.
  Change: YKSourceRowCell hides the Latest pill and drops its accessibility action; configure() no
  longer takes a latest title or handler. The pin keeps its state and toggle.
  Device, iPhone 11, zero warnings, ui-lint clean: Browse rows show icon, name, language and the
  pin, with LAST USED, PINNED (accent pin) and MULTI sections (browse-rows-mihon.png).
  Open deltas against Mihon 0.21.3, both in this screen: Mihon has a selection checkbox at the left
  of every row and a collapse chevron on a section header; ours has neither. Section headers are
  uppercase here and title case there; the pinned pin is accent here and white there.
  The Latest listing still exists inside YKSourceSearchViewController for other callers.

Correction: the Latest control stays (27 Oct 2026, 21:44 build)
  The previous section read the landscape Browse screenshot and concluded Mihon had no Latest
  control. The portrait screen on the same phone shows the opposite: every latest-capable source
  row carries a plain-text "Latest" before the pin (mihon-0213-browse-portrait.png). The boxes in
  the landscape shot belong to a landscape rail, not row checkboxes.
  Change: the Latest pill returns, now in Mihon's shape: plain text at 15 pt in textPrimary with no
  capsule (`YKMiniPill.setPlainStyle()`), on a 44 pt hit row, with its accessibility action. The
  Browse tab labels centre in their slot and the underline tracks the label, as Mihon's TabRow does.
  Device, iPhone 11, zero warnings, ui-lint clean: rows show icon, name, language, a plain "Latest"
  and the pin; tabs read Sources | Extensions - 30 | Migrate, centred, underline under Sources
  (browse-latest-restored.png against mihon-0213-browse-portrait.png).
  Open deltas: section headers are uppercase here and title case there.

Tab row and cover badges match Mihon 0.21.3 portrait (27 Oct 2026, 21:46 build)
  Reference: mihon-0213-library-portrait.png (phone, portrait). Its category row is centred text
  tabs in equal slots, the chosen tab bold with an underline across the whole slot, and both
  weights in the theme ink. Its covers carry two badges, white for unread and lighter grey for
  downloads, with dark text.
  Change: YKPills.tab centres the label in its slot, draws the underline across the capsule, and
  keeps the theme ink for both weights. YKCoverCell draws unread as background ink on the theme
  ink (white on black in the dark theme) and downloads at 70 % of that ink.
  Device, iPhone 11, zero warnings, ui-lint clean:
   1. Library: centred text tabs, gallery bold with a full-slot underline (library-badges-mihon.png).
   2. The unread badge on Byoru - Cinderella Cr is a white pill with a dark "2", as Mihon draws it.
   3. Browse: the underline under Sources spans its third, the labels centre.
  Open deltas: Mihon shows a continue-reading play button on in-progress covers; ours needs an
  unread count and shows none in this category. Mihon's section headers are title case, ours upper.

Continue-reading disc matches Mihon 0.21.3 (27 Oct 2026, 21:49 build)
  Reference: mihon-0213-library-portrait.png. Mihon draws a small white disc with a dark play
  triangle at the bottom right of a cover that has downloaded chapters; a tile with no download
  shows none.
  Change: the play button is a circle about 30 % of the tile width (22 to 36 pt), in the theme ink
  with the background glyph, and it appears when the entry has downloaded chapters rather than
  when it has unread ones. The screen passes the action; the cell no longer gates on a badge, so a
  hidden badge preference cannot hide the button.
  Device, iPhone 11, zero warnings, ui-lint clean: the "Byoru - Cinderella Cr..." tile, the only
  one in this category with a download, carries the small disc at its bottom right
  (library-play-button.png).

Library overflow holds Mihon's three items (27 Oct 2026, 21:53 build)
  Reference: mihon-0213-library-overflow.png. The phone's library overflow is Update library,
  Update category and Open random entry, nothing else.
  Change: the "Select" and "Updates summary" rows leave the overflow. Selection starts on a long
  press, which the phone test confirms ("1 Selected"), and the update report opens from the Updates
  screen (YKUpdatesViewController), which already used the same report sheet. The two methods that
  became dead (beginSelectionMode, presentUpdatesSummary) are deleted.
  Device, iPhone 11, zero warnings, ui-lint clean: the overflow lists three items (Update library,
  Update category, Open random entry), and a long press on a cover shows "1 Selected".

Library settings dialog uses Mihon's tab row (27 Oct 2026, 21:56 build)
  Reference: mihon-0213-library-settings.png. The phone's library dialog is a bottom sheet with
  Filter | Sort | Display as centred TabRow tabs, the chosen one bold with an underline across its
  slot, then checkbox rows with no card.
  Change: the dialog's tab row uses YKPills(style: .tab) instead of capsules. The three tabs spread
  as equal thirds with the underline under the chosen one.
  Device, iPhone 11, zero warnings, ui-lint clean: Filter | Sort | Display centred, Filter bold with
  its underline, then Downloaded, Unread, Started, Bookmarked, Completed with square checkboxes
  (library-settings-tabs.png).
  Open delta: our rows keep the kit's bordered card; Mihon's rows are plain on the sheet background.
  That card-versus-plain gap applies to every settings screen, not only this dialog.

Filter rows are plain, as Mihon draws them (27 Oct 2026, 21:58 build)
  Change: YKLibraryTriStateRow drops the card (clear background, no border, no corner radius),
  keeps the 22 pt square checkbox with a 2 pt outline and a 4 pt corner, fills the mark with the
  accent for included and excluded, and draws the white check and bar on that fill. No row tint.
  Reference: mihon-0213-library-settings.png, whose filter page is plain rows with square boxes.
  Device, iPhone 11, zero warnings, ui-lint clean: Downloaded, Unread, Started, Bookmarked,
  Completed and Customized update frequency are plain rows with square boxes
  (library-filter-plain-rows.png).
  Still carded in this sheet: the Sources value row and the Reset button.

More screen matches Mihon 0.21.3 portrait (27 Oct 2026, 22:04 build)
  Reference: mihon-0213-more.png. Its More screen holds Downloaded only and Incognito mode as
  toggles (subtitles "Filters all entries in your library" and "Pauses reading history"), then
  Download queue, Categories, Statistics, Data and storage, then Settings, Support Us, About and
  Help. No top-bar action, no chevron on a row, row icons in the same ink as the title, and Migrate
  is not here because it is a Browse tab.
  Change: the top-bar gear, the Migrate row, the Share row and every row chevron are gone; the
  Incognito subtitle matches; settings icons use textPrimary.
  Device, iPhone 11, zero warnings, ui-lint clean (more-mihon-rows.png).
  Deltas kept on purpose: the header card (Youshiki, version) where Mihon shows its logo, and the
  accent-tinted toggle track.
  Correction to an earlier note in this file: the Migrate row added to More is removed again.

Updates screen matches Mihon 0.21.3 portrait (27 Oct 2026, 22:09 build)
  Reference: mihon-0213-updates.png. Its bar holds filter, calendar and refresh only; the header
  reads "Library last updated: ..." with no disclosure; sections are title case ("Today"); a row is
  cover, bold title and "• Chapter" on the second line, with a filled check for a downloaded
  chapter and a down-arrow circle for one that is not.
  Change: the overflow button and its menu are gone (Select, Updates settings, Updates summary);
  the status header draws no chevron; the unread dot moves from the title to a "• " before the
  chapter name; the downloaded check uses the theme ink; section titles are title case.
  Device, iPhone 11, zero warnings, ui-lint clean: three bar actions, title-case "Today", "• Chapter"
  second lines, theme-ink checks (updates-screen.png). A long press on a row shows "1 Selected".
  Where the removed actions live now: updates preferences sit in Settings -> Library -> Global
  update (Mihon's own home for them), selection starts on a long press, and the run report opens
  from the status header tap. Dead helpers showSettings and beginSelection are deleted.
  Open deltas: Mihon sets the last-updated line in italic and shows no "Skipped" line; our rows keep
  a hairline divider and rounded covers.

History screen matches Mihon 0.21.3 portrait (27 Oct 2026, 22:18 build)
  Reference: mihon-0213-history.png. Its bar holds two round buttons (search and remove), the
  section header is title case ("Today"), and the second line of a row carries the chapter and the
  clock time.
  Change: the custom nav row (an incognito eye plus a search/trash capsule) is replaced by the
  standard round action buttons, the incognito eye is gone (More owns that toggle), section titles
  are title case, and the row shows "Chapter N · page P · HH:mm" on one line with no clock glyph and
  no third line.
  Crash found and fixed during this pass: the old third-line stack view stayed in a constraint
  after it left the view hierarchy, so UIKit raised NSGenericException "no common ancestor" and the
  app terminated on History. The console caught it; the orphan view, its constraints and two unused
  labels are removed.
  Device, iPhone 11, zero warnings, ui-lint clean: two round bar buttons, "Today", single chapter
  line with the clock time, trash per row (history-screen.png).
  Open delta: our rows keep a hairline divider; Mihon's do not.
