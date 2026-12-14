import Foundation

/// Settings preference keys, passed to `YKPreferences` without the `yk.` prefix.
/// Names follow Mihon v0.21.2 where the value has the same meaning on iOS.
enum YKPref {
    // Tabs
    static let defaultTab = "default_tab"
    static let lastTab = "last_tab"
    static let visibleTabIDs = "visible_tab_ids"
    static let tabLabels = "tab_labels"

    // More root
    static let downloadedOnly = "pref_downloaded_only"
    static let incognitoMode = "incognito_mode"

    // Appearance
    static let themeMode = "pref_theme_mode_key"
    static let appTheme = "pref_app_theme"
    static let trueBlack = "pref_theme_dark_amoled_key"
    static let language = "app_language"
    static let tabletMode = "tablet_ui_mode"
    static let dateFormat = "app_date_format"
    static let relativeTime = "relative_time_v2"
    static let imagesInDescription = "pref_render_images_description"

    // Library
    static let defaultCategory = "default_category"
    static let categorizedDisplay = "categorized_display"
    static let displayMode = "pref_display_mode_library"
    static let portraitColumns = "pref_library_columns_portrait_key"
    static let landscapeColumns = "pref_library_columns_landscape_key"
    static let unreadBadge = "display_unread_badge"
    static let downloadBadge = "display_download_badge"
    static let localBadge = "display_local_badge"
    static let languageBadge = "display_language_badge"
    static let updateInterval = "pref_library_update_interval_key"
    static let updateRestrictions = "library_update_restriction"
    static let updateCategories = "library_update_categories"
    static let updateCategoriesExclude = "library_update_categories_exclude"
    static let updateMetadata = "auto_update_metadata"
    static let updateMangaRestrictions = "library_update_manga_restriction"
    static let showUpdatesCount = "library_show_updates_count"
    static let updateTitles = "pref_update_library_manga_titles"
    static let hideMissingChapters = "pref_hide_missing_chapter_indicators"
    static let swipeStartAction = "pref_chapter_swipe_end_action"
    static let swipeEndAction = "pref_chapter_swipe_start_action"
    static let markDuplicateRead = "mark_duplicate_read_chapter_read"
    static let disallowNonAscii = "disallow_non_ascii_filenames"
    static let chapterNameHash = "pref_enable_chapter_name_hash"

    // Downloads
    static let downloadWiFiOnly = "pref_download_only_over_wifi_key"
    static let saveAsCBZ = "save_chapter_as_cbz"
    static let splitTallImages = "split_tall_images"
    static let parallelSources = "download_parallel_source_limit"
    static let parallelPages = "download_parallel_page_limit"
    static let removeAfterMarkedRead = "pref_remove_after_marked_as_read_key"
    static let removeAfterReadSlots = "remove_after_read_slots"
    static let removeBookmarked = "pref_remove_bookmarked"
    static let removeExcludeCategories = "remove_exclude_categories"
    static let downloadNewChapters = "download_new"
    static let downloadNewUnreadOnly = "download_new_unread_chapters_only"
    static let downloadNewCategories = "download_new_categories"
    static let downloadNewCategoriesExclude = "download_new_categories_exclude"
    static let downloadAhead = "auto_download_while_reading"

