# Mihon 0.21.2 — user-visible feature inventory (iOS parity checklist)

Root: `/tmp/mihon-0.21.2`. All paths are relative to it.

---

## 1. Routes and screens

### 1.1 Top-level shell

`HomeScreen` (Voyager) holds a `TabNavigator` of 5 tabs, persisted under key `HomeTabs`. Root tab is Library. Back from any other tab returns to Library. Tablet (>= 720dp or per `tablet_ui_mode`) uses a navigation rail instead of the bottom bar.

| Feature | Exact options / defaults | Source path |
|---|---|---|
| Shell + tab list | Library, Updates, History, Browse, More; start tab Library; back → Library | `app/src/main/java/eu/kanade/tachiyomi/ui/home/HomeScreen.kt` |
| Library tab | index 0; re-tap opens library settings sheet | `app/src/main/java/eu/kanade/tachiyomi/ui/library/LibraryTab.kt` |
| Updates tab | index 1; badge = unseen update count when `library_show_updates_count`; re-tap → download queue | `app/src/main/java/eu/kanade/tachiyomi/ui/updates/UpdatesTab.kt` |
| History tab | index 2; re-tap → resume last read chapter (snackbar "no next chapter" if none) | `app/src/main/java/eu/kanade/tachiyomi/ui/history/HistoryTab.kt` |
| Browse tab | index 3; 3 sub-tabs: Sources, Extensions, Migrate; badge = extension updates; re-tap → global search | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/BrowseTab.kt` |
| More tab | index 4; re-tap → Settings | `app/src/main/java/eu/kanade/tachiyomi/ui/more/MoreTab.kt` |
| More screen items | Downloaded only switch, Incognito switch, Download queue (state + count), Categories, Statistics, Data and storage, Settings, Support us, About, Help link | `app/src/main/java/eu/kanade/presentation/more/MoreScreen.kt` |
| Bottom bar visibility | Hidden while library/updates selection mode is active | `app/src/main/java/eu/kanade/tachiyomi/ui/library/LibraryTab.kt` |
| State banners | Indexing, Downloaded only, Incognito; status-bar tint follows banner | `app/src/main/java/eu/kanade/presentation/components/Banners.kt` |
| Screen transitions | Shared-axis X slide; forward on push, reverse on pop | `app/src/main/java/eu/kanade/presentation/util/Navigator.kt` |
| App migration gate | Blocks UI with migrating screen until DB/migrator release | `app/src/main/java/eu/kanade/presentation/more/AppMigratingScreen.kt` |

### 1.2 Pushed screens

| Screen (route class) | Entry point | Actions | Loading / empty / error | Source path |
|---|---|---|---|---|
| `MangaScreen(mangaId, fromSource)` | Library item, history cover, update cover, search result, migrate dialog, upcoming item, notification/deep link | Add/remove library (long-press = edit categories), fetch-interval edit, tracking sheet, open in WebView (long-press = copy URL), share, download menu, edit categories, migrate, notes, tag search/copy, search (local/global), cover dialog, chapter list actions | `LoadingScreen`; chapter list may be empty; fetch errors → snackbar (`no_chapters_error` or formatted message) | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/MangaScreen.kt` |
| Reader | Chapter tap, continue-reading, notification, deep link | Full reader (see §3) | Initial load spinner; error → toast + finish | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/ReaderActivity.kt` |
| `CategoryScreen` | More, library settings, edit-categories dialogs | Create, rename, delete, drag-reorder | `LoadingScreen` | `app/src/main/java/eu/kanade/tachiyomi/ui/category/CategoryScreen.kt` |
| `DownloadQueueScreen` | More, updates re-tap, manga download | Sort (upload date new/old, chapter number asc/desc), drag reorder, pause/resume, cancel all, per-item cancel/retry/move to top/bottom | `EmptyScreen` "no downloads" | `app/src/main/java/eu/kanade/tachiyomi/ui/download/DownloadQueueScreen.kt` |
| `StatsScreen` | More | Read-only 4 sections (see §8) | `Loading` state | `app/src/main/java/eu/kanade/tachiyomi/ui/stats/StatsScreen.kt` |
| `SettingsScreen(destination)` | More, manga tracking redirect, onboarding | Nested navigator: Main → category screens; destinations About / DataAndStorage / Tracking; two-pane on tablet | — | `app/src/main/java/eu/kanade/tachiyomi/ui/setting/SettingsScreen.kt` |
| `SettingsMainScreen` | — | 10 rows: Appearance, Library, Reader, Downloads, Tracking, Browse, Data and storage, Security, Advanced, About (+ version subtitle); search action | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsMainScreen.kt` |
| `SettingsSearchScreen` | Settings search action | Search across all settings; result jumps to and highlights the preference | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsSearchScreen.kt` |
| `SettingsAppearanceScreen` | Settings | Theme mode, app theme, AMOLED, language, tablet UI, date format, relative time, images in description | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsAppearanceScreen.kt` |
| `SettingsLibraryScreen` | Settings | Edit categories, default category, categorized display settings, update interval/restrictions/categories/metadata/smart update, tab badge, swipe actions, duplicate-read marking, missing-chapter indicators | Category list empty → dialog handles | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsLibraryScreen.kt` |
| `SettingsReaderScreen` | Settings | All `ReaderPreferences` keys (see §3.1) | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsReaderScreen.kt` |
| `SettingsDownloadScreen` | Settings | WiFi only, CBZ, split tall images, concurrent sources/pages, delete-chapter group, auto-download group, download-ahead group | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsDownloadScreen.kt` |
| `SettingsTrackingScreen` | Settings; manga screen when no tracker logged in | Auto-update switch, auto-update-on-mark-read, 9 services login/logout, enhanced services, help action | Login dialog: input error state, processing state | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsTrackingScreen.kt` |
| `SettingsBrowseScreen` | Settings | Hide in library, extension stores (count), allowed content warnings, apply to installed, info | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsBrowseScreen.kt` |
| `SettingsDataScreen` | Settings, More | Storage location picker, storage usage, create/restore backup, auto-backup interval, clear chapter cache, auto-clear cache, CSV export with column selection | Toasts for invalid location / backup running / restore running | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsDataScreen.kt` |
| `SettingsSecurityScreen` | Settings | Biometric lock, lock-when-idle, hide notification content, secure screen mode, Firebase crashlytics/analytics (only if telemetry build) | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsSecurityScreen.kt` |
| `SettingsAdvancedScreen` | Settings | Dump crash logs, verbose logging, debug info, onboarding guide, notification settings, battery optimisation, data (invalidate cache / clear database), network (cookies, WebView data, DoH, user agent), library (refresh covers, reset viewer flags, update titles, non-ASCII filenames, chapter name hash), reader (hardware bitmap threshold, display profile), extensions (installer, revoke trust) | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsAdvancedScreen.kt` |
| `AboutScreen` | Settings, More | Version (tap copies debug info), check for updates (progress + no-update/EOL toasts), What's new, licenses, privacy policy, website/Discord/GitHub links | Update check spinner | `app/src/main/java/eu/kanade/presentation/more/settings/screen/about/AboutScreen.kt` |
| `OpenSourceLicensesScreen` | About | License list | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/about/OpenSourceLicensesScreen.kt` |
| `AppLanguageScreen` | Appearance | Per-app language list + Default | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/appearance/AppLanguageScreen.kt` |
| `CreateBackupScreen` | Data and storage | 10 checkboxes (library, chapters, track, history, categories, non-library settings, app settings, extension stores, source settings, private settings); Create action enabled when `canCreate()` | MIUI warning banner; backup-in-progress toast | `app/src/main/java/eu/kanade/presentation/more/settings/screen/data/CreateBackupScreen.kt` |
| `RestoreBackupScreen(uri)` | Data and storage, file intent | 5 checkboxes (library, categories, app settings, extension stores, source settings); restore action; error handling | Invalid/failed backup → error screen with message | `app/src/main/java/eu/kanade/presentation/more/settings/screen/data/RestoreBackupScreen.kt` |
| `ClearDatabaseScreen` | Advanced | Multi-select sources with non-library manga; select all / invert; delete with "keep read manga" switch | `LoadingScreen`; empty → "database clean" | `app/src/main/java/eu/kanade/presentation/more/settings/screen/advanced/ClearDatabaseScreen.kt` |
| `DebugInfoScreen` | Advanced | Worker info, backup schema, app info, device info (copyable) | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/debug/DebugInfoScreen.kt` |
| `WorkerInfoScreen` | Debug info | WorkManager job list | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/debug/WorkerInfoScreen.kt` |
| `BackupSchemaScreen` | Debug info | Backup proto schema text | — | `app/src/main/java/eu/kanade/presentation/more/settings/screen/debug/BackupSchemaScreen.kt` |
| `ExtensionStoresScreen(url?)` | Settings > Browse, Extensions overflow, deeplink | Add store by index URL, refresh, delete, copy index URL, open website/Discord | `LoadingScreen`; create dialog: processing/error/already-exists | `app/src/main/java/eu/kanade/presentation/more/settings/screen/browse/ExtensionStoresScreen.kt` |
| `SourcesFilterScreen` | Sources actions | Language multi-select, show only pinned?, hide-in-library | — | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/source/SourcesFilterScreen.kt` |
| `GlobalSearchScreen(query, filter)` | Sources action, Browse re-tap, library no-result, deeplink | Search all sources; per-source filter; toggle show-only-results; open source; open manga | `LoadingScreen`; per-source loading/error states | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/source/globalsearch/GlobalSearchScreen.kt` |
| `BrowseSourceScreen(sourceId, listingQuery)` | Sources item, global search source | Listing, search, filters, refresh (pull), open manga (long-press = duplicates dialog), open in WebView, source settings, local-source help | `LoadingScreen`; empty list; error snackbar | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/source/browse/BrowseSourceScreen.kt` |
| `SourcePreferencesScreen(sourceId)` | Browse source, extension details | Hosts extension's own preference screen | — | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/extension/details/SourcePreferencesScreen.kt` |
| `ExtensionDetailsScreen(pkgName)` | Extensions list | Enable/disable all sources, per-source toggle, incognito per source, clear cookies, uninstall, per-source preferences | Loading; uninstalled → pops | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/extension/details/ExtensionDetailsScreen.kt` |
| `ExtensionFilterScreen` | Extensions overflow | Filter by language, content warning, show only updates/installed | — | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/extension/ExtensionFilterScreen.kt` |
| `MigrateMangaScreen(sourceId)` | Migrate sub-tab source | Select manga to migrate; search; selection mode | Loading; empty | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/migration/manga/MigrateMangaScreen.kt` |
| `MigrateSearchScreen(mangaId)` | Migrate dialog, manga | Select destination source; per-source search | Loading | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/migration/search/MigrateSearchScreen.kt` |
| `MigrateSourceSearchScreen(manga, sourceId, query)` | Migrate search | Results for one source; open in WebView; long-press → manga | Loading | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/migration/search/MigrateSourceSearchScreen.kt` |
| `MigrationConfigScreen(mangaIds)` | Library bulk, manga screen | Source picker with obey/most-chapters ordering, select all/none/pinned/disabled, drag order; options: chapters, categories, custom cover, notes, remove download, deep search, extra query | Loading | `app/src/main/java/mihon/feature/migration/config/MigrationConfigScreen.kt` |
| `MigrationListScreen(mangaIds, extraSearchQuery)` | Migration config | Live migration with per-item progress dialog, exit confirmation, match override | Progress/exit dialogs | `app/src/main/java/mihon/feature/migration/list/MigrationListScreen.kt` |
| `UpcomingScreen` | Updates calendar action | Calendar month paging, day jump, list grouped by date, filter by category, help link | `LoadingScreen` in filter sheet | `app/src/main/java/mihon/feature/upcoming/UpcomingScreen.kt` |
| `SupportUsScreen` | More | Donation/support links | — | `app/src/main/java/mihon/feature/support/SupportUsScreen.kt` |
| `NewUpdateScreen` | In-app update check | Changelog + download link | — | `app/src/main/java/eu/kanade/tachiyomi/ui/more/NewUpdateScreen.kt` |
| `OnboardingScreen` | First launch, Advanced | 4 steps: Theme, Storage, Permissions (notifications), Guides/Restore; cannot back out until finished | Finish disabled until step valid | `app/src/main/java/eu/kanade/tachiyomi/ui/more/OnboardingScreen.kt` |
| Onboarding step content | — | Theme mode/theme picker; storage location picker; notification permission; guide links + "restore backup" jump | — | `app/src/main/java/eu/kanade/presentation/more/onboarding/OnboardingScreen.kt` |
| `WebViewScreen(url, title, sourceId)` | Manga, source, extension | WebView with share, open in browser, clear cookies; internal window stack | `LoadingScreen` until headers ready | `app/src/main/java/eu/kanade/tachiyomi/ui/webview/WebViewScreen.kt` |
| `MangaNotesScreen(manga)` | Manga | Markdown notes editor (edit/preview, save) | Empty notes state | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/notes/MangaNotesScreen.kt` |
| `DeepLinkScreen(query)` | Intent `ACTION_SEARCH`/`SEND`/app URI | Resolve URL → manga or chapter → replace with MangaScreen or open reader | Loading; no results → replace with global search | `app/src/main/java/eu/kanade/tachiyomi/ui/deeplink/DeepLinkScreen.kt` |
| `TrackInfoDialogHomeScreen` | Manga tracking sheet | Per-service rows: status, chapters, score, start/end date, search/register, open in browser, copy link, remove, toggle private | Toast on refresh error | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| `TrackStatusSelectorScreen` | Track row | Status list from tracker | — | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| `TrackChapterSelectorScreen` | Track row | Wheel picker for last chapter read (+1 from remote) | — | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| `TrackScoreSelectorScreen` | Track row | Wheel picker over tracker score list | — | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| `TrackDateSelectorScreen` | Track row | Date picker for start/finish | — | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| `TrackDateRemoverScreen` | Date cell | Confirm removal of date | — | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| `TrackerSearchScreen(mangaId, query, url, serviceId)` | Track row | Search tracker, pick match, preview | Loading / empty results | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| `TrackerRemoveScreen` | Track overflow | Confirm delete of remote entry | — | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| Crash screen | Uncaught exception | Shows stack trace, copy/save log | — | `app/src/main/java/eu/kanade/presentation/crash/CrashScreen.kt` |

