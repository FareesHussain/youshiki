import Foundation

// MARK: - Display

/// Mihon `LibraryDisplayMode`, with the same wire strings.
enum YKLibraryDisplayMode: String, CaseIterable, Sendable {
    case compact = "COMPACT_GRID"
    case comfortable = "COMFORTABLE_GRID"
    case coverOnly = "COVER_ONLY_GRID"
    case list = "LIST"
    case descriptiveList = "DESCRIPTIVE_LIST"

    var title: String {
        switch self {
        case .compact: "Compact grid"
        case .comfortable: "Comfortable grid"
        case .coverOnly: "Cover-only grid"
        case .list: "List"
        case .descriptiveList: "Descriptive list"
        }
    }

    var isGrid: Bool {
        switch self {
        case .compact, .comfortable, .coverOnly: true
        case .list, .descriptiveList: false
        }
    }

    var isList: Bool { !isGrid }

    /// The four modes in the Display tab, in Mihon order.
    static let offered: [YKLibraryDisplayMode] = [.compact, .comfortable, .coverOnly, .list]

    /// Mihon has no descriptive list, so a stored legacy value renders as List.
    var offeredMode: YKLibraryDisplayMode {
        switch self {
        case .descriptiveList: .list
        default: self
        }
    }
}

// MARK: - Sort

/// Mihon `LibrarySort.Type`. The raw values are the Mihon wire names.
enum YKLibrarySortType: String, CaseIterable, Sendable {
    case alphabetical = "ALPHABETICAL"
    case lastRead = "LAST_READ"
    case lastUpdate = "LAST_MANGA_UPDATE"
    case unreadCount = "UNREAD_COUNT"
    case totalChapters = "TOTAL_CHAPTERS"
    case latestChapter = "LATEST_CHAPTER"
    case chapterFetchDate = "CHAPTER_FETCH_DATE"
    case dateAdded = "DATE_ADDED"
    case trackerMean = "TRACKER_MEAN"
    case random = "RANDOM"

    var title: String {
        switch self {
        case .alphabetical: "Alphabetical"
        case .lastRead: "Last read"
        case .lastUpdate: "Last update check"
        case .unreadCount: "Unread count"
        case .totalChapters: "Total chapters"
        case .latestChapter: "Latest chapter"
        case .chapterFetchDate: "Chapter fetch date"
        case .dateAdded: "Date added"
        case .trackerMean: "Tracker score"
        case .random: "Random"
        }
    }

    /// The order in the Sort tab, in Mihon order.
    static let menuOrder: [YKLibrarySortType] = [
        .alphabetical, .totalChapters, .lastRead, .lastUpdate, .unreadCount, .latestChapter,
        .chapterFetchDate, .dateAdded, .trackerMean, .random,
    ]
}

/// Mihon `LibrarySort`, serialized as `TYPE,DIRECTION`.
struct YKLibrarySort: Hashable, Sendable {
    var type: YKLibrarySortType
    var ascending: Bool

    init(_ type: YKLibrarySortType, ascending: Bool) {
        self.type = type
        self.ascending = ascending
    }

    static let `default` = YKLibrarySort(.alphabetical, ascending: true)

    init(serialized: String) {
        let parts = serialized.split(separator: ",", omittingEmptySubsequences: false)
        type = parts.first.flatMap { YKLibrarySortType(rawValue: String($0)) } ?? .alphabetical
        ascending = parts.count > 1 ? parts[1] == "ASCENDING" : true
    }

    var serialized: String {
        "\(type.rawValue),\(ascending ? "ASCENDING" : "DESCENDING")"
    }

    /// Mihon `SortPage` click rule: clicking the current type flips the direction;
    /// a different type keeps descending, otherwise ascends. Random always ascends
    /// and reseeds.
    func clicking(_ clicked: YKLibrarySortType) -> YKLibrarySort {
        if clicked == .random { return YKLibrarySort(.random, ascending: true) }
        if clicked == type { return YKLibrarySort(clicked, ascending: !ascending) }
        // A different type keeps the current category direction: descending stays
        // descending, otherwise ascending.
        return YKLibrarySort(clicked, ascending: ascending)
    }
}

