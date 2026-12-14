import Foundation

/// One displayed page. `half` is 0 for the whole page, 1 for the first half of a split spread and
/// 2 for the second half. Split halves never change chapter progress, as in Mihon's InsertPage.
struct YKReaderPageID: Hashable, Sendable {
    let chapterID: String
    let pageIndex: Int
    var half: Int = 0
}

/// A chapter gap marker. Reading one loads the destination chapter, or shows the menu at a boundary.
enum YKReaderTransition: Hashable, Sendable {
    case previous(chapterID: String, gap: Int, destinationExists: Bool)
    case next(chapterID: String, gap: Int, destinationExists: Bool)

    var gap: Int {
        switch self {
        case let .previous(_, gap, _), let .next(_, gap, _): gap
        }
    }

    var destinationExists: Bool {
        switch self {
        case let .previous(_, _, exists), let .next(_, _, exists): exists
        }
    }

    var isNext: Bool {
        if case .next = self { return true }
        return false
    }

    var chapterID: String {
        switch self {
        case let .previous(id, _, _), let .next(id, _, _): id
        }
    }
}

enum YKReaderItem: Hashable, Sendable {
    case page(YKReaderPageID)
    case transition(YKReaderTransition)

    var pageID: YKReaderPageID? {
        if case let .page(id) = self { return id }
        return nil
    }

    var transition: YKReaderTransition? {
        if case let .transition(value) = self { return value }
        return nil
    }
}

/// Pure chapter ordering and filtering for the reader. Mihon's `ReaderViewModel.loadChapterList`
/// sorts with `getChapterSort(manga, sortDescending = false)`: ascending by number, date or name,
/// and the source's own order for SOURCE. The Detail sort direction never reaches the reader.
enum YKReaderChapterOrder {
    /// Whether the source list already runs oldest first. The first and last recognized chapter
    /// numbers decide it; with fewer than two recognized numbers the newest-first assumption
    /// stands. Every tie-break below reads through this, so a tied group reads oldest first
    /// whatever sort is on, and the feed's "next" (index + 1) never loads the older chapter.
    static func sourceIsAscending(_ chapters: [YKChapter]) -> Bool {
        let recognized = chapters.filter { $0.number >= 0 }
        guard let first = recognized.first, let last = recognized.last, recognized.count > 1 else {
            return false
        }
        return last.number > first.number
    }

    static func readingOrder(_ chapters: [YKChapter], settings: YKReaderSettings) -> [YKChapter] {
        let scoped = chapters.filter { chapter in
            settings.excludedScanlators.isEmpty
                || !settings.excludedScanlators.contains((chapter.scanlator ?? "").lowercased())
        }
        // A newest-first source must be reversed inside every tied group, not only by the SOURCE
        // sort. A source with no usable chapter numbers (all -1, passed straight through by the
        // engine) or with equal numbers ties on every key, so the old "keep the source offset"
        // fallback left the list descending and "next" led to the older chapter.
        let ascendingSource = sourceIsAscending(scoped)
        func tiesAscend(_ left: Int, _ right: Int) -> Bool {
            ascendingSource ? left < right : left > right
        }
        switch settings.chapterSort {
        case 1:
            return scoped.enumerated().sorted { lhs, rhs in
                let left = lhs.element.number
                let right = rhs.element.number
                let leftKnown = left >= 0
                let rightKnown = right >= 0
                if leftKnown != rightKnown { return leftKnown }
                if leftKnown && left != right { return left < right }
                return tiesAscend(lhs.offset, rhs.offset)
            }.map(\.element)
        case 2:
            return scoped.enumerated().sorted { lhs, rhs in
                let left = lhs.element.uploadedAt ?? .distantPast
                let right = rhs.element.uploadedAt ?? .distantPast
                if left != right { return left < right }
                // Equal or missing dates must not keep the newest-first source order: that
                // would read descending while every other sort reads ascending, and the feed's
                // "next" (index + 1) would load the older chapter.
                let leftNumber = lhs.element.number
                let rightNumber = rhs.element.number
                if leftNumber >= 0, rightNumber >= 0, leftNumber != rightNumber {
                    return leftNumber < rightNumber
                }
                return tiesAscend(lhs.offset, rhs.offset)
            }.map(\.element)
        case 3:
            return scoped.enumerated().sorted { lhs, rhs in
                let result = lhs.element.name.localizedStandardCompare(rhs.element.name)
                if result != .orderedSame { return result == .orderedAscending }
                return tiesAscend(lhs.offset, rhs.offset)
            }.map(\.element)
        default:
            // SOURCE: most sources return newest first, so ascending reading order reverses
            // it. A source that already returns oldest first must not be reversed again, or
            // the feed's "next" (index + 1) loads the older chapter. The direction comes from
            // the first and last recognized chapter numbers; with fewer than two, keep the
            // newest-first assumption.
            return ascendingSource ? scoped : scoped.reversed()
        }
    }

    static func isRecognizedNumber(_ chapter: YKChapter) -> Bool {
        chapter.number >= 0
    }

