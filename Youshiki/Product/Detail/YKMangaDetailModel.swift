import Foundation

// MARK: - Chapter filter, sort and display
//
// Mihon v0.21.2 `Manga.chapterFlags` plus `LibraryPreferences` chapter defaults.
// The per-title values live in `YKReadingState.mangaOptions[manga.id]`; the global
// defaults live in YKPreferences. The numeric values below are the shared contract
// ReaderParity and HistoryUpdatesStatsParity read, so do not renumber them.

/// Unread filter values: 0 all, 1 read only, 2 unread only.
enum YKChapterUnreadFilter: Int, CaseIterable, Sendable {
    case all = 0
    case readOnly = 1
    case unreadOnly = 2

    /// Mihon `TriStateItem`: all → unread → read → all.
    var next: Self {
        switch self {
        case .all: .unreadOnly
        case .unreadOnly: .readOnly
        case .readOnly: .all
        }
    }

    var title: String {
        switch self {
        case .all: "Any"
        case .readOnly: "Read"
        case .unreadOnly: "Unread"
        }
    }
}

/// Downloaded filter values: 0 all, 1 downloaded only, 2 not downloaded only.
enum YKChapterDownloadFilter: Int, CaseIterable, Sendable {
    case all = 0
    case downloadedOnly = 1
    case notDownloadedOnly = 2

    var next: Self {
        switch self {
        case .all: .downloadedOnly
        case .downloadedOnly: .notDownloadedOnly
        case .notDownloadedOnly: .all
        }
    }

    var title: String {
        switch self {
        case .all: "Any"
        case .downloadedOnly: "Downloaded"
        case .notDownloadedOnly: "Not downloaded"
        }
    }
}

/// Bookmarked filter values: 0 all, 1 bookmarked only, 2 not bookmarked only.
enum YKChapterBookmarkFilter: Int, CaseIterable, Sendable {
    case all = 0
    case bookmarkedOnly = 1
    case notBookmarkedOnly = 2

    var next: Self {
        switch self {
        case .all: .bookmarkedOnly
        case .bookmarkedOnly: .notBookmarkedOnly
        case .notBookmarkedOnly: .all
        }
    }

    var title: String {
        switch self {
        case .all: "Any"
        case .bookmarkedOnly: "Bookmarked"
        case .notBookmarkedOnly: "Not bookmarked"
        }
    }
}

/// `Manga.CHAPTER_SORTING_*`.
enum YKChapterSort: Int, CaseIterable, Sendable {
    case source = 0
    case number = 1
    case uploadDate = 2
    case alphabet = 3

    var title: String {
        switch self {
        case .source: "By source"
        case .number: "By number"
        case .uploadDate: "By upload date"
        case .alphabet: "Alphabetical"
        }
    }
}

/// `Manga.CHAPTER_DISPLAY_*`.
enum YKChapterDisplay: Int, CaseIterable, Sendable {
    case name = 0
    case number = 1

    var title: String {
        switch self {
        case .name: "Show title"
        case .number: "Show chapter number"
        }
    }
}

/// The chapter list controls for one title.
struct YKChapterFlags: Equatable, Sendable {
    var unread: YKChapterUnreadFilter = .all
    var downloaded: YKChapterDownloadFilter = .all
    var bookmarked: YKChapterBookmarkFilter = .all
    var sort: YKChapterSort = .number
    /// false is Mihon's descending default.
    var ascending = false
    var display: YKChapterDisplay = .name
    /// Exact scanlator names the user hid. HistoryUpdatesStatsParity reads this key.
    var excludedScanlators: Set<String> = []

    // Per-title option keys in YKReadingState.mangaOptions[manga.id].
    static let unreadKey = "chapters.filter.unread"
    static let downloadedKey = "chapters.filter.downloaded"
    static let bookmarkedKey = "chapters.filter.bookmarked"
    static let sortKey = "chapters.sort"
    static let ascendingKey = "chapters.sort.ascending"
    static let displayKey = "chapters.display"
    static let excludedScanlatorsKey = "excludedScanlators"

    init(unread: YKChapterUnreadFilter = .all, downloaded: YKChapterDownloadFilter = .all,
         bookmarked: YKChapterBookmarkFilter = .all, sort: YKChapterSort = .number,
         ascending: Bool = false, display: YKChapterDisplay = .name,
         excludedScanlators: Set<String> = []) {
        self.unread = unread
        self.downloaded = downloaded
        self.bookmarked = bookmarked
        self.sort = sort
        self.ascending = ascending
        self.display = display
        self.excludedScanlators = excludedScanlators
    }