    // Reader
    static let pageTransitions = "pref_enable_transitions_key"
    static let doubleTapSpeed = "pref_double_tap_anim_speed"
    static let showReadingMode = "pref_show_reading_mode"
    static let showNavigationOverlay = "reader_navigation_overlay_on_start"
    static let pageNumber = "pref_show_page_number_key"
    static let loadAheadWiFiOnly = "pref_reader_load_ahead_only_over_wifi"
    static let readingMode = "pref_default_reading_mode_key"
    static let orientation = "pref_default_orientation_type_key"
    static let readerTheme = "pref_reader_theme_key"
    static let fullscreen = "fullscreen"
    static let drawUnderCutout = "cutout_short"
    static let keepScreenOn = "pref_keep_screen_on_key"
    static let flash = "pref_reader_flash"
    static let flashDuration = "pref_reader_flash_duration"
    static let flashInterval = "pref_reader_flash_interval"
    static let flashMode = "pref_reader_flash_mode"
    static let skipRead = "skip_read"
    static let skipFiltered = "skip_filtered"
    static let skipDupe = "skip_dupe"
    static let chapterTransition = "always_show_chapter_transition"
    static let pagerNavigation = "reader_navigation_mode_pager"
    static let pagerInversion = "reader_tapping_inverted"
    static let imageScale = "pref_image_scale_type_key"
    static let zoomStart = "pref_zoom_start_key"
    static let cropBorders = "crop_borders"
    static let landscapeZoom = "landscape_zoom"
    static let navigateToPan = "navigate_pan"
    static let dualPageSplit = "pref_dual_page_split"
    static let dualPageInvert = "pref_dual_page_invert"
    static let dualPageRotate = "pref_dual_page_rotate"
    static let dualPageRotateInvert = "pref_dual_page_rotate_invert"
    static let webtoonNavigation = "reader_navigation_mode_webtoon"
    static let webtoonInversion = "reader_tapping_inverted_webtoon"
    static let webtoonPadding = "webtoon_side_padding"
    static let webtoonHideThreshold = "reader_hide_threshold"
    static let cropBordersWebtoon = "crop_borders_webtoon"
    static let webtoonDualPageSplit = "pref_dual_page_split_webtoon"
    static let webtoonDualPageInvert = "pref_dual_page_invert_webtoon"
    static let webtoonDualPageRotate = "pref_dual_page_rotate_webtoon"
    static let webtoonDualPageRotateInvert = "pref_dual_page_rotate_invert_webtoon"
    static let webtoonDoubleTapZoom = "pref_enable_double_tap_zoom_webtoon"
    static let webtoonDisableZoomOut = "webtoon_disable_zoom_out"
    static let verticalNavigator = "pref_vertical_navigator"
    static let verticalNavigatorLeft = "pref_vertical_navigator_on_left"
    static let verticalNavigatorHeight = "pref_vertical_navigator_height"
    static let longTap = "reader_long_tap"
    static let folderPerManga = "create_folder_per_manga"
    static let customBrightness = "pref_custom_brightness_key"
    static let customBrightnessValue = "custom_brightness_value"
    static let colorFilter = "pref_color_filter_key"
    static let colorFilterValue = "color_filter_value"
    static let colorFilterMode = "color_filter_mode"
    static let grayscale = "pref_grayscale"
    static let invertedColors = "pref_inverted_colors"

    // Reader extras. YKReaderKey holds the same values; the reader sheet writes them.
    static let autoWebtoonMode = "auto_webtoon_mode"
    static let swipeBack = "reader_swipe_back"
    static let holdToScroll = "reader_hold_to_scroll"
    static let autoScroll = "reader_auto_scroll"
    static let autoScrollSpeed = "reader_auto_scroll_speed"
    static let autoScrollStopMinutes = "reader_auto_scroll_stop_minutes"
    static let limitZoom = "reader_limit_zoom"
    static let pinchZoom = "reader_pinch_zoom"
    static let showStatusBar = "reader_show_status_bar"
    static let homeIndicatorAutoHide = "reader_home_indicator_auto_hide"
    static let statusBarTapTop = "reader_status_bar_tap_top"
    /// The Settings > Reader screens own these keys. `YKReaderSettingsScreens` writes the same values.
    static let pageLayout = "reader_page_layout"
    static let bottomToolbar = "reader_bottom_toolbar"
    static let bottomToolbarButtons = "reader_bottom_toolbar_buttons"
    static let imageWatermark = "reader_image_watermark"
    static let sidePaddingPaged = "reader_side_padding_paged"

    // Tracking
    static let autoUpdateTrack = "pref_auto_update_manga_sync_key"
    static let autoUpdateOnMarkRead = "pref_auto_update_manga_on_mark_read"

    // Browse
    static let hideInLibrary = "browse_hide_in_library_items"
    static let contentWarnings = "enabled_content_warnings"
    static let applyContentWarnings = "apply_content_warnings_to_installed"

    // Data and storage
    static let backupInterval = "backup_interval"
    static let lastAutoBackup = "last_auto_backup_timestamp"
    static let autoClearChapterCache = "auto_clear_chapter_cache"

    // Advanced
    static let verboseLogging = "verbose_logging"
    static let dohProvider = "doh_provider"
    static let userAgent = "default_user_agent"
}

/// One restore-default entry. Types mirror the getters of `YKPreferences`.
enum YKDefaultValue: Equatable {
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case strings([String])
}

