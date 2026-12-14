# Youshiki code map — screen parity (read-only)

Paths are relative to `Youshiki/`. No build, no edit. Line numbers are from this tree.

## 1. Detail cover — how `refreshCover()` gets the URL

1. Model field: `YKManga.thumbnailURL: String?` (`Store/YKReadingStore.swift:13`, init `:27,34`). Library copy: `LibraryEntry.thumbnailURL` (`Store/LibraryStore.swift:13`).
2. `refreshCover()` (`Product/Detail/YKMangaDetailViewController.swift:471-500`) has two branches.
   a. A custom cover wins: `context.images.customCoverURL(mangaID:)` (`:472`) then a disk read (`:475`).
   b. Else `manga.thumbnailURL`, guarded non-empty (`:484`), goes to `context.images.image(sourceID:url:kind:.cover)` (`:491`).
3. `manga` is the stored record, not the fetch result: `apply()` sets `manga = state.mangas[mangaID]` (`:346-348`). The cover URL comes from `reading.json`.
4. Cache key: `YKImageDisk.cacheKey(sourceID:url:) = sha256Hex(sourceID + "\u{1F}" + url)` (`Store/YKImageLoader.swift:199-201`). File `Covers/<key>.img` (`:207-211`). Custom cover `CustomCovers/sha256(mangaID).img` (`:203-205` key, `:213-217` URL). Loader entry `image(sourceID:url:kind:)` `:432`; custom lookup `:511`.
5. Browse result cell: `YKMangaRowView.configure(manga:imageLoader:)` (`Product/Search/YKMangaCells.swift:126-146`). Guard `:137`, stale-request key `sourceID + "\u{1F}" + url` `:132-133`. Library cell `YKCoverCell` uses the custom cover first (`Product/Library/YKCoverCell.swift:398`), then `manga.thumbnailURL` (`:396`). The Browse source row has no cover image, only an extension icon (`Product/Browse/YKBrowseCells.swift:123-126`).
6. Loss point A, fetch overwrite: `fetchRemote()` writes `state.mangas[id] = loadedManga` (`:380`) with no merge. `decodeManga` reads only the camel-case key `thumbnailUrl` (`Engine/YKEngineAPI.swift:308`), and `text()` maps absent or empty to nil (`:475-478`). A detail response without that key erases the saved URL.
7. Loss point B, no refresh after fetch: `reloadFromStore()` (`:415-424`) runs `apply`, `rebuild` and `refreshJobs` only. `refreshCover()` runs from `refreshLocal()` (`:336`) and the cover-sheet callback (`:869`). A URL that the fetch adds shows no image until the screen reloads.
8. Safe paths, for contrast: `Store/YKLibraryUpdater.swift:1046-1048` keeps the old URL unless `forceCover`. `Product/Library/YKLibraryViewController.swift:1526` uses `?? old.thumbnailURL`. The store merge keeps the first non-nil (`Store/YKReadingStore.swift:778`), but only on backup and history merge (`:399-407`), not on `update`.

## 2. Reader progress bar — slider direction

