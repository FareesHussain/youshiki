import CoreGraphics
import Foundation

// MARK: - Exact Mihon v0.21.2 reader enums, keys and defaults

/// ReadingMode.kt. `defaultMode` resolves to the global preference; it never reaches a viewer.
enum YKReadingMode: Int, CaseIterable, Sendable {
    case defaultMode = 0
    case leftToRight = 1
    case rightToLeft = 2
    case vertical = 3
    case webtoon = 4
    case continuousVertical = 5
    case gallery = 6

    var isPager: Bool { self == .leftToRight || self == .rightToLeft || self == .vertical }
    var isWebtoon: Bool { self == .webtoon || self == .continuousVertical || self == .gallery }
    var isRightToLeft: Bool { self == .rightToLeft }
    var isVerticalPager: Bool { self == .vertical }

    /// Mihon keeps blank space between long-strip pages only in the continuous mode.
    var insertsStripGaps: Bool { self == .continuousVertical }

    /// `ReadingMode.fromPreference` plus the per-manga DEFAULT fallback in `ReaderViewModel`.
    /// An unknown flag and a raw DEFAULT both resolve to the global default; a broken global
    /// default resolves to the shipped default, right to left.
    static func resolve(perManga: Int?, global: Int) -> YKReadingMode {
        let raw: Int
        if let perManga, perManga != 0, YKReadingMode(rawValue: perManga) != nil {
            raw = perManga
        } else {
            raw = global
        }
        guard let mode = YKReadingMode(rawValue: raw), mode != .defaultMode else { return .rightToLeft }
        return mode
    }

    /// One reader setting can come from four homes. The order is fixed: this manga, then a
    /// category of the entry, then the source, then the app default.
    enum ModeScope: Equatable, Sendable {
        case manga
        case category(String)
        case source(String)
        case global
    }

    @MainActor var displayName: String {
        switch self {
        case .defaultMode: YKRText("Default", key: "label_default")
        case .leftToRight: YKRText("Left to right")
        case .rightToLeft: YKRText("Right to left")
        case .vertical: YKRText("Vertical")
        case .webtoon: YKRText("Webtoon")
        case .continuousVertical: YKRText("Continuous vertical")
        case .gallery: YKRText("Gallery")
        }
    }
}

/// ReaderOrientation.kt flag values, kept exactly so per-manga flags match Mihon.
/// The reading-mode priority chain: this manga, then a category of the entry, then the source,
/// then the app default. One function so the reader and the settings sheet cannot disagree.
@MainActor
enum YKReaderModeResolver {
    static func sourceKey(_ sourceID: String) -> String { "reader.mode.source.\(sourceID)" }

    /// The first home that names a mode, in priority order.
    static func resolve(
        mangaOptions: [String: YKValue],
        categoryIDs: [String],
        categories: [YKCategory],
        sourceID: String,
        preferences: YKPreferences
    ) -> (value: Int, scope: YKReadingMode.ModeScope)? {
        if let value = named(mangaOptions.int(YKReaderKey.mangaReadingMode)) {
            return (value, .manga)
        }
        // A category the entry belongs to, in category order.
        let ordered = categories.sorted { $0.order < $1.order }
        for category in ordered where categoryIDs.contains(category.id) {
            if let value = named(category.readingMode) { return (value, .category(category.name)) }
        }
        if let value = named(preferences.int(sourceKey(sourceID))) {
            return (value, .source(sourceID))
        }
        return nil
    }

    /// The options the reader loads: the resolved override rides as the series value, so one
    /// resolver feeds `YKReaderSettings.load`.
    static func apply(
        mangaOptions: [String: YKValue],
        categoryIDs: [String],
        categories: [YKCategory],
        sourceID: String,
        preferences: YKPreferences
    ) -> [String: YKValue] {
        guard let resolved = resolve(mangaOptions: mangaOptions, categoryIDs: categoryIDs,
                                     categories: categories, sourceID: sourceID,
                                     preferences: preferences) else { return mangaOptions }
        var options = mangaOptions
        options[YKReaderKey.mangaReadingMode] = .int(resolved.value)
        return options
    }

    private static func named(_ raw: Int?) -> Int? {
        guard let raw, raw != 0, YKReadingMode(rawValue: raw) != nil else { return nil }
        return raw
    }
}

enum YKReaderOrientation: Int, CaseIterable, Sendable {
    case defaultOrientation = 0x0
    case free = 0x8
    case portrait = 0x10
    case landscape = 0x18
    case lockedPortrait = 0x20
    case lockedLandscape = 0x28
    case reversePortrait = 0x30

