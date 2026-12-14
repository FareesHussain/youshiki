import UIKit

// MARK: - Per-series overrides

/// Reads one reader preference. A series option of the right type wins, then the global
/// preference, then the caller default. It never writes.
@MainActor
struct YKReaderOverrides {
    let preferences: YKPreferences
    let mangaOptions: [String: YKValue]

    func bool(_ key: String, default value: Bool) -> Bool {
        mangaOptions.bool(key) ?? preferences.bool(key, default: value)
    }

    func int(_ key: String, default value: Int) -> Int {
        mangaOptions.int(key) ?? preferences.int(key, default: value)
    }

    func double(_ key: String, default value: Double) -> Double {
        switch mangaOptions[key] {
        case .double(let stored): stored
        case .int(let stored): Double(stored)
        default: preferences.double(key, default: value)
        }
    }

    func string(_ key: String, default value: String) -> String {
        mangaOptions.string(key) ?? preferences.string(key, default: value)
    }

    func strings(_ key: String, default value: [String]) -> [String] {
        guard case .array = mangaOptions[key] else { return preferences.strings(key, default: value) }
        return mangaOptions.stringArray(key)
    }
}

// MARK: - Settings that need app services

@MainActor
extension YKReaderSettings {
    var imageStyle: YKReaderImageStyle {
        YKReaderImageStyle(
            grayscale: grayscale,
            inverted: invertedColors,
            filterColor: colorFilter ? colorFilterValue : 0,
            filterMode: colorFilterMode,
            cropBorders: isWebtoonMode ? cropBordersWebtoon : cropBorders
        )
    }

    var readerBackground: UIColor {
        YKReaderPalette.background(for: theme, isDarkAppearance: YKReaderPalette.appIsDark)
    }

