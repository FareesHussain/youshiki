# Mihon reference behavior — 5 screens (pinned 0.21.2)

Read-only. Source root `/tmp/mihon-0.21.2`. Path prefixes:
`A/` = `app/src/main/java/eu/kanade/`, `M/` = `app/src/main/java/mihon/`,
`D/` = `data/src/main/`, `S/` = `source-api/src/main/kotlin/eu/kanade/tachiyomi/`.

## 1. Reader bottom bar — chapter arrows and page seek

1. One bottom block holds two rows: the chapter row first, the four-button bar second. `A/presentation/reader/appbars/ReaderAppBars.kt:149-162` builds the horizontal navigator, `:163-175` places `ReaderBottomBar` under it.
2. The bar spreads four equal buttons: reading mode, orientation, crop toggle, settings. `A/presentation/reader/appbars/ReaderBottomBar.kt:32-36`, `:38-64`. The crop icon flips between Crop and CropOff (`:52-57`).
3. Arrow position never mirrors. The button row forces left-to-right: `A/presentation/reader/components/ChapterNavigator.kt:176`.
4. Left button takes `enabled = if (isRtl) enabledNext else enabledPrevious` and swaps its action; its icon stays `SkipPrevious` (`:184-192`). Right button takes the other pair; icon stays `SkipNext` (`:230-238`). In RTL the left arrow goes to the next chapter and the right arrow to the previous one.
5. Enabled state comes only from a loaded neighbour: `enabledNext = state.viewerChapters?.nextChapter != null` (`A/tachiyomi/ui/reader/ReaderActivity.kt:493`), `enabledPrevious = ...prevChapter != null` (`:495`).
6. A disabled arrow keeps its plate colour and dims only the icon: `disabledContainerColor = backgroundColor` (`ChapterNavigator.kt:110-113`).
7. Arrow destination is page 1 of the target chapter: the click awaits the model, then calls `moveToPageIndex(0)` (`ReaderActivity.kt:670-686`), which moves the viewer to `pages[0]` (`:659-664`).
8. The model repeats the guard and returns early when that neighbour is null (`A/tachiyomi/ui/reader/ReaderViewModel.kt:764-775`). It raises `isLoadingAdjacentChapter` for a blocking dialog (`:440-461`, wired at `ReaderActivity.kt:203-206`).
9. The seek control exists only for two or more pages: `totalPages > 1` (`ChapterNavigator.kt:80-91`). Track is `1f..totalPages`, steps are `totalPages - 2`, value is `currentPage`.
10. The slider value is 1-based. Page index = value - 1 (`ChapterNavigator.kt:115`), then `moveToPageIndex` (`ReaderActivity.kt:498-504`).
11. Only the slider mirrors. Direction comes from `isRtl` (`ChapterNavigator.kt:173`) and wraps the slider row alone (`:197`). In RTL page 1 sits at the right edge and the value grows leftward. [INFERENCE from RTL mirroring]
12. Number placement: current page sits at `CenterEnd` of a fixed box with the total drawn transparent behind it to stop jitter (`:206-210`); the total repeats at the trailing end (`:222`). In RTL the current page reads on the right of the pill and the total on the left.
13. A haptic tick fires per page while dragging (`:95-101`).
14. `currentPage` is 1-based, written on every page change (`ReaderViewModel.kt:654-657`, field `:1112`). `totalPages` is the chapter page count or `-1` (`:1125-1126`).
15. Vertical variant: both arrows rotate 90° (`ChapterNavigator.kt:271-276`, `:307-315`), the seek control is a `VerticalSlider` (`:291-299`), and its side comes from `verticalNavigatorOnLeft` (`ReaderActivity.kt:484-489`, `ReaderAppBars.kt:103-106`).

Map: Youshiki code map items 9-16. Symbols `YKReaderChromeView.setPages` (`YKReaderChromeView.swift:262-271`), chevrons `:79-80`, handlers `YKReaderViewController.swift:98-99,713-731`, `seek(toPage:)` `:733-750`. Gap at items 18-19: no chrome arrow reaches an adjacent chapter, and `goToPreviousPage` has no else branch.

## 2. Chapter download control