enum YKSettingsDefaults {
    /// Every preference this Settings module writes, with the app default.
    /// The owner-observed values replace the Mihon factory value where the parent supplied one.
    /// Credentials, security keys and per-title options are intentionally absent.
    static let values: [(key: String, value: YKDefaultValue)] = [
        (YKPref.defaultTab, .string("LAST")),
        (YKPref.visibleTabIDs, .strings([])),
        (YKPref.tabLabels, .bool(true)),
        (YKPref.downloadedOnly, .bool(false)),
        (YKPref.incognitoMode, .bool(false)),
        (YKPref.themeMode, .string("DARK")),
        (YKPref.appTheme, .string("CATPPUCCIN")),
        (YKPref.trueBlack, .bool(false)),
        (YKPref.language, .string("")),
        (YKPref.tabletMode, .string("AUTOMATIC")),
        (YKPref.dateFormat, .string("")),
        (YKPref.relativeTime, .bool(true)),
        (YKPref.imagesInDescription, .bool(true)),
        (YKPref.defaultCategory, .string("-1")),
        (YKPref.categorizedDisplay, .bool(false)),
        (YKPref.displayMode, .string("COMFORTABLE_GRID")),
        (YKPref.portraitColumns, .int(4)),
        (YKPref.landscapeColumns, .int(0)),
        (YKPref.unreadBadge, .bool(true)),
        (YKPref.downloadBadge, .bool(true)),
        (YKPref.localBadge, .bool(true)),
        (YKPref.languageBadge, .bool(false)),
        (YKPref.updateInterval, .int(0)),
        (YKPref.updateRestrictions, .strings(["wifi"])),
        (YKPref.updateCategories, .strings([])),
        (YKPref.updateCategoriesExclude, .strings([])),
        (YKPref.updateMetadata, .bool(false)),
        (YKPref.updateMangaRestrictions, .strings([
            "manga_fully_read", "manga_ongoing", "manga_started", "manga_outside_release_period",
        ])),
        (YKPref.showUpdatesCount, .bool(true)),
        (YKPref.updateTitles, .bool(false)),
        (YKPref.hideMissingChapters, .bool(false)),
        (YKPref.swipeStartAction, .string("ToggleBookmark")),
        (YKPref.swipeEndAction, .string("ToggleRead")),
        (YKPref.markDuplicateRead, .strings([])),
        (YKPref.disallowNonAscii, .bool(true)),
        (YKPref.chapterNameHash, .bool(true)),
        (YKPref.downloadWiFiOnly, .bool(true)),
        (YKPref.saveAsCBZ, .bool(true)),
        (YKPref.splitTallImages, .bool(true)),
        (YKPref.parallelSources, .int(5)),
        (YKPref.parallelPages, .int(5)),
        (YKPref.removeAfterMarkedRead, .bool(false)),
        (YKPref.removeAfterReadSlots, .int(2)),
        (YKPref.removeBookmarked, .bool(false)),
        (YKPref.removeExcludeCategories, .strings([])),
        (YKPref.downloadNewChapters, .bool(true)),
        (YKPref.downloadNewUnreadOnly, .bool(false)),
        (YKPref.downloadNewCategories, .strings([])),
        (YKPref.downloadNewCategoriesExclude, .strings([])),
        (YKPref.downloadAhead, .int(0)),
        (YKPref.pageTransitions, .bool(true)),
        (YKPref.doubleTapSpeed, .int(500)),
        (YKPref.showReadingMode, .bool(true)),
        (YKPref.showNavigationOverlay, .bool(false)),
        (YKPref.pageNumber, .bool(true)),
        (YKPref.loadAheadWiFiOnly, .bool(true)),
        (YKPref.readingMode, .int(2)),
        (YKPref.orientation, .int(8)),
        (YKPref.readerTheme, .int(1)),
        (YKPref.fullscreen, .bool(true)),
        (YKPref.drawUnderCutout, .bool(true)),
        (YKPref.keepScreenOn, .bool(false)),
        (YKPref.flash, .bool(false)),
        (YKPref.flashDuration, .int(100)),
        (YKPref.flashInterval, .int(1)),
        (YKPref.flashMode, .string("BLACK")),
        (YKPref.skipRead, .bool(false)),
        (YKPref.skipFiltered, .bool(true)),
        (YKPref.skipDupe, .bool(false)),
        (YKPref.chapterTransition, .bool(true)),
        (YKPref.pagerNavigation, .int(0)),
        (YKPref.pagerInversion, .string("NONE")),
        (YKPref.imageScale, .int(1)),
        (YKPref.zoomStart, .int(1)),
        (YKPref.cropBorders, .bool(false)),
        (YKPref.landscapeZoom, .bool(true)),
        (YKPref.navigateToPan, .bool(true)),
        (YKPref.dualPageSplit, .bool(false)),
        (YKPref.dualPageInvert, .bool(false)),
        (YKPref.dualPageRotate, .bool(false)),
        (YKPref.dualPageRotateInvert, .bool(false)),
        (YKPref.webtoonNavigation, .int(0)),
        (YKPref.webtoonInversion, .string("NONE")),
        (YKPref.webtoonPadding, .int(0)),
        (YKPref.webtoonHideThreshold, .string("LOW")),
        (YKPref.cropBordersWebtoon, .bool(false)),
        (YKPref.webtoonDualPageSplit, .bool(false)),
        (YKPref.webtoonDualPageInvert, .bool(false)),
        (YKPref.webtoonDualPageRotate, .bool(false)),
        (YKPref.webtoonDualPageRotateInvert, .bool(false)),
        (YKPref.webtoonDoubleTapZoom, .bool(true)),
        (YKPref.webtoonDisableZoomOut, .bool(false)),
        (YKPref.verticalNavigator, .strings(["4"])),
        (YKPref.verticalNavigatorLeft, .bool(false)),
        (YKPref.verticalNavigatorHeight, .int(65)),
        (YKPref.longTap, .bool(true)),
        (YKPref.folderPerManga, .bool(false)),
        (YKPref.customBrightness, .bool(false)),
        (YKPref.customBrightnessValue, .int(0)),
        (YKPref.colorFilter, .bool(false)),
        (YKPref.colorFilterValue, .int(0)),
        (YKPref.colorFilterMode, .int(0)),
        (YKPref.grayscale, .bool(false)),
        (YKPref.invertedColors, .bool(false)),
        // Tachimanga reader extras. Each alias matches a YKReaderKey value.
        (YKPref.autoWebtoonMode, .bool(false)),
        (YKPref.swipeBack, .bool(true)),
        (YKPref.holdToScroll, .bool(false)),
        (YKPref.autoScroll, .bool(false)),
        (YKPref.autoScrollSpeed, .int(5)),
        (YKPref.autoScrollStopMinutes, .int(30)),
        (YKPref.limitZoom, .bool(false)),
        (YKPref.pinchZoom, .bool(true)),
        (YKPref.showStatusBar, .bool(false)),
        (YKPref.homeIndicatorAutoHide, .bool(true)),
        (YKPref.statusBarTapTop, .bool(true)),
        (YKPref.pageLayout, .int(0)),
        (YKPref.bottomToolbar, .int(0)),
        (YKPref.bottomToolbarButtons, .strings(["bookmark", "previous", "slider", "next", "settings"])),
        (YKPref.imageWatermark, .bool(false)),
        (YKPref.sidePaddingPaged, .int(0)),
        (YKPref.autoUpdateTrack, .bool(true)),
        (YKPref.autoUpdateOnMarkRead, .string("ALWAYS")),
        (YKPref.hideInLibrary, .bool(false)),
        (YKPref.contentWarnings, .strings(["SAFE", "MIXED", "NSFW"])),
        (YKPref.applyContentWarnings, .bool(true)),
        (YKPref.backupInterval, .int(12)),
        (YKPref.lastAutoBackup, .int(0)),
        (YKPref.autoClearChapterCache, .bool(false)),
        (YKPref.verboseLogging, .bool(false)),
        (YKPref.dohProvider, .int(-1)),
        (YKPref.userAgent, .string("")),
    ]