### 1.3 Intent / deeplink entry points

| Feature | Options | Source path |
|---|---|---|
| App shortcuts / intents | `ACTION_SEARCH`, `ACTION_SEND`, GMS search → global search; app URL → deep link screen; backup file → restore screen; extension store URL → stores screen | `app/src/main/java/eu/kanade/tachiyomi/ui/main/MainActivity.kt` |
| Incognito reset on launch | `incognito_mode` set false at startup | `app/src/main/java/eu/kanade/tachiyomi/ui/main/MainActivity.kt` |
| Reader extras | `manga`, `chapter` long IDs; key code `N` loads next chapter | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/ReaderActivity.kt` |

---

## 2. Settings — every preference key, type, default

No "General" screen exists in 0.21.2. General app toggles live in More; general display prefs live in Appearance.

### 2.1 General (More screen / global app state)

| Feature | Key, type, default | Source path |
|---|---|---|
| Downloaded only | `pref_downloaded_only`: Boolean = false | `app/src/main/java/eu/kanade/domain/base/BasePreferences.kt` |
| Incognito mode | `incognito_mode`: Boolean = false (reset on launch) | `app/src/main/java/eu/kanade/domain/base/BasePreferences.kt` |
| Onboarding shown | `onboarding_complete`: Boolean = false | `app/src/main/java/eu/kanade/domain/base/BasePreferences.kt` |
| Extension installer | `extension_installer`: ExtensionInstaller = LEGACY on MIUI package-installer devices, else PACKAGEINSTALLER | `app/src/main/java/eu/kanade/domain/base/ExtensionInstallerPreference.kt` |
| Display color profile | `pref_display_profile_key`: String = "" | `app/src/main/java/eu/kanade/domain/base/BasePreferences.kt` |
| Hardware bitmap threshold | `pref_hardware_bitmap_threshold`: Int = `GLUtil.SAFE_TEXTURE_LIMIT` | `app/src/main/java/eu/kanade/domain/base/BasePreferences.kt` |
| Installation id | `installation_id`: String = "" | `app/src/main/java/eu/kanade/domain/base/BasePreferences.kt` |
| Donation campaign shown | `donation_campaign_shown`: Boolean = false | `app/src/main/java/eu/kanade/domain/base/BasePreferences.kt` |
| Skipped app update | `skipped_app_update`: String = "" | `app/src/main/java/eu/kanade/domain/base/BasePreferences.kt` |

### 2.2 Appearance

| Feature | Key, type, default | Source path |
|---|---|---|
| Theme mode | `pref_theme_mode_key`: ThemeMode = SYSTEM (LIGHT, DARK, SYSTEM) | `app/src/main/java/eu/kanade/domain/ui/UiPreferences.kt` |
| App theme | `pref_app_theme`: AppTheme = MONET if dynamic color device, else DEFAULT; options: DEFAULT, MONET, CATPPUCCIN, GREEN_APPLE, LAVENDER, MIDNIGHT_DUSK, NORD, STRAWBERRY_DAIQUIRI, TAKO, TEALTURQUOISE, TIDAL_WAVE, YINYANG, YOTSUBA, TOKYONIGHT, MONOCHROME (+ deprecated DARK_BLUE, HOT_PINK, BLUE) | `app/src/main/java/eu/kanade/domain/ui/model/AppTheme.kt` |
| Pure black dark theme | `pref_theme_dark_amoled_key`: Boolean = false; visible when theme mode != LIGHT; recreates activity | `app/src/main/java/eu/kanade/domain/ui/UiPreferences.kt` |
| App language | Android per-app locale (`locales_config.xml`), no pref key; Default = system | `app/src/main/java/eu/kanade/presentation/more/settings/screen/appearance/AppLanguageScreen.kt` |
| Tablet UI mode | `tablet_ui_mode`: TabletUiMode = AUTOMATIC (AUTOMATIC, ALWAYS, LANDSCAPE, NEVER); needs restart | `app/src/main/java/eu/kanade/domain/ui/model/TabletUiMode.kt` |
| Date format | `app_date_format`: String = "" (localized SHORT); options "", `MM/dd/yy`, `dd/MM/yy`, `yyyy-MM-dd`, `dd MMM yyyy`, `MMM dd, yyyy` | `app/src/main/java/eu/kanade/domain/ui/UiPreferences.kt` |
| Relative timestamps | `relative_time_v2`: Boolean = true | `app/src/main/java/eu/kanade/domain/ui/UiPreferences.kt` |
| Images in description | `pref_render_images_description`: Boolean = true | `app/src/main/java/eu/kanade/domain/ui/UiPreferences.kt` |

### 2.3 Library

| Feature | Key, type, default | Source path |
|---|---|---|
| Display mode (global) | `pref_display_mode_library`: LibraryDisplayMode = CompactGrid | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Sort (global/per category) | `library_sorting_mode`: LibrarySort = Alphabetical/Ascending | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Random sort seed | `library_random_sort_seed`: Int = 0 (new seed on each Random pick) | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Portrait columns | `pref_library_columns_portrait_key`: Int = 0 (0 = auto, 1..10) | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Landscape columns | `pref_library_columns_landscape_key`: Int = 0 (0 = auto, 1..10) | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Last update timestamp | `library_update_last_timestamp`: Long = 0 | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Auto-update interval | `pref_library_update_interval_key`: Int = 0 (0 never, 12, 24, 48, 72, 168 h) | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Update device restrictions | `library_update_restriction`: Set<String> = {`wifi`}; values `wifi`, `network_not_metered`, `ac` | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Smart update restrictions | `library_update_manga_restriction`: Set<String> = {`manga_ongoing`, `manga_fully_read`, `manga_started`, `manga_outside_release_period`} | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Refresh metadata on update | `auto_update_metadata`: Boolean = false | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Continue-reading button | `display_continue_reading_button`: Boolean = false | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Duplicate read marking | `mark_duplicate_read_chapter_read`: Set<String> = {} (`new`, `existing`) | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Filter downloaded | `pref_filter_library_downloaded_v2`: TriState = DISABLED | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Filter unread | `pref_filter_library_unread_v2`: TriState = DISABLED | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Filter started | `pref_filter_library_started_v2`: TriState = DISABLED | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Filter bookmarked | `pref_filter_library_bookmarked_v2`: TriState = DISABLED | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Filter completed | `pref_filter_library_completed_v2`: TriState = DISABLED | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Filter custom interval | `pref_filter_library_interval_custom`: TriState = DISABLED (debug builds only) | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Filter tracked per tracker | `pref_filter_library_tracked_<id>_v2`: TriState = DISABLED | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Download badge | `display_download_badge`: Boolean = false | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Unread badge | `display_unread_badge`: Boolean = true | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Local badge | `display_local_badge`: Boolean = true | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Language badge | `display_language_badge`: Boolean = false | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Show updates tab badge | `library_show_updates_count`: Boolean = true | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Unseen updates count | `library_unseen_updates_count`: Int = 0 | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Default category | `default_category`: Int = -1 (default-category entry) | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Last used category | `last_used_category`: Int = 0 | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Category tabs | `display_category_tabs`: Boolean = true | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Show item count per tab | `display_number_of_items`: Boolean = false | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Per-category display settings | `categorized_display`: Boolean = false (disabling resets all category flags) | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Update categories include / exclude | `library_update_categories` / `library_update_categories_exclude`: Set<String> = {} | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Default chapter read filter | `default_chapter_filter_by_read`: Long = `SHOW_ALL` | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Default chapter download filter | `default_chapter_filter_by_downloaded`: Long = `SHOW_ALL` | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Default chapter bookmark filter | `default_chapter_filter_by_bookmarked`: Long = `SHOW_ALL` | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Default chapter sort | `default_chapter_sort_by_source_or_number`: Long = `CHAPTER_SORTING_SOURCE` | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Default chapter display | `default_chapter_display_by_name_or_number`: Long = `CHAPTER_DISPLAY_NAME` | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Default chapter direction | `default_chapter_sort_by_ascending_or_descending`: Long = `CHAPTER_SORT_DESC` | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Auto-clear chapter cache | `auto_clear_chapter_cache`: Boolean = false | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Hide missing-chapter indicators | `pref_hide_missing_chapter_indicators`: Boolean = false | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Swipe to start action | `pref_chapter_swipe_end_action`: ChapterSwipeAction = ToggleBookmark | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Swipe to end action | `pref_chapter_swipe_start_action`: ChapterSwipeAction = ToggleRead | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Update library manga titles | `pref_update_library_manga_titles`: Boolean = false | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Disallow non-ASCII filenames | `disallow_non_ascii_filenames`: Boolean = false | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Chapter name hash in folder | `pref_enable_chapter_name_hash`: Boolean = false | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |

### 2.4 Downloads

| Feature | Key, type, default | Source path |
|---|---|---|
| WiFi only | `pref_download_only_over_wifi_key`: Boolean = true | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| Save as CBZ | `save_chapter_as_cbz`: Boolean = true | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| Split tall images | `split_tall_images`: Boolean = true | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| Concurrent sources | `download_parallel_source_limit`: Int = 5 (1..10) | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| Concurrent pages | `download_parallel_page_limit`: Int = 5 (1..15) | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| Download ahead while reading | `auto_download_while_reading`: Int = 0 (0 disabled, 2, 3, 5, 10) | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| Remove after read (slots) | `remove_after_read_slots`: Int = -1 (-1 disabled, 0 last read, 1 second-to-last, 2, 3, 4) | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| Remove after marked read | `pref_remove_after_marked_as_read_key`: Boolean = false | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| Keep bookmarked chapters | `pref_remove_bookmarked`: Boolean = false | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| Exclude categories from deletion | `remove_exclude_categories`: Set<String> = {} | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| Download new chapters | `download_new`: Boolean = false | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| New-chapter categories include / exclude | `download_new_categories` / `download_new_categories_exclude`: Set<String> = {} | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| Only unread new chapters | `download_new_unread_chapters_only`: Boolean = false | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |

### 2.5 Tracking

| Feature | Key, type, default | Source path |
|---|---|---|
| Auto-update trackers | `pref_auto_update_manga_sync_key`: Boolean = true | `app/src/main/java/eu/kanade/domain/track/service/TrackPreferences.kt` |
| Auto-update on mark read | `pref_auto_update_manga_on_mark_read`: AutoTrackState = ALWAYS | `app/src/main/java/eu/kanade/domain/track/service/TrackPreferences.kt` |
| AniList score type | `anilist_score_type`: String = `POINT_10` | `app/src/main/java/eu/kanade/domain/track/service/TrackPreferences.kt` |
| Kitsu score type | `kitsu_score_type`: String = `RATING_ADVANCED` | `app/src/main/java/eu/kanade/domain/track/service/TrackPreferences.kt` |
| MangaBaka score type | `mangabaka_score_type`: String = `STEP_1` | `app/src/main/java/eu/kanade/domain/track/service/TrackPreferences.kt` |
| Per-tracker credentials | `pref_mangasync_username_<id>`, `pref_mangasync_displayname_<id>`, `pref_mangasync_password_<id>`, `pref_tracker_auth_expired_<id>` (Boolean false), `track_token_<id>` — all private keys | `app/src/main/java/eu/kanade/domain/track/service/TrackPreferences.kt` |

### 2.6 Browse / sources / extensions

| Feature | Key, type, default | Source path |
|---|---|---|
| Source display mode | `pref_display_mode_catalogue`: LibraryDisplayMode = CompactGrid | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Enabled languages | `source_languages`: Set<String> = device default languages | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Disabled sources | `hidden_catalogues`: Set<String> = {} | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Incognito extensions | `incognito_extensions`: Set<String> = {} | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Pinned sources | `pinned_catalogues`: Set<String> = {} | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Last used source | `last_catalogue_source`: Long = -1 | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Allowed content warnings | `enabled_content_warnings`: Set<ContentWarning> = {SAFE, MIXED, NSFW}; adding non-SAFE requires biometric auth | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Apply content warnings to installed | `apply_content_warnings_to_installed`: Boolean = true | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Migration sorting mode | `pref_migration_sorting`: Mode = ALPHABETICAL | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Migration sorting direction | `pref_migration_direction`: Direction = ASCENDING | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Hide in library items | `browse_hide_in_library_items`: Boolean = false | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Extension stores | `extension_repos`: Set<String> = {} | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Extension updates count | `ext_updates_count`: Int = 0 | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Trusted extensions | `trusted_extensions`: Set<String> = {} | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Global search filter state | `has_filters_toggle_state`: Boolean = false | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Migration sources | `migration_sources`: List<Long> = [] | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Migration flags | `migration_flags`: Set<MigrationFlag> = all (CHAPTER, CATEGORY, CUSTOM_COVER, NOTES, REMOVE_DOWNLOAD) | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Migration deep search | `migration_deep_search`: Boolean = false | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Prioritize by chapters | `migration_prioritize_by_chapters`: Boolean = false | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Hide unmatched | `migration_hide_unmatched`: Boolean = false | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |
| Hide without updates | `migration_hide_without_updates`: Boolean = false | `app/src/main/java/eu/kanade/domain/source/service/SourcePreferences.kt` |

### 2.7 Advanced (network, library, reader, extensions)

| Feature | Key, type, default | Source path |
|---|---|---|
| Verbose logging | `verbose_logging`: Boolean = build-type debug | `core/common/src/main/kotlin/eu/kanade/tachiyomi/network/NetworkPreferences.kt` |
| DNS over HTTPS | `doh_provider`: Int = -1 (off; Cloudflare, Google, AdGuard, Quad9, AliDNS, DNSPod, 360, Quad 101, Mullvad, Control D, Njalla, Shecan, or disabled); needs restart | `core/common/src/main/kotlin/eu/kanade/tachiyomi/network/NetworkPreferences.kt` |
| Default user agent | `default_user_agent`: String = Chrome 149 mobile UA; reset action when changed | `core/common/src/main/kotlin/eu/kanade/tachiyomi/network/NetworkPreferences.kt` |
| Dump crash logs | Action, no key | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsAdvancedScreen.kt` |
| Manage notifications | Opens system notification settings | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsAdvancedScreen.kt` |
| Battery optimisation | Opens system ignore-optimisation prompt | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsAdvancedScreen.kt` |
| Invalidate download cache | Action | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsAdvancedScreen.kt` |
| Clear cookies / WebView data | Actions | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsAdvancedScreen.kt` |
| Refresh library covers | Starts `MetadataUpdateWorker` | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsAdvancedScreen.kt` |
| Reset viewer flags | Clears per-manga reading mode/orientation | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsAdvancedScreen.kt` |
| Revoke extension trust | Action | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsAdvancedScreen.kt` |

### 2.8 Data and storage

| Feature | Key, type, default | Source path |
|---|---|---|
| Backup interval | `backup_interval`: Int = 12 h (0 off, 6, 12, 24, 48, 168) | `domain/src/main/java/tachiyomi/domain/backup/service/BackupPreferences.kt` |
| Last auto backup | `last_auto_backup_timestamp`: Long = 0 | `domain/src/main/java/tachiyomi/domain/backup/service/BackupPreferences.kt` |
| Storage location | `storage_dir`: String = app-provided default folder | `domain/src/main/java/tachiyomi/domain/storage/service/StoragePreferences.kt` |
| Clear chapter cache | Action; shows readable cache size | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsDataScreen.kt` |
| Auto-clear chapter cache | `auto_clear_chapter_cache`: Boolean = false | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| CSV export | Columns: title (always), author, artist; filename `mihon_library.csv` | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsDataScreen.kt` |

### 2.9 Security

| Feature | Key, type, default | Source path |
|---|---|---|
| Biometric lock | `use_biometric_lock`: Boolean = false; enabling requires auth | `core/common/src/main/kotlin/eu/kanade/tachiyomi/core/security/SecurityPreferences.kt` |
| Lock when idle | `lock_app_after`: Int = 0 (minutes; 0 always, 1, 2, 5, 10, -1 never) | `core/common/src/main/kotlin/eu/kanade/tachiyomi/core/security/SecurityPreferences.kt` |
| Secure screen | `secure_screen_v2`: SecureScreenMode = INCOGNITO (ALWAYS, INCOGNITO, NEVER) | `core/common/src/main/kotlin/eu/kanade/tachiyomi/core/security/SecurityPreferences.kt` |
| Hide notification content | `hide_notification_content`: Boolean = false | `core/common/src/main/kotlin/eu/kanade/tachiyomi/core/security/SecurityPreferences.kt` |
| Last app closed | `last_app_closed`: Long = 0 (internal timed-lock state) | `core/common/src/main/kotlin/eu/kanade/tachiyomi/core/security/SecurityPreferences.kt` |
| Crashlytics / analytics | `crashlytics` / `analytics`: Boolean = true (telemetry builds only) | `core/common/src/main/kotlin/eu/kanade/tachiyomi/core/security/PrivacyPreferences.kt` |
| Unlock screen | Biometric / device-credential prompt; cancels to lock screen | `app/src/main/java/eu/kanade/tachiyomi/ui/security/UnlockActivity.kt` |

---

## 3. Reader

### 3.1 Every `ReaderPreferences` key

All from `app/src/main/java/eu/kanade/tachiyomi/ui/reader/setting/ReaderPreferences.kt`.

| Preference (UI name) | Key, type, default / range | Notes |
|---|---|---|
| Page transitions | `pref_enable_transitions_key`: Boolean = true | Pager page animation |
| Load ahead only over WiFi | `pref_reader_load_ahead_only_over_wifi`: Boolean = true | Next-chapter preload |
| Flash on page change | `pref_reader_flash`: Boolean = false | E-Ink |
| Flash duration | `pref_reader_flash_duration`: Int = 100 ms | Slider 100..1500 step 100 |
| Flash page interval | `pref_reader_flash_interval`: Int = 1 | 1..10 pages |
| Flash color | `pref_reader_flash_mode`: FlashColor = BLACK | BLACK, WHITE, WHITE_BLACK |
| Double-tap animation speed | `pref_double_tap_anim_speed`: Int = 500 ms | Options 1 (instant), 500 (normal), 250 (fast) |
| Show page number | `pref_show_page_number_key`: Boolean = true | Overlay |
| Vertical navigator modes | `pref_vertical_navigator`: Set<ReadingMode> = {} | Any of the 6 modes except DEFAULT |
| Vertical navigator on left | `pref_vertical_navigator_on_left`: Boolean = false | Visible when set non-empty |
| Vertical navigator height | `pref_vertical_navigator_height`: Int = 65 % | 65..100, 6 steps |
| Show reading mode | `pref_show_reading_mode`: Boolean = true | Toast on mode change |
| Fullscreen | `fullscreen`: Boolean = true | |
| Draw under cutout | `cutout_short`: Boolean = true | Visible when fullscreen and device has a cutout |
| Keep screen on | `pref_keep_screen_on_key`: Boolean = false | |
| Default reading mode | `pref_default_reading_mode_key`: Int = RIGHT_TO_LEFT (2) | Options: L2R, R2L, Vertical, Webtoon, Continuous vertical |
| Default orientation | `pref_default_orientation_type_key`: Int = FREE (8) | See ReaderOrientation |
| Webtoon double-tap zoom | `pref_enable_double_tap_zoom_webtoon`: Boolean = true | |
| Image scale type | `pref_image_scale_type_key`: Int = 1 | 1 fit screen, 2 stretch, 3 fit width, 4 fit height, 5 original, 6 smart fit |
| Zoom start | `pref_zoom_start_key`: Int = 1 | 1 automatic, 2 left, 3 right, 4 center |
| Reader theme | `pref_reader_theme_key`: Int = 1 | 1 black, 2 gray, 0 white, 3 automatic |
| Always show chapter transition | `always_show_chapter_transition`: Boolean = true | |
| Crop borders (paged) | `crop_borders`: Boolean = false | Toggle also in bottom bar |
| Navigate to pan | `navigate_pan`: Boolean = true | Tap-to-pan when zoomed |
| Landscape zoom | `landscape_zoom`: Boolean = true | Only when scale type = fit screen |
| Crop borders (webtoon) | `crop_borders_webtoon`: Boolean = false | |
| Webtoon side padding | `webtoon_side_padding`: Int = 0 | 0..25 % |
| Reader hide threshold | `reader_hide_threshold`: ReaderHideThreshold = LOW (31) | HIGHEST 5, HIGH 13, LOW 31, LOWEST 47 |
| Folder per manga | `create_folder_per_manga`: Boolean = false | Page save location |
| Skip read chapters | `skip_read`: Boolean = false | Chapter navigation |
| Skip filtered chapters | `skip_filtered`: Boolean = true | |
| Skip duplicate chapters | `skip_dupe`: Boolean = false | |
| Webtoon disable zoom out | `webtoon_disable_zoom_out`: Boolean = false | |
| Dual page split (paged) | `pref_dual_page_split`: Boolean = false | Turning on turns off rotate-to-fit |
| Dual page invert (paged) | `pref_dual_page_invert`: Boolean = false | Visible when split on |
| Dual page split (webtoon) | `pref_dual_page_split_webtoon`: Boolean = false | |
| Dual page invert (webtoon) | `pref_dual_page_invert_webtoon`: Boolean = false | |
| Rotate to fit (paged) | `pref_dual_page_rotate`: Boolean = false | Turning on turns off split |
| Rotate invert (paged) | `pref_dual_page_rotate_invert`: Boolean = false | Visible when rotate on |
| Rotate to fit (webtoon) | `pref_dual_page_rotate_webtoon`: Boolean = false | |
| Rotate invert (webtoon) | `pref_dual_page_rotate_invert_webtoon`: Boolean = false | |
| Custom brightness | `pref_custom_brightness_key`: Boolean = false | |
| Brightness value | `custom_brightness_value`: Int = 0 | -75..100; <0 overlay, >0 window brightness |
| Color filter | `pref_color_filter_key`: Boolean = false | |
| Color filter value | `color_filter_value`: Int = 0 | ARGB channels 0..255 |
| Color filter mode | `color_filter_mode`: Int = 0 | Index into ColorFilterMode: default, multiply, screen (+ overlay, lighten, darken on API 28+) |
| Grayscale | `pref_grayscale`: Boolean = false | |
| Inverted colors | `pref_inverted_colors`: Boolean = false | |
| Long tap | `reader_long_tap`: Boolean = true | Long-press opens page actions |
| Volume keys | `reader_volume_keys`: Boolean = false | |
| Volume keys inverted | `reader_volume_keys_inverted`: Boolean = false | Visible when volume keys on |
| Pager tap zones | `reader_navigation_mode_pager`: Int = 0 | 0 default, 1 L-nav, 2 kindlish, 3 edge, 4 right-and-left, 5 disabled |
| Webtoon tap zones | `reader_navigation_mode_webtoon`: Int = 0 | Same index set |
| Pager tapping inverted | `reader_tapping_inverted`: TappingInvertMode = NONE | NONE, HORIZONTAL, VERTICAL, BOTH; hidden when zones = disabled |
| Webtoon tapping inverted | `reader_tapping_inverted_webtoon`: TappingInvertMode = NONE | |
| Navigation overlay for new users | `reader_navigation_overlay_new_user`: Boolean = true | First-run tap-zone overlay |
| Show navigation overlay on start | `reader_navigation_overlay_on_start`: Boolean = false | |

### 3.2 Reader display, modes and controls

| Feature | Exact options / defaults | Source path |
|---|---|---|
| Reading modes (6) | DEFAULT (resolve to pref), LEFT_TO_RIGHT, RIGHT_TO_LEFT, VERTICAL, WEBTOON, CONTINUOUS_VERTICAL; flag values 0x0..0x5 | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/setting/ReadingMode.kt` |
| Viewer mapping | L2R/R2L/Vertical → pager viewers; Webtoon/Continuous → webtoon viewer (`isContinuous=false` for continuous) | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/setting/ReadingMode.kt` |
| Orientation options (7) | DEFAULT, FREE, PORTRAIT, LANDSCAPE, LOCKED_PORTRAIT, LOCKED_LANDSCAPE, REVERSE_PORTRAIT (ActivityInfo sensor/locked values) | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/setting/ReaderOrientation.kt` |
| Per-manga override (mode) | `manga.viewerFlags` bits 0x7; DEFAULT defers to global pref | `app/src/main/java/eu/kanade/domain/manga/model/Manga.kt`, `app/src/main/java/eu/kanade/domain/manga/interactor/SetMangaViewerFlags.kt` |
| Per-manga override (orientation) | `manga.viewerFlags` bits 0x38 | `app/src/main/java/eu/kanade/domain/manga/model/Manga.kt` |
| Mode/orientation pickers | Bottom-bar buttons open selection dialogs, written straight to the manga | `app/src/main/java/eu/kanade/presentation/reader/ReadingModeSelectDialog.kt`, `app/src/main/java/eu/kanade/presentation/reader/OrientationSelectDialog.kt` |
| Reader settings sheet | 3 tabs: Reading mode, General, Custom filter; height ≤ 75 % screen; filter tab removes dim | `app/src/main/java/eu/kanade/presentation/reader/settings/ReaderSettingsDialog.kt` |
| Top bar | Manga title (tap → manga screen), chapter title, back, bookmark toggle, WebView, browser, share | `app/src/main/java/eu/kanade/presentation/reader/appbars/ReaderTopBar.kt` |
| Bottom bar | Page slider + page numbers, reading mode, orientation, crop toggle, settings | `app/src/main/java/eu/kanade/presentation/reader/appbars/ReaderBottomBar.kt` |
| Chapter navigator | Horizontal bottom slider or vertical left/right slider (configurable modes + height + side) | `app/src/main/java/eu/kanade/presentation/reader/components/ChapterNavigator.kt` |
| Tap zones: default | Pager R2L/L2R: left third = prev, right third = next, middle thirds = menu; vertical pager defaults to L-nav | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/pager/PagerConfig.kt` |
| Tap zones: L-nav | Top third prev, bottom third next, middle left prev / right next, middle-centre menu | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/navigation/LNavigation.kt` |
| Tap zones: Kindlish | Left third prev, right two-thirds next, top third menu | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/navigation/KindlishNavigation.kt` |
| Tap zones: Edge | Left/right edges next, bottom-centre prev | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/navigation/EdgeNavigation.kt` |
| Tap zones: Right and left | Left third left, right third right, centre menu (direction-aware for R2L) | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/navigation/RightAndLeftNavigation.kt` |
| Tap zones: Disabled | Only menu region; swipe still pages | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/navigation/DisabledNavigation.kt` |
| Menu region | Constant top 5 % strip always opens menu | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/ViewerNavigation.kt` |
| Double tap (paged) | Toggles zoom: scale > 1 → reset to fit, else zoom in at tap point | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/ReaderPageImageView.kt` |
| Double tap (webtoon) | Zoom in/out around tap when `webtoonDoubleTapZoomEnabled`; respects disabled zoom-out | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/webtoon/WebtoonRecyclerView.kt` |
| Long press (both) | Opens page actions: set as cover, copy to clipboard, share, save | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/ReaderActivity.kt`, `app/src/main/java/eu/kanade/presentation/reader/ReaderPageActionsDialog.kt` |
| Swipes | Pager: horizontal page change (R2L default); vertical pager: vertical; webtoon: vertical scroll; pinch zoom + fling in webtoon | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/pager/Pager.kt`, `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/webtoon/WebtoonFrame.kt` |
| Volume keys | Prev/next page (invertible) | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/setting/ReaderPreferences.kt` |
| Keyboard | `N` = next chapter; viewer `handleKeyEvent` first | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/ReaderActivity.kt` |
| Tap → hide/show chrome | Single tap menu zone toggles bars; webtoon scroll hides bars | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/webtoon/WebtoonViewer.kt` |
| Chapter transitions | Separate transition view between chapters; suppressible via `always_show_chapter_transition` | `app/src/main/java/eu/kanade/presentation/reader/ChapterTransition.kt` |
| Page error UI | Retry page; chapter reload | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/ReaderPageImageView.kt` |
| Reader color overlay | Brightness veil, color filter blend, grayscale/invert layer paint | `app/src/main/java/eu/kanade/presentation/reader/ReaderContentOverlay.kt` |
| Reader progress indicator | Chapter progress and page numbers | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/ReaderProgressIndicator.kt` |
| Incognito in reader | Skips history writes and tracker updates | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/ReaderViewModel.kt` |
| Page save | Saves to Pictures/<manga or flat>/chapter dir; notification progress | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/SaveImageNotifier.kt` |
| Missing chapter notice | After last page, dialog offering to open gap search | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/MissingChapters.kt` |
| Archive/EPUB loaders | CBZ/ZIP/RAR/7z/TAR and EPUB page loaders | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/loader/ArchivePageLoader.kt`, `.../EpubPageLoader.kt` |