1. One composable switches on `Download.State` (`A/presentation/manga/components/ChapterDownloadIndicator.kt:59-82`).
2. There are five states only: NOT_DOWNLOADED, QUEUE, DOWNLOADING, DOWNLOADED, ERROR (`A/tachiyomi/data/download/model/Download.kt:67-73`). There is no paused state. Pausing rewrites DOWNLOADING to QUEUE (`A/tachiyomi/data/download/Downloader.kt:201-207`).
3. Not downloaded: outline download-circle glyph, `onSurfaceVariant` tint, half alpha, tap starts, long-press starts now (`ChapterDownloadIndicator.kt:86-110`, handlers `:97-98`, alpha `:100`).
4. Queued: indeterminate ring, transparent track, amplitude 0 so it reads as waiting (`:136-148`, amplitude `:146`). Long-press cancels, tap opens the menu (`:127-128`); the menu holds Start downloading now and Cancel (`:166-180`). A download-arrow glyph sits in the middle (`:182-186`).
5. Downloading: same ring, determinate once progress is above 0 (`:136-137`), animated to `progress / 100f` (`:149-155`), with the wave amplitude animated (`:162`). Progress 0 stays indeterminate (`:137`).
6. Downloaded: filled check circle. Tap and long-press both open a one-item menu with Delete (`:192-225`).
7. Failed: error glyph in `colorScheme.error`. Tap and long-press both retry (`:228-251`).
8. Geometry: 26 dp glyph, 2 dp stroke, 1 dp inner padding, 7 dp wavelength, 0.6 amplitude, 0.25 track alpha, 48 dp hit box (`:273-282`, `:88`).
9. Chapter progress is the mean of page progress (`Download.kt:61-65`). One page reports `100 * bytesRead / contentLength`, or -1 when the length is unknown (`S/source/model/Page.kt:43-49`).
10. `progressFlow` averages the page flows, drops duplicates, debounces 50 ms, and gives 0 before pages load (`Download.kt:50-59`).
11. The screen collects that flow per manga id and stores it by chapter id (`A/tachiyomi/ui/manga/MangaViewModel.kt:307-312`), reads it with `getDownloadProgress`, default 0 (`:586-588`), and passes it to the row (`A/presentation/manga/MangaScreen.kt:768`).
12. The stored progress is removed for every non-downloading status, so a stale bar cannot survive (`MangaViewModel.kt:579-583`).
13. Row state order: live queue status, then the downloaded set, else not downloaded (`MangaViewModel.kt:590-608`). Status overrides drop on the two terminal states (`:568-584`).
14. Tap results: START, START_NOW, CANCEL, DELETE (`ChapterDownloadIndicator.kt:44-49`), applied at `MangaViewModel.kt:713-736`.

Map: Youshiki code map items 20-24. Symbol `configure(item:display:job:isChosen:isLocal:)` (`YKDetailComponents.swift:572-627`) plus the fill in `layoutSubviews` (`:639-644`). Item 24.1 is the one to copy: `totalPages == 0` reads "Preparing download", not an empty bar.

## 3. Category dialog and the add-to-library path

1. Dialog is `ChangeCategoryDialog` (`A/presentation/category/components/CategoryDialogs.kt:189-296`).
2. A title, a scrolling column of rows, and one confirm row. Title is "Move to category" (`:250`); the column scrolls (`:252-255`).
3. Empty case: no rows at all. A different dialog shows the "no categories" text and one button, Edit categories, which opens the manager (`:194-215`).
4. One row per category. The whole row is clickable, with a checkbox at the start and the name after it (`:256-290`; box `:279-283`, name `:287`).
5. Plain rows use `Checkbox`. Rows that carry an Include/Exclude/None value use `TriStateCheckbox` (`:272-283`). One tap cycles `it.next()` (`:257-264`).
6. Confirm row order: Edit, flexible space, Cancel, OK (`:222-247`).
7. Edit closes the dialog and opens the category manager (`:223-227`; navigation `A/tachiyomi/ui/manga/MangaScreen.kt:192`).
8. Cancel closes with no write (`:229-231`).
9. OK closes, then reports the included ids and the excluded ids (`:232-244`).
10. Default is never a row. The row list strips the system category (`MangaViewModel.kt:515-517`; system means id 0, `/tmp/mihon-0.21.2/domain/src/main/java/tachiyomi/domain/category/model/Category.kt:12`).
11. Manager screen: title Edit categories (`A/presentation/category/CategoryScreen.kt:45`), empty text (`:57-62`), rows in `ReorderableItem` with drag reorder writing the new index (`:86-119`).
12. Manager row: drag handle, name, Edit icon, Delete icon. A row tap renames (`A/presentation/category/components/CategoryListItem.kt:32-66`).
13. New category is an extended FAB with an Add icon and the label "Add" (`CategoryScreen.kt:51-55`, `A/presentation/category/components/CategoryFloatingActionButton.kt:26-36`). Its dialog is `CategoryDialogs.kt:37-95`. Delete asks first (`:159-186`).
14. Add to Library calls `toggleFavorite` (`A/tachiyomi/ui/manga/MangaScreen.kt:119-126`). The Edit-categories entry stays null until the title is in the library (`:156`).
15. `toggleFavorite` branches in this order: a configured default category means favourite and move there; default id 0 or no categories means favourite and stay in Default; else open the dialog (`MangaViewModel.kt:436-455`).
16. Dialog OK calls `moveMangaToCategoriesAndAddToLibrary` (`A/tachiyomi/ui/manga/MangaScreen.kt:193-195`), which writes the categories first and favourites second (`MangaViewModel.kt:530-542`). The write replaces the whole set (`:549-552`, `:560-562`).
17. Default category is a preference, not a row: `defaultCategory`, default -1 (`/tmp/mihon-0.21.2/domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt:130`), chosen as the first entry of a list in Settings → Library (`A/presentation/more/settings/screen/SettingsLibraryScreen.kt:71-93`), cleared when its category is deleted (`/tmp/mihon-0.21.2/domain/src/main/java/tachiyomi/domain/category/interactor/DeleteCategory.kt:30-33`).