9. `YKReaderChromeView` sets no direction. `setPages` sets `minimumValue = 1`, `maximumValue = total`, `value = current` (`Product/Reader/YKReaderChromeView.swift:262-271`). Slider declared `:88`, page row `:79-80`, row build `:190`.
10. No `semanticContentAttribute` sits on the slider or its row. In the whole tree the attribute appears only at `App.swift:68,227` (window, from `YKLocalization.isRightToLeft`) and `Product/Reader/YKReaderChapterNavigator.swift:99`.
11. Consequence: the slider mirrors with the app language only, not with the reading mode. A right-to-left pager in a left-to-right UI keeps a left-to-right slider. [INFERENCE from items 9 and 10]
12. RTL reading-mode storage: global key `pref_default_reading_mode_key` (`Product/Reader/YKReaderSettings.swift:264`, default 2 = rightToLeft at `Product/Reader/YKReaderSettings+App.swift:71`). Per series: `mangaOptions["reader.mode"]` (`YKReaderSettings.swift:329`) or `viewerFlags & 0x7` (`YKReaderSettings+App.swift:65-67`). Resolution `YKReaderSettings+App.swift:69-74`, `YKReaderSettings.swift:484`. Enum value `rightToLeft = 2`, `isRightToLeft` (`YKReaderSettings.swift:10,17`).
13. Places that need a direction flip:
    1. `YKReaderChromeView.setPages` `:266-269`, value or attribute.
    2. Chrome chevrons `:79-80` and their handlers `Product/Reader/YKReaderViewController.swift:98-99`.
    3. `YKReaderViewController.seek(toPage:)` `:733-750`, `pageIndex = number - 1`.
    4. Page feed to chrome: `updateChrome` `:1075-1077`, `setChromeVisible` `:1103`.
    5. Chapter navigator flips only the horizontal panel (`YKReaderChapterNavigator.swift:98-99`). The side panel and `onLeft` never flip (`:169-176`).
14. Already correct, do not change: tap zones (`Product/Reader/YKReaderNavigation.swift:106-107`), pager slot mirror (`YKReaderFeed.swift:257-266`, `YKReaderPagerView.swift:61-66`), zoom pan (`YKReaderPagerView.swift:239`), swipe-back blocked in RTL (`YKReaderViewController.swift:1933`).

## 3. Reader chapter arrows

15. Wiring: `chrome.onPreviousPage` (`YKReaderViewController.swift:98`) → `goToPreviousPage()` (`:723-731`). `chrome.onNextPage` (`:99`) → `goToNextPage()` (`:713-721`). Closures declared `YKReaderChromeView.swift:66-67`.
16. `goToNextPage` calls `pager.advance()` or `strip.scrollPage(1)`. `advance` → `move(by: 1)` → `show(itemIndex:)` (`YKReaderPagerView.swift:226-257`). It cannot leave the chapter. At the last page a transition card shows, but `viewerDidDisplay` returns early on a transition item (`YKReaderViewController.swift:608-611`). Activation needs a tap: `viewerDidActivate` `:668` → `activate` `:752`.
17. `goToPreviousPage` is `if pager.retreat() { return }` with no else (`:727`). At page 1 the tap does nothing: no earlier chapter and no chrome reveal.
18. Chapter transitions live here:
    - chapter list `chapters` (`:14`), current index `chapterIndex` (`:15`);
    - index writes `prepareFeed` `:392-393`, `adopt` `:767`, `switchChapter` `:780`;
    - next or previous chapter `destinationChapter(for:)` `:822-829`;
    - the move `switchChapter(to:pageIndex:atLastPage:)` `:778-817`;
    - preload `preload(destination:)` `:831`, `preloadAdjacent()` `:843`;
    - chapter list UI `showMoreMenu` item `:1166-1169`, `showChapterNavigator()` `:1496-1517`.
19. Gap: no method steps to the previous or next chapter from a chrome arrow. `destinationChapter` has three callers only: `activate`, `preload`, `viewerTransitionView` (`:481`).

## 4. Chapter download progress