---

## 4. Library

| Feature | Exact options / defaults | Source path |
|---|---|---|
| Display modes (4) | CompactGrid (default), ComfortableGrid, CoverOnlyGrid, List | `domain/src/main/java/tachiyomi/domain/library/model/LibraryDisplayMode.kt` |
| Columns | Portrait pref, landscape pref; 0 = auto; slider 0..10 | `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt` |
| Category tabs | Scrollable tab row, optional per-tab count pill; toggle `display_category_tabs` | `app/src/main/java/eu/kanade/presentation/library/components/LibraryTabs.kt` |
| Search | Debounced 250 ms; full-text query language (§4.3); empty results show "no results found" | `app/src/main/java/eu/kanade/tachiyomi/ui/library/LibraryViewModel.kt` |
| Search no-result action | "Search globally" row pushing `GlobalSearchScreen(query)` | `app/src/main/java/eu/kanade/presentation/library/components/LibraryContent.kt` |
| Selection | Long-press starts selection; long-press on another item extends range; tap toggles while selecting; Back clears | `app/src/main/java/eu/kanade/presentation/library/components/LibraryContent.kt` |
| Toolbar (normal) | Filter, Update library, Update category, Open random manga, search field | `app/src/main/java/eu/kanade/presentation/library/components/LibraryToolbar.kt` |
| Toolbar (selection) | Count, select all, invert, cancel | `app/src/main/java/eu/kanade/presentation/library/components/LibraryToolbar.kt` |
| Bulk actions | Change category, mark read, mark unread, download (menu), migrate, delete | `app/src/main/java/eu/kanade/presentation/manga/components/MangaBottomActionMenu.kt` |
| Bulk download options | 1 / 5 / 10 / 25 next unread, all unread, bookmarked | `app/src/main/java/eu/kanade/presentation/components/DownloadDropdownMenu.kt` |
| Delete dialog | Checkboxes: remove from library, delete downloaded chapters (hidden for local manga) | `app/src/main/java/eu/kanade/presentation/library/DeleteLibraryMangaDialog.kt` |
| Continue-reading button | Per-item overlay button when `display_continue_reading_button`; jumps to next unread or snackbar | `app/src/main/java/eu/kanade/tachiyomi/ui/library/LibraryTab.kt` |
| Badges | Download, unread, local, language (each toggleable) | `app/src/main/java/eu/kanade/presentation/library/components/LibraryBadges.kt` |
| Pull to refresh | Library refresh action per category (hidden during selection) | `app/src/main/java/eu/kanade/presentation/library/components/LibraryContent.kt` |
| Empty library | `EmptyScreen` "library is empty" + Getting-started action | `app/src/main/java/eu/kanade/tachiyomi/ui/library/LibraryTab.kt` |
| Settings sheet | 3 tabs: Filter, Sort, Display | `app/src/main/java/eu/kanade/presentation/library/LibrarySettingsDialog.kt` |
| Filter tab | Downloaded (locked to include when downloaded-only), Unread, Started, Bookmarked, Completed, custom interval (debug), one row per logged-in tracker | `app/src/main/java/eu/kanade/presentation/library/LibrarySettingsDialog.kt` |
| Sort tab | All 10 sort types (tracker-score row only when a tracker is logged in); tapping active type flips direction; Random re-rolls | `app/src/main/java/eu/kanade/presentation/library/LibrarySettingsDialog.kt` |
| Display tab | Display mode chips, columns slider (hidden for List), overlay checkboxes ×5, tabs checkboxes ×2 | `app/src/main/java/eu/kanade/presentation/library/LibrarySettingsDialog.kt` |
| Per-category settings | Sort and display flags stored in `Category.flags` when `categorized_display` on; else global pref and all categories updated | `domain/src/main/java/tachiyomi/domain/category/interactor/SetSortModeForCategory.kt`, `domain/src/main/java/tachiyomi/domain/category/interactor/ResetCategoryFlags.kt` |
| Categories screen | Create / rename / delete / reorder; unique names; system category "Default" id 0 | `app/src/main/java/eu/kanade/tachiyomi/ui/category/CategoryScreen.kt` |