    /// Keys restored by "Reset settings". `last_auto_backup_timestamp` belongs to the backup service.
    static var resettable: [(key: String, value: YKDefaultValue)] {
        values.filter { $0.key != YKPref.lastAutoBackup }
    }
}

// MARK: - Tabs

/// The five shell tab ids and the rules of the saved tab configuration.
/// `visible_tab_ids` holds the shown ids in bar order. An absent or unusable value shows every tab.
enum YKTabConfig {
    static let library = "library"
    static let updates = "updates"
    static let history = "history"
    static let browse = "browse"
    static let more = "more"

    /// The canonical order. `YKAppShellViewController` builds the tabs in this order.
    static let allIDs = [library, updates, history, browse, more]
    /// These tabs stay visible, so Settings cannot hide them.
    static let requiredIDs: Set<String> = [library, more]
    /// `default_tab` uses this value for the tab that was open at the last launch.
    static let lastOpened = "LAST"

    /// The shown tabs. Library and More are always in the set.
    static func visibleIDs(stored: [String], allIDs: [String], required: Set<String>) -> Set<String> {
        guard !stored.isEmpty else { return Set(allIDs) }
        let known = Set(allIDs)
        var visible = Set(stored.filter { known.contains($0) })
        guard !visible.isEmpty else { return known }
        visible.formUnion(required.intersection(known))
        return visible
    }

    /// The bar order: shown tabs in the saved order, then any shown tab the saved order misses.
    static func visibleOrder(stored: [String], allIDs: [String], required: Set<String>) -> [String] {
        let visible = visibleIDs(stored: stored, allIDs: allIDs, required: required)
        var ordered: [String] = []
        for id in stored where visible.contains(id) && !ordered.contains(id) {
            ordered.append(id)
        }
        for id in allIDs where visible.contains(id) && !ordered.contains(id) {
            ordered.append(id)
        }
        return ordered
    }

    /// The Customize tabs row order: shown tabs first, then the hidden tabs.
    /// ponytail: A hidden tab keeps no saved slot, so it returns at the end of the bar.
    static func rowOrder(stored: [String], allIDs: [String], required: Set<String>) -> [String] {
        let ordered = visibleOrder(stored: stored, allIDs: allIDs, required: required)
        return ordered + allIDs.filter { !ordered.contains($0) }
    }
}