// MARK: - Filters

/// Mihon `TriState`: 0 disabled, 1 include, 2 exclude.
enum YKLibraryTriState: Int, CaseIterable, Sendable {
    case disabled = 0
    case included = 1
    case excluded = 2

    var next: YKLibraryTriState {
        switch self {
        case .disabled: .included
        case .included: .excluded
        case .excluded: .disabled
        }
    }
}

struct YKLibraryFilterState: Equatable, Sendable {
    var downloaded: YKLibraryTriState = .disabled
    var unread: YKLibraryTriState = .disabled
    var started: YKLibraryTriState = .disabled
    var bookmarked: YKLibraryTriState = .disabled
    var completed: YKLibraryTriState = .disabled
    /// Komikku's `isLewd`: a title whose genres name adult content.
    var lewd: YKLibraryTriState = .disabled
    var intervalCustom: YKLibraryTriState = .disabled
    /// Source IDs kept by the Sources dialog. Empty means every source.
    var sourceIDs: Set<String> = []
    /// Komikku sort tags kept by the Tags dialog. Empty means every title.
    var tags: Set<String> = []
    /// Category IDs kept by the Categories dialog. Empty means every category.
    var categoryIDs: Set<String> = []
    /// `pref_downloaded_only`, owned by Settings.
    var downloadedOnly = false
    /// `manga_outside_release_period` in `library_update_manga_restriction`.
    var skipOutsideReleasePeriod = false

    var hasActiveFilters: Bool {
        [downloaded, unread, started, bookmarked, completed, lewd, intervalCustom]
            .contains { $0 != .disabled }
            || !sourceIDs.isEmpty || !tags.isEmpty || !categoryIDs.isEmpty
    }

    /// All filters are ANDed. Tracker states are keyed by tracker ID; when none is
    /// active the tracker filter passes everything (Mihon).
    func apply(
        to items: [YKLibraryItem],
        trackerStates: [Int: YKLibraryTriState] = [:],
        trackerIDs: [String: Set<Int>] = [:]
    ) -> [YKLibraryItem] {
        let downloadedState = downloadedOnly ? .included : downloaded
        let includedTrackers = Set(trackerStates.compactMap { $0.value == .included ? $0.key : nil })
        let excludedTrackers = Set(trackerStates.compactMap { $0.value == .excluded ? $0.key : nil })
        let trackerFiltersIgnored = includedTrackers.isEmpty && excludedTrackers.isEmpty

        func passes(_ state: YKLibraryTriState, _ value: Bool) -> Bool {
            switch state {
            case .disabled: true
            case .included: value
            case .excluded: !value
            }
        }

        return items.filter { item in
            guard sourceIDs.isEmpty || sourceIDs.contains(item.sourceID) else { return false }
            // Komikku: a tag filter keeps the entries that carry any selected tag.
            guard tags.isEmpty || !tags.isDisjoint(with: item.tags) else { return false }
            guard passes(downloadedState, item.isLocal || item.downloadCount > 0) else { return false }
            guard passes(unread, item.unreadCount > 0) else { return false }
            guard passes(started, item.readCount > 0) else { return false }
            guard passes(bookmarked, item.bookmarkCount > 0) else { return false }
            guard passes(completed, item.status == 2) else { return false }
            guard passes(lewd, Self.isLewd(item)) else { return false }
            // Komikku: a category filter keeps the entries in any selected category.
            guard categoryIDs.isEmpty
                    || !categoryIDs.isDisjoint(with: item.effectiveCategoryIDs) else { return false }
            if skipOutsideReleasePeriod {
                guard passes(intervalCustom, item.fetchInterval < 0) else { return false }
            }
            if !trackerFiltersIgnored {
                let bound = trackerIDs[item.id] ?? []
                if !excludedTrackers.isDisjoint(with: bound) { return false }
                if !includedTrackers.isEmpty, includedTrackers.isDisjoint(with: bound) { return false }
            }
            return true
        }
    }
}