    static func resolve(perManga: Int?, global: Int) -> YKReaderOrientation {
        let raw: Int
        if let perManga, perManga != 0, YKReaderOrientation(rawValue: perManga) != nil {
            raw = perManga
        } else {
            raw = global
        }
        guard let orientation = YKReaderOrientation(rawValue: raw), orientation != .defaultOrientation else { return .free }
        return orientation
    }

    @MainActor var displayName: String {
        switch self {
        case .defaultOrientation: YKRText("Default", key: "label_default")
        case .free: YKRText("Free")
        case .portrait: YKRText("Portrait")
        case .landscape: YKRText("Landscape")
        case .lockedPortrait: YKRText("Locked portrait")
        case .lockedLandscape: YKRText("Locked landscape")
        case .reversePortrait: YKRText("Reverse portrait")
        }
    }
}

/// ReaderPreferences.TapZones order. The raw value is the stored index.
enum YKTapZoneLayout: Int, CaseIterable, Sendable {
    case standard = 0
    case lNavigation = 1
    case kindlish = 2
    case edge = 3
    case rightAndLeft = 4
    case disabled = 5

    @MainActor var displayName: String {
        switch self {
        case .standard: YKRText("Default", key: "label_default")
        case .lNavigation: YKRText("L shaped", key: "l_nav")
        case .kindlish: YKRText("Kindle-ish", key: "kindlish_nav")
        case .edge: YKRText("Edge", key: "edge_nav")
        case .rightAndLeft: YKRText("Right and left", key: "right_and_left_nav")
        case .disabled: YKRText("Disabled", key: "disabled_nav")
        }
    }
}

/// ReaderPreferences.TappingInvertMode.
enum YKTapInvert: String, CaseIterable, Sendable {
    case none = "NONE"
    case horizontal = "HORIZONTAL"
    case vertical = "VERTICAL"
    case both = "BOTH"

    var invertsHorizontal: Bool { self == .horizontal || self == .both }
    var invertsVertical: Bool { self == .vertical || self == .both }

    @MainActor var displayName: String {
        switch self {
        case .none: YKRText("None", key: "tapping_inverted_none")
        case .horizontal: YKRText("Horizontal", key: "tapping_inverted_horizontal")
        case .vertical: YKRText("Vertical", key: "tapping_inverted_vertical")
        case .both: YKRText("Both", key: "tapping_inverted_both")
        }
    }
}

/// ReaderPreferences.ZoomStart, stored 1...4.
enum YKZoomStart: Int, CaseIterable, Sendable {
    case automatic = 1
    case left = 2
    case right = 3
    case center = 4

    @MainActor var displayName: String {
        switch self {
        case .automatic: YKRText("Automatic", key: "zoom_start_automatic")
        case .left: YKRText("Left", key: "zoom_start_left")
        case .right: YKRText("Right", key: "zoom_start_right")
        case .center: YKRText("Center", key: "zoom_start_center")
        }
    }

    /// PagerConfig.zoomTypeFromPreference.
    static func position(for mode: YKReadingMode, start: YKZoomStart) -> YKZoomStart {
        switch start {
        case .automatic:
            switch mode {
            case .leftToRight: .left
            case .rightToLeft: .right
            default: .center
            }
        default: start
        }
    }
}

/// ReaderPreferences.ImageScaleType, stored 1...6.
enum YKImageScaleType: Int, CaseIterable, Sendable {
    case fitScreen = 1
    case stretch = 2
    case fitWidth = 3
    case fitHeight = 4
    case originalSize = 5
    case smartFit = 6

    @MainActor var displayName: String {
        switch self {
        case .fitScreen: YKRText("Fit screen", key: "scale_type_fit_screen")
        case .stretch: YKRText("Stretch", key: "scale_type_stretch")
        case .fitWidth: YKRText("Fit width", key: "scale_type_fit_width")
        case .fitHeight: YKRText("Fit height", key: "scale_type_fit_height")
        case .originalSize: YKRText("Original size", key: "scale_type_original_size")
        case .smartFit: YKRText("Smart fit", key: "scale_type_smart_fit")
        }
    }
}

/// ReaderActivity reader themes.
enum YKReaderTheme: Int, CaseIterable, Sendable {
    case white = 0
    case black = 1
    case gray = 2
    case automatic = 3