### 4.1 Every `LibrarySort` type

`domain/src/main/java/tachiyomi/domain/library/model/LibrarySortMode.kt`.

| Sort type | Flag | Notes |
|---|---|---|
| Alphabetical (default) | 0b000000 | Title A→Z by default |
| LastRead | 0b000100 | Last read timestamp |
| LastUpdate | 0b001000 | Manga last update (serialized `LAST_MANGA_UPDATE`) |
| UnreadCount | 0b001100 | |
| TotalChapters | 0b00010000 | |
| LatestChapter | 0b00010100 | Highest chapter number |
| ChapterFetchDate | 0b00011000 | Newest chapter fetch time |
| DateAdded | 0b00011100 | Library added time |
| TrackerMean | 0b00100000 | Only shown when a tracker is logged in |
| Random | 0b00111100 | Re-rolls on select; new seed stored |

Directions: Ascending = 0b01000000, Descending = 0b00000000. Masks: type 0b00111100, direction 0b01000000. Serialized `TYPE,DIRECTION`, e.g. `ALPHABETICAL,ASCENDING`.

### 4.2 Library filters (tri-state)

| Filter | Key | States |
|---|---|---|
| Downloaded | `pref_filter_library_downloaded_v2` | DISABLED / ENABLED_IS (downloaded) / ENABLED_NOT |
| Unread | `pref_filter_library_unread_v2` | same |
| Started | `pref_filter_library_started_v2` | same |
| Bookmarked | `pref_filter_library_bookmarked_v2` | same |
| Completed | `pref_filter_library_completed_v2` | same |
| Custom interval | `pref_filter_library_interval_custom` | same; debug only |
| Tracked per tracker | `pref_filter_library_tracked_<id>_v2` | same |

