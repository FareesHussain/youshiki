import Foundation

// MARK: - Group and destination

struct YKSettingsSection {
    let title: String?
    let items: [YKSettingItem]

    init(title: String?, items: [YKSettingItem]) {
        self.title = title
        self.items = items
    }
}

enum YKSettingsGroup: String, CaseIterable, Sendable {
    case general, appearance, library, reader, downloads, tracking, browse, dataStorage, security, advanced, about

    var title: String {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .library: "Library"
        case .reader: "Reader"
        case .downloads: "Downloads"
        case .tracking: "Tracking"
        case .browse: "Browse"
        case .dataStorage: "Data and storage"
        case .security: "Security and privacy"
        case .advanced: "Advanced"
        case .about: "About"
        }
    }

    var subtitle: String {
        switch self {
        case .general: "Default tab, tab order and labels"
        case .appearance: "Theme, date & time format"
        case .library: "Categories, display, global update"
        case .reader: "Reading mode, layout, toolbar"
        case .downloads: "Concurrency, delete rules, download ahead"
        case .tracking: "One-way progress sync, enhanced sync"
        case .browse: "Sources, extensions, global search"
        case .dataStorage: "Manual & automatic backups, storage space"
        case .security: "App lock, secure screen"
        case .advanced: "Dump crash logs, battery optimizations"
        case .about: "Version, licenses, privacy, help"
        }
    }

    var symbol: String {
        switch self {
        case .general: "rectangle.stack"
        case .appearance: "paintpalette"
        case .library: "books.vertical"
        case .reader: "book"
        case .downloads: "arrow.down.circle"
        case .tracking: "arrow.triangle.2.circlepath"
        case .browse: "safari"
        case .dataStorage: "externaldrive"
        case .security: "lock.shield"
        case .advanced: "chevron.left.forwardslash.chevron.right"
        case .about: "info.circle"
        }
    }
}

enum YKSettingsDestination: Sendable {
    case group(YKSettingsGroup)
    case customizeTabs
    case categories
    case statistics
    case downloads
    case trackingSettings
    case backup
    case localSource
    case extensionStores
    case security
    case diagnostics
    case onboarding
    case licenses
    case privacy
    case about
    case support
    case language
    /// A pushed reader settings screen. `YKReaderSettingsScreens` builds it.
    case readerSettings(YKReaderSettingsScreen)
}

enum YKSettingsAction: Sendable {
    case pickDefaultCategory
    case pickUpdateCategories
    case pickDownloadNewCategories
    case pickRemoveExcludeCategories
    case filterColor
    case storageDetails
    case clearChapterCache
    case exportCSV
    case exportDiagnostics
    case lastBackupDetails
    case refreshMetadata
    case refreshCovers
    case updateLibraryNow
    case resetViewerFlags
    case clearHistory
    case clearDatabase
    case reindexDownloads
    case clearCookies
    case clearWebViewData
    case resetSettings
    case editBrightness
    case openAppSettings
    case chooseAppIcon
    case openHelp
    case appUpdateInfo
    case revokeExtensionTrust
    case editDoH
    case editUserAgent
    case resetUserAgent
}

enum YKSettingsEffect: Sendable {
    case none
    case appearance
    case layout
    case language
    case librarySchedule
    case backupSchedule
    case contentWarnings
}

// MARK: - Condition

enum YKSettingCondition: Sendable {
    case always
    case boolTrue(key: String, default: Bool)
    case intPositive(key: String, default: Int)
    case intEquals(key: String, default: Int, value: Int)
    case intNotEquals(key: String, default: Int, value: Int)
    case stringNotEquals(key: String, default: String, value: String)
    case stringsNotEmpty(key: String, default: [String])
    case stringNotEmpty(key: String, default: String)
}

// MARK: - Item

/// One integer axis of a stepper row. Two axes share one row, for example portrait and landscape.
struct YKStepperAxis: Sendable {
    let key: String
    /// "Portrait", or nil for a single value.
    let name: String?
    let range: ClosedRange<Int>
    /// The value used when the preference is absent.
    let value: Int
    /// The title shown instead of a value below the range, for example "Auto" for zero.
    let zeroTitle: String?
}

struct YKSettingItem {
    enum Kind {
        case toggle(key: String, default: Bool)
        case choice(key: String, default: YKDefaultValue, options: [YKSettingOption])
        case multi(key: String, default: [String], options: [YKSettingOption])
        case stepper(axes: [YKStepperAxis])
        case action(YKSettingsAction)
        case navigation(YKSettingsDestination)
        case info(String)
    }

    let id: String
    let title: String
    let subtitle: String?
    let symbol: String
    let kind: Kind
    var condition: YKSettingCondition = .always
    var effect: YKSettingsEffect = .none
    /// Mutually exclusive toggles share a group. Turning one on clears the others.
    var exclusiveGroup: String? = nil
    /// A dynamic trailing value, for counts, sizes and dates.
    var detail: (@MainActor (YKAppContext) -> String?)? = nil
}