    @MainActor var displayName: String {
        switch self {
        case .white: YKRText("White", key: "white_background")
        case .black: YKRText("Black", key: "black_background")
        case .gray: YKRText("Gray", key: "gray_background")
        case .automatic: YKRText("Automatic", key: "automatic_background")
        }
    }
}

/// ReaderPreferences.ColorFilterMode order. API 28+ blend modes apply on every iOS version.
enum YKColorFilterMode: Int, CaseIterable, Sendable {
    case sourceOver = 0
    case multiply = 1
    case screen = 2
    case overlay = 3
    case lighten = 4
    case darken = 5

    @MainActor var displayName: String {
        switch self {
        case .sourceOver: YKRText("Default", key: "label_default")
        case .multiply: YKRText("Multiply", key: "filter_mode_multiply")
        case .screen: YKRText("Screen", key: "filter_mode_screen")
        case .overlay: YKRText("Overlay", key: "filter_mode_overlay")
        case .lighten: YKRText("Lighten", key: "filter_mode_lighten")
        case .darken: YKRText("Darken", key: "filter_mode_darken")
        }
    }
}

/// ReaderPreferences.FlashColor.
enum YKFlashColor: String, CaseIterable, Sendable {
    case black = "BLACK"
    case white = "WHITE"
    case whiteBlack = "WHITE_BLACK"

    @MainActor var displayName: String {
        switch self {
        case .black: YKRText("Black", key: "pref_flash_style_black")
        case .white: YKRText("White", key: "pref_flash_style_white")
        case .whiteBlack: YKRText("White then black", key: "pref_flash_style_white_black")
        }
    }
}

/// ReaderPreferences.ReaderHideThreshold, in points after screen scaling.
enum YKReaderHideThreshold: Int, CaseIterable, Sendable {
    case highest = 5
    case high = 13
    case low = 31
    case lowest = 47

    static func from(_ raw: String) -> YKReaderHideThreshold {
        switch raw.uppercased() {
        case "HIGHEST": .highest
        case "HIGH": .high
        case "LOWEST": .lowest
        default: .low
        }
    }
}

/// Page pairing for the paged viewer. Stored 0...2 in `reader_page_layout`.
enum YKPageLayout: Int, CaseIterable, Sendable {
    case singlePage = 0
    case doublePage = 1
    case automatic = 2

    /// A double page needs two slots, so the layout only changes the pager.
    var pairsPages: Bool { self != .singlePage }

    @MainActor var displayName: String {
        switch self {
        case .singlePage: YKRText("Single page")
        case .doublePage: YKRText("Double page")
        case .automatic: YKRText("Automatic")
        }
    }
}

/// Bottom toolbar layout. Stored 0...2 in `reader_bottom_toolbar`.
enum YKReaderBottomToolbar: Int, CaseIterable, Sendable {
    case classic = 0
    case compact = 1
    case custom = 2

    @MainActor var displayName: String {
        switch self {
        case .classic: YKRText("Classic")
        case .compact: YKRText("Compact")
        case .custom: YKRText("Custom")
        }
    }
}

/// One bottom toolbar button. The order is the Classic bar: the chapter and seek row, then the
/// four actions. Bookmark sits in the top bar, so only a Custom bar can add it.
enum YKReaderToolbarButton: String, CaseIterable, Sendable {
    case previous
    case slider
    case next
    case readingMode
    case rotation
    case crop
    case bookmark
    case settings

    @MainActor var displayName: String {
        switch self {
        case .previous: YKRText("Previous chapter")
        case .slider: YKRText("Page slider")
        case .next: YKRText("Next chapter")
        case .readingMode: YKRText("Reading mode")
        case .rotation: YKRText("Rotation")
        case .crop: YKRText("Crop borders", key: "pref_crop_borders")
        case .bookmark: YKRText("Bookmark")
        case .settings: YKRText("Reader settings")
        }
    }

    /// The SF Symbol the chrome draws for this button.
    var symbol: String {
        switch self {
        case .previous: "chevron.left"
        case .slider: "capsule.portrait"
        case .next: "chevron.right"
        case .readingMode: "rectangle.split.3x1"
        case .rotation: "rotate.right"
        case .crop: "crop"
        case .bookmark: "bookmark"
        case .settings: "slider.horizontal.3"
        }
    }

    /// Settings is the only button the reader keeps, so it never offers Remove.
    var isRemovable: Bool { self != .settings }