    init(options: [String: YKValue], defaults: YKChapterDefaults = YKChapterDefaults()) {
        unread = YKChapterUnreadFilter(rawValue: options.int(Self.unreadKey) ?? defaults.unread.rawValue) ?? defaults.unread
        downloaded = YKChapterDownloadFilter(
            rawValue: options.int(Self.downloadedKey) ?? defaults.downloaded.rawValue
        ) ?? defaults.downloaded
        bookmarked = YKChapterBookmarkFilter(
            rawValue: options.int(Self.bookmarkedKey) ?? defaults.bookmarked.rawValue
        ) ?? defaults.bookmarked
        sort = YKChapterSort(rawValue: options.int(Self.sortKey) ?? defaults.sort.rawValue) ?? defaults.sort
        ascending = options.bool(Self.ascendingKey) ?? defaults.ascending
        display = YKChapterDisplay(rawValue: options.int(Self.displayKey) ?? defaults.display.rawValue) ?? defaults.display
        if case .array(let list)? = options[Self.excludedScanlatorsKey] {
            excludedScanlators = Set(list.compactMap { value in
                if case .string(let name) = value { return name }
                return nil
            })
        }
    }

    /// Writes every key so a later default change never reinterprets saved state.
    func options() -> [String: YKValue] {
        [
            Self.unreadKey: .int(unread.rawValue),
            Self.downloadedKey: .int(downloaded.rawValue),
            Self.bookmarkedKey: .int(bookmarked.rawValue),
            Self.sortKey: .int(sort.rawValue),
            Self.ascendingKey: .bool(ascending),
            Self.displayKey: .int(display.rawValue),
            Self.excludedScanlatorsKey: .array(excludedScanlators.sorted().map(YKValue.string)),
        ]
    }

    var isFilterActive: Bool {
        unread != .all || downloaded != .all || bookmarked != .all || !excludedScanlators.isEmpty
    }

    func includes(_ item: YKChapterItem) -> Bool {
        switch unread {
        case .all: break
        case .readOnly: if !item.isRead { return false }
        case .unreadOnly: if item.isRead { return false }
        }
        switch downloaded {
        case .all: break
        case .downloadedOnly: if !item.isDownloaded { return false }
        case .notDownloadedOnly: if item.isDownloaded { return false }
        }
        switch bookmarked {
        case .all: break
        case .bookmarkedOnly: if !item.isBookmarked { return false }
        case .notBookmarkedOnly: if item.isBookmarked { return false }
        }
        if let scanlator = item.scanlator, excludedScanlators.contains(scanlator) { return false }
        return true
    }
}

/// The global chapter defaults (`default_chapter_*` keys).
struct YKChapterDefaults: Equatable, Sendable {
    var unread: YKChapterUnreadFilter = .all
    var downloaded: YKChapterDownloadFilter = .all
    var bookmarked: YKChapterBookmarkFilter = .all
    var sort: YKChapterSort = .number
    var ascending = false
    var display: YKChapterDisplay = .name

    var flags: YKChapterFlags {
        YKChapterFlags(
            unread: unread, downloaded: downloaded, bookmarked: bookmarked,
            sort: sort, ascending: ascending, display: display, excludedScanlators: [])
    }
}

// MARK: - Chapter row state

/// The real download state of one chapter, derived from `YKDownloadJob.state`.
enum YKChapterDownloadState: Equatable, Sendable {
    case notDownloaded
    case queued
    case downloading
    case paused
    case failed
    case downloaded

    init(jobState: String?) {
        switch jobState {
        case "queued": self = .queued
        case "downloading": self = .downloading
        case "paused": self = .paused
        case "failed": self = .failed
        case "complete": self = .downloaded
        default: self = .notDownloaded
        }
    }

    var isDownloaded: Bool { self == .downloaded }

    /// A new download replaces an absent or failed one; a running one can be cancelled.
    var canStart: Bool { self == .notDownloaded || self == .failed }
    var canCancel: Bool { self == .queued || self == .downloading || self == .paused }
}