// MARK: - Grouping

/// Komikku `LibraryGroup`, minus `BY_TRACK_STATUS`: this app keeps no per-entry tracker status, so a
/// tracking group would have nothing to read. The raw values match the owner's stored preference.
@MainActor
enum YKLibraryGroupMode: Int, CaseIterable, Sendable {
    case categories = 0
    case source = 1
    case status = 2
    case ungrouped = 4

    var title: String {
        switch self {
        case .categories: YKText("Categories", key: "label_categories")
        case .source: YKText("Sources", key: "label_sources")
        case .status: YKText("Status", key: "status")
        case .ungrouped: YKText("Ungrouped", key: "ungrouped")
        }
    }

    var symbol: String {
        switch self {
        case .categories: "square.grid.2x2"
        case .source: "globe"
        case .status: "clock"
        case .ungrouped: "tray"
        }
    }
}

/// The grid's sections. Items keep the caller's sort order inside each section.
@MainActor
enum YKLibraryGroupSections {
    static func build(_ items: [YKLibraryItem],
                      mode: YKLibraryGroupMode) -> [(title: String, items: [YKLibraryItem])] {
        switch mode {
        case .categories:
            return items.isEmpty ? [] : [("", items)]
        case .ungrouped:
            let loose = items.filter { $0.categoryIDs.isEmpty }
            return loose.isEmpty ? [] : [(YKLibraryGroupMode.ungrouped.title, loose)]
        case .source:
            return grouped(items, key: { $0.sourceName.isEmpty ? $0.sourceID : $0.sourceName })
                .sorted { YKLibrarySorter.titleOrder($0.key, $1.key) < 0 }
                .map { ($0.key, $0.items) }
        case .status:
            return grouped(items, key: { Self.statusTitle($0.status) })
                .sorted { Self.statusOrder($0.key) < Self.statusOrder($1.key) }
                .map { ($0.key, $0.items) }
        }
    }

    private static func grouped(_ items: [YKLibraryItem],
                                key: (YKLibraryItem) -> String) -> [(key: String, items: [YKLibraryItem])] {
        var order: [String] = []
        var map: [String: [YKLibraryItem]] = [:]
        for item in items {
            let name = key(item)
            if map[name] == nil { order.append(name) }
            map[name, default: []].append(item)
        }
        return order.map { ($0, map[$0, default: []]) }
    }

    /// The library entry's own status, as Komikku's status list writes it.
    static func statusTitle(_ status: Int) -> String {
        switch status {
        case 1: return YKText("Reading", key: "reading")
        case 2: return YKText("Completed", key: "completed")
        case 3: return YKText("On hold", key: "on_hold")
        case 4: return YKText("Dropped", key: "dropped")
        case 6: return YKText("Plan to read", key: "plan_to_read")
        case 7: return YKText("Rereading", key: "rereading")
        default: return YKText("Unknown", key: "unknown")
        }
    }

    private static func statusOrder(_ title: String) -> Int {
        let order = [YKText("Reading", key: "reading"), YKText("Rereading", key: "rereading"),
                     YKText("Plan to read", key: "plan_to_read"), YKText("On hold", key: "on_hold"),
                     YKText("Completed", key: "completed"), YKText("Dropped", key: "dropped")]
        return order.firstIndex(of: title) ?? order.count
    }
}

// MARK: - Lewd rule

extension YKLibraryFilterState {
    /// Komikku `isLewd` minus its source-name list: a title is adult when a genre names it. The
    /// source-name table is fork data that names third-party sites, so this port keeps the genre rule.
    static func isLewd(_ item: YKLibraryItem) -> Bool {
        let markers = ["hentai", "adult", "smut", "lewd", "nsfw", "erotica", "pornographic",
                       "mature", "18+"]
        return item.genres.contains { genre in
            markers.contains { genre.localizedCaseInsensitiveContains($0) }
        }
    }
}