20. Track and fill: `progressTrack` and `progressFill` (`Product/Detail/YKDetailComponents.swift:475-476`). Track hidden at build (`:518`), fill width constraint `:543`, height 3 pt (`:555-558`). Fill width = `progressTrack.bounds.width * progressFraction` in `layoutSubviews` (`:639-644`).
21. Cell feed: `configure(item:display:job:isChosen:isLocal:)` (`:572-627`). Progress reads `job?.totalPages` and `job?.completedPages` (`:598-599`). The track shows only for `.downloading` (`:602-604`). `.notDownloaded`, `.queued`, `.paused`, `.failed` and `.downloaded` never show a bar (`:590-620`).
22. Detail feed: `.ykDownloadsChanged` observer (`YKMangaDetailViewController.swift:145-146`) → `downloadsChanged()` (`:160-162`) → `refreshJobs()` (`:426-444`). That call reads `context.downloads.jobs()` (`:434`), filters by `$0.manga.id == mangaID` (`:436`), reads `downloadedChapterIDs()` (`:435`), then maps `applyJob` (`:443-469`). Cell call site `:1454`.
23. Manager: `YKDownloadJob` fields and states (`Store/YKDownloadManager.swift:10-39`). A new job has `totalPages = 0` (`:30-31`). `updateProgress` sets `totalPages` only when `total > 0` (`:931`) and announces at most once per second per chapter (`:933-939`). `announce()` posts `.ykDownloadsChanged` (`:1196-1198`).
24. Why a bar stays hidden or at zero:
    1. `totalPages == 0` before the first page list: fraction 0, the row reads "Preparing download" (`:604`).
    2. `.queued`: the track is hidden before the switch (`:588`), so a queued chapter shows a clock icon only.
    3. `downloadedChapterIDs` takes priority over the job (`:454-458`), so a complete row shows a check, never a bar.
    4. The job map is filtered by manga id (`:436`). A chapter queued under another manga identity never matches and reads `.notDownloaded`.
    5. `refreshJobs` swallows a read error (`:444`), so rows keep their old state.
    6. The 1 s write throttle (`:934`) makes short chapters jump from 0 to complete.
    7. `configure` calls `setNeedsLayout()` (`:626`), so a reused cell recovers on the next pass. Before layout the fill constant is 0 (`:641-642`).

## 5. Categories

25. Sheet: `YKCategoriesSheet` (`Product/Detail/YKDetailSheets.swift:556`). Init `:561-568` sorts by `order`. Empty note `:575`. Check rows `:582-584`. Save writes the full set `:597`. It selects and saves only.
26. Where it opens: `editCategories()` (`YKMangaDetailViewController.swift:814-834`). When the title is not in the library it calls `addToLibrary()` instead (`:815-817`).
27. Add to Library does not open the sheet: `addToLibrary` (`:699-737`) only applies the global `default_category` (`defaultCategoryID` `:805-810`, write `:723-731`).
28. Store API: `context.reading.update { state in ... }` (`Store/YKReadingStore.swift:301-305`). State fields `categories` and `categoryIDs` (`:221-223`), type `YKCategory` (`:204-210`). `validate` rejects an unknown or duplicate category id (`:747-752`).
29. Create, rename and delete exist, but only in the Library manager `Product/Library/YKCategoriesViewController.swift`: `presentCreate` `:217`, `create` `:226`, `presentRename` `:250`, `rename` `:259`, `delete` `:290`, implicit Default row `:39,168-171`, drag reorder `:36-41`.
30. Missing against Mihon's category dialog: no create row inside the dialog, no rename, no delete, no Default row, no auto-open after Add to Library. Selection saves once, so an id removed elsewhere is dropped silently (`YKDetailSheets.swift:597`).

## 6. Files for each screen