    /// The two rows of the Classic bar, as `YKReaderChromeView` draws them.
    static let classicRows: [[YKReaderToolbarButton]] = [
        [.previous, .slider, .next],
        [.readingMode, .rotation, .crop, .settings],
    ]
    static let compactRows: [[YKReaderToolbarButton]] = [
        [.readingMode, .rotation, .crop, .settings],
    ]

    static let classic: [YKReaderToolbarButton] = classicRows.flatMap { $0 }
    static let compact: [YKReaderToolbarButton] = compactRows.flatMap { $0 }
}

// MARK: - Preference keys

/// Exact Mihon keys. `YKPreferences` adds the `yk.` namespace itself.
enum YKReaderKey {
    static let pageTransitions = "pref_enable_transitions_key"
    static let loadAheadOnlyOverWiFi = "pref_reader_load_ahead_only_over_wifi"
    static let flash = "pref_reader_flash"
    static let flashDuration = "pref_reader_flash_duration"
    static let flashInterval = "pref_reader_flash_interval"
    static let flashMode = "pref_reader_flash_mode"
    static let doubleTapAnimationSpeed = "pref_double_tap_anim_speed"
    static let showPageNumber = "pref_show_page_number_key"
    static let verticalNavigator = "pref_vertical_navigator"
    static let verticalNavigatorOnLeft = "pref_vertical_navigator_on_left"
    static let verticalNavigatorHeight = "pref_vertical_navigator_height"
    static let showReadingMode = "pref_show_reading_mode"
    static let fullscreen = "fullscreen"
    static let drawUnderCutout = "cutout_short"
    static let keepScreenOn = "pref_keep_screen_on_key"
    static let defaultReadingMode = "pref_default_reading_mode_key"
    static let defaultOrientation = "pref_default_orientation_type_key"
    static let webtoonDoubleTapZoom = "pref_enable_double_tap_zoom_webtoon"
    static let imageScaleType = "pref_image_scale_type_key"
    static let zoomStart = "pref_zoom_start_key"
    static let readerTheme = "pref_reader_theme_key"
    static let alwaysShowChapterTransition = "always_show_chapter_transition"
    static let cropBorders = "crop_borders"
    static let navigateToPan = "navigate_pan"
    static let landscapeZoom = "landscape_zoom"
    static let cropBordersWebtoon = "crop_borders_webtoon"
    static let webtoonSidePadding = "webtoon_side_padding"
    static let readerHideThreshold = "reader_hide_threshold"
    static let folderPerManga = "create_folder_per_manga"
    static let skipRead = "skip_read"
    static let skipFiltered = "skip_filtered"
    static let skipDupe = "skip_dupe"
    static let webtoonDisableZoomOut = "webtoon_disable_zoom_out"
    static let dualPageSplit = "pref_dual_page_split"
    static let dualPageInvert = "pref_dual_page_invert"
    static let dualPageSplitWebtoon = "pref_dual_page_split_webtoon"
    static let dualPageInvertWebtoon = "pref_dual_page_invert_webtoon"
    static let dualPageRotate = "pref_dual_page_rotate"
    static let dualPageRotateInvert = "pref_dual_page_rotate_invert"
    static let dualPageRotateWebtoon = "pref_dual_page_rotate_webtoon"
    static let dualPageRotateInvertWebtoon = "pref_dual_page_rotate_invert_webtoon"
    static let customBrightness = "pref_custom_brightness_key"
    static let customBrightnessValue = "custom_brightness_value"
    static let colorFilter = "pref_color_filter_key"
    static let colorFilterValue = "color_filter_value"
    static let colorFilterMode = "color_filter_mode"
    static let grayscale = "pref_grayscale"
    static let invertedColors = "pref_inverted_colors"
    static let longTap = "reader_long_tap"
    static let navigationModePager = "reader_navigation_mode_pager"
    static let navigationModeWebtoon = "reader_navigation_mode_webtoon"
    static let tappingInverted = "reader_tapping_inverted"
    static let tappingInvertedWebtoon = "reader_tapping_inverted_webtoon"
    static let navigationOverlayNewUser = "reader_navigation_overlay_new_user"
    static let navigationOverlayOnStart = "reader_navigation_overlay_on_start"

    // Tachimanga reader extras. Every one reads through `YKReaderOverrides`, so a series value wins.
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
    static let pageLayout = "reader_page_layout"
    static let bottomToolbar = "reader_bottom_toolbar"
    static let bottomToolbarButtons = "reader_bottom_toolbar_buttons"
    static let imageWatermark = "reader_image_watermark"
    static let sidePaddingPaged = "reader_side_padding_paged"