// MARK: - Options

struct YKSettingOption: Equatable {
    let id: String
    var title: String
    var detail: String? = nil
    /// A 0xRRGGBB value for a color swatch. Nil for a text-only option.
    var swatch: UInt32? = nil
    /// Extra search words, for example the Mihon raw value.
    var keywords: [String] = []
}

enum YKSettingOptions {
    static let defaultTabs = [
        YKSettingOption(id: YKTabConfig.lastOpened, title: "Last opened tab"),
        YKSettingOption(id: YKTabConfig.library, title: "Library"),
        YKSettingOption(id: YKTabConfig.updates, title: "Updates"),
        YKSettingOption(id: YKTabConfig.history, title: "History"),
        YKSettingOption(id: YKTabConfig.browse, title: "Browse"),
        YKSettingOption(id: YKTabConfig.more, title: "More"),
    ]

    static let themeModes = [
        YKSettingOption(id: "SYSTEM", title: "System"),
        YKSettingOption(id: "LIGHT", title: "Light"),
        YKSettingOption(id: "DARK", title: "Dark"),
    ]

    static let themes: [YKSettingOption] = [
        YKSettingOption(id: "DEFAULT", title: "Default"),
        YKSettingOption(id: "MONET", title: "Dynamic"),
        YKSettingOption(id: "CATPPUCCIN", title: "Catppuccin"),
        YKSettingOption(id: "GREEN_APPLE", title: "Green Apple"),
        YKSettingOption(id: "LAVENDER", title: "Lavender"),
        YKSettingOption(id: "MIDNIGHT_DUSK", title: "Midnight Dusk"),
        YKSettingOption(id: "NORD", title: "Nord"),
        YKSettingOption(id: "STRAWBERRY_DAIQUIRI", title: "Strawberry Daiquiri"),
        YKSettingOption(id: "TAKO", title: "Tako"),
        YKSettingOption(id: "TEALTURQUOISE", title: "Teal & Turquoise"),
        YKSettingOption(id: "TIDAL_WAVE", title: "Tidal Wave"),
        YKSettingOption(id: "YINYANG", title: "Yin & Yang"),
        YKSettingOption(id: "YOTSUBA", title: "Yotsuba"),
        YKSettingOption(id: "TOKYONIGHT", title: "Tokyo Night"),
        YKSettingOption(id: "MONOCHROME", title: "Monochrome"),
    ]

    static let tabletModes = [
        YKSettingOption(id: "AUTOMATIC", title: "Auto"),
        YKSettingOption(id: "ALWAYS", title: "Always"),
        YKSettingOption(id: "LANDSCAPE", title: "Landscape"),
        YKSettingOption(id: "NEVER", title: "Never"),
    ]

    /// The raw values of `YKLibraryDisplayMode`.
    static let libraryDisplayModes = [
        YKSettingOption(id: "COMPACT_GRID", title: "Compact grid"),
        YKSettingOption(id: "COMFORTABLE_GRID", title: "Comfortable grid"),
        YKSettingOption(id: "COVER_ONLY_GRID", title: "Cover-only grid"),
        YKSettingOption(id: "LIST", title: "List"),
    ]

    /// The keys write `reader_page_layout` and `reader_bottom_toolbar`. The reader screens read them.
    static let pageLayouts = [
        YKSettingOption(id: "0", title: "Single page"),
        YKSettingOption(id: "1", title: "Double page"),
        YKSettingOption(id: "2", title: "Automatic"),
    ]

    static let bottomToolbars = [
        YKSettingOption(id: "0", title: "Classic"),
        YKSettingOption(id: "1", title: "Compact"),
        YKSettingOption(id: "2", title: "Custom"),
    ]

    static let dateFormats = [
        YKSettingOption(id: "", title: "Default"),
        YKSettingOption(id: "MM/dd/yy", title: "MM/dd/yy"),
        YKSettingOption(id: "dd/MM/yy", title: "dd/MM/yy"),
        YKSettingOption(id: "yyyy-MM-dd", title: "yyyy-MM-dd"),
        YKSettingOption(id: "dd MMM yyyy", title: "dd MMM yyyy"),
        YKSettingOption(id: "MMM dd, yyyy", title: "MMM dd, yyyy"),
    ]

    static let readingModes = [
        YKSettingOption(id: "1", title: "Left to right"),
        YKSettingOption(id: "2", title: "Right to left"),
        YKSettingOption(id: "3", title: "Vertical"),
        YKSettingOption(id: "4", title: "Webtoon"),
        YKSettingOption(id: "5", title: "Continuous vertical"),
    ]