struct YKSettingsSearchEntry: Sendable {
    let title: String
    let subtitle: String?
    let path: String
    let destination: YKSettingsDestination
    let keywords: [String]
}

// MARK: - Catalog

@MainActor
enum YKSettingsCatalog {
    static func sections(for group: YKSettingsGroup) -> [YKSettingsSection] {
        switch group {
        case .general: general
        case .appearance: appearance
        case .library: library
        case .reader: reader
        case .downloads: downloads
        case .browse: browse
        case .dataStorage: dataStorage
        case .advanced: advanced
        case .tracking, .security, .about: []
        }
    }

    /// Search covers every group except About, as Mihon does. Information rows and hidden rows are skipped.
    static func searchEntries(context: YKAppContext) -> [YKSettingsSearchEntry] {
        var entries: [YKSettingsSearchEntry] = []
        for group in YKSettingsGroup.allCases where group != .about {
            entries.append(YKSettingsSearchEntry(
                title: group.title, subtitle: group.subtitle, path: "All settings",
                destination: .group(group), keywords: [group.rawValue]
            ))
            guard group != .tracking, group != .security else { continue }
            for section in sections(for: group) {
                for item in section.items {
                    if case .info = item.kind { continue }
                    if !isVisible(item, context: context) { continue }
                    entries.append(YKSettingsSearchEntry(
                        title: item.title,
                        subtitle: item.subtitle,
                        path: "All settings › \(group.title)",
                        destination: .group(group),
                        keywords: []
                    ))
                }
            }
        }
        return entries.filter { !($0.title.isEmpty) }
    }

    static func isVisible(_ item: YKSettingItem, context: YKAppContext) -> Bool {
        let preferences = context.preferences
        switch item.condition {
        case .always:
            return true
        case .boolTrue(let key, let value):
            return preferences.bool(key, default: value)
        case .intPositive(let key, let value):
            return preferences.int(key, default: value) > 0
        case .intEquals(let key, let value, let expected):
            return preferences.int(key, default: value) == expected
        case .intNotEquals(let key, let value, let expected):
            return preferences.int(key, default: value) != expected
        case .stringNotEquals(let key, let value, let expected):
            return preferences.string(key, default: value).uppercased() != expected.uppercased()
        case .stringsNotEmpty(let key, let value):
            return !preferences.strings(key, default: value).isEmpty
        case .stringNotEmpty(let key, let value):
            return !preferences.string(key, default: value).isEmpty
        }
    }

    // MARK: General

    private static let general: [YKSettingsSection] = [
        YKSettingsSection(title: "Tabs", items: [
            .choice(
                id: "general.defaultTab",
                title: "Default tab",
                subtitle: "The tab the app opens on",
                symbol: "rectangle.stack",
                key: YKPref.defaultTab,
                default: .string(YKTabConfig.lastOpened),
                options: YKSettingOptions.defaultTabs
            ),
            .navigation(
                id: "general.customizeTabs",
                title: "Customize tabs",
                subtitle: "Show, hide and reorder tabs",
                symbol: "slider.horizontal.3",
                destination: .customizeTabs
            ),
        ]),
    ]

    // MARK: Appearance

    private static let appearance: [YKSettingsSection] = [
        YKSettingsSection(title: "Theme", items: [
            .choice(
                id: "appearance.theme",
                title: "Theme",
                subtitle: "The colour palette",
                symbol: "paintpalette",
                key: YKPref.appTheme,
                default: .string("CATPPUCCIN"),
                options: YKSettingOptions.themes,
                effect: .appearance
            ),
            .choice(
                id: "appearance.mode",
                title: "Theme mode",
                subtitle: "System, light or dark",
                symbol: "circle.lefthalf.filled",
                key: YKPref.themeMode,
                default: .string("DARK"),
                options: YKSettingOptions.themeModes,
                effect: .appearance
            ),
            .toggle(
                id: "appearance.trueBlack",
                title: "Pure black dark mode",
                subtitle: "Black background and white text in the dark scheme",
                symbol: "moon.fill",
                key: YKPref.trueBlack,
                default: false,
                condition: .stringNotEquals(key: YKPref.themeMode, default: "DARK", value: "LIGHT"),
                effect: .appearance
            ),
            .toggle(
                id: "appearance.autoThemeColor",
                title: "Auto theme colour",
                subtitle: "Tint the entry screen with the cover colour",
                symbol: "paintpalette.fill",
                key: "auto_theme_color",
                default: true,
                effect: .appearance
            ),
            .info(
                id: "appearance.themeInfo",
                text: "All Mihon palettes are available. Dynamic uses the system colours. The default is Catppuccin dark."
            ),
        ]),
        YKSettingsSection(title: "Display", items: [
            .action(
                id: "appearance.appIcon",
                title: "App icon",
                subtitle: "Choose the icon on the home screen",
                symbol: "app.badge",
                action: .chooseAppIcon,
                detail: { _ in YKText(YKAppIcon.current.title) }
            ),
            .navigation(
                id: "appearance.language",
                title: "App language",
                subtitle: "Native Mihon translations. Restart-free rebuild.",
                symbol: "globe",
                destination: .language,
                detail: { _ in
                    let code = YKLocalization.language
                    return code.isEmpty ? YKText("System") : YKLocalization.languageName(code)
                }
            ),
            .choice(
                id: "appearance.tablet",
                title: "Tablet UI",
                subtitle: "Automatic follows the window size",
                symbol: "ipad.and.iphone",
                key: YKPref.tabletMode,
                default: .string("AUTOMATIC"),
                options: YKSettingOptions.tabletModes,
                effect: .layout
            ),
            .choice(
                id: "appearance.dateFormat",
                title: "Date format",
                subtitle: "Used by history, updates and manga details",
                symbol: "calendar",
                key: YKPref.dateFormat,
                default: .string(""),
                options: YKSettingOptions.dateFormats
            ),
            .toggle(
                id: "appearance.relativeTime",
                title: "Relative timestamps",
                subtitle: "Show “Today” instead of the date",
                symbol: "clock",
                key: YKPref.relativeTime,
                default: true
            ),
            .toggle(
                id: "appearance.imagesInDescription",
                title: "Images in description",
                subtitle: "Render images inside a manga description",
                symbol: "photo",
                key: YKPref.imagesInDescription,
                default: true
            ),
        ]),
    ]