31. Library: `Product/Library/YKLibraryViewController.swift`, `YKLibraryModel.swift`, `YKLibrarySheets.swift`, `YKCategoriesViewController.swift`, `YKCoverCell.swift`, `Store/LibraryStore.swift`.
32. Updates: `Product/Updates/YKUpdatesViewController.swift`, `YKUpcomingUpdatesViewController.swift`, `YKChapterDiff.swift`, `YKUpdatesSupport.swift`, `Store/YKLibraryUpdater.swift`.
33. History: `Product/History/YKHistoryViewController.swift`.
34. Browse: `Product/Browse/YKBrowseViewController.swift`, `YKBrowseCells.swift`, `YKSourcesFilterViewController.swift`, `Product/Search/YKSourceSearchViewController.swift`, `YKMangaCells.swift`, `YKFiltersSheet.swift`, `YKSourcePreferencesViewController.swift`, `YKSourceWebViewController.swift`, `YKGlobalSearchViewController.swift`.
35. Extensions: `Product/Store/YKExtensionsViewController.swift`, `YKExtensionComponents.swift`, `YKExtensionDetailViewController.swift`, `YKExtensionSettings.swift`, `YKExtensionTrustSheet.swift`, `YKExtensionAddStoreSheet.swift`, `YKExtensionStoresViewController.swift`, `YKExtensionEngine.swift`, `ExtensionInstaller.swift`, `Store/ExtensionStore.swift`, `ExtensionIndex.swift`.
36. Detail: `Product/Detail/YKMangaDetailViewController.swift`, `YKMangaDetailModel.swift`, `YKDetailComponents.swift`, `YKDetailSheets.swift`, `YKMigrationViewController.swift`, `YKMigrationModel.swift`, `YKNotesAndMetadata.swift`.
37. Reader: `Product/Reader/YKReaderViewController.swift`, `YKReaderChromeView.swift`, `YKReaderSettings.swift`, `YKReaderSettings+App.swift`, `YKReaderSettingsSheet.swift`, `YKReaderPageSource.swift`, `YKReaderPagerView.swift`, `YKReaderPageView.swift`, `YKReaderStripView.swift`, `YKReaderNavigation.swift`, `YKReaderFeed.swift`, `YKReaderEffects.swift`, `YKReaderAnimation.swift`, `YKReaderTransitionView.swift`, `YKReaderChapterNavigator.swift`, `YKReaderText.swift`.
38. Settings hub: `Product/Settings/YKMoreViewController.swift` (More tab, `Product/AppShell/YKAppShellViewController.swift:108`) and `YKSettingsViewController.swift` (Settings list, pushed at `YKMoreViewController.swift:74` and `:103`).
39. General, Appearance, Library settings, Reader settings, Downloads settings: one screen class, `Product/Settings/YKSettingsDetailViewController.swift`, driven by `YKSettingsCatalog.swift` (groups `:15-16`, sections `:176-179`). Helpers `YKSettingsComponents.swift`, `YKSettingsSheets.swift`, `YKSettingsModel.swift`, `YKCustomizeTabsSheet.swift`, `YKSettingsNavigation.swift`.
40. Backup: `Product/Backup/YKBackupViewController.swift`, `YKBackupWire.swift`, `Store/YKBackupService.swift`.
41. Security: `Product/Security/YKSecurityViewController.swift`, `YKAppLockController.swift`, `YKAppLockSecretStore.swift`, `YKAppLockViews.swift`, `YKBiometry.swift`, `YKSecurityPolicy.swift`, `YKNotificationPrivacy.swift`, `Policy/YoushikiPolicy.swift`.
42. Tracking: `Product/Tracking/YKTrackingViewController.swift`, `YKTrackingSettingsViewController.swift`, `YKTrackingLoginSheet.swift`, `YKTrackingSearchViewController.swift`, `YKTrackingUI.swift`, `YKTrackingModels.swift`, `YKTrackingAuth.swift`, `YKTrackingPolicy.swift`, `YKTrackerSession.swift`, `YKTrackerProvider.swift`, `Store/YKTrackingService.swift`.
43. Insights: no screen has this name. The nearest surface is `Product/Statistics/YKStatisticsViewController.swift` (title "Statistics" `:39`, pushed from `YKMoreViewController.swift:94-97`, dispatch `YKSettingsNavigation.swift:41-42`). Treat "Insights" as unmapped until a reference screen names it.
44. Shared shell every screen inherits: `DesignSystem/YKSheet.swift`, `YKTopBar.swift`, `YKControls.swift`, `YKTabShell.swift`, `YKTokens.swift`, `YKScroll.swift`, `YKEmptyStateView.swift`.