// MARK: - Item

/// One library row, built from `LibraryEntry`, `YKReadingState` and the download
/// queue. The query engine and the sorts take this value; it has no UIKit or store
/// dependency, so the standalone check can run it.
struct YKLibraryItem: Identifiable, Hashable, Sendable {
    let id: String
    let sourceID: String
    let mangaURL: String
    let title: String
    let author: String?
    let artist: String?
    let descriptionText: String?
    let genres: [String]
    let notes: String
    /// Komikku sort tags for this entry.
    let tags: [String]
    let sourceName: String
    let sourceLanguage: String
    /// Decimal `YKSource.stableID`; empty when the source is not installed.
    let stableSourceID: String
    let isLocal: Bool
    let thumbnailURL: String?
    let status: Int

    let addedAt: Date
    let lastReadAt: Date?
    let lastUpdateAt: Date?
    let latestUploadAt: Date?
    let chapterFetchedAt: Date?
    let nextUpdateAt: Date?
    let fetchInterval: Int
    let trackerScore: Double?

    let totalChapters: Int
    let readCount: Int
    let bookmarkCount: Int
    let downloadCount: Int

    /// UUID strings. An empty list means the implicit Default category.
    let categoryIDs: [String]

    /// App identity used by the query `id:` comparison. FNV-1a over `id`, so it is
    /// stable across launches and reinstalls without storing another field.
    let queryID: Int64

    var unreadCount: Int { max(0, totalChapters - readCount) }

    var effectiveCategoryIDs: [String] { categoryIDs.isEmpty ? [""] : categoryIDs }

    init(
        id: String, sourceID: String, mangaURL: String, title: String, author: String? = nil,
        artist: String? = nil, descriptionText: String? = nil, genres: [String] = [], notes: String = "",
        tags: [String] = [],
        sourceName: String = "", sourceLanguage: String = "", stableSourceID: String = "",
        isLocal: Bool = false, thumbnailURL: String? = nil, status: Int = 0,
        addedAt: Date, lastReadAt: Date? = nil, lastUpdateAt: Date? = nil,
        latestUploadAt: Date? = nil, chapterFetchedAt: Date? = nil, nextUpdateAt: Date? = nil,
        fetchInterval: Int = 0, trackerScore: Double? = nil,
        totalChapters: Int = 0, readCount: Int = 0, bookmarkCount: Int = 0, downloadCount: Int = 0,
        categoryIDs: [String] = []
    ) {
        self.id = id
        self.sourceID = sourceID
        self.mangaURL = mangaURL
        self.title = title
        self.author = author
        self.artist = artist
        self.descriptionText = descriptionText
        self.genres = genres
        self.notes = notes
        self.tags = tags
        self.sourceName = sourceName
        self.sourceLanguage = sourceLanguage
        self.stableSourceID = stableSourceID
        self.isLocal = isLocal
        self.thumbnailURL = thumbnailURL
        self.status = status
        self.addedAt = addedAt
        self.lastReadAt = lastReadAt
        self.lastUpdateAt = lastUpdateAt
        self.latestUploadAt = latestUploadAt
        self.chapterFetchedAt = chapterFetchedAt
        self.nextUpdateAt = nextUpdateAt
        self.fetchInterval = fetchInterval
        self.trackerScore = trackerScore
        self.totalChapters = totalChapters
        self.readCount = readCount
        self.bookmarkCount = bookmarkCount
        self.downloadCount = downloadCount
        self.categoryIDs = categoryIDs
        self.queryID = Self.stableID(id)
    }

    static func stableID(_ text: String) -> Int64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return Int64(bitPattern: hash >> 1)
    }
}

// MARK: - Sort implementation