    // MARK: Library

    private static let library: [YKSettingsSection] = [
        YKSettingsSection(title: "Categories", items: [
            .navigation(
                id: "library.editCategories",
                title: "Edit categories",
                subtitle: nil,
                symbol: "tag",
                destination: .categories
            ),
            .action(
                id: "library.defaultCategory",
                title: "Default category",
                subtitle: "The category for a new library entry",
                symbol: "folder",
                action: .pickDefaultCategory
            ),
            .toggle(
                id: "library.categorizedDisplay",
                title: "Categorized display settings",
                subtitle: "Show each category with its own sort and filters",
                symbol: "rectangle.3.group",
                key: YKPref.categorizedDisplay,
                default: false
            ),
        ]),
        YKSettingsSection(title: "Display", items: [
            .choice(
                id: "library.displayMode",
                title: "Display mode",
                subtitle: nil,
                symbol: "square.grid.2x2",
                key: YKPref.displayMode,
                default: .string("COMFORTABLE_GRID"),
                options: YKSettingOptions.libraryDisplayModes
            ),
            .stepper(
                id: "library.itemsPerRow",
                title: "Items per row",
                symbol: "square.grid.3x3",
                axes: [
                    YKStepperAxis(key: YKPref.portraitColumns, name: "Portrait", range: 1...10,
                                  value: 4, zeroTitle: nil),
                    YKStepperAxis(key: YKPref.landscapeColumns, name: "Landscape", range: 1...10,
                                  value: 4, zeroTitle: "Auto"),
                ]
            ),
        ]),
        YKSettingsSection(title: "Badges", items: [
            .toggle(
                id: "library.badgeUnread", title: "Unread chapters", subtitle: nil,
                symbol: "circle.dashed", key: YKPref.unreadBadge, default: true
            ),
            .toggle(
                id: "library.badgeDownload", title: "Downloaded chapters", subtitle: nil,
                symbol: "arrow.down.circle", key: YKPref.downloadBadge, default: true
            ),
            .toggle(
                id: "library.badgeLocal", title: "Local source", subtitle: nil,
                symbol: "folder", key: YKPref.localBadge, default: true
            ),
            .toggle(
                id: "library.badgeLanguage", title: "Language", subtitle: nil,
                symbol: "globe", key: YKPref.languageBadge, default: false
            ),
        ]),
        YKSettingsSection(title: "Global update", items: [
            .choice(
                id: "library.interval",
                title: "Update interval",
                subtitle: "Automatic library update",
                symbol: "arrow.clockwise",
                key: YKPref.updateInterval,
                default: .int(0),
                options: YKSettingOptions.updateIntervals,
                effect: .librarySchedule
            ),
            .multi(
                id: "library.restrictions",
                title: "Device restrictions",
                subtitle: "Only update when these conditions hold",
                symbol: "wifi",
                key: YKPref.updateRestrictions,
                default: ["wifi"],
                options: YKSettingOptions.deviceRestrictions,
                condition: .intPositive(key: YKPref.updateInterval, default: 0),
                effect: .librarySchedule
            ),
            .action(
                id: "library.updateCategories",
                title: "Categories",
                subtitle: "Choose which categories the global update visits",
                symbol: "tag",
                action: .pickUpdateCategories
            ),
            .toggle(
                id: "library.updateMetadata",
                title: "Automatically refresh metadata",
                subtitle: nil,
                symbol: "photo.badge.arrow.down",
                key: YKPref.updateMetadata,
                default: false
            ),
            .multi(
                id: "library.smartUpdate",
                title: "Smart update",
                subtitle: "Only update entries that match",
                symbol: "line.3.horizontal.decrease",
                key: YKPref.updateMangaRestrictions,
                default: ["manga_fully_read", "manga_ongoing", "manga_started", "manga_outside_release_period"],
                options: YKSettingOptions.smartUpdateRestrictions
            ),
            .toggle(
                id: "library.updateBadge",
                title: "Show updates count badge",
                subtitle: "A badge on the Updates destination",
                symbol: "app.badge",
                key: YKPref.showUpdatesCount,
                default: true
            ),
            .action(
                id: "library.updateNow",
                title: "Update library now",
                subtitle: "Start one manual update",
                symbol: "arrow.triangle.2.circlepath",
                action: .updateLibraryNow
            ),
            .action(
                id: "library.refreshCovers",
                title: "Refresh library covers",
                subtitle: nil,
                symbol: "photo.badge.arrow.down",
                action: .refreshCovers
            ),
            .info(
                id: "library.backgroundInfo",
                text: "iOS runs a background update when the system grants time. A manual update starts here at any time."
            ),
        ]),
        YKSettingsSection(title: "Chapter behaviour", items: [
            .choice(
                id: "library.swipeStart",
                title: "Swipe start action",
                subtitle: "Swipe towards the end",
                symbol: "hand.draw",
                key: YKPref.swipeStartAction,
                default: .string("ToggleBookmark"),
                options: YKSettingOptions.swipeActions
            ),
            .choice(
                id: "library.swipeEnd",
                title: "Swipe end action",
                subtitle: "Swipe towards the start",
                symbol: "hand.draw.fill",
                key: YKPref.swipeEndAction,
                default: .string("ToggleRead"),
                options: YKSettingOptions.swipeActions
            ),
            .multi(
                id: "library.duplicateRead",
                title: "Mark duplicate chapters as read",
                subtitle: "When a chapter number already exists",
                symbol: "checkmark.circle",
                key: YKPref.markDuplicateRead,
                default: [],
                options: YKSettingOptions.duplicateReadActions
            ),
            .toggle(
                id: "library.hideMissing",
                title: "Hide missing chapter indicators",
                subtitle: "Do not show gaps between chapter numbers",
                symbol: "eye.slash",
                key: YKPref.hideMissingChapters,
                default: false
            ),
        ]),
    ]