Path: `domain/src/main/java/tachiyomi/domain/library/service/LibraryPreferences.kt`. Filter application: `app/src/main/java/eu/kanade/tachiyomi/ui/library/LibraryViewModel.kt`.

### 4.3 Library search query grammar

Lexer/parser: `domain/src/main/java/mihon/domain/library/model/search/LibrarySearchLexer.kt`, `.../LibrarySearchParser.kt`, `.../LibrarySearchAst.kt`.

| Element | Syntax | Semantics |
|---|---|---|
| Free text | `word`, `"exact phrase"`, `'exact phrase'` | Matches title/author/artist/description/genre/source/notes |
| Field queries | `title:`, `author:`, `artist:`, `description:` / `desc:`, `genre:` / `tag:`, `source:` / `src:`, `notes:` / `note:` | Value quoted or bare; unknown field falls back to free text `field:value` |
| Field-only queries | `language:` / `lang:`, `source_id:` / `sourceid:` / `src_id:` / `srcid:` | Must use a field prefix |
| Comparison fields | `id`, `added`, `fetchinterval` / `fi`, `nextupdate` / `nu`, `unread`, `read`, `total` | Numeric compare |
| Comparators | `>`, `>=`, `<`, `<=`, `=` | e.g. `unread>=5`, `added<2024-01-01` |
| AND | implicit adjacency or `&&` | All terms |
| OR | `\|\|` | Any term |
| NOT | `-term` or `-(...)` | Excludes; double negation cancels |
| Grouping | `(` `)` | Precedence NOT → AND → OR |
| Separators | whitespace or `,` | Tokens |
| Empty query | `""` | Matches all |