Map: Youshiki code map items 25-30. Symbols `YKCategoriesSheet` (`YKDetailSheets.swift:556-597`) and `addToLibrary` (`YKMangaDetailViewController.swift:699-737`, `editCategories` `:814-834`). Missing in Youshiki per item 30: no create row, no rename, no delete, no Default row, no auto-open after Add to Library.

## 4. Manga detail cover — merge and keep the stored URL

1. A detail fetch merges through `UpdateMangaFromRemote.awaitUpdateFromSource` (`M/domain/source/interactor/UpdateMangaFromRemote.kt:89-152`).
2. The response cover becomes null when it is missing or empty: `remoteManga.thumbnail_url?.takeIf { it.isNotEmpty() }` (`:123`).
3. A null cover must not bump the cache stamp: `coverLastModified = null` when the URL is null or empty (`:108-110`).
4. An unchanged URL also keeps the stamp on a background fetch (`:111`). A manual fetch bumps it (`:117-120`).
5. A custom cover survives: the cache entry drops but the stamp does not move (`:113-116`).
6. The database keeps the stored column on null: `remote_cover = coalesce(:remoteCover, remote_cover)` (`D/sqldelight/tachiyomi/data/manga.sq:263`). The cover stamp uses the same rule (`:266`).
7. The repository passes the nullable URL straight to that query (`D/java/tachiyomi/data/manga/MangaRepositoryImpl.kt:233`).
8. First sight of a title outside the library: `insertNetworkManga` takes fresh details only when the cover is not blank (`MangaRepositoryImpl.kt:214-222`), and the SQL says a library entry keeps what the user has (`manga.sq:271-273`).
9. After the write the caller re-reads the row and returns it (`M/domain/source/interactor/UpdateMangaFromRemote.kt:76-78`), so the screen shows the merged value.
10. The model copy helper states the same rule: `val thumbnailUrl = other.thumbnail_url ?: thumbnailUrl` (`A/domain/manga/model/Manga.kt:64`).
11. Net effect: a detail response without a cover changes no URL and no cached file. The cover stays.

Map: Youshiki code map items 1-8. Symbol `refreshCover()` (`YKMangaDetailViewController.swift:471-500`) fed by `apply()` (`:346-348`). Loss point A is the exact defect to remove: `fetchRemote()` overwrites with `state.mangas[id] = loadedManga` (`:380`) and no merge.

## 5. Chapter row layout

1. Row wrapper is a swipeable box with a 56 dp swipe threshold (`A/presentation/manga/components/MangaChapterListItem.kt:84-91`, `:240`).
2. Row padding: 16 start, 12 top, 8 end, 12 bottom (`:99`).
3. A leading content column takes the remaining width (`:101-102`).
4. Title line order: unread dot when unread, bookmark glyph when bookmarked, then the title (`:111-137`). The bookmark sits before the title, not at the row end.
5. The unread dot is 8 dp and primary-tinted (`:111-119`). The bookmark is capped to the title height minus 2 dp (`:120-128`).
6. Subtitle line: date, read progress, scanlator, joined by dot separators (`:140-172`).
7. The download control is the only trailing child, with 4 dp start padding (`:174-180`).
8. There is no overflow button on the row. Row actions are: tap reads (`:96`), long-press starts selection (`:97`), plus the two swipes (`:84-91`).
9. Swipe actions: toggle read, toggle bookmark, download, disabled. The download glyph follows the state (`:193-214`).
10. Selection actions live in the screen-bottom action bar, not in the row (`A/presentation/manga/components/MangaBottomActionMenu.kt:70-181`).
11. The control is enabled only when nothing is selected and the source is remote (`A/presentation/manga/MangaScreen.kt:766-768`).
12. Read rows dim: title at `DISABLED_ALPHA`, subtitle mixes `DISABLED_ALPHA` and `SECONDARY_ALPHA` (`:135`, `:143`).

Map: Youshiki code map has no row-layout entry. Nearest symbol is the cell `configure(item:display:job:isChosen:isLocal:)` (`YKDetailComponents.swift:572-627`), which builds the same row. Add a row-layout entry to the map at `YKDetailComponents.swift:475-476,572-627`. Order to restore: bookmark before the title, download last, no per-row overflow.