    // MARK: Reader

    /// The ten Tachimanga rows. A value row opens its reader settings screen and shows the value
    /// that screen writes, from the same key. The switches act in place. No reader control appears
    /// twice: the in-reader sheet and these screens share one component and one key.
    private static let reader: [YKSettingsSection] = [
        YKSettingsSection(title: nil, items: [
            .navigation(
                id: "reader.mode", title: "Reading mode",
                subtitle: nil, symbol: "book", destination: .readerSettings(.readingMode),
                detail: { context in
                    YKText(YKSettingOptions.title(
                        YKSettingOptions.readingModes,
                        for: String(context.preferences.int(YKPref.readingMode, default: 2))))
                }
            ),
            .navigation(
                id: "reader.pageLayout", title: "Page layout",
                subtitle: nil, symbol: "rectangle.split.2x1", destination: .readerSettings(.pageLayout),
                detail: { context in
                    YKText(YKSettingOptions.title(
                        YKSettingOptions.pageLayouts,
                        for: String(context.preferences.int(YKPref.pageLayout, default: 0))))
                }
            ),
            .navigation(
                id: "reader.tapZones", title: "Tap zones",
                subtitle: nil, symbol: "hand.point.up", destination: .readerSettings(.tapZones),
                detail: { context in
                    YKText(YKSettingOptions.title(
                        YKSettingOptions.tapZones,
                        for: String(context.preferences.int(YKPref.pagerNavigation, default: 0))))
                }
            ),
            .navigation(
                id: "reader.bottomToolbar", title: "Bottom toolbar",
                subtitle: nil, symbol: "menubar.rectangle", destination: .readerSettings(.bottomToolbar),
                detail: { context in
                    YKText(YKSettingOptions.title(
                        YKSettingOptions.bottomToolbars,
                        for: String(context.preferences.int(YKPref.bottomToolbar, default: 0))))
                }
            ),
            .navigation(
                id: "reader.background", title: "Background color",
                subtitle: nil, symbol: "circle.fill", destination: .readerSettings(.background),
                detail: { context in
                    YKText(YKSettingOptions.title(
                        YKSettingOptions.readerThemes,
                        for: String(context.preferences.int(YKPref.readerTheme, default: 1))))
                }
            ),
            .toggle(
                id: "reader.autoWebtoonMode", title: "Auto webtoon mode",
                subtitle: "Use Webtoon mode when the tags say webtoon or long strip",
                symbol: "wand.and.stars", key: YKPref.autoWebtoonMode, default: false
            ),
            .navigation(
                id: "reader.sidePadding", title: "Side padding",
                subtitle: nil, symbol: "rectangle.lefthalf.inset.filled",
                destination: .readerSettings(.sidePadding)
            ),
            .toggle(
                id: "reader.skipDupe", title: "Skip duplicate chapters",
                subtitle: nil, symbol: "doc.on.doc", key: YKPref.skipDupe, default: false
            ),
            .choice(
                id: "reader.orientation", title: "Default orientation",
                subtitle: "The rotation the reader asks for",
                symbol: "rectangle.portrait.rotate",
                key: YKReaderKey.defaultOrientation, default: .int(8),
                options: YKSettingOptions.orientations
            ),
            .toggle(
                id: "reader.skipRead", title: "Skip read chapters",
                subtitle: "A transition starts at the first unread chapter",
                symbol: "checkmark.circle", key: YKReaderKey.skipRead, default: false
            ),
            .toggle(
                id: "reader.skipFiltered", title: "Skip filtered chapters",
                subtitle: "A transition skips the chapters the filter hides",
                symbol: "line.3.horizontal.decrease", key: YKReaderKey.skipFiltered, default: true
            ),
            .toggle(
                id: "reader.loadAheadOnlyOverWiFi", title: "Load ahead on Wi-Fi only",
                subtitle: nil, symbol: "wifi", key: YKPref.loadAheadWiFiOnly, default: true
            ),
            .toggle(
                id: "reader.cropBorders", title: "Crop borders",
                subtitle: "Removes the white margin around a page",
                symbol: "crop", key: YKReaderKey.cropBorders, default: false
            ),
            .toggle(
                id: "reader.cropBordersWebtoon", title: "Crop borders in Webtoon mode",
                subtitle: nil, symbol: "crop.rotate", key: YKReaderKey.cropBordersWebtoon, default: false
            ),
            .toggle(
                id: "reader.dualPageRotate", title: "Rotate wide pages",
                subtitle: "Turns a landscape page upright in a dual-page spread",
                symbol: "rotate.right", key: YKReaderKey.dualPageRotate, default: false
            ),
            .toggle(
                id: "reader.dualPageRotateInvert", title: "Invert page rotation",
                subtitle: nil, symbol: "arrow.triangle.2.circlepath",
                key: YKReaderKey.dualPageRotateInvert, default: false
            ),
            .toggle(
                id: "reader.imageWatermark", title: "Watermark saved images",
                subtitle: "Add a Youshiki mark to a saved or shared page",
                symbol: "drop", key: YKPref.imageWatermark, default: false
            ),
            .navigation(
                id: "reader.advanced", title: "Advanced",
                subtitle: nil, symbol: "slider.horizontal.3",
                destination: .readerSettings(.advanced)
            ),
        ]),
    ]