enum YKLibrarySorter {
    static func sorted(
        _ items: [YKLibraryItem], using sort: YKLibrarySort, randomSeed: Int
    ) -> [YKLibraryItem] {
        guard sort.type != .random else {
            var generator = YKLibrarySplitMix64(seed: UInt64(bitPattern: Int64(randomSeed)))
            return items.shuffled(using: &generator)
        }
        return items.sorted { left, right in
            let primary = comparePrimary(left, right, sort: sort)
            let directed = sort.ascending ? primary : -primary
            if directed != 0 { return directed < 0 }
            let alphabetical = titleOrder(left.title, right.title)
            if alphabetical != 0 { return alphabetical < 0 }
            return left.id < right.id
        }
    }

    private static func comparePrimary(
        _ left: YKLibraryItem, _ right: YKLibraryItem, sort: YKLibrarySort
    ) -> Int {
        switch sort.type {
        case .alphabetical:
            return titleOrder(left.title, right.title)
        case .lastRead:
            return compareOptional(left.lastReadAt, right.lastReadAt)
        case .lastUpdate:
            return compareOptional(left.lastUpdateAt, right.lastUpdateAt)
        case .unreadCount:
            // Mihon keeps zero-unread entries last in both directions.
            if left.unreadCount == right.unreadCount { return 0 }
            if left.unreadCount == 0 { return sort.ascending ? 1 : -1 }
            if right.unreadCount == 0 { return sort.ascending ? -1 : 1 }
            return compareValues(left.unreadCount, right.unreadCount)
        case .totalChapters:
            return compareValues(left.totalChapters, right.totalChapters)
        case .latestChapter:
            return compareOptional(left.latestUploadAt, right.latestUploadAt)
        case .chapterFetchDate:
            return compareOptional(left.chapterFetchedAt, right.chapterFetchedAt)
        case .dateAdded:
            return compareOptional(left.addedAt, right.addedAt)
        case .trackerMean:
            return compareValues(left.trackerScore ?? -1, right.trackerScore ?? -1)
        case .random:
            return 0
        }
    }

    /// Kotlin `compareValues`: null sorts before a value.
    static func compareOptional<T: Comparable>(_ left: T?, _ right: T?) -> Int {
        switch (left, right) {
        case (nil, nil): 0
        case (nil, _): -1
        case (_, nil): 1
        case let (left?, right?): compareValues(left, right)
        }
    }

    static func compareValues<T: Comparable>(_ left: T, _ right: T) -> Int {
        if left < right { return -1 }
        if left > right { return 1 }
        return 0
    }

    /// Android uses a PRIMARY-strength Collator: case and accents are ignored.
    static func titleOrder(_ left: String, _ right: String) -> Int {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let result = left.compare(right, options: options, range: nil, locale: Locale(identifier: "en_US_POSIX"))
        if result == .orderedSame { return 0 }
        return result == .orderedAscending ? -1 : 1
    }
}

/// Deterministic generator for Mihon's seeded Random sort.
struct YKLibrarySplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

// MARK: - Categories

/// One user category, copied from `YKCategory` without the store dependency.
struct YKLibraryCategoryInfo: Hashable, Sendable {
    var id: String
    var name: String
    var order: Int
    var sort: YKLibrarySort?
    init(id: String, name: String, order: Int, sort: YKLibrarySort? = nil) {
        self.id = id
        self.name = name
        self.order = order
        self.sort = sort
    }
}

struct YKLibraryTab: Identifiable, Hashable, Sendable {
    /// Empty string is the implicit Default category.
    let id: String
    let name: String
    let isDefault: Bool
    let sort: YKLibrarySort
    let itemIDs: [String]
    let unreadCount: Int

    var count: Int { itemIDs.count }
}