---

## 5. Chapter list (manga screen)

| Feature | Exact options / defaults | Source path |
|---|---|---|
| Filters | Downloaded tri-state, Unread tri-state, Bookmarked tri-state, scanlator multi-select (excluded set) | `app/src/main/java/eu/kanade/presentation/manga/ChapterSettingsDialog.kt` |
| Chapter flags | `chapterFlags` per manga: read 0x2/0x4, downloaded 0x8/0x10, bookmarked 0x20/0x40, sort 0x100/0x200/0x300, display 0x100000, direction 0x1 | `domain/src/main/java/tachiyomi/domain/manga/model/Manga.kt` |
| Sort modes (4) | Source order (`CHAPTER_SORTING_SOURCE`, default), Chapter number, Upload date, Alphabetical | `domain/src/main/java/tachiyomi/domain/manga/model/Manga.kt` |
| Display mode (2) | Show title (`CHAPTER_DISPLAY_NAME`, default) or chapter number (`CHAPTER_DISPLAY_NUMBER`) | `domain/src/main/java/tachiyomi/domain/manga/model/Manga.kt` |
| Set as default | Dialog with "also set for library" checkbox → writes LibraryPreferences defaults | `app/src/main/java/eu/kanade/presentation/manga/ChapterSettingsDialog.kt` |
| Reset to default | Resets this manga's chapter flags to library defaults | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/MangaViewModel.kt` |
| List item | Title/number, date, scanlator, read state, bookmark, download indicator (ring/progress), unread dot | `app/src/main/java/eu/kanade/presentation/manga/components/MangaChapterListItem.kt` |
| Swipe start / end | ToggleRead, ToggleBookmark, Download, Disabled (prefs `pref_chapter_swipe_start` / `_end`); download swipe cancels queued or deletes downloaded | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/MangaViewModel.kt`, `app/src/main/java/eu/kanade/presentation/manga/components/MangaChapterListItem.kt` |
| Per-chapter download menu | Start, Start now, Cancel (`ChapterDownloadAction`) | `app/src/main/java/eu/kanade/presentation/manga/components/ChapterDownloadIndicator.kt` |
| Bulk selection toolbar | Count, select all, invert, cancel; Back cancels | `app/src/main/java/eu/kanade/presentation/manga/components/MangaToolbar.kt` |
| Bulk actions | Bookmark, remove bookmark, mark read, mark unread, mark previous as read, download, delete; long-press a button for 1 s reveals its label | `app/src/main/java/eu/kanade/presentation/manga/components/MangaBottomActionMenu.kt` |
| Bulk download options | Next 1, 5, 10, 25 unread; all unread; bookmarked | `app/src/main/java/eu/kanade/presentation/manga/MangaScreenConstants.kt` |
| Delete chapters | Confirmation dialog, deletes downloads; snackbar offers delete-from-library flow when relevant | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/MangaViewModel.kt` |
| Missing chapter gaps | Header warning with count; inline divider row per gap (`ChapterList.MissingCount`); computed from distinct integer chapter numbers; hidden by `pref_hide_missing_chapter_indicators` | `domain/src/main/java/tachiyomi/domain/chapter/service/MissingChapters.kt`, `app/src/main/java/eu/kanade/presentation/manga/components/MissingChapterCountListItem.kt` |
| Chapter header | Chapter count, missing count, filter shortcut | `app/src/main/java/eu/kanade/presentation/manga/components/ChapterHeader.kt` |
| Continue-reading FAB | Shown when unread chapters exist; opens next unread | `app/src/main/java/eu/kanade/presentation/manga/MangaScreen.kt` |
| Auto-track prompt | Snackbar asking to update tracker to highest read chapter | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/MangaViewModel.kt` |

---

## 6. Downloads

| Feature | Exact options / defaults | Source path |
|---|---|---|
| Queue order | New chapters queued sorted by `sourceOrder` descending; manual drag reorder; "start now" moves to front | `app/src/main/java/eu/kanade/tachiyomi/data/download/Downloader.kt` |
| Dedupe on queue | Skips chapters already downloaded (filesystem check) and already queued | `app/src/main/java/eu/kanade/tachiyomi/data/download/Downloader.kt` |
| Sources accepted | Only `HttpSource`; local/stub sources cannot download | `app/src/main/java/eu/kanade/tachiyomi/data/download/Downloader.kt` |
| Concurrency | Per source: 1 chapter at a time; up to `download_parallel_source_limit` (default 5) sources; pages share a semaphore of `download_parallel_page_limit` (default 5) | `app/src/main/java/eu/kanade/tachiyomi/data/download/Downloader.kt` |
| Queue-size warning | Notification when queued or per-source queue pass internal thresholds | `app/src/main/java/eu/kanade/tachiyomi/data/download/Downloader.kt` |
| Formats | CBZ (`save_chapter_as_cbz` true) or plain directory; split tall images; temp `.tmp` then rename | `app/src/main/java/eu/kanade/tachiyomi/data/download/Downloader.kt` |
| Path scheme | `<root>/<source name>/<manga title>/<chapter dir>`; chapter dir includes scanlator/hash, with legacy-name fallbacks | `app/src/main/java/eu/kanade/tachiyomi/data/download/DownloadProvider.kt` |
| Retry | Page fetch retried 3 times with 2 s, 4 s, 8 s backoff; failed chapter → ERROR; user retry via chapter/download menu | `app/src/main/java/eu/kanade/tachiyomi/data/download/Downloader.kt` |
| Cancel | Per-item cancel removes from queue; cancel all clears queue and stops worker; removing a queued item cancels its job | `app/src/main/java/eu/kanade/tachiyomi/data/download/DownloadManager.kt`, `app/src/main/java/eu/kanade/tachiyomi/data/download/Downloader.kt` |
| Pause / resume | Pause keeps queue, running chapters go back to QUEUE; resume restarts worker | `app/src/main/java/eu/kanade/tachiyomi/data/download/Downloader.kt` |
| Persistence | Queue stored in `DownloadStore` and restored on start | `app/src/main/java/eu/kanade/tachiyomi/data/download/DownloadStore.kt` |
| Disk space guard | Refuses chapter when free space below minimum; notification error | `app/src/main/java/eu/kanade/tachiyomi/data/download/Downloader.kt` |
| Download states | NOT_DOWNLOADED, QUEUE, DOWNLOADING, DOWNLOADED, ERROR | `app/src/main/java/eu/kanade/tachiyomi/data/download/model/Download.kt` |
| Auto download new chapters | On library update for favorites; category include/exclude; unread-only option | `domain/src/main/java/mihon/domain/chapter/interactor/FilterChaptersForDownload.kt` |
| Download ahead | Prefetches next 2/3/5/10 unread chapters while reading | `domain/src/main/java/tachiyomi/domain/download/service/DownloadPreferences.kt` |
| Delete after read | Pending-deleter list persisted in `chapters_to_delete` SharedPreferences; applied on next start | `app/src/main/java/eu/kanade/tachiyomi/data/download/DownloadPendingDeleter.kt` |
| Delete guards | Never delete bookmarked (if pref), never delete in excluded categories | `app/src/main/java/eu/kanade/tachiyomi/data/download/DownloadManager.kt` |
| Download cache | In-memory directory cache; invalidation action; initialization banner | `app/src/main/java/eu/kanade/tachiyomi/data/download/DownloadCache.kt` |
| Notifications | Progress with pause/cancel, error, complete; content hideable by security pref | `app/src/main/java/eu/kanade/tachiyomi/data/download/DownloadNotifier.kt` |
| Queue screen empty state | `EmptyScreen` "no downloads" | `app/src/main/java/eu/kanade/tachiyomi/ui/download/DownloadQueueScreen.kt` |

---

## 7. Tracking, backup, CSV, local source, extensions

### 7.1 Tracking providers and actions

| Provider | Statuses exposed | Notes | Source path |
|---|---|---|---|
| MangaBaka | READING, COMPLETED, PAUSED, DROPPED, PLAN_TO_READ, REREADING, CONSIDERING | OAuth in default browser; enhanced tracker | `app/src/main/java/eu/kanade/tachiyomi/data/track/mangabaka/MangaBaka.kt` |
| MyAnimeList | READING, COMPLETED, ON_HOLD, DROPPED, PLAN_TO_READ, REREADING | OAuth | `app/src/main/java/eu/kanade/tachiyomi/data/track/myanimelist/MyAnimeList.kt` |
| AniList | READING, COMPLETED, ON_HOLD, DROPPED, PLAN_TO_READ, REREADING | OAuth; score type pref | `app/src/main/java/eu/kanade/tachiyomi/data/track/anilist/Anilist.kt` |
| Kitsu | READING, COMPLETED, ON_HOLD, DROPPED, PLAN_TO_READ | Username/password dialog; score type pref | `app/src/main/java/eu/kanade/tachiyomi/data/track/kitsu/Kitsu.kt` |
| MangaUpdates | READING_LIST, COMPLETE_LIST, ON_HOLD_LIST, UNFINISHED_LIST, WISH_LIST | Username/password dialog | `app/src/main/java/eu/kanade/tachiyomi/data/track/mangaupdates/MangaUpdates.kt` |
| Shikimori | READING, COMPLETED, ON_HOLD, DROPPED, PLAN_TO_READ, REREADING | OAuth | `app/src/main/java/eu/kanade/tachiyomi/data/track/shikimori/Shikimori.kt` |
| Bangumi | READING, COMPLETED, ON_HOLD, DROPPED, PLAN_TO_READ | OAuth | `app/src/main/java/eu/kanade/tachiyomi/data/track/bangumi/Bangumi.kt` |
| Hikka | READING, COMPLETED, ON_HOLD, DROPPED, PLAN_TO_READ, REREADING | OAuth | `app/src/main/java/eu/kanade/tachiyomi/data/track/hikka/Hikka.kt` |
| Comick | READING, COMPLETED, ON_HOLD, DROPPED, PLAN_TO_READ | OAuth | `app/src/main/java/eu/kanade/tachiyomi/data/track/comick/Comick.kt` |
| Enhanced-only (Kavita, Komga, Suwayomi) | UNREAD, READING, COMPLETED | Not listed in services; matched by source | `app/src/main/java/eu/kanade/tachiyomi/data/track/kavita/Kavita.kt`, `.../komga/Komga.kt`, `.../suwayomi/Suwayomi.kt` |

| Track action | Behavior | Source path |
|---|---|---|
| Set status | Picker writes status remotely and locally | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| Set chapters | Wheel picker; local + remote update | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| Set score | Only when tracker has a score list | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| Set start / finish date | Only when `supportsReadingDates` | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| Private toggle | Only when `supportsPrivateTracking` | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| Search / register | Enhanced trackers auto-match; others open search screen | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| Open in browser / copy link | Uses remote URL | `app/src/main/java/eu/kanade/presentation/track/TrackInfoDialogHome.kt` |
| Remove entry | Confirmation screen; deletes local and remote | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/track/TrackInfoDialog.kt` |
| Auto-track on mark read | AutoTrackState enum (ALWAYS default) | `app/src/main/java/eu/kanade/domain/track/service/TrackPreferences.kt` |
| Login state | Per-tracker username, token, auth-expired flag stored privately | `app/src/main/java/eu/kanade/domain/track/service/TrackPreferences.kt` |