    // MARK: Downloads

    private static let downloads: [YKSettingsSection] = [
        YKSettingsSection(title: "Downloads", items: [
            .stepper(
                id: "downloads.concurrent", title: "Concurrent downloads",
                symbol: "square.stack.3d.up",
                axes: [YKStepperAxis(
                    key: YKPref.parallelSources, name: nil, range: 1...10, value: 5, zeroTitle: nil)]
            ),
            .info(
                id: "downloads.background",
                text: "Background Download: iOS gives the queue a short window when the app leaves the screen, then pauses it and saves the state. No app setting can extend that window."
            ),
            .choice(
                id: "downloads.deleteAfterRead", title: "Delete download after reading", subtitle: nil,
                symbol: "clock.arrow.circlepath", key: YKPref.removeAfterReadSlots, default: .int(2),
                options: YKSettingOptions.removeAfterRead
            ),
            .toggle(
                id: "downloads.wifi", title: "Connected to Wi-Fi", subtitle: nil,
                symbol: "wifi", key: YKPref.downloadWiFiOnly, default: true
            ),
            .toggle(
                id: "downloads.cbz", title: "Save as CBZ archive", subtitle: nil,
                symbol: "archivebox", key: YKPref.saveAsCBZ, default: true
            ),
            .toggle(
                id: "downloads.splitTall", title: "Split tall images", subtitle: "Improves reader performance",
                symbol: "rectangle.split.3x1", key: YKPref.splitTallImages, default: true
            ),
            .stepper(
                id: "downloads.pages", title: "Concurrent page downloads",
                symbol: "photo.stack",
                axes: [YKStepperAxis(
                    key: YKPref.parallelPages, name: nil, range: 1...15, value: 5, zeroTitle: nil)]
            ),
        ]),
        YKSettingsSection(title: "Delete chapters", items: [
            .toggle(
                id: "downloads.removeMarked", title: "Remove after marked as read", subtitle: nil,
                symbol: "trash", key: YKPref.removeAfterMarkedRead, default: false
            ),
            .toggle(
                id: "downloads.removeBookmarked", title: "Remove bookmarked chapters", subtitle: nil,
                symbol: "bookmark", key: YKPref.removeBookmarked, default: false
            ),
            .action(
                id: "downloads.removeExcluded", title: "Excluded categories",
                subtitle: "Never delete read chapters in these categories",
                symbol: "tag.slash", action: .pickRemoveExcludeCategories
            ),
        ]),
        YKSettingsSection(title: "Auto download", items: [
            .toggle(
                id: "downloads.new", title: "Download new chapters", subtitle: nil,
                symbol: "arrow.down.circle", key: YKPref.downloadNewChapters, default: true
            ),
            .toggle(
                id: "downloads.newUnread", title: "Download new unread chapters only", subtitle: nil,
                symbol: "circle.dashed", key: YKPref.downloadNewUnreadOnly, default: false,
                condition: .boolTrue(key: YKPref.downloadNewChapters, default: true)
            ),
            .action(
                id: "downloads.newCategories", title: "Download new chapters for categories",
                subtitle: nil, symbol: "tag", action: .pickDownloadNewCategories,
                condition: .boolTrue(key: YKPref.downloadNewChapters, default: true)
            ),
        ]),
        YKSettingsSection(title: "Download ahead", items: [
            .choice(
                id: "downloads.ahead", title: "Auto download while reading", subtitle: nil,
                symbol: "text.line.first.and.arrowtriangle.forward", key: YKPref.downloadAhead, default: .int(0),
                options: YKSettingOptions.downloadAheadCounts
            ),
            .info(
                id: "downloads.aheadInfo",
                text: "Downloads the next chapters while you read. Chapters that already have a file are skipped."
            ),
        ]),
    ]