/// One chapter with everything the row and the actions need.
struct YKChapterItem: Equatable, Sendable, Identifiable {
    var chapter: YKChapter
    /// Array position in the source chapter list. `CHAPTER_SORTING_SOURCE` uses it.
    var sourceIndex: Int
    var progress: YKChapterProgress
    var download: YKChapterDownloadState = .notDownloaded
    /// Real pages finished and total pages; `totalPages` is 0 until the page list loads.
    var downloadedPages = 0
    var totalPages = 0

    var id: String { chapter.id }
    var isRead: Bool { progress.isRead }
    var isBookmarked: Bool { progress.isBookmarked }
    var isDownloaded: Bool { download.isDownloaded }
    var number: Double { chapter.number }
    var scanlator: String? {
        guard let value = chapter.scanlator?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return nil }
        return value
    }

    /// The row title. `CHAPTER_DISPLAY_NUMBER` uses "Chapter N"; otherwise the source name.
    func title(display: YKChapterDisplay) -> String {
        let trimmed = chapter.name.trimmingCharacters(in: .whitespacesAndNewlines)
        switch display {
        case .number:
            // Mihon `MangaChapterListItem`: a missing number falls back to the source title.
            guard number.isFinite, number > 0 else { return trimmed.isEmpty ? "Chapter" : trimmed }
            return "Chapter " + Self.numberText(number)
        case .name:
            return trimmed.isEmpty ? "Chapter " + Self.numberText(number) : trimmed
        }
    }

    /// Reading progress shown for an unread chapter that has started: "Page: N".
    var readProgressText: String? {
        guard !isRead, progress.page > 0 else { return nil }
        return "Page: \(progress.page + 1)"
    }

    static func numberText(_ number: Double) -> String {
        guard number.isFinite, number > 0 else { return "?" }
        if number == number.rounded() { return String(Int(number)) }
        var text = String(format: "%.2f", number)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }
}

// MARK: - Filter and sort

enum YKChapterQuery {
    /// Filter, search then sort, exactly like Mihon `MangaViewModel.State.Success.processedChapters`.
    /// The search matches the chapter title and the chapter number.
    static func processed(_ items: [YKChapterItem], flags: YKChapterFlags,
                          search: String = "") -> [YKChapterItem] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = items.filter(flags.includes)
        guard !query.isEmpty else { return sort(filtered, flags: flags) }
        let matched = filtered.filter { item in
            item.chapter.name.localizedCaseInsensitiveContains(query)
                || YKChapterItem.numberText(item.number).localizedCaseInsensitiveContains(query)
        }
        return sort(matched, flags: flags)
    }

    /// `getChapterSort` semantics. The array is stable because every comparison
    /// falls back to the unique source index.
    static func sort(_ items: [YKChapterItem], flags: YKChapterFlags) -> [YKChapterItem] {
        switch flags.sort {
        case .source:
            // Mihon: descending keeps the source order; ascending reverses it.
            let ordered = items.sorted { $0.sourceIndex < $1.sourceIndex }
            return flags.ascending ? ordered.reversed() : ordered
        case .number:
            return items.sorted { left, right in
                if left.number != right.number {
                    return flags.ascending ? left.number < right.number : left.number > right.number
                }
                return left.sourceIndex < right.sourceIndex
            }
        case .uploadDate:
            return items.sorted { left, right in
                let leftDate = left.chapter.uploadedAt ?? .distantPast
                let rightDate = right.chapter.uploadedAt ?? .distantPast
                if leftDate != rightDate {
                    return flags.ascending ? leftDate < rightDate : leftDate > rightDate
                }
                return left.sourceIndex < right.sourceIndex
            }
        case .alphabet:
            return items.sorted { left, right in
                let order = left.chapter.name.compare(
                    right.chapter.name,
                    options: [.caseInsensitive, .diacriticInsensitive],
                    range: nil,
                    locale: .current)
                if order != .orderedSame {
                    return flags.ascending ? order == .orderedAscending : order == .orderedDescending
                }
                return left.sourceIndex < right.sourceIndex
            }
        }
    }
}

// MARK: - Missing chapter gaps

/// A "N missing chapters" separator. It is a row, never a chapter.
struct YKChapterGap: Equatable, Sendable, Identifiable {
    let id: String
    let count: Int
}

enum YKChapterListRow: Equatable, Sendable, Identifiable {
    case chapter(YKChapterItem)
    case gap(YKChapterGap)

    var id: String {
        switch self {
        case .chapter(let item): item.id
        case .gap(let gap): gap.id
        }
    }
}