    // Cross-feature keys, owned by More/Downloads. Reader only reads them.
    static let incognitoMode = "incognito_mode"
    static let incognitoExtensions = "incognito_extensions"
    static let autoUpdateTrack = "pref_auto_update_manga_sync_key"
    static let autoUpdateOnMarkRead = "pref_auto_update_manga_on_mark_read"
    static let autoDownloadWhileReading = "auto_download_while_reading"
    static let removeAfterReadSlots = "remove_after_read_slots"
    static let markDuplicateReadChapterRead = "mark_duplicate_read_chapter_read"
    static let downloadedOnly = "pref_downloaded_only"

    // Per-manga keys inside YKReadingState.mangaOptions[manga.id].
    static let mangaReadingMode = "reader.mode"
    static let mangaOrientation = "reader.orientation"

    /// Reader keys the reader sheet stores inside `mangaOptions` for one series.
    /// Reset custom settings clears these and only these. Chapter sort, filters,
    /// notes, progress and downloads keep their own per-manga keys.
    static let perSeriesKeys: Set<String> = [
        mangaReadingMode, mangaOrientation,
        pageTransitions, showPageNumber,
        verticalNavigator, verticalNavigatorOnLeft, verticalNavigatorHeight,
        fullscreen, drawUnderCutout, keepScreenOn, alwaysShowChapterTransition,
        webtoonDoubleTapZoom, webtoonDisableZoomOut, imageScaleType, zoomStart, readerTheme,
        cropBorders, navigateToPan, landscapeZoom, cropBordersWebtoon, webtoonSidePadding,
        dualPageSplit, dualPageInvert, dualPageRotate, dualPageRotateInvert,
        dualPageSplitWebtoon, dualPageInvertWebtoon, dualPageRotateWebtoon, dualPageRotateInvertWebtoon,
        customBrightness, customBrightnessValue,
        colorFilter, colorFilterValue, colorFilterMode, grayscale, invertedColors,
        longTap, navigationModePager, navigationModeWebtoon, tappingInverted, tappingInvertedWebtoon,
        flash, flashDuration, flashInterval, flashMode,
        autoWebtoonMode, swipeBack, holdToScroll,
        autoScroll, autoScrollSpeed, autoScrollStopMinutes,
        limitZoom, pinchZoom, showStatusBar, homeIndicatorAutoHide, statusBarTapTop,
        pageLayout, bottomToolbar, bottomToolbarButtons, imageWatermark, sidePaddingPaged,
    ]

    // Detail-owned keys the reader reads.
    static let chapterSort = "chapters.sort"
    static let chapterSortAscending = "chapters.sort.ascending"
    static let excludedScanlators = "excludedScanlators"
    static let filterUnread = "chapters.filter.unread"
    static let filterDownloaded = "chapters.filter.downloaded"
    static let filterBookmarked = "chapters.filter.bookmarked"
}

// MARK: - Settings snapshot

/// One immutable read of every reader preference plus the per-manga overrides.
/// The controller reloads it after a settings change and applies only the affected part.
struct YKReaderSettings: Sendable {
    var mode: YKReadingMode = .rightToLeft
    var orientation: YKReaderOrientation = .free
    var showReadingModeHint = true

    var pageTransitions = true
    var loadAheadOnlyOverWiFi = true
    var doubleTapAnimationSeconds: Double = 0.5
    var showPageNumber = true
    var verticalNavigatorModes: Set<Int> = []
    var verticalNavigatorOnLeft = false
    var verticalNavigatorHeight = 65
    var fullscreen = true
    var drawUnderCutout = true
    var keepScreenOn = false
    var alwaysShowChapterTransition = true

    var webtoonDoubleTapZoom = true
    var webtoonDisableZoomOut = false
    var imageScaleType: YKImageScaleType = .fitScreen
    var zoomStart: YKZoomStart = .automatic
    var theme: YKReaderTheme = .black

    var cropBorders = false
    var navigateToPan = true
    var landscapeZoom = true
    var cropBordersWebtoon = false
    var webtoonSidePadding = 0
    var sidePaddingPaged = 0
    var pageLayout: YKPageLayout = .singlePage
    var bottomToolbar: YKReaderBottomToolbar = .classic
    var toolbarButtons: [YKReaderToolbarButton] = YKReaderToolbarButton.classic
    var imageWatermark = false
    var hideThreshold: YKReaderHideThreshold = .low