    // MARK: Browse

    private static let browse: [YKSettingsSection] = [
        YKSettingsSection(title: "Sources", items: [
            .toggle(
                id: "browse.hideLibrary", title: "Hide in library items", subtitle: "Hide entries that are already in the library",
                symbol: "eye.slash", key: YKPref.hideInLibrary, default: false
            ),
            .navigation(
                id: "browse.stores", title: "Extension stores", subtitle: "Add and refresh extension index URLs",
                symbol: "shippingbox", destination: .extensionStores
            ),
        ]),
        YKSettingsSection(title: "Extensions", items: [
            .multi(
                id: "browse.warnings", title: "Allowed content warnings",
                subtitle: "Extensions with another warning do not load",
                symbol: "exclamationmark.triangle", key: YKPref.contentWarnings,
                default: ["SAFE", "MIXED", "NSFW"], options: YKSettingOptions.contentWarnings,
                effect: .contentWarnings
            ),
            .toggle(
                id: "browse.applyWarnings", title: "Apply content warnings to installed extensions",
                subtitle: "Filter already installed sources too",
                symbol: "checkmark.shield", key: YKPref.applyContentWarnings, default: true,
                effect: .contentWarnings
            ),
            .info(
                id: "browse.warningInfo",
                text: "Changing a warning or turning off the filter asks for device authentication first."
            ),
        ]),
    ]

    // MARK: Data and storage

    private static let dataStorage: [YKSettingsSection] = [
        YKSettingsSection(title: "Backup", items: [
            .navigation(
                id: "data.backup", title: "Create or restore a backup",
                subtitle: "Real gzip Mihon .tachibk files with merge restore",
                symbol: "arrow.up.arrow.down.circle", destination: .backup
            ),
            .choice(
                id: "data.backupInterval", title: "Automatic backup interval", subtitle: nil,
                symbol: "clock.arrow.circlepath", key: YKPref.backupInterval, default: .int(12),
                options: YKSettingOptions.backupIntervals, effect: .backupSchedule
            ),
            .action(
                id: "data.lastBackup", title: "Last automatic backup", subtitle: nil,
                symbol: "clock", action: .lastBackupDetails,
                detail: { context in
                    let milliseconds = context.preferences.int(YKPref.lastAutoBackup, default: 0)
                    guard milliseconds > 0 else { return "Never" }
                    let date = Date(timeIntervalSince1970: Double(milliseconds) / 1_000)
                    return YKSettingDisplay.relative(date)
                }
            ),
            .navigation(
                id: "data.localSource", title: "Local source",
                subtitle: "Folders and archives on this device",
                symbol: "folder", destination: .localSource
            ),
        ]),
        YKSettingsSection(title: "Storage", items: [
            .action(
                id: "data.storage", title: "Storage usage", subtitle: nil,
                symbol: "internaldrive", action: .storageDetails
            ),
            .action(
                id: "data.clearCache", title: "Clear chapter cache", subtitle: "Downloaded chapters are not removed",
                symbol: "trash", action: .clearChapterCache,
                detail: { _ in nil }
            ),
            .toggle(
                id: "data.autoClear", title: "Auto clear chapter cache", subtitle: "Clear the page cache when the app launches",
                symbol: "autostartstop", key: YKPref.autoClearChapterCache, default: false
            ),
            .action(
                id: "data.exportCSV", title: "Export library as CSV",
                subtitle: "Title, author and artist columns",
                symbol: "tablecells", action: .exportCSV
            ),
            .info(
                id: "data.locationLimit",
                text: "iOS keeps app data in the app container. A user-selected storage location is not available. Downloaded files survive a cache clear and an update."
            ),
        ]),
    ]