### 7.2 Backup and restore

| Feature | Exact options / defaults | Source path |
|---|---|---|
| Backup format | ProtoBuf, gzip-compressed, extension `.tachibk`; filename `<applicationId>_yyyy-MM-dd_HH-mm.tachibk` | `app/src/main/java/eu/kanade/tachiyomi/data/backup/create/BackupCreator.kt` |
| Backup content options | libraryEntries, categories, chapters, tracking, history, readEntries, appSettings, extensionStores, sourceSettings, privateSettings (false; others true) | `app/src/main/java/eu/kanade/tachiyomi/data/backup/create/BackupOptions.kt` |
| Backup validity rule | At least one of libraryEntries, categories, appSettings, extensionStores, sourceSettings | `app/src/main/java/eu/kanade/tachiyomi/data/backup/create/BackupOptions.kt` |
| Auto backup | `backup_interval` default 12 h; keeps max 4 auto backups | `app/src/main/java/eu/kanade/tachiyomi/data/backup/create/BackupCreator.kt` |
| Restore options | libraryEntries, categories, appSettings, extensionStores, sourceSettings (all true) | `app/src/main/java/eu/kanade/tachiyomi/data/backup/restore/RestoreOptions.kt` |
| Restore behaviour | Prefs restorer applies matching keys; sources matched by class name; missing source → stub; per-manga merge | `app/src/main/java/eu/kanade/tachiyomi/data/backup/restore/BackupRestorer.kt`, `.../restorers/PreferenceRestorer.kt` |
| Backup validation | Rejects JSON-signature files, missing/corrupt backups | `app/src/main/java/eu/kanade/tachiyomi/data/backup/BackupFileValidator.kt`, `.../BackupDecoder.kt` |
| Backup notifications | Progress, complete, error; tap opens folder | `app/src/main/java/eu/kanade/tachiyomi/data/backup/BackupNotifier.kt` |
| CSV export | Favorites → CSV via `LibraryExporter.exportToCsv`, columns title/author/artist selectable | `app/src/main/java/eu/kanade/tachiyomi/data/export/LibraryExporter.kt` |