    var skipRead = false
    var skipFiltered = true
    var skipDupe = false

    var dualPageSplit = false
    var dualPageInvert = false
    var dualPageSplitWebtoon = false
    var dualPageInvertWebtoon = false
    var dualPageRotate = false
    var dualPageRotateInvert = false
    var dualPageRotateWebtoon = false
    var dualPageRotateInvertWebtoon = false

    var customBrightness = false
    var customBrightnessValue = 0
    var colorFilter = false
    var colorFilterValue = 0
    var colorFilterMode: YKColorFilterMode = .sourceOver
    var grayscale = false
    var invertedColors = false

    var longTap = true
    var navigationModePager: YKTapZoneLayout = .standard
    var navigationModeWebtoon: YKTapZoneLayout = .standard
    var tapInvert: YKTapInvert = .none
    var tapInvertWebtoon: YKTapInvert = .none
    var navigationOverlayNewUser = true
    var navigationOverlayOnStart = false

    var autoWebtoonMode = false
    var swipeBack = true
    var holdToScroll = false
    var autoScroll = false
    var autoScrollSpeed = 5
    var autoScrollStopMinutes = 30
    var limitZoom = false
    var pinchZoom = true
    var showStatusBar = false
    var homeIndicatorAutoHide = true
    var statusBarTapTop = true

    var flashOnPageChange = false
    var flashDurationMilliseconds = 100
    var flashInterval = 1
    var flashColor: YKFlashColor = .black

    var incognito = false
    var autoUpdateTrack = true
    var autoUpdateOnMarkRead = "ALWAYS"
    /// Contains `existing` when the user asked to mark duplicate chapters read.
    var markDuplicateReadChapterRead: [String] = []
    var downloadedOnly = false
    var autoDownloadWhileReading = 0
    var removeAfterReadSlots = -1

    var chapterSort = 1
    var chapterSortAscending = false
    var excludedScanlators: [String] = []
    var filterUnread = 0
    var filterDownloaded = 0
    var filterBookmarked = 0

    var isWebtoonMode: Bool { mode.isWebtoon }
    var usesDualPageSplit: Bool { mode.isWebtoon ? dualPageSplitWebtoon : dualPageSplit }
    var usesDualPageRotate: Bool { mode.isWebtoon ? dualPageRotateWebtoon : dualPageRotate }
    var dualPageInverted: Bool { mode.isWebtoon ? dualPageInvertWebtoon : dualPageInvert }
    var dualPageRotateInverted: Bool { mode.isWebtoon ? dualPageRotateInvertWebtoon : dualPageRotateInvert }

    var activeTapLayout: YKTapZoneLayout {
        mode.isWebtoon ? navigationModeWebtoon : navigationModePager
    }

    var activeTapInvert: YKTapInvert {
        mode.isWebtoon ? tapInvertWebtoon : tapInvert
    }

    /// The buttons the chrome draws for the active toolbar layout.
    var activeToolbarButtons: [YKReaderToolbarButton] {
        switch bottomToolbar {
        case .classic: YKReaderToolbarButton.classic
        case .compact: YKReaderToolbarButton.compact
        case .custom: toolbarButtons
        }
    }

    var pageAnimation: Bool { pageTransitions }

    /// Auto scroll pace. One speed step is 80 points per second.
    var autoScrollPointsPerSecond: CGFloat { CGFloat(autoScrollSpeed) * 80 }

    /// PagerConfig.zoomStartPosition for the active mode.
    var resolvedZoomStart: YKZoomStart {
        YKZoomStart.position(for: mode, start: zoomStart)
    }

    /// Resolves the viewer mode. An explicit series mode wins. `autoWebtoonMode` upgrades a
    /// series with no explicit mode when its genres name a long strip.
    static func resolvedMode(
        perSeries: Int?,
        global: Int,
        autoWebtoon: Bool,
        genres: [String]
    ) -> YKReadingMode {
        let mode = YKReadingMode.resolve(perManga: perSeries, global: global)
        guard autoWebtoon, (perSeries ?? 0) == 0, isWebtoonGenre(genres) else { return mode }
        return .webtoon
    }

    /// True when a genre names a long strip. Case, leading and trailing space do not matter.
    static func isWebtoonGenre(_ genres: [String]) -> Bool {
        genres.contains {
            let genre = $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return genre == "webtoon" || genre == "long strip"
        }
    }
}