enum YKChapterGaps {
    /// Mihon `calculateChapterGap`: unrecognized numbers give 0.
    static func count(higher: Double, lower: Double) -> Int {
        guard higher >= 0, lower >= 0 else { return 0 }
        return Int(higher.rounded(.down)) - Int(lower.rounded(.down)) - 1
    }

    /// Mihon `missingChaptersCount`: unique whole numbers, gaps from the first chapter.
    static func missing(_ numbers: [Double]) -> Int {
        let chapters = numbers
            .filter { $0 != -1 }
            .map { Int($0.rounded(.towardZero)) }
            .reduce(into: [Int]()) { result, value in
                if result.last != value { result.append(value) }
            }
            .sorted()
        guard !chapters.isEmpty else { return 0 }
        var missing = 0
        var previous = 0
        for number in chapters {
            if number > previous + 1 { missing += number - previous - 1 }
            previous = number
        }
        return missing
    }

    /// Inserts the gaps into an already filtered and sorted list, unless hidden.
    static func rows(_ items: [YKChapterItem], ascending: Bool, hideMissing: Bool) -> [YKChapterListRow] {
        guard !hideMissing else { return items.map { .chapter($0) } }
        var rows: [YKChapterListRow] = []
        for (index, item) in items.enumerated() {
            if ascending {
                let higher = item.number
                let lower = index == 0 ? nil : items[index - 1].number
                let gap = lower.map { count(higher: higher, lower: $0) } ?? leadingGap(higher)
                appendGap(gap, id: "gap-\(index)-start", to: &rows)
            } else if index > 0 {
                let gap = count(higher: items[index - 1].number, lower: item.number)
                appendGap(gap, id: "gap-\(items[index - 1].id)-\(item.id)", to: &rows)
            }
            rows.append(.chapter(item))
        }
        return rows
    }

    private static func leadingGap(_ first: Double) -> Int {
        guard first >= 0 else { return 0 }
        return max(0, Int(first.rounded(.down)) - 1)
    }

    private static func appendGap(_ gap: Int, id: String, to rows: inout [YKChapterListRow]) {
        guard gap > 0 else { return }
        rows.append(.gap(YKChapterGap(id: id, count: gap)))
    }
}

// MARK: - Swipe actions

/// `LibraryPreferences.ChapterSwipeAction`. The user-facing keys are inverted in Mihon:
/// `pref_chapter_swipe_start_action` drives the end side and `pref_chapter_swipe_end_action`
/// drives the start side. `YKDetailViewController` applies that exact binding.
enum YKChapterSwipeAction: String, CaseIterable, Sendable {
    case toggleRead = "ToggleRead"
    case toggleBookmark = "ToggleBookmark"
    case download = "Download"
    case disabled = "Disabled"

    var title: String {
        switch self {
        case .toggleRead: "Toggle read"
        case .toggleBookmark: "Toggle bookmark"
        case .download: "Download"
        case .disabled: "Disabled"
        }
    }

    init(preference: String) {
        self = YKChapterSwipeAction(rawValue: preference) ?? .disabled
    }
}

// MARK: - Selection

/// Mihon chapter selection: tap toggles, long press selects the range between anchors,
/// select all and invert use every chapter, action counts use the filtered list.
struct YKChapterSelection: Equatable, Sendable {
    private(set) var ids: Set<String> = []
    private var lowAnchor = -1
    private var highAnchor = -1

    var isEmpty: Bool { ids.isEmpty }

    mutating func clear() {
        ids.removeAll()
        lowAnchor = -1
        highAnchor = -1
    }

    mutating func toggle(_ id: String, at index: Int, ordered: [String], fromLongPress: Bool) {
        let isSelected = ids.contains(id)
        let wantSelected = !isSelected
        let firstSelection = !ordered.contains { ids.contains($0) }
        if wantSelected {
            ids.insert(id)
        } else {
            ids.remove(id)
        }

        if wantSelected, fromLongPress {
            if firstSelection {
                lowAnchor = index
                highAnchor = index
            } else {
                let range: Range<Int>
                if index < lowAnchor {
                    range = (index + 1)..<max(lowAnchor, index + 1)
                    lowAnchor = index
                } else if index > highAnchor {
                    range = (highAnchor + 1)..<index
                    highAnchor = index
                } else {
                    range = index..<index
                }
                for position in range where ordered.indices.contains(position) {
                    ids.insert(ordered[position])
                }
            }
        } else if !fromLongPress {
            if !wantSelected {
                if index == lowAnchor {
                    lowAnchor = ordered.firstIndex { ids.contains($0) } ?? -1
                } else if index == highAnchor {
                    highAnchor = ordered.lastIndex { ids.contains($0) } ?? -1
                }
            } else {
                if lowAnchor < 0 || index < lowAnchor { lowAnchor = index }
                if highAnchor < 0 || index > highAnchor { highAnchor = index }
            }
        }
    }