    // MARK: Advanced

    private static let advanced: [YKSettingsSection] = [
        YKSettingsSection(title: "Diagnostics", items: [
            .action(
                id: "advanced.exportLogs", title: "Export diagnostics",
                subtitle: "App, engine, storage and failure counts. No titles, URLs or tokens.",
                symbol: "square.and.arrow.up", action: .exportDiagnostics
            ),
            .toggle(
                id: "advanced.verbose", title: "Verbose logging",
                subtitle: "Operation time and failure state only. No request data.",
                symbol: "ladybug", key: YKPref.verboseLogging, default: false
            ),
            .navigation(
                id: "advanced.debugInfo", title: "Debug information",
                subtitle: "Live runtime probe and build details",
                symbol: "ladybug", destination: .diagnostics
            ),
            .navigation(
                id: "advanced.onboarding", title: "Onboarding guide",
                subtitle: "The first-run flow",
                symbol: "sparkles", destination: .onboarding
            ),
            .action(
                id: "advanced.notifications", title: "Manage notifications",
                subtitle: "Opens the real iOS settings for Youshiki",
                symbol: "bell", action: .openAppSettings
            ),
            .info(
                id: "advanced.backgroundInfo",
                text: "iOS controls background refresh and battery use. An app cannot turn off battery optimization or keep a download service alive in the way Android does."
            ),
        ]),
        YKSettingsSection(title: "Data", items: [
            .info(
                id: "advanced.downloadCacheInfo",
                text: "The iOS download manager checks its files on every start, so there is no separate cache to invalidate. The storage summary shows the real bytes."
            ),
            .action(
                id: "advanced.clearHistory", title: "Clear reading history",
                subtitle: "Keeps library entries and chapter progress",
                symbol: "clock.arrow.circlepath", action: .clearHistory
            ),
            .action(
                id: "advanced.clearDatabase", title: "Clear database",
                subtitle: "Delete history for entries that are not saved in your library",
                symbol: "cylinder.split.1x2", action: .clearDatabase
            ),
            .action(
                id: "advanced.reindexDownloads", title: "Reindex downloads",
                subtitle: "Force app to recheck downloaded chapters",
                symbol: "arrow.triangle.2.circlepath", action: .reindexDownloads
            ),
        ]),
        YKSettingsSection(title: "Network", items: [
            .action(
                id: "advanced.clearCookies", title: "Clear cookies",
                subtitle: "Clears every source cookie in the engine",
                symbol: "network.slash", action: .clearCookies
            ),
            .action(
                id: "advanced.clearWebData", title: "Clear WebView data",
                subtitle: "Clears the source browser. System sign-in data stays in iOS.",
                symbol: "trash", action: .clearWebViewData
            ),
            .action(
                id: "advanced.doh", title: "DNS over HTTPS", subtitle: "Changes the engine DNS resolver",
                symbol: "network", action: .editDoH,
                detail: { context in
                    YKText(YKSettingOptions.title(
                        YKSettingOptions.dohProviders,
                        for: String(context.preferences.int(YKPref.dohProvider, default: -1))))
                }
            ),
            .action(
                id: "advanced.userAgent", title: "User agent", subtitle: "Used by every source request",
                symbol: "textformat", action: .editUserAgent,
                detail: { context in
                    let value = context.preferences.string(YKPref.userAgent)
                    return value.isEmpty ? YKText("App default") : value
                }
            ),
            .action(
                id: "advanced.resetUserAgent", title: "Reset user agent",
                subtitle: "Use the pinned engine default",
                symbol: "arrow.counterclockwise", action: .resetUserAgent,
                condition: .stringNotEmpty(key: YKPref.userAgent, default: "")
            ),
            .info(
                id: "advanced.networkRestart",
                text: "The engine writes the network configuration on the next JVM start. A change that needs it asks you to close and open Youshiki. No current request is changed."
            ),
        ]),
        YKSettingsSection(title: "Library files", items: [
            .action(
                id: "advanced.refreshCovers", title: "Refresh library covers", subtitle: nil,
                symbol: "photo.badge.arrow.down", action: .refreshCovers
            ),
            .action(
                id: "advanced.refreshMetadata", title: "Refresh library metadata", subtitle: nil,
                symbol: "arrow.clockwise", action: .refreshMetadata
            ),
            .action(
                id: "advanced.resetViewer", title: "Reset viewer flags",
                subtitle: "Clears the per-series reading mode and orientation only",
                symbol: "arrow.counterclockwise", action: .resetViewerFlags
            ),
            .toggle(
                id: "advanced.updateTitles", title: "Update library manga titles",
                subtitle: "Use the source title during metadata refresh",
                symbol: "textformat", key: YKPref.updateTitles, default: false
            ),
            .toggle(
                id: "advanced.nonAscii", title: "Disallow non-ASCII filenames",
                subtitle: "Required on iOS: the engine rejects a path with a non-ASCII character",
                symbol: "character.cursor.ibeam", key: YKPref.disallowNonAscii, default: true
            ),
            .toggle(
                id: "advanced.chapterHash", title: "Add a chapter name hash",
                subtitle: "Avoid collisions between equal chapter names",
                symbol: "number", key: YKPref.chapterNameHash, default: true
            ),
        ]),
        YKSettingsSection(title: "Display profile and memory", items: [
            .info(
                id: "advanced.displayProfileLimit",
                text: "Android applies an ICC display profile to the reader. iOS does not expose a per-app display profile, so the reader uses the system wide colour management."
            ),
            .info(
                id: "advanced.bitmapLimit",
                text: "Android limits hardware bitmaps by texture size. iOS decodes through ImageIO with a bounded memory budget, so there is no threshold to choose."
            ),
        ]),
        YKSettingsSection(title: "Extensions", items: [
            .info(
                id: "advanced.installerLimit",
                text: "iOS cannot install APK extensions. Youshiki converts a trusted extension to Java classes; the extension installer choice does not exist here."
            ),
            .action(
                id: "advanced.revokeTrust", title: "Revoke extension trust",
                subtitle: "Every installed extension must be trusted again",
                symbol: "xmark.shield", action: .revokeExtensionTrust
            ),
        ]),
        YKSettingsSection(title: "Reset", items: [
            .action(
                id: "advanced.reset", title: "Reset all settings",
                subtitle: "Restores the app defaults. Library, history, downloads and credentials stay.",
                symbol: "arrow.counterclockwise.circle", action: .resetSettings
            ),
        ]),
    ]
}