    static let orientations = [
        YKSettingOption(id: "0", title: "Default"),
        YKSettingOption(id: "8", title: "Free"),
        YKSettingOption(id: "16", title: "Portrait"),
        YKSettingOption(id: "24", title: "Landscape"),
        YKSettingOption(id: "32", title: "Locked portrait"),
        YKSettingOption(id: "40", title: "Locked landscape"),
        YKSettingOption(id: "48", title: "Reverse portrait"),
    ]

    static let readerThemes = [
        YKSettingOption(id: "0", title: "White"),
        YKSettingOption(id: "1", title: "Black"),
        YKSettingOption(id: "2", title: "Gray"),
        YKSettingOption(id: "3", title: "Automatic"),
    ]

    static let imageScales = [
        YKSettingOption(id: "1", title: "Fit screen"),
        YKSettingOption(id: "2", title: "Stretch"),
        YKSettingOption(id: "3", title: "Fit width"),
        YKSettingOption(id: "4", title: "Fit height"),
        YKSettingOption(id: "5", title: "Original size"),
        YKSettingOption(id: "6", title: "Smart fit"),
    ]

    static let zoomStarts = [
        YKSettingOption(id: "1", title: "Automatic"),
        YKSettingOption(id: "2", title: "Left"),
        YKSettingOption(id: "3", title: "Right"),
        YKSettingOption(id: "4", title: "Center"),
    ]

    static let tapZones = [
        YKSettingOption(id: "0", title: "Default"),
        YKSettingOption(id: "1", title: "L shaped"),
        YKSettingOption(id: "2", title: "Kindle-ish"),
        YKSettingOption(id: "3", title: "Edge"),
        YKSettingOption(id: "4", title: "Right and left"),
        YKSettingOption(id: "5", title: "Disabled"),
    ]

    static let inversions = [
        YKSettingOption(id: "NONE", title: "None"),
        YKSettingOption(id: "HORIZONTAL", title: "Horizontal"),
        YKSettingOption(id: "VERTICAL", title: "Vertical"),
        YKSettingOption(id: "BOTH", title: "Both"),
    ]

    static let hideThresholds = [
        YKSettingOption(id: "HIGHEST", title: "Highest"),
        YKSettingOption(id: "HIGH", title: "High"),
        YKSettingOption(id: "LOW", title: "Low"),
        YKSettingOption(id: "LOWEST", title: "Lowest"),
    ]

    static let flashModes = [
        YKSettingOption(id: "BLACK", title: "Black"),
        YKSettingOption(id: "WHITE", title: "White"),
        YKSettingOption(id: "WHITE_BLACK", title: "White then black"),
    ]

    static let colorFilterModes = [
        YKSettingOption(id: "0", title: "Source over"),
        YKSettingOption(id: "1", title: "Multiply"),
        YKSettingOption(id: "2", title: "Screen"),
        YKSettingOption(id: "3", title: "Overlay"),
        YKSettingOption(id: "4", title: "Lighten"),
        YKSettingOption(id: "5", title: "Darken"),
    ]

    static let updateIntervals = [
        YKSettingOption(id: "0", title: "Never"),
        YKSettingOption(id: "12", title: "Every 12 hours"),
        YKSettingOption(id: "24", title: "Every 24 hours"),
        YKSettingOption(id: "48", title: "Every 48 hours"),
        YKSettingOption(id: "72", title: "Every 72 hours"),
        YKSettingOption(id: "168", title: "Every week"),
    ]

    static let backupIntervals = [
        YKSettingOption(id: "0", title: "Off"),
        YKSettingOption(id: "6", title: "Every 6 hours"),
        YKSettingOption(id: "12", title: "Every 12 hours"),
        YKSettingOption(id: "24", title: "Every 24 hours"),
        YKSettingOption(id: "48", title: "Every 48 hours"),
        YKSettingOption(id: "168", title: "Every week"),
    ]

    static let deviceRestrictions = [
        YKSettingOption(id: "wifi", title: "Wi-Fi", keywords: ["connected to wifi"]),
        YKSettingOption(id: "network_not_metered", title: "Network not metered"),
        YKSettingOption(id: "ac", title: "Charging"),
    ]

    static let smartUpdateRestrictions = [
        YKSettingOption(id: "manga_fully_read", title: "Only completely read"),
        YKSettingOption(id: "manga_started", title: "Only started"),
        YKSettingOption(id: "manga_ongoing", title: "Only non-completed"),
        YKSettingOption(id: "manga_outside_release_period", title: "Only in release period"),
    ]

    static let swipeActions = [
        YKSettingOption(id: "Disabled", title: "Disabled"),
        YKSettingOption(id: "ToggleBookmark", title: "Toggle bookmark"),
        YKSettingOption(id: "ToggleRead", title: "Toggle read"),
        YKSettingOption(id: "Download", title: "Download"),
    ]