### 7.3 Local source

| Feature | Exact options / defaults | Source path |
|---|---|---|
| Supported layouts | Directory of images, `.epub`, archives: zip, cbz, rar, cbr, 7z, cb7, tar, cbt | `source-local/src/main/kotlin/tachiyomi/source/local/io/Archive.kt`, `.../Format.kt` |
| Base folder | `local_source` root; each subfolder = manga, non-hidden only | `source-local/src/main/kotlin/tachiyomi/source/local/LocalSource.kt` |
| Metadata | `ComicInfo.xml` / `comicinfo.xml`; optional cover; EPUB metadata | `source-local/src/main/kotlin/tachiyomi/source/local/LocalSource.kt` |
| Filters | Order by popular / latest | `source-local/src/main/kotlin/tachiyomi/source/local/filter/OrderBy.kt` |
| Chapter recognition | Filename → chapter number/name via `ChapterRecognition` | `domain/src/main/java/tachiyomi/domain/chapter/service/ChapterRecognition.kt` |
| Cover editing | Add/replace/delete custom cover; save to gallery | `source-local/src/main/kotlin/tachiyomi/source/local/image/LocalCoverManager.kt` |

### 7.4 Extensions and stores

| Feature | Exact options / defaults | Source path |
|---|---|---|
| Installed / available / updates lists | Search, filter (language, content warning, updates only), long-press to install/uninstall, update all, cancel pending | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/extension/ExtensionsTab.kt` |
| Extension detail | Enable/disable all sources, per-source enable, per-source incognito, clear cookies, uninstall, open source prefs | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/extension/details/ExtensionDetailsScreen.kt` |
| Trust prompt | Untrusted APK install requires explicit trust; revoke all in Advanced | `app/src/main/java/eu/kanade/presentation/browse/ExtensionsScreen.kt` |
| Extension stores screen | Index-URL based; add, delete, refresh; deeplink add; copy URL; website/Discord | `app/src/main/java/eu/kanade/presentation/more/settings/screen/browse/ExtensionStoresScreen.kt` |
| Store model | `indexUrl`, `name`, `badgeLabel`, `signingKey`, `contact.website`, `contact.discord`, `isLegacy`, `extensionListUrl` | `domain/src/main/java/mihon/domain/extension/model/ExtensionStore.kt` |
| Content warnings | SAFE / MIXED / NSFW; installing non-allowed warning requires auth | `domain/src/main/java/mihon/domain/extension/model/ContentWarning.kt` |
| Sources screen | Pinned sources first, long-press options (pin/unpin, disable), global search, filter | `app/src/main/java/eu/kanade/tachiyomi/ui/browse/source/SourcesTab.kt` |

---

## 8. Features an iOS clone can easily miss

| Feature | Exact behavior / defaults | Source path |
|---|---|---|
| Incognito mode | Global toggle (reset on launch) plus per-extension list; suppresses history writes and tracker updates | `app/src/main/java/eu/kanade/domain/source/interactor/GetIncognitoState.kt` |
| Downloaded only mode | Global toggle that hides non-downloaded content in library, source browse and chapter list; download filter locked on | `app/src/main/java/eu/kanade/domain/base/BasePreferences.kt` |
| Statistics | Overview (library count, total read duration, completed titles); Titles (global-update entries, started, local); Chapters (total, read, downloaded); Trackers (tracked titles, mean score, trackers used) | `app/src/main/java/eu/kanade/presentation/more/stats/data/StatsData.kt`, `app/src/main/java/eu/kanade/presentation/more/stats/StatsScreenContent.kt` |
| Release calendar | Month grid with per-day counts, jump-to-day, grouped list, category include/exclude filter, help link | `app/src/main/java/mihon/feature/upcoming/UpcomingScreenContent.kt`, `domain/src/main/java/tachiyomi/domain/upcoming/service/UpcomingPreferences.kt` |
| Missing chapter gaps | Gap count in header plus inline gap rows; hideable by pref; reader offers gap search after last page | `domain/src/main/java/tachiyomi/domain/chapter/service/MissingChapters.kt`, `app/src/main/java/eu/kanade/tachiyomi/ui/reader/viewer/MissingChapters.kt` |
| Duplicate detection | Before adding to library, detects duplicates and offers open/migrate/cancel | `app/src/main/java/eu/kanade/presentation/manga/DuplicateMangaDialog.kt` |
| Migration per-item flags | Chapters, categories, custom cover, notes, remove download; deep search, chapter-count ordering, hide unmatched/no-update | `app/src/main/java/mihon/domain/migration/models/MigrationFlag.kt` |
| Random manga | Toolbar action picks a random library entry in current category; snackbar when empty | `app/src/main/java/eu/kanade/tachiyomi/ui/library/LibraryTab.kt` |
| Per-manga notes | Markdown notes with edit/preview, stored per manga | `app/src/main/java/eu/kanade/tachiyomi/ui/manga/notes/MangaNotesScreen.kt` |
| Per-manga fetch interval | Custom update interval with expected next update preview | `domain/src/main/java/tachiyomi/domain/manga/interactor/FetchInterval.kt` |
| Reader page actions | Set as cover, copy image, share image, save image; save notifier | `app/src/main/java/eu/kanade/presentation/reader/ReaderPageActionsDialog.kt` |
| Reader vertical navigator | Optional chapter scrubber for selected modes, left/right, height 65..100 % | `app/src/main/java/eu/kanade/presentation/reader/components/ChapterNavigator.kt` |
| E-Ink flash | Whole-screen flash on page change, duration, interval, three color orders | `app/src/main/java/eu/kanade/presentation/reader/settings/GeneralSettingsPage.kt` |
| Gestures everywhere | Library long-press range select; chapter long-press multi-select; long-press action reveals label; long-press WebView copies URL; long-press tag copies; long-press cover opens dialog; long-press tracker icon copies link | `app/src/main/java/eu/kanade/presentation/manga/components/MangaBottomActionMenu.kt`, `app/src/main/java/eu/kanade/presentation/manga/components/MangaInfoHeader.kt`, `app/src/main/java/eu/kanade/presentation/track/TrackInfoDialogHome.kt` |
| Reader key handling | `N` next chapter; volume keys page | `app/src/main/java/eu/kanade/tachiyomi/ui/reader/ReaderActivity.kt` |
| App lock | Biometric/device credential, lock after delay, secure screen for incognito, hide notification content | `core/common/src/main/kotlin/eu/kanade/tachiyomi/core/security/SecurityPreferences.kt`, `app/src/main/java/eu/kanade/tachiyomi/ui/security/UnlockActivity.kt` |
| Update check | In-app check, EOL detection, skip version, What's-new screen | `app/src/main/java/eu/kanade/tachiyomi/data/updater/AppUpdateChecker.kt`, `domain/src/main/java/tachiyomi/domain/release/interactor/GetApplicationRelease.kt` |
| Widgets | Updates grid widget, cover-screen widget, locked widget | `presentation-widget/src/main/java/tachiyomi/presentation/widget/UpdatesGridGlanceWidget.kt` |
| Intents/shortcuts | Search, send, backup file, store URL, reader | `app/src/main/java/eu/kanade/tachiyomi/ui/main/MainActivity.kt` |
| Crash reporting | Crash screen with copy/save log; crash log dump action | `app/src/main/java/eu/kanade/presentation/crash/CrashScreen.kt` |
| Telemetry toggle | Crashlytics and analytics switches; telemetry build flavour only | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsSecurityScreen.kt` |
| Content-warning gating | Source install and pref change behind biometric auth | `app/src/main/java/eu/kanade/presentation/more/settings/screen/SettingsBrowseScreen.kt` |
| Banners | Downloaded-only and incognito banners with status-bar tint | `app/src/main/java/eu/kanade/presentation/components/Banners.kt` |
| Two-pane tablets | Library rail, settings two-pane, upcoming calendar left panel, manga master/detail | `app/src/main/java/eu/kanade/presentation/util/WindowSize.kt`, `app/src/main/java/eu/kanade/tachiyomi/ui/setting/SettingsScreen.kt` |