    static func load(
        preferences: YKPreferences,
        mangaOptions: [String: YKValue],
        manga: YKManga? = nil
    ) -> YKReaderSettings {
        var settings = YKReaderSettings()
        let o = YKReaderOverrides(preferences: preferences, mangaOptions: mangaOptions)
        // Mihon packs the per-series mode in viewerFlags & 0x7 and the orientation in
        // viewerFlags & 0x38. An explicit reader key wins; a zero value stays DEFAULT.
        let viewerFlags = mangaOptions.int("viewerFlags")

        let perSeriesMode = mangaOptions.int(YKReaderKey.mangaReadingMode) ?? viewerFlags.map { $0 & 0x7 }
        settings.autoWebtoonMode = o.bool(YKReaderKey.autoWebtoonMode, default: false)
        settings.mode = YKReaderSettings.resolvedMode(
            perSeries: perSeriesMode,
            global: o.int(YKReaderKey.defaultReadingMode, default: 2),
            autoWebtoon: settings.autoWebtoonMode,
            genres: manga?.genres ?? []
        )
        settings.orientation = YKReaderOrientation.resolve(
            perManga: mangaOptions.int(YKReaderKey.mangaOrientation) ?? viewerFlags.map { $0 & 0x38 },
            global: o.int(YKReaderKey.defaultOrientation, default: YKReaderOrientation.free.rawValue)
        )
        settings.showReadingModeHint = o.bool(YKReaderKey.showReadingMode, default: true)

        settings.pageTransitions = o.bool(YKReaderKey.pageTransitions, default: true)
        settings.loadAheadOnlyOverWiFi = o.bool(YKReaderKey.loadAheadOnlyOverWiFi, default: true)
        settings.doubleTapAnimationSeconds = Double(o.int(YKReaderKey.doubleTapAnimationSpeed, default: 500)) / 1000
        settings.showPageNumber = o.bool(YKReaderKey.showPageNumber, default: true)
        settings.verticalNavigatorModes = Set(
            o.strings(YKReaderKey.verticalNavigator, default: []).compactMap { Int($0) }
        )
        settings.verticalNavigatorOnLeft = o.bool(YKReaderKey.verticalNavigatorOnLeft, default: false)
        settings.verticalNavigatorHeight = min(100, max(65, o.int(YKReaderKey.verticalNavigatorHeight, default: 65)))
        settings.fullscreen = o.bool(YKReaderKey.fullscreen, default: true)
        settings.drawUnderCutout = o.bool(YKReaderKey.drawUnderCutout, default: true)
        settings.keepScreenOn = o.bool(YKReaderKey.keepScreenOn, default: false)
        settings.alwaysShowChapterTransition = o.bool(YKReaderKey.alwaysShowChapterTransition, default: true)

        settings.webtoonDoubleTapZoom = o.bool(YKReaderKey.webtoonDoubleTapZoom, default: true)
        settings.webtoonDisableZoomOut = o.bool(YKReaderKey.webtoonDisableZoomOut, default: false)
        settings.imageScaleType = YKImageScaleType(rawValue: o.int(YKReaderKey.imageScaleType, default: 1)) ?? .fitScreen
        settings.zoomStart = YKZoomStart(rawValue: o.int(YKReaderKey.zoomStart, default: 1)) ?? .automatic
        settings.theme = YKReaderTheme(rawValue: o.int(YKReaderKey.readerTheme, default: 1)) ?? .black

        settings.cropBorders = o.bool(YKReaderKey.cropBorders, default: false)
        settings.navigateToPan = o.bool(YKReaderKey.navigateToPan, default: true)
        settings.landscapeZoom = o.bool(YKReaderKey.landscapeZoom, default: true)
        settings.cropBordersWebtoon = o.bool(YKReaderKey.cropBordersWebtoon, default: false)
        settings.webtoonSidePadding = min(40, max(0, o.int(YKReaderKey.webtoonSidePadding, default: 0)))
        settings.sidePaddingPaged = min(40, max(0, o.int(YKReaderKey.sidePaddingPaged, default: 0)))
        settings.pageLayout = YKPageLayout(rawValue: o.int(YKReaderKey.pageLayout, default: 0)) ?? .singlePage
        settings.bottomToolbar = YKReaderBottomToolbar(rawValue: o.int(YKReaderKey.bottomToolbar, default: 0)) ?? .classic
        settings.toolbarButtons = Self.toolbarButtons(o.strings(YKReaderKey.bottomToolbarButtons, default: []))
        settings.imageWatermark = o.bool(YKReaderKey.imageWatermark, default: false)
        settings.hideThreshold = YKReaderHideThreshold.from(o.string(YKReaderKey.readerHideThreshold, default: "LOW"))

        settings.skipRead = o.bool(YKReaderKey.skipRead, default: false)
        settings.skipFiltered = o.bool(YKReaderKey.skipFiltered, default: true)
        settings.skipDupe = o.bool(YKReaderKey.skipDupe, default: false)

        settings.dualPageSplit = o.bool(YKReaderKey.dualPageSplit, default: false)
        settings.dualPageInvert = o.bool(YKReaderKey.dualPageInvert, default: false)
        settings.dualPageSplitWebtoon = o.bool(YKReaderKey.dualPageSplitWebtoon, default: false)
        settings.dualPageInvertWebtoon = o.bool(YKReaderKey.dualPageInvertWebtoon, default: false)
        settings.dualPageRotate = o.bool(YKReaderKey.dualPageRotate, default: false)
        settings.dualPageRotateInvert = o.bool(YKReaderKey.dualPageRotateInvert, default: false)
        settings.dualPageRotateWebtoon = o.bool(YKReaderKey.dualPageRotateWebtoon, default: false)
        settings.dualPageRotateInvertWebtoon = o.bool(YKReaderKey.dualPageRotateInvertWebtoon, default: false)

        settings.customBrightness = o.bool(YKReaderKey.customBrightness, default: false)
        settings.customBrightnessValue = min(100, max(-75, o.int(YKReaderKey.customBrightnessValue, default: 0)))
        settings.colorFilter = o.bool(YKReaderKey.colorFilter, default: false)
        settings.colorFilterValue = o.int(YKReaderKey.colorFilterValue, default: 0)
        settings.colorFilterMode = YKColorFilterMode(rawValue: o.int(YKReaderKey.colorFilterMode, default: 0)) ?? .sourceOver
        settings.grayscale = o.bool(YKReaderKey.grayscale, default: false)
        settings.invertedColors = o.bool(YKReaderKey.invertedColors, default: false)

        settings.longTap = o.bool(YKReaderKey.longTap, default: true)
        settings.navigationModePager = YKTapZoneLayout(rawValue: o.int(YKReaderKey.navigationModePager, default: 0)) ?? .standard
        settings.navigationModeWebtoon = YKTapZoneLayout(rawValue: o.int(YKReaderKey.navigationModeWebtoon, default: 0)) ?? .standard
        settings.tapInvert = YKTapInvert(rawValue: o.string(YKReaderKey.tappingInverted, default: "NONE")) ?? .none
        settings.tapInvertWebtoon = YKTapInvert(rawValue: o.string(YKReaderKey.tappingInvertedWebtoon, default: "NONE")) ?? .none
        settings.navigationOverlayNewUser = o.bool(YKReaderKey.navigationOverlayNewUser, default: true)
        settings.navigationOverlayOnStart = o.bool(YKReaderKey.navigationOverlayOnStart, default: false)

        settings.swipeBack = o.bool(YKReaderKey.swipeBack, default: true)
        settings.holdToScroll = o.bool(YKReaderKey.holdToScroll, default: false)
        settings.autoScroll = o.bool(YKReaderKey.autoScroll, default: false)
        settings.autoScrollSpeed = min(10, max(1, o.int(YKReaderKey.autoScrollSpeed, default: 5)))
        settings.autoScrollStopMinutes = max(0, o.int(YKReaderKey.autoScrollStopMinutes, default: 30))
        settings.limitZoom = o.bool(YKReaderKey.limitZoom, default: false)
        settings.pinchZoom = o.bool(YKReaderKey.pinchZoom, default: true)
        settings.showStatusBar = o.bool(YKReaderKey.showStatusBar, default: false)
        settings.homeIndicatorAutoHide = o.bool(YKReaderKey.homeIndicatorAutoHide, default: true)
        settings.statusBarTapTop = o.bool(YKReaderKey.statusBarTapTop, default: true)

        settings.flashOnPageChange = o.bool(YKReaderKey.flash, default: false)
        settings.flashDurationMilliseconds = min(1500, max(100, o.int(YKReaderKey.flashDuration, default: 100)))
        settings.flashInterval = min(10, max(1, o.int(YKReaderKey.flashInterval, default: 1)))
        settings.flashColor = YKFlashColor(rawValue: o.string(YKReaderKey.flashMode, default: "BLACK")) ?? .black

        settings.incognito = Self.isIncognito(preferences: preferences, manga: manga)
        settings.autoUpdateTrack = o.bool(YKReaderKey.autoUpdateTrack, default: true)
        settings.autoUpdateOnMarkRead = o.string(YKReaderKey.autoUpdateOnMarkRead, default: "ALWAYS")
        settings.markDuplicateReadChapterRead = o.strings(YKReaderKey.markDuplicateReadChapterRead, default: [])
            .map { $0.lowercased() }
        settings.downloadedOnly = o.bool(YKReaderKey.downloadedOnly, default: false)
        settings.autoDownloadWhileReading = max(0, o.int(YKReaderKey.autoDownloadWhileReading, default: 0))
        settings.removeAfterReadSlots = max(-1, o.int(YKReaderKey.removeAfterReadSlots, default: -1))

        settings.chapterSort = mangaOptions.int(YKReaderKey.chapterSort) ?? 1
        settings.chapterSortAscending = mangaOptions.bool(YKReaderKey.chapterSortAscending) ?? false
        settings.excludedScanlators = mangaOptions.stringArray(YKReaderKey.excludedScanlators)
            .map { $0.lowercased() }
        settings.filterUnread = mangaOptions.int(YKReaderKey.filterUnread) ?? 0
        settings.filterDownloaded = mangaOptions.int(YKReaderKey.filterDownloaded) ?? 0
        settings.filterBookmarked = mangaOptions.int(YKReaderKey.filterBookmarked) ?? 0

        return settings
    }