    /// `calculateChapterGap` for two neighbour chapters. The list can run either way, so the
    /// distance is always the positive difference of the chapter numbers.
    static func gap(between first: YKChapter?, and second: YKChapter?) -> Int {
        guard let first, let second,
              isRecognizedNumber(first), isRecognizedNumber(second) else { return 0 }
        return max(0, abs(Int(floor(first.number)) - Int(floor(second.number))) - 1)
    }

    /// ChapterRemoveDuplicates.kt. Keeps the current chapter, then the same scanlator, then the first.
    static func removingDuplicates(_ chapters: [YKChapter], keeping current: YKChapter) -> [YKChapter] {
        var groups: [Double: [YKChapter]] = [:]
        var order: [Double] = []
        for chapter in chapters {
            if groups[chapter.number] == nil { order.append(chapter.number) }
            groups[chapter.number, default: []].append(chapter)
        }
        return order.compactMap { number in
            guard let group = groups[number] else { return nil }
            return group.first { $0.id == current.id }
                ?? group.first { $0.scanlator == current.scanlator }
                ?? group.first
        }
    }

    /// ReaderViewModel.loadChapterList: skip read and the Detail chapter filters.
    /// The predicate returns true when a chapter must be hidden.
    static func applyingSkipRules(
        _ chapters: [YKChapter],
        current: YKChapter,
        settings: YKReaderSettings,
        progress: [String: YKChapterProgress],
        bookmarked: Set<String>,
        isDownloaded: (String) -> Bool
    ) -> [YKChapter] {
        func isRejected(_ chapter: YKChapter) -> Bool {
            let isRead = progress[chapter.id]?.isRead ?? false
            if settings.downloadedOnly && !isDownloaded(chapter.id) { return true }
            if settings.skipRead && isRead { return true }
            guard settings.skipFiltered else { return false }
            switch settings.filterUnread {
            case 1 where !isRead: return true
            case 2 where isRead: return true
            default: break
            }
            switch settings.filterDownloaded {
            case 1 where !isDownloaded(chapter.id): return true
            case 2 where isDownloaded(chapter.id): return true
            default: break
            }
            switch settings.filterBookmarked {
            case 1 where !bookmarked.contains(chapter.id): return true
            case 2 where bookmarked.contains(chapter.id): return true
            default: break
            }
            return false
        }
        // The current chapter always survives, in its own place in the reading order. Appending
        // it to the end would put both of its reading neighbours on the wrong side.
        return chapters.filter { !isRejected($0) || $0.id == current.id }
    }
}

/// The ordered pager item list, exactly the shape of PagerViewerAdapter.setChapters.
enum YKReaderFeed {
    struct Input {
        var chapters: [YKChapter]
        var chapterIndex: Int
        /// Page lists by chapter ID. A missing entry means the chapter is not loaded yet.
        var pageLists: [String: [String]]
        var settings: YKReaderSettings
        /// Pages known to be a wide spread, so they show as two items.
        var widePages: Set<YKReaderPageID>
        /// Gallery mode: the loaded neighbours' pages join the list, and no gap marker is inserted.
        /// The grid has no row for a chapter title, so a continuous scroll shows page after page.
        var continuousChapters = false
    }

    static func items(_ input: Input) -> [YKReaderItem] {
        guard input.chapters.indices.contains(input.chapterIndex) else { return [] }
        let current = input.chapters[input.chapterIndex]
        guard input.pageLists[current.id] != nil else { return [] }
        let previous = input.chapterIndex > 0 ? input.chapters[input.chapterIndex - 1] : nil
        let next = input.chapterIndex + 1 < input.chapters.count ? input.chapters[input.chapterIndex + 1] : nil

        var result: [YKReaderItem] = []

        if let previous {
            if let pages = input.pageLists[previous.id] {
                result.append(contentsOf: pageItems(chapter: previous, count: pages.count, input: input))
            }
        }

        let previousLoaded = previous.map { input.pageLists[$0.id] != nil } ?? false
        let previousGap = YKReaderChapterOrder.gap(between: previous, and: current)
        if !input.continuousChapters,
           previousGap > 0 || input.settings.alwaysShowChapterTransition || !previousLoaded {
            let anchor = previous ?? current
            result.append(.transition(.previous(
                chapterID: anchor.id,
                gap: previousGap,
                destinationExists: previous != nil
            )))
        }

        let currentPages = input.pageLists[current.id] ?? []
        result.append(contentsOf: pageItems(chapter: current, count: currentPages.count, input: input))

        let nextLoaded = next.map { input.pageLists[$0.id] != nil } ?? false
        let nextGap = YKReaderChapterOrder.gap(between: current, and: next)
        if !input.continuousChapters,
           nextGap > 0 || input.settings.alwaysShowChapterTransition || !nextLoaded {
            let anchor = next ?? current
            result.append(.transition(.next(
                chapterID: anchor.id,
                gap: nextGap,
                destinationExists: next != nil
            )))
            if let next, let pages = input.pageLists[next.id] {
                result.append(contentsOf: pageItems(chapter: next, count: pages.count, input: input))
            }
        } else if let next, let pages = input.pageLists[next.id] {
            result.append(contentsOf: pageItems(chapter: next, count: pages.count, input: input))
        }

        return result
    }