    /// Mihon `toggleAllSelection(true)`: every chapter, including filtered-out rows.
    mutating func selectAll(_ allIDs: [String]) {
        ids = Set(allIDs)
        lowAnchor = -1
        highAnchor = -1
    }

    mutating func invert(_ allIDs: [String]) {
        ids = Set(allIDs.filter { !ids.contains($0) })
        lowAnchor = -1
        highAnchor = -1
    }

    func items(in processed: [YKChapterItem]) -> [YKChapterItem] {
        processed.filter { ids.contains($0.id) }
    }
}

// MARK: - Bulk download and delete

/// `DownloadAction`.
enum YKBulkDownload: String, CaseIterable, Sendable {
    case next1
    case next5
    case next10
    case next25
    case unread
    case bookmarked
    case all

    var title: String {
        switch self {
        case .next1: "Next chapter"
        case .next5: "Next 5 chapters"
        case .next10: "Next 10 chapters"
        case .next25: "Next 25 chapters"
        case .unread: "Unread chapters"
        case .bookmarked: "Bookmarked chapters"
        case .all: "All chapters"
        }
    }

    var count: Int? {
        switch self {
        case .next1: 1
        case .next5: 5
        case .next10: 10
        case .next25: 25
        case .unread, .bookmarked, .all: nil
        }
    }
}

enum YKChapterBulk {
    /// Mihon `getNextUnread`: the earliest unread chapter of the processed list.
    static func nextUnread(_ processed: [YKChapterItem], ascending: Bool) -> YKChapterItem? {
        if ascending {
            return processed.first { !$0.isRead }
        }
        return processed.last { !$0.isRead }
    }

    /// Mihon `markPreviousChapterRead`: every processed chapter before the pointer, read.
    static func previousReadTargets(pointerID: String, processed: [YKChapterItem],
                                    ascending: Bool) -> [YKChapterItem] {
        let ordered = ascending ? processed : processed.reversed()
        guard let position = ordered.firstIndex(where: { $0.id == pointerID }) else { return [] }
        return Array(ordered.prefix(position))
    }

    /// `MangaViewModel.runDownloadAction`. `skipFiltered` is the reader preference
    /// `skip_filtered` (default true): with it on, only the visible chapters count.
    static func downloadCandidates(
        _ action: YKBulkDownload,
        all: [YKChapterItem],
        filtered: [YKChapterItem],
        flags: YKChapterFlags,
        skipFiltered: Bool
    ) -> [YKChapterItem] {
        let pool = skipFiltered ? filtered : YKChapterQuery.sort(all, flags: flags)
        let unread = pool.filter { !$0.isRead && $0.download == .notDownloaded }
        switch action {
        case .unread:
            return unread
        case .bookmarked:
            return pool.filter { $0.isBookmarked && $0.download == .notDownloaded }
        case .all:
            return pool.filter { $0.download == .notDownloaded }
        case .next1, .next5, .next10, .next25:
            // Mihon sorts with the chapter comparator and reverses for a descending list,
            // so the "next" chapters are the earliest unread ones.
            let sorted = YKChapterQuery.sort(unread, flags: flags)
            let ordered = flags.ascending ? sorted : sorted.reversed()
            return Array(ordered.prefix(action.count ?? 0))
        }
    }
}

/// Mihon `DownloadManager.getChaptersToDelete`, applied before `remove(chapterIDs:)`.
struct YKDownloadDeletionPolicy: Equatable, Sendable {
    /// `pref_remove_bookmarked`, default false: bookmarked chapters stay.
    var removeBookmarked = false
    /// `remove_exclude_categories`: with a matching category, only unread chapters are deleted.
    var excludedCategoryIDs: Set<String> = []