// MARK: - Builders

private extension YKSettingItem {
    static func toggle(
        id: String, title: String, subtitle: String?, symbol: String, key: String, default value: Bool,
        condition: YKSettingCondition = .always, effect: YKSettingsEffect = .none,
        exclusiveGroup: String? = nil
    ) -> YKSettingItem {
        YKSettingItem(
            id: id, title: title, subtitle: subtitle, symbol: symbol,
            kind: .toggle(key: key, default: value), condition: condition, effect: effect,
            exclusiveGroup: exclusiveGroup
        )
    }

    static func choice(
        id: String, title: String, subtitle: String?, symbol: String, key: String,
        default value: YKDefaultValue, options: [YKSettingOption],
        condition: YKSettingCondition = .always, effect: YKSettingsEffect = .none
    ) -> YKSettingItem {
        YKSettingItem(
            id: id, title: title, subtitle: subtitle, symbol: symbol,
            kind: .choice(key: key, default: value, options: options), condition: condition, effect: effect
        )
    }

    static func multi(
        id: String, title: String, subtitle: String?, symbol: String, key: String,
        default value: [String], options: [YKSettingOption],
        condition: YKSettingCondition = .always, effect: YKSettingsEffect = .none
    ) -> YKSettingItem {
        YKSettingItem(
            id: id, title: title, subtitle: subtitle, symbol: symbol,
            kind: .multi(key: key, default: value, options: options), condition: condition, effect: effect
        )
    }

    static func stepper(
        id: String, title: String, symbol: String, axes: [YKStepperAxis]
    ) -> YKSettingItem {
        YKSettingItem(id: id, title: title, subtitle: nil, symbol: symbol, kind: .stepper(axes: axes))
    }

    static func action(
        id: String, title: String, subtitle: String?, symbol: String,
        action: YKSettingsAction, condition: YKSettingCondition = .always,
        detail: (@MainActor (YKAppContext) -> String?)? = nil
    ) -> YKSettingItem {
        YKSettingItem(
            id: id, title: title, subtitle: subtitle, symbol: symbol,
            kind: .action(action), condition: condition, detail: detail
        )
    }

    static func navigation(
        id: String, title: String, subtitle: String?, symbol: String,
        destination: YKSettingsDestination,
        detail: (@MainActor (YKAppContext) -> String?)? = nil
    ) -> YKSettingItem {
        YKSettingItem(
            id: id, title: title, subtitle: subtitle, symbol: symbol,
            kind: .navigation(destination), detail: detail
        )
    }

    static func info(id: String, text: String) -> YKSettingItem {
        YKSettingItem(id: id, title: text, subtitle: nil, symbol: "info.circle", kind: .info(text))
    }
}