    static func pageItems(chapter: YKChapter, count: Int, input: Input) -> [YKReaderItem] {
        (0..<count).flatMap { index -> [YKReaderItem] in
            let whole = YKReaderPageID(chapterID: chapter.id, pageIndex: index)
            guard input.settings.usesDualPageSplit, input.widePages.contains(whole) else {
                return [.page(whole)]
            }
            let first = YKReaderPageID(chapterID: chapter.id, pageIndex: index, half: input.settings.dualPageInverted ? 2 : 1)
            let second = YKReaderPageID(chapterID: chapter.id, pageIndex: index, half: input.settings.dualPageInverted ? 1 : 2)
            return [.page(first), .page(second)]
        }
    }

    /// The chapter a transition leads to, taken from the transition's own anchor chapter, not
    /// from the reader's current index. The anchor is fixed when the feed is built, so the
    /// label, a tap and a swipe into the neighbour all resolve to the same chapter even after
    /// `adopt` has moved the current index (the viewer keeps the old feed around the adopted
    /// chapter, with its already-configured transition views).
    static func destinationChapter(
        for transition: YKReaderTransition, in chapters: [YKChapter]
    ) -> YKChapter? {
        guard transition.destinationExists else { return nil }
        return chapters.first { $0.id == transition.chapterID }
    }

    static func index(of pageID: YKReaderPageID, in items: [YKReaderItem]) -> Int? {
        items.firstIndex { item in
            guard let candidate = item.pageID else { return false }
            return candidate.chapterID == pageID.chapterID
                && candidate.pageIndex == pageID.pageIndex
                && (candidate.half == pageID.half || pageID.half == 0)
        }
    }

    /// Reading order index of the page. Split halves share the page index.
    static func chapterPageIndex(of item: YKReaderItem, chapterID: String) -> Int? {
        guard let page = item.pageID, page.chapterID == chapterID else { return nil }
        return page.pageIndex
    }

    /// ReaderViewModel resume rule: a restored page wins, then the saved page of an unread
    /// chapter. A read chapter starts at its first page. Always bounded by the real page count.
    static func resumePageIndex(saved: YKChapterProgress?, pending: Int?, pageCount: Int) -> Int {
        guard pageCount > 0 else { return 0 }
        if let pending { return min(max(0, pending), pageCount - 1) }
        if let saved, !saved.isRead { return min(max(0, saved.page), pageCount - 1) }
        return 0
    }
}

/// Slot placement for the pager, the same shape as Mihon's `PagerViewerAdapter`: the reading list
/// is reversed for a right-to-left mode, so the next page sits to the left and a right swipe
/// advances. Every position-to-item conversion goes through these two functions.
enum YKReaderPagerSlot {
    static func slot(itemIndex: Int, count: Int, rightToLeft: Bool) -> Int {
        guard count > 0 else { return 0 }
        let clamped = min(max(0, itemIndex), count - 1)
        return rightToLeft ? count - 1 - clamped : clamped
    }

    static func itemIndex(slot: Int, count: Int, rightToLeft: Bool) -> Int {
        self.slot(itemIndex: slot, count: count, rightToLeft: rightToLeft)
    }
}

/// The bounded page window. Mihon loads `index-1 .. index+4` when load-ahead is allowed.
enum YKReaderPrefetchWindow {
    static let back = YoushikiPolicy.readerPrefetchBack
    static let ahead = YoushikiPolicy.prefetchPageCount

    static func range(current: Int, pageCount: Int, allowsAhead: Bool) -> ClosedRange<Int>? {
        guard pageCount > 0, current >= 0 else { return nil }
        let lower = max(0, current - back)
        let upper = allowsAhead
            ? min(pageCount - 1, current + ahead)
            : min(pageCount - 1, current)
        guard lower <= upper else { return nil }
        return lower...upper
    }
}

/// The two download policies the reader applies on its own: fetch the next chapters while reading, and
/// delete a downloaded chapter that sits a set number of chapters behind the current one.
enum YKReaderDownloadPolicy {
    /// The next `amount` chapters, minus the ones that already have a file.
    static func ahead(after index: Int, chapters: [YKChapter], amount: Int,
                      isDownloaded: (YKChapter) -> Bool) -> [YKChapter] {
        guard amount > 0, chapters.indices.contains(index) else { return [] }
        var targets: [YKChapter] = []
        for offset in 1...amount {
            let next = index + offset
            guard chapters.indices.contains(next) else { break }
            let chapter = chapters[next]
            guard !isDownloaded(chapter) else { continue }
            targets.append(chapter)
        }
        return targets
    }

    /// The chapter `slots` places behind `index`. nil when the setting is off or no chapter is that old.
    static func slotTarget(index: Int, slots: Int, chapters: [YKChapter]) -> YKChapter? {
        guard slots >= 0 else { return nil }
        let target = index - slots
        guard chapters.indices.contains(target) else { return nil }
        return chapters[target]
    }
}