    func deletable(_ items: [YKChapterItem], mangaCategoryIDs: [String]) -> [YKChapterItem] {
        let categories = mangaCategoryIDs.isEmpty ? ["0"] : mangaCategoryIDs
        let inExcludedCategory = !excludedCategoryIDs.isDisjoint(with: Set(categories))
        var result = items
        if inExcludedCategory {
            result = result.filter { !$0.isRead }
        }
        if !removeBookmarked {
            result = result.filter { !$0.isBookmarked }
        }
        return result
    }
}

// MARK: - Release timing

/// The custom fetch interval and the next expected release.
///
/// `ponytail:` Mihon `ReleaseSchedule` also detects batch patterns, phase and hiatus
/// back-off. This keeps the median gap between real upload days and the user interval,
/// which is the number the header shows. Add the pattern model when a real source shows
/// the difference.
enum YKReleaseTiming {
    static let defaultIntervalDays = 7
    static let maximumIntervalDays = 28
    /// Per-title option key, in days. Absent means automatic.
    static let intervalKey = "fetch.interval"

    static func customInterval(options: [String: YKValue]) -> Int? {
        guard let days = options.int(intervalKey), (1...maximumIntervalDays).contains(abs(days)) else { return nil }
        return abs(days)
    }

    /// Median gap between the newest real upload days, clamped to 1...28.
    static func estimatedIntervalDays(chapters: [YKChapter], now: Date = Date(),
                                      calendar: Calendar = .current) -> Int {
        let limit = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let days = Set(chapters.compactMap { chapter -> Date? in
            guard let uploaded = chapter.uploadedAt, uploaded <= limit else { return nil }
            return calendar.startOfDay(for: uploaded)
        }).sorted(by: >)
        guard days.count >= 3 else { return defaultIntervalDays }
        let gaps = Array(days.prefix(10)).adjacentPairs().map { pair -> Int in
            calendar.dateComponents([.day], from: pair.0, to: pair.1).day ?? 0
        }.filter { $0 > 0 }.sorted()
        let medianIndex = (gaps.count - 1) / 2
        guard gaps.indices.contains(medianIndex), gaps[medianIndex] > 0 else { return defaultIntervalDays }
        let median = gaps[medianIndex]
        return min(max(median, 1), maximumIntervalDays)
    }

    /// The next expected release: the newest real release day plus the interval, moved
    /// forward in whole intervals until it is today or later, and capped at 28 days.
    static func nextUpdate(chapters: [YKChapter], options: [String: YKValue], now: Date = Date(),
                           calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: now)
        let limit = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let interval = customInterval(options: options)
            ?? estimatedIntervalDays(chapters: chapters, now: now, calendar: calendar)
        let uploadDays = chapters.compactMap { chapter -> Date? in
            guard let uploaded = chapter.uploadedAt, uploaded <= limit else { return nil }
            return calendar.startOfDay(for: uploaded)
        }
        let anchor: Date
        if let newest = uploadDays.max() {
            anchor = newest
        } else if customInterval(options: options) != nil {
            // A user interval needs only a real starting point; use the oldest chapter day.
            guard let oldest = chapters.compactMap(\.uploadedAt).min() else { return nil }
            anchor = calendar.startOfDay(for: oldest)
        } else {
            return nil
        }
        guard var next = calendar.date(byAdding: .day, value: interval, to: anchor) else { return nil }
        let cap = calendar.date(byAdding: .day, value: maximumIntervalDays, to: today) ?? next
        while next < today, next < cap {
            guard let advanced = calendar.date(byAdding: .day, value: interval, to: next) else { break }
            next = advanced
        }
        return min(next, cap)
    }

    /// Whole days until the next expected release. Zero or less is "due".
    static func dayCount(next: Date?, now: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard let next else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                       to: calendar.startOfDay(for: next)).day ?? 0
    }

    /// English fallback for non-UI callers. The screens use `dayCount` with their string table.
    static func label(next: Date?, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let days = dayCount(next: next, now: now, calendar: calendar) else { return "N/A" }
        if days <= 0 { return "Soon" }
        return days == 1 ? "1 day" : "\(days) days"
    }
}

// MARK: - Reading time

/// The compact reading time of the detail header: "2 m", "1 h 5 m".
enum YKReadingTime {
    /// nil below one minute, because a zero value shows no row.
    static func compact(_ seconds: Double) -> String? {
        guard seconds.isFinite, seconds >= 60 else { return nil }
        let total = Int(seconds.rounded())
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        if hours > 0 { return minutes > 0 ? "\(hours) h \(minutes) m" : "\(hours) h" }
        return "\(max(minutes, 1)) m"
    }
}