    static let duplicateReadActions = [
        YKSettingOption(id: "existing", title: "Existing chapters"),
        YKSettingOption(id: "new", title: "New chapters"),
    ]

    static let contentWarnings = [
        YKSettingOption(id: "SAFE", title: "Safe"),
        YKSettingOption(id: "MIXED", title: "Mixed"),
        YKSettingOption(id: "NSFW", title: "NSFW"),
    ]

    static let autoTrackStates = [
        YKSettingOption(id: "ALWAYS", title: "Always"),
        YKSettingOption(id: "ASK", title: "Ask"),
        YKSettingOption(id: "NEVER", title: "Never"),
    ]

    static let removeAfterRead = [
        YKSettingOption(id: "-1", title: "Disabled"),
        YKSettingOption(id: "0", title: "Last read chapter"),
        YKSettingOption(id: "1", title: "Second to last"),
        YKSettingOption(id: "2", title: "Third to last"),
        YKSettingOption(id: "3", title: "Fourth to last"),
        YKSettingOption(id: "4", title: "Fifth to last"),
    ]

    static let downloadAheadCounts = [
        YKSettingOption(id: "0", title: "Disabled"),
        YKSettingOption(id: "2", title: "Next 2 chapters"),
        YKSettingOption(id: "3", title: "Next 3 chapters"),
        YKSettingOption(id: "5", title: "Next 5 chapters"),
        YKSettingOption(id: "10", title: "Next 10 chapters"),
    ]

    static let dohProviders = [
        YKSettingOption(id: "-1", title: "Disabled"),
        YKSettingOption(id: "1", title: "Cloudflare"),
        YKSettingOption(id: "2", title: "Google"),
        YKSettingOption(id: "3", title: "AdGuard"),
        YKSettingOption(id: "4", title: "Quad9"),
        YKSettingOption(id: "5", title: "AliDNS"),
        YKSettingOption(id: "6", title: "DNSPod"),
        YKSettingOption(id: "7", title: "360"),
        YKSettingOption(id: "8", title: "Quad 101"),
        YKSettingOption(id: "9", title: "Mullvad"),
        YKSettingOption(id: "10", title: "Control D"),
        YKSettingOption(id: "11", title: "Njalla"),
        YKSettingOption(id: "12", title: "Shecan"),
    ]

    static let colorFilterValues: [YKSettingOption] = [
        YKSettingOption(id: "0x33FF0000", title: "Red", swatch: 0xFF0000),
        YKSettingOption(id: "0x33FFA500", title: "Orange", swatch: 0xFFA500),
        YKSettingOption(id: "0x33FFFF00", title: "Yellow", swatch: 0xFFFF00),
        YKSettingOption(id: "0x3300FF00", title: "Green", swatch: 0x00FF00),
        YKSettingOption(id: "0x3300FFFF", title: "Cyan", swatch: 0x00FFFF),
        YKSettingOption(id: "0x330000FF", title: "Blue", swatch: 0x0000FF),
        YKSettingOption(id: "0x33800080", title: "Purple", swatch: 0x800080),
        YKSettingOption(id: "0x33FF00FF", title: "Magenta", swatch: 0xFF00FF),
        YKSettingOption(id: "0x33FFFFFF", title: "White", swatch: 0xFFFFFF),
        YKSettingOption(id: "0x33808080", title: "Gray", swatch: 0x808080),
        YKSettingOption(id: "0x33000000", title: "Black", swatch: 0x000000),
        YKSettingOption(id: "0x66FFB6C1", title: "Soft pink", swatch: 0xFFB6C1),
    ]

    static func title(_ options: [YKSettingOption], for id: String) -> String {
        options.first { $0.id == id }?.title ?? id
    }

    static func titles(_ options: [YKSettingOption], for ids: [String]) -> [String] {
        ids.map { title(options, for: $0) }
    }
}

// MARK: - Display and validation

enum YKSettingDisplay {
    static func dateSample(_ pattern: String, now: Date = Date()) -> String {
        formattedDate(now, pattern: pattern)
    }

    static func formattedDate(_ date: Date, pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        if pattern.isEmpty {
            formatter.dateStyle = .short
            formatter.timeStyle = .none
        } else {
            formatter.dateFormat = pattern
        }
        return formatter.string(from: date)
    }

    static func relative(_ date: Date, now: Date = Date()) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale.current
        formatter.unitsStyle = .full
        formatter.dateTimeStyle = .named
        return formatter.localizedString(for: date, relativeTo: now)
    }

    static func bytes(_ count: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        return formatter.string(fromByteCount: max(0, count))
    }

    static func categorySelection(included: [String], excluded: [String], names: [String: String]) -> String {
        if included.isEmpty && excluded.isEmpty { return "All categories" }
        func list(_ ids: [String]) -> String {
            ids.map { names[$0] ?? $0 }.sorted().joined(separator: ", ")
        }
        var parts: [String] = []
        if !included.isEmpty { parts.append("Only " + list(included)) }
        if !excluded.isEmpty { parts.append("Except " + list(excluded)) }
        return parts.joined(separator: " · ")
    }

    static func defaultCategory(_ id: String, names: [String: String]) -> String {
        id == "-1" || id.isEmpty ? "Default category" : (names[id] ?? "Missing category")
    }
}