    /// Stored button ids, cleaned: unknown ids drop, duplicates drop, order holds, and Settings
    /// stays in the list because the chrome always offers a way back to its settings.
    static func toolbarButtons(_ stored: [String]) -> [YKReaderToolbarButton] {
        var seen = Set<YKReaderToolbarButton>()
        var buttons = stored.compactMap { YKReaderToolbarButton(rawValue: $0) }.filter { seen.insert($0).inserted }
        if !buttons.contains(.settings) { buttons.append(.settings) }
        #if DEBUG
        // A stored list is never empty and never names one button twice.
        assert(!buttons.isEmpty)
        assert(Set(buttons).count == buttons.count)
        assert(buttons.contains(.settings))
        #endif
        return buttons
    }

    /// Incognito is global, or per installed source package, as in `GetIncognitoState`.
    static func isIncognito(preferences: YKPreferences, manga: YKManga?) -> Bool {
        if preferences.bool(YKReaderKey.incognitoMode, default: false) { return true }
        guard let manga else { return false }
        let packages = preferences.strings(YKReaderKey.incognitoExtensions, default: [])
        guard !packages.isEmpty else { return false }
        let package = manga.sourceID.split(separator: "#").first.map(String.init) ?? manga.sourceID
        return packages
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .contains(package.lowercased())
    }
}

// MARK: - Palette

@MainActor
enum YKReaderPalette {
    static var appIsDark: Bool {
        UITraitCollection.current.userInterfaceStyle != .light
    }

    static func background(for theme: YKReaderTheme, isDarkAppearance: Bool) -> UIColor {
        switch theme {
        case .white: .white
        case .black: .black
        case .gray: UIColor(white: 0x20 / 255, alpha: 1)
        case .automatic: isDarkAppearance ? UIColor(white: 0x20 / 255, alpha: 1) : .white
        }
    }

    /// Text that stays readable on the chosen reader background.
    static func ink(on background: UIColor) -> UIColor {
        var white: CGFloat = 0
        background.getWhite(&white, alpha: nil)
        return white > 0.5 ? UIColor(white: 0.08, alpha: 1) : .white
    }
}