// MARK: - Description markdown

enum YKDescriptionMarkdown {
    /// Absolute image targets of `![alt](url "title")`, in order and deduplicated.
    /// The detail header renders them when `pref_render_images_description` is on.
    static func imageURLs(in text: String) -> [String] {
        let characters = Array(text)
        var results: [String] = []
        var index = 0
        while index + 1 < characters.count {
            guard characters[index] == "!", characters[index + 1] == "[" else {
                index += 1
                continue
            }
            var close = index + 2
            while close < characters.count, characters[close] != "]" { close += 1 }
            guard close + 1 < characters.count, characters[close] == "]",
                  characters[close + 1] == "(" else {
                index += 1
                continue
            }
            var cursor = close + 2
            var depth = 1
            var raw = ""
            while cursor < characters.count {
                let character = characters[cursor]
                if character == "(" { depth += 1 }
                if character == ")" {
                    depth -= 1
                    if depth == 0 { break }
                }
                raw.append(character)
                cursor += 1
            }
            let token = raw.split(whereSeparator: { $0 == " " || $0 == "\t" }).first.map(String.init) ?? ""
            let cleaned = token.trimmingCharacters(in: CharacterSet(charactersIn: "<> "))
            if let url = URL(string: cleaned), url.scheme != nil, !results.contains(cleaned) {
                results.append(cleaned)
            }
            index = max(cursor, index + 1)
        }
        return results
    }
}

// MARK: - Notes formatting

/// The markdown actions of Mihon `MangaNotesTextArea`.
enum YKNotesAction: String, CaseIterable, Sendable {
    case bold
    case italic
    case underline
    case bulleted
    case numbered

    var title: String {
        switch self {
        case .bold: "Bold"
        case .italic: "Italic"
        case .underline: "Underline"
        case .bulleted: "Bulleted list"
        case .numbered: "Numbered list"
        }
    }

    var symbol: String {
        switch self {
        case .bold: "bold"
        case .italic: "italic"
        case .underline: "underline"
        case .bulleted: "list.bullet"
        case .numbered: "list.number"
        }
    }
}

enum YKNotesFormatter {
    /// Applies or removes one markdown action around `selection` (UTF-16 units).
    static func apply(_ action: YKNotesAction, to text: String, selection: NSRange) -> (text: String, selection: NSRange) {
        let string = text as NSString
        let safe = clamp(selection, length: string.length)
        switch action {
        case .bold, .italic, .underline:
            let markers = wrappers(action)
            return applyWrap(to: string, selection: safe, open: markers.open, close: markers.close)
        case .bulleted:
            return applyList(to: string, selection: safe, prefix: "- ")
        case .numbered:
            return applyList(to: string, selection: safe, prefix: "1. ")
        }
    }

    /// True when the caret or selection already has the action, so the toolbar can show it.
    static func isActive(_ action: YKNotesAction, in text: String, selection: NSRange) -> Bool {
        let string = text as NSString
        let safe = clamp(selection, length: string.length)
        switch action {
        case .bold, .italic, .underline:
            let markers = wrappers(action)
            if safe.length > 0 {
                let selected = string.substring(with: safe)
                return selected.hasPrefix(markers.open) && selected.hasSuffix(markers.close) && selected.count >= 4
            }
            return hasMarkers(string, at: safe.location, open: markers.open, close: markers.close)
        case .bulleted:
            return linePrefixes(string, selection: safe).allSatisfy { $0.hasPrefix("- ") }
        case .numbered:
            return linePrefixes(string, selection: safe).allSatisfy { $0.hasPrefix("1. ") }
        }
    }

    private static func wrappers(_ action: YKNotesAction) -> (open: String, close: String) {
        switch action {
        case .bold: ("**", "**")
        case .italic: ("_", "_")
        case .underline: ("<u>", "</u>")
        case .bulleted, .numbered: ("", "")
        }
    }

    private static func clamp(_ range: NSRange, length: Int) -> NSRange {
        let location = min(max(range.location, 0), length)
        let maxLength = length - location
        return NSRange(location: location, length: min(max(range.length, 0), maxLength))
    }