enum YKSettingValidation {
    static func webtoonPadding(_ value: Int) -> Bool { (0...25).contains(value) }
    static func brightness(_ value: Int) -> Bool { (-75...100).contains(value) }
    static func colorFilterMode(_ value: Int) -> Bool { (0...5).contains(value) }
    static func flashDuration(_ value: Int) -> Bool { (100...1500).contains(value) && value % 100 == 0 }
    static func flashInterval(_ value: Int) -> Bool { (1...10).contains(value) }
    static func parallelSources(_ value: Int) -> Bool { (1...10).contains(value) }
    static func parallelPages(_ value: Int) -> Bool { (1...15).contains(value) }
    static func verticalNavigatorHeight(_ value: Int) -> Bool { (65...100).contains(value) }

    /// The value becomes an HTTP header. Empty resets to the pinned default.
    /// OkHttp accepts visible ASCII 0x20...0x7E and tab only.
    static func userAgent(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.utf8.count <= 512 else { return false }
        if trimmed.isEmpty { return true }
        return trimmed.unicodeScalars.allSatisfy { scalar in
            scalar.value == 0x09 || (0x20...0x7E).contains(scalar.value)
        }
    }

    /// Category ids must not be blank, duplicated, or in both sets.
    static func categorySelection(included: [String], excluded: [String]) -> Bool {
        let include = Set(included.filter { !$0.isEmpty })
        let exclude = Set(excluded.filter { !$0.isEmpty })
        return include.count == included.count && exclude.count == excluded.count && include.isDisjoint(with: exclude)
    }
}

/// The library CSV choice rows. Mihon clears author and artist when title is off.
struct YKCSVChoice: Equatable {
    var title = true
    var author = true
    var artist = true

    var resolved: (title: Bool, author: Bool, artist: Bool) {
        title ? (true, author, artist) : (false, false, false)
    }

    var isExportable: Bool { resolved.title || resolved.author || resolved.artist }
}

// MARK: - Registered defaults

/// Values used when a key is absent. `UserDefaults.register(defaults:)` never overwrites a saved value.
/// Parent calls `install()` once at launch, before `YKAppContext` reads any preference.
@MainActor
enum YKDefaultRegistry {
    static func install(_ defaults: UserDefaults = .standard) {
        defaults.register(defaults: values)
    }

    static let values: [String: Any] = {
        var table: [String: Any] = [:]
        for entry in YKSettingsDefaults.values {
            let full = "yk." + entry.key
            switch entry.value {
            case .bool(let value): table[full] = value
            case .int(let value): table[full] = value
            case .double(let value): table[full] = value
            case .string(let value): table[full] = value
            case .strings(let value): table[full] = value
            }
        }
        // The owner's real Mihon values from the parsed backup. Library and shell keys are not Settings rows.
        table["yk.pref_display_mode_library"] = "COMFORTABLE_GRID"
        table["yk.pref_library_columns_portrait_key"] = 4
        table["yk.pref_library_columns_landscape_key"] = 0
        table["yk.library_sorting_mode"] = "LAST_MANGA_UPDATE,ASCENDING"
        table["yk.library_sorting_mode_default"] = ""
        table["yk.display_continue_reading_button"] = true
        table["yk.display_download_badge"] = true
        table["yk.display_unread_badge"] = true
        table["yk.display_local_badge"] = true
        table["yk.display_language_badge"] = false
        table["yk.display_number_of_items"] = false
        table["yk.display_category_tabs"] = true
        table["yk.last_used_category"] = 0
        table["yk.library_random_sort_seed"] = 0
        table["yk.pref_filter_library_downloaded_v2"] = 0
        table["yk.pref_filter_library_unread_v2"] = 0
        table["yk.pref_filter_library_started_v2"] = 0
        table["yk.pref_filter_library_bookmarked_v2"] = 0
        table["yk.pref_filter_library_completed_v2"] = 0
        table["yk.pref_filter_library_interval_custom"] = 0
        table["yk.pref_reader_theme_key"] = 1
        table["yk.pref_default_reading_mode_key"] = 2
        table["yk.crop_borders"] = false
        table["yk.pref_vertical_navigator"] = ["4"]
        table["yk.download_new"] = true
        table["yk.remove_after_read_slots"] = 2
        table["yk.pref_enable_chapter_name_hash"] = true
        return table
    }()
}