enum YKLibraryGrouping {
    /// Mihon `applyGrouping` + `applySort`. Every item appears in every assigned
    /// category, the Default tab appears only when an item has no category, and
    /// categories with no items still make a tab.
    static func tabs(
        items: [YKLibraryItem],
        categories: [YKLibraryCategoryInfo],
        globalSort: YKLibrarySort,
        defaultCategorySort: YKLibrarySort? = nil,
        categorizedDisplay: Bool,
        randomSeed: Int
    ) -> [YKLibraryTab] {
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        var grouped: [String: [YKLibraryItem]] = [:]
        var showsDefault = false
        for item in items {
            if item.categoryIDs.isEmpty {
                showsDefault = true
                grouped["", default: []].append(item)
            }
            for id in item.categoryIDs {
                grouped[id, default: []].append(item)
            }
        }

        func tab(id: String, name: String, isDefault: Bool, sort: YKLibrarySort) -> YKLibraryTab {
            let members = grouped[id] ?? []
            let sorted = YKLibrarySorter.sorted(members, using: sort, randomSeed: randomSeed)
            return YKLibraryTab(
                id: id, name: name, isDefault: isDefault, sort: sort,
                itemIDs: sorted.compactMap { byID[$0.id]?.id },
                unreadCount: members.reduce(0) { $0 + $1.unreadCount })
        }

        var tabs: [YKLibraryTab] = []
        if showsDefault {
            let sort = categorizedDisplay ? (defaultCategorySort ?? globalSort) : globalSort
            tabs.append(tab(id: "", name: "Default", isDefault: true, sort: sort))
        }
        for category in categories.sorted(by: { left, right in
            if left.order != right.order { return left.order < right.order }
            return left.id < right.id
        }) {
            let sort = categorizedDisplay ? (category.sort ?? globalSort) : globalSort
            tabs.append(tab(id: category.id, name: category.name, isDefault: false, sort: sort))
        }
        return tabs
    }
}

// MARK: - Columns

/// Grid metrics for one layout pass. It holds no UIKit type, so the standalone check can run it.
struct YKGridMetrics: Equatable, Sendable {
    /// Columns per row.
    var columns: Int
    /// Width of one cell, in points.
    var itemWidth: CGFloat
}

enum YKLibraryGrid {
    /// A cell is never narrower than this, so a wide window gets more columns and not wider cells.
    static let minimumCellWidth: CGFloat = 128
    /// At and above this content width the grid uses an even column count, so a gap crosses the middle.
    static let evenColumnsWidth: CGFloat = 700

    /// Cells of at least `minimumWidth` that fit in `width`. `0` is Auto: Compose `GridCells.Adaptive(128.dp)`,
    /// a fixed value clamps to 1...`maximum`. `metrics(configuration:contentWidth:...)` adds the even-count rule.
    static func columns(configuration: Int, width: CGFloat, spacing: CGFloat = 10,
                        minimumWidth: CGFloat = YKLibraryGrid.minimumCellWidth,
                        maximum: Int = 10) -> Int {
        if configuration > 0 { return min(maximum, max(1, configuration)) }
        guard width > 0 else { return 1 }
        let fitted = Int(((width + spacing) / (minimumWidth + spacing)).rounded(.down))
        return min(maximum, max(1, fitted))
    }

    /// Columns and cell width for a measured content width. `bandWidth` is the part of that width that an
    /// active division band covers, so the cells keep clear of it.
    static func metrics(configuration: Int, contentWidth: CGFloat, bandWidth: CGFloat = 0,
                        spacing: CGFloat, minimumWidth: CGFloat = YKLibraryGrid.minimumCellWidth,
                        maximum: Int = 10) -> YKGridMetrics {
        let usable = max(0, contentWidth - bandWidth)
        var count = columns(configuration: configuration, width: usable, spacing: spacing,
                            minimumWidth: minimumWidth, maximum: maximum)
        // An even count puts one gap on the middle of the grid, where a fold splits it.
        if contentWidth >= evenColumnsWidth, count > 2 { count -= count % 2 }
        let gaps = CGFloat(count - 1)
        let width = ((usable - gaps * spacing) / CGFloat(max(1, count))).rounded(.down)
        return YKGridMetrics(columns: count, itemWidth: max(0, width))
    }
}