    private static func applyWrap(to string: NSString, selection: NSRange,
                                  open: String, close: String) -> (text: String, selection: NSRange) {
        if selection.length > 0 {
            let selected = string.substring(with: selection)
            let selectedLength = (selected as NSString).length
            if selected.hasPrefix(open), selected.hasSuffix(close), selectedLength >= open.count + close.count {
                let inner = (selected as NSString).substring(
                    with: NSRange(location: open.count, length: selectedLength - open.count - close.count))
                let text = string.replacingCharacters(in: selection, with: inner)
                return (text, NSRange(location: selection.location, length: (inner as NSString).length))
            }
            if selection.location >= open.count, string.length >= selection.location + selection.length + close.count {
                let before = string.substring(with: NSRange(location: selection.location - open.count, length: open.count))
                let after = string.substring(with: NSRange(location: selection.location + selection.length, length: close.count))
                if before == open, after == close {
                    let text = string.replacingCharacters(in: NSRange(location: selection.location - open.count,
                                                                    length: open.count), with: "")
                    let afterRemoval = text as NSString
                    let closeLocation = selection.location - open.count + selection.length
                    guard closeLocation + close.count <= afterRemoval.length else { return (text, selection) }
                    let unwrapped = afterRemoval.replacingCharacters(
                        in: NSRange(location: closeLocation, length: close.count), with: "")
                    return (unwrapped, NSRange(location: selection.location - open.count, length: selection.length))
                }
            }
            let text = string.replacingCharacters(in: selection, with: open + selected + close)
            return (text, NSRange(location: selection.location + open.count, length: selection.length))
        }
        // No selection: insert the pair and put the caret between the markers.
        let at = selection.location
        if hasMarkers(string, at: at, open: open, close: close) {
            let text = string.replacingCharacters(in: NSRange(location: at - open.count, length: open.count), with: "")
            let after = text as NSString
            let closeLocation = at - open.count
            let unwrapped = after.replacingCharacters(in: NSRange(location: closeLocation, length: close.count), with: "")
            return (unwrapped, NSRange(location: closeLocation, length: 0))
        }
        let text = string.replacingCharacters(in: NSRange(location: at, length: 0), with: open + close)
        return (text, NSRange(location: at + open.count, length: 0))
    }

    private static func hasMarkers(_ string: NSString, at location: Int, open: String, close: String) -> Bool {
        guard location >= open.count, location + close.count <= string.length else { return false }
        let before = string.substring(with: NSRange(location: location - open.count, length: open.count))
        let after = string.substring(with: NSRange(location: location, length: close.count))
        return before == open && after == close
    }

    /// Whole lines touched by the selection, with their list prefix toggled.
    private static func applyList(to string: NSString, selection: NSRange,
                                  prefix: String) -> (text: String, selection: NSRange) {
        let lineRange = string.lineRange(for: selection)
        let lines = string.substring(with: lineRange)
            .components(separatedBy: "\n")
            .map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
        let hadTrailingNewline = lines.count > 1 && lines.last == ""
        var content = lines
        if hadTrailingNewline { content.removeLast() }
        let allPrefixed = !content.isEmpty && content.allSatisfy { $0.hasPrefix(prefix) }
        let other = prefix == "- " ? "1. " : "- "
        let updated = content.map { line -> String in
            if allPrefixed { return String(line.dropFirst(prefix.count)) }
            if line.hasPrefix(other) { return prefix + line.dropFirst(other.count) }
            return prefix + line
        }
        let replacement = updated.joined(separator: "\n") + (hadTrailingNewline ? "\n" : "")
        let text = string.replacingCharacters(in: lineRange, with: replacement)
        let firstLineLength = (updated.first.map { ($0 as NSString).length } ?? 0)
        let selectionStart = lineRange.location + (allPrefixed ? 0 : (prefix as NSString).length)
        let selectionLength = max(0, min(firstLineLength, selection.length))
        return (text, NSRange(location: selectionStart, length: selectionLength))
    }

    private static func linePrefixes(_ string: NSString, selection: NSRange) -> [String] {
        let lineRange = string.lineRange(for: selection)
        let lines = string.substring(with: lineRange)
            .components(separatedBy: "\n")
            .filter { !$0.isEmpty }
        return lines.isEmpty ? [""] : lines
    }
}

// MARK: - Small helpers




private extension Array where Element == Date {
    /// Older first pairs, matching `zipWithNext` on a descending array.
    func adjacentPairs() -> [(Date, Date)] {
        guard count > 1 else { return [] }
        return (1..<count).map { (self[$0], self[$0 - 1]) }
    }
}
