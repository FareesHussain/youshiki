import CoreGraphics
import Foundation
import ImageIO

/// Runnable reader boundary check. No framework, no simulator. Compile on the Mac with:
///
///   xcrun swiftc -D DEBUG \
///     Youshiki/Policy/YoushikiPolicy.swift Youshiki/Store/AppPaths.swift \
///     Youshiki/Store/JSONFile.swift Youshiki/Store/LibraryStore.swift \
///     Youshiki/Store/YKReadingStore.swift \
///     Youshiki/Product/Tracking/YKTrackerProvider.swift \
///     Youshiki/Product/Tracking/YKTrackingModels.swift \
///     Youshiki/Store/YKLocalization.swift \
///     Youshiki/Product/Reader/YKReaderText.swift \
///     Youshiki/Product/Reader/YKReaderSettings.swift \
///     Youshiki/Product/Reader/YKReaderFeed.swift \
///     Youshiki/Product/Reader/YKReaderNavigation.swift \
///     Youshiki/Product/Reader/YKReaderAnimation.swift \
///     tests/Support/YKPreferencesStub.swift \
///     tests/ReaderBehaviorCheck.swift -o /tmp/reader-check && /tmp/reader-check
///
/// It covers the rules most likely to break parity: DEFAULT resolution, resume bounds, tap zones
/// with all four inversions, reading direction, RTL pager slots, letterbox centering, transition
/// insertion, split halves, skip and duplicate rules, and the bounded prefetch window.
@main
struct ReaderBehaviorCheck {
    @MainActor
    static func main() {
        var checks = 0
        func expect(_ condition: Bool, _ message: String) {
            checks += 1
            precondition(condition, message)
        }
        func close(_ value: CGFloat, _ expected: CGFloat, _ message: String) {
            expect(abs(value - expected) < 0.0001, message)
        }

        // MARK: Reading mode DEFAULT resolution

        expect(YKReadingMode.resolve(perManga: 2, global: 1) == .rightToLeft, "per-manga wins")
        expect(YKReadingMode.resolve(perManga: 0, global: 1) == .leftToRight, "DEFAULT uses global")
        expect(YKReadingMode.resolve(perManga: nil, global: 3) == .vertical, "nil uses global")
        expect(YKReadingMode.resolve(perManga: 99, global: 4) == .webtoon, "unknown uses global")
        expect(YKReadingMode.resolve(perManga: 0, global: 0) == .rightToLeft, "broken global is RTL")
        expect(YKReadingMode.resolve(perManga: 5, global: 1) == .continuousVertical, "continuous")
        expect(YKReadingMode.defaultMode.isPager == false, "DEFAULT is not a viewer")
        expect(YKReadingMode.continuousVertical.insertsStripGaps, "continuous has gaps")
        expect(YKReadingMode.webtoon.insertsStripGaps == false, "webtoon has no gaps")

        // MARK: Orientation flags

        expect(YKReaderOrientation.resolve(perManga: 0, global: 8) == .free, "orientation default")
        expect(YKReaderOrientation.resolve(perManga: 24, global: 8) == .landscape, "orientation per-manga")
        expect(YKReaderOrientation.resolve(perManga: 99, global: 8) == .free, "orientation unknown")
        expect(YKReaderOrientation.resolve(perManga: nil, global: 0) == .free, "orientation broken global")

        // MARK: Resume bounds

        var saved = YKChapterProgress()
        saved.page = 4
        expect(YKReaderFeed.resumePageIndex(saved: saved, pending: nil, pageCount: 10) == 4, "unread resumes")
        saved.page = 99
        expect(YKReaderFeed.resumePageIndex(saved: saved, pending: nil, pageCount: 10) == 9, "resume clamps high")
        saved.page = -3
        expect(YKReaderFeed.resumePageIndex(saved: saved, pending: nil, pageCount: 10) == 0, "resume clamps low")
        saved.isRead = true
        saved.page = 6
        expect(YKReaderFeed.resumePageIndex(saved: saved, pending: nil, pageCount: 3) == 0, "read starts at 0")
        expect(YKReaderFeed.resumePageIndex(saved: saved, pending: 7, pageCount: 5) == 4, "restored page clamps")
        expect(YKReaderFeed.resumePageIndex(saved: nil, pending: nil, pageCount: 0) == 0, "empty chapter")

        // MARK: Prefetch window

        expect(YKReaderPrefetchWindow.range(current: 0, pageCount: 20, allowsAhead: true) == 0...4, "start window")
        expect(YKReaderPrefetchWindow.range(current: 10, pageCount: 20, allowsAhead: true) == 8...14, "middle window")
        expect(YKReaderPrefetchWindow.range(current: 19, pageCount: 20, allowsAhead: true) == 17...19, "end window")
        expect(YKReaderPrefetchWindow.range(current: 10, pageCount: 20, allowsAhead: false) == 8...10, "no ahead")
        expect(YKReaderPrefetchWindow.range(current: 0, pageCount: 0, allowsAhead: true) == nil, "empty")
        let window = YKReaderPrefetchWindow.range(current: 3, pageCount: 5, allowsAhead: true)
        expect(window?.lowerBound ?? -1 >= 0, "window never negative")

        // MARK: Tap zones

        func region(_ x: CGFloat, _ y: CGFloat, _ layout: YKTapZoneLayout, _ invert: YKTapInvert = .none,
                    _ mode: YKReadingMode = .leftToRight) -> YKReaderNavRegion {
            YKReaderTapZones.action(at: CGPoint(x: x, y: y), layout: layout, invert: invert, mode: mode)
        }

        expect(region(0.1, 0.5, .rightAndLeft) == .left, "right-and-left left")
        expect(region(0.9, 0.5, .rightAndLeft) == .right, "right-and-left right")
        expect(region(0.5, 0.5, .rightAndLeft) == .menu, "right-and-left middle menu")
        expect(region(0.5, 0.02, .rightAndLeft) == .menu, "top strip menu")

        expect(region(0.5, 0.1, .lNavigation) == .prev, "L top is prev, region beats menu strip")
        expect(region(0.1, 0.5, .lNavigation) == .prev, "L middle-left prev")
        expect(region(0.9, 0.5, .lNavigation) == .next, "L middle-right next")
        expect(region(0.5, 0.9, .lNavigation) == .next, "L bottom next")

        expect(region(0.5, 0.5, .kindlish) == .next, "kindlish body next")
        expect(region(0.1, 0.5, .kindlish) == .prev, "kindlish left prev")
        expect(region(0.5, 0.1, .kindlish) == .menu, "kindlish top menu")

        expect(region(0.1, 0.1, .edge) == .next, "edge left next")
        expect(region(0.5, 0.8, .edge) == .prev, "edge bottom middle prev")
        expect(region(0.5, 0.5, .edge) == .menu, "edge center menu")
        expect(region(0.9, 0.2, .edge) == .next, "edge right next")

        expect(region(0.5, 0.5, .disabled) == .menu, "disabled always menu")
        expect(region(0.1, 0.1, .disabled) == .menu, "disabled corner menu")

        expect(region(0.5, 0.1, .standard, .none, .vertical) == .prev, "vertical pager defaults to L")
        expect(region(0.1, 0.5, .standard, .none, .rightToLeft) == .left, "RTL pager defaults to right-and-left")
        expect(region(0.5, 0.1, .standard, .none, .webtoon) == .prev, "webtoon defaults to L")

        // Inversion math
        let prevMiddleLeft = CGRect(x: 0, y: 0.33, width: 0.33, height: 0.33)
        let mirrored = YKReaderTapZones.invert(prevMiddleLeft, mode: .horizontal)
        close(mirrored.minX, 0.67, "horizontal invert x")
        close(mirrored.minY, 0.33, "horizontal invert y")
        let flipped = YKReaderTapZones.invert(CGRect(x: 0, y: 0, width: 1, height: 0.33), mode: .vertical)
        close(flipped.minY, 0.67, "vertical invert y")
        let both = YKReaderTapZones.invert(CGRect(x: 0, y: 0, width: 0.33, height: 0.33), mode: .both)
        close(both.minX, 0.67, "both invert x")
        close(both.minY, 0.67, "both invert y")

        expect(region(0.9, 0.5, .lNavigation, .horizontal) == .prev, "horizontal inversion moves prev right")
        expect(region(0.1, 0.5, .lNavigation, .horizontal) == .next, "horizontal inversion moves next left")
        expect(region(0.5, 0.9, .lNavigation, .vertical) == .prev, "vertical inversion moves prev down")
        expect(region(0.5, 0.1, .lNavigation, .vertical) == .next, "vertical inversion moves next up")
        expect(region(0.9, 0.2, .lNavigation, .both) == .next, "both inversion top-right next")

        // MARK: Reading direction and pager slots

        expect(YKReaderTapZones.pageDirection(.left, mode: .rightToLeft) == .next, "RTL left reads forward")
        expect(YKReaderTapZones.pageDirection(.right, mode: .rightToLeft) == .prev, "RTL right reads back")
        expect(YKReaderTapZones.pageDirection(.left, mode: .leftToRight) == .prev, "LTR left reads back")
        expect(YKReaderTapZones.pageDirection(.right, mode: .leftToRight) == .next, "LTR right reads forward")
        expect(YKReaderTapZones.pageDirection(.next, mode: .rightToLeft) == .next,
               "reading-order zone keeps its meaning")

        // Mihon reverses the adapter list for right to left, so the next page sits to the left:
        // the reading order is the slot order backwards, and a right swipe advances.
        let rtlCount = 22
        for index in [0, 1, 2, 10, 21] {
            let slot = YKReaderPagerSlot.slot(itemIndex: index, count: rtlCount, rightToLeft: true)
            expect(slot == rtlCount - 1 - index, "RTL slot mirrors item \(index)")
            expect(YKReaderPagerSlot.itemIndex(slot: slot, count: rtlCount, rightToLeft: true) == index,
                   "RTL slot round-trips item \(index)")
        }
        expect(YKReaderPagerSlot.slot(itemIndex: 5, count: rtlCount, rightToLeft: true)
            < YKReaderPagerSlot.slot(itemIndex: 4, count: rtlCount, rightToLeft: true),
               "RTL forward lowers the slot, so the next page sits to the left")
        expect(YKReaderPagerSlot.slot(itemIndex: 3, count: rtlCount, rightToLeft: false) == 3,
               "LTR slot is the item index")
        expect(YKReaderPagerSlot.itemIndex(slot: 5, count: 0, rightToLeft: true) == 0,
               "empty pager clamps")

        // MARK: Chapter order

        func chapter(_ number: Double, _ name: String, scanlator: String? = nil) -> YKChapter {
            YKChapter(sourceID: "src#0", mangaURL: "/m", url: "/m/\(name)", name: name,
                      number: number, uploadedAt: nil, scanlator: scanlator)
        }

        // MARK: Download ahead and delete slots

        do {
            let list = [chapter(1, "one"), chapter(2, "two"), chapter(3, "three"),
                        chapter(4, "four"), chapter(5, "five")]
            let downloaded: Set<String> = [list[1].id]
            let targets = YKReaderDownloadPolicy.ahead(
                after: 0, chapters: list, amount: 2,
                isDownloaded: { downloaded.contains($0.id) })
            expect(targets.map(\.name) == ["three"], "the window is the next two chapters; a downloaded one is skipped")
            expect(YKReaderDownloadPolicy.ahead(
                after: 4, chapters: list, amount: 2, isDownloaded: { _ in false }).isEmpty,
                   "no chapter after the last one")
            expect(YKReaderDownloadPolicy.ahead(
                after: 0, chapters: list, amount: 0, isDownloaded: { _ in false }).isEmpty,
                   "amount zero downloads nothing")
            expect(YKReaderDownloadPolicy.slotTarget(index: 4, slots: 2, chapters: list)?.name == "three",
                   "two chapters behind the current one")
            expect(YKReaderDownloadPolicy.slotTarget(index: 1, slots: 2, chapters: list) == nil,
                   "no chapter that old")
            expect(YKReaderDownloadPolicy.slotTarget(index: 4, slots: -1, chapters: list) == nil,
                   "slot delete off")
        }
        let c1 = chapter(1, "one")
        let c2 = chapter(2, "two")
        let c4 = chapter(4, "four")
        let cX = chapter(-1, "extra")

        // Mihon sorts the reader list with getChapterSort(sortDescending = false): ascending by
        // number whatever the Detail list shows. Proven on the Android device: chapter 162 ends
        // with "Next: Chapter 162.2".
        var order = YKReaderSettings()
        order.chapterSort = 1
        order.chapterSortAscending = false
        expect(YKReaderChapterOrder.readingOrder([c2, cX, c4, c1], settings: order).map(\.name)
            == ["one", "two", "four", "extra"], "number ascending, unrecognized last")
        order.chapterSortAscending = true
        expect(YKReaderChapterOrder.readingOrder([c2, cX, c4, c1], settings: order).map(\.name)
            == ["one", "two", "four", "extra"], "the list direction does not reach the reader")

        // SOURCE: sources return newest first. The reader reads ascending, so it reverses the
        // source order, in both list directions.
        order.chapterSort = 0
        order.chapterSortAscending = false
        expect(YKReaderChapterOrder.readingOrder([c4, c2, c1], settings: order).map(\.name) == ["one", "two", "four"],
               "source order is reversed to oldest first")
        order.chapterSortAscending = true
        expect(YKReaderChapterOrder.readingOrder([c4, c2, c1], settings: order).map(\.name) == ["one", "two", "four"],
               "source order ignores the list direction")

        order.chapterSort = 0
        order.chapterSortAscending = false
        order.excludedScanlators = ["team b"]
        let scanned = [chapter(1, "a", scanlator: "Team B"), chapter(2, "b", scanlator: "Team A")]
        expect(YKReaderChapterOrder.readingOrder(scanned, settings: order).map(\.name) == ["b"],
               "scanlator exclusion is case-insensitive")

        let sameNumber = [chapter(1, "first"), chapter(1, "second", scanlator: "me"), chapter(1, "third", scanlator: "me")]
        expect(YKReaderChapterOrder.removingDuplicates(sameNumber, keeping: sameNumber[1]).map(\.name) == ["second"],
               "duplicates keep the current chapter")
        expect(YKReaderChapterOrder.removingDuplicates(sameNumber, keeping: chapter(1, "other", scanlator: "me")).map(\.name)
            == ["second"], "duplicates keep the same scanlator")
        expect(YKReaderChapterOrder.removingDuplicates(sameNumber, keeping: c2).map(\.name) == ["first"],
               "duplicates fall back to the first")

        // MARK: Gap math

        expect(YKReaderChapterOrder.gap(between: c1, and: c4) == 2, "gap 2")
        expect(YKReaderChapterOrder.gap(between: c4, and: c1) == 2, "a descending list measures the same gap")
        expect(YKReaderChapterOrder.gap(between: c1, and: c2) == 0, "adjacent gap")
        expect(YKReaderChapterOrder.gap(between: nil, and: c2) == 0, "nil gap")
        expect(YKReaderChapterOrder.gap(between: cX, and: c4) == 0, "unrecognized gap")
        expect(YKReaderChapterOrder.gap(between: chapter(1.9, "a"), and: chapter(3.2, "b")) == 1, "floor math")

        // MARK: Skip rules

        // Regression: shipped defaults must keep every chapter. A drop-predicate returned
        // directly from filter() once left only the current chapter.
        let defaults = YKReaderSettings()
        let allKept = YKReaderChapterOrder.applyingSkipRules(
            [c1, c2, c4], current: c2, settings: defaults, progress: [:],
            bookmarked: [], isDownloaded: { _ in false }
        )
        expect(allKept.map(\.name) == ["one", "two", "four"], "default filters keep every chapter")

        var skip = YKReaderSettings()
        skip.skipRead = true
        skip.skipFiltered = false
        var progress: [String: YKChapterProgress] = [:]
        var readOne = YKChapterProgress()
        readOne.isRead = true
        progress[c1.id] = readOne
        let skipped = YKReaderChapterOrder.applyingSkipRules(
            [c1, c2, c4], current: c2, settings: skip, progress: progress,
            bookmarked: [], isDownloaded: { _ in false }
        )
        expect(skipped.map(\.name) == ["two", "four"], "skip read removes read chapters")

        let keptCurrent = YKReaderChapterOrder.applyingSkipRules(
            [c1, c2, c4], current: c2, settings: skip, progress: progress,
            bookmarked: [], isDownloaded: { _ in false }
        )
        expect(keptCurrent.contains { $0.id == c2.id }, "current chapter survives filters")

        var filtered = YKReaderSettings()
        filtered.skipFiltered = true
        filtered.filterUnread = 2
        let unreadOnly = YKReaderChapterOrder.applyingSkipRules(
            [c1, c2, c4], current: c2, settings: filtered, progress: progress,
            bookmarked: [], isDownloaded: { _ in false }
        )
        expect(unreadOnly.map(\.name) == ["two", "four"], "unread filter")

        filtered.filterUnread = 0
        filtered.filterBookmarked = 1
        let bookmarkedOnly = YKReaderChapterOrder.applyingSkipRules(
            [c1, c2, c4], current: c2, settings: filtered, progress: progress,
            bookmarked: [c4.id], isDownloaded: { _ in false }
        )
        expect(bookmarkedOnly.map(\.name) == ["two", "four"],
               "bookmark filter keeps the current chapter in its reading place")

        var downloadsOnly = YKReaderSettings()
        downloadsOnly.downloadedOnly = true
        let downloaded = YKReaderChapterOrder.applyingSkipRules(
            [c1, c2, c4], current: c2, settings: downloadsOnly, progress: [:],
            bookmarked: [], isDownloaded: { $0 == c4.id }
        )
        expect(downloaded.map(\.name) == ["two", "four"],
               "downloaded only keeps the current chapter in its reading place")

        // A filtered-out current chapter must keep its reading neighbours, not be appended to the
        // end, or both of its transitions point at the wrong side.
        do {
            let source = [chapter(1, "one"), chapter(2, "two"), chapter(3, "three"), chapter(4, "four")]
            var settings = YKReaderSettings()
            settings.skipFiltered = true
            settings.filterBookmarked = 1
            let kept = YKReaderChapterOrder.applyingSkipRules(
                source, current: source[1], settings: settings, progress: [:],
                bookmarked: [source[3].id], isDownloaded: { _ in false }
            )
            expect(kept.map(\.name) == ["two", "four"],
                   "the filtered-out current chapter stays between its reading neighbours")
            let index = kept.firstIndex { $0.id == source[1].id } ?? -1
            expect(index == 0, "nothing reads before the current chapter, so previous is the boundary")
        }

        // MARK: Feed items and transitions

        func input(_ chapters: [YKChapter], current: Int, lists: [String: [String]],
                   _ configure: (inout YKReaderSettings) -> Void = { _ in }) -> YKReaderFeed.Input {
            var settings = YKReaderSettings()
            settings.mode = .leftToRight
            configure(&settings)
            return YKReaderFeed.Input(
                chapters: chapters, chapterIndex: current, pageLists: lists,
                settings: settings, widePages: []
            )
        }

        let c3 = chapter(3, "three")
        let threeChapters = [c1, c2, c3]
        let onlyCurrent = input(threeChapters, current: 1, lists: [c2.id: ["b0", "b1"]]) { $0.alwaysShowChapterTransition = false }
        let onlyCurrentItems = YKReaderFeed.items(onlyCurrent)
        expect(onlyCurrentItems.count == 4, "unloaded neighbours get transitions")
        expect(onlyCurrentItems.first?.transition != nil, "prev transition first")
        expect(onlyCurrentItems.last?.transition != nil, "next transition last")
        expect(onlyCurrentItems[1].pageID?.pageIndex == 0, "current page 0")
        expect(onlyCurrentItems[2].pageID?.pageIndex == 1, "current page 1")

        let allLoaded = input(threeChapters, current: 1, lists: [
            c1.id: ["a0"], c2.id: ["b0", "b1"], c3.id: ["c0"],
        ]) { $0.alwaysShowChapterTransition = false }
        let allLoadedItems = YKReaderFeed.items(allLoaded)
        expect(allLoadedItems.count == 4, "loaded neighbours flow without transitions")
        expect(allLoadedItems.compactMap { $0.pageID?.chapterID } == [c1.id, c2.id, c2.id, c3.id],
               "neighbour pages appear in reading order")

        // Boundary invariant: a newest-first source list, run through readingOrder, makes the next
        // transition lead to the newer chapter and the previous transition to the older one.
        do {
            var sourceOrder = YKReaderSettings()
            sourceOrder.chapterSort = 0
            for ascending in [false, true] {
                sourceOrder.chapterSortAscending = ascending
                let newestFirst = [c3, c2, c1]
                let reading = YKReaderChapterOrder.readingOrder(newestFirst, settings: sourceOrder)
                expect(reading.map(\.name) == ["one", "two", "three"], "newest-first source reads oldest first")
                let index = reading.firstIndex { $0.id == c2.id } ?? -1
                let feed = YKReaderFeed.items(input(reading, current: index, lists: [c2.id: ["b0"]]))
                let transitions = feed.compactMap(\.transition)
                expect(transitions.contains(.next(chapterID: c3.id, gap: 0, destinationExists: true)),
                       "next transition from the middle chapter goes to the newer chapter")
                expect(transitions.contains(.previous(chapterID: c1.id, gap: 0, destinationExists: true)),
                       "previous transition from the middle chapter goes to the older chapter")
            }
        }

        let forced = input(threeChapters, current: 1, lists: [
            c1.id: ["a0"], c2.id: ["b0"], c3.id: ["c0"],
        ]) { $0.alwaysShowChapterTransition = true }
        let forcedItems = YKReaderFeed.items(forced)
        expect(forcedItems.filter { $0.transition != nil }.count == 2, "always show adds both transitions")

        // Gallery mode scrolls into both loaded neighbours and inserts no gap marker, because the
        // grid has no row for a chapter title.
        var galleryInput = input(threeChapters, current: 1, lists: [
            c1.id: ["a0"], c2.id: ["b0", "b1"], c3.id: ["c0"],
        ]) { $0.alwaysShowChapterTransition = true }
        galleryInput.continuousChapters = true
        let galleryItems = YKReaderFeed.items(galleryInput)
        expect(galleryItems.count == 4, "gallery holds both neighbours and the open chapter")
        expect(galleryItems.allSatisfy { $0.transition == nil },
               "gallery has no chapter transitions")
        expect(galleryItems.compactMap { $0.pageID?.chapterID } == [c1.id, c2.id, c2.id, c3.id],
               "gallery pages run from the earlier chapter into the next")

        let gapped = input([c1, c4], current: 1, lists: [c1.id: ["a0"], c4.id: ["c0"]]) {
            $0.alwaysShowChapterTransition = false
        }
        let gappedItems = YKReaderFeed.items(gapped)
        let prevTransition = gappedItems.compactMap(\.transition).first
        expect(prevTransition?.gap == 2, "gap transition present")
        expect(prevTransition?.destinationExists == true, "gap destination exists")

        let firstChapter = input([c1, c2], current: 0, lists: [c1.id: ["a0"]]) {
            $0.alwaysShowChapterTransition = true
        }
        let firstItems = YKReaderFeed.items(firstChapter)
        expect(firstItems.first?.transition?.destinationExists == false, "no previous chapter at the start")

        let lastChapter = input([c1, c2], current: 1, lists: [c2.id: ["b0"]]) {
            $0.alwaysShowChapterTransition = true
        }
        let lastItems = YKReaderFeed.items(lastChapter)
        expect(lastItems.last?.transition?.destinationExists == false, "no next chapter at the end")

        // MARK: Split spreads

        let wide = YKReaderPageID(chapterID: c2.id, pageIndex: 0)
        var splitInput = input([c2], current: 0, lists: [c2.id: ["b0", "b1"]]) {
            $0.dualPageSplit = true
        }
        splitInput.widePages = [wide]
        let splitItems = YKReaderFeed.items(splitInput)
        let halves = splitItems.compactMap(\.pageID).filter { $0.pageIndex == 0 }
        expect(halves.count == 2, "wide page splits in two")
        expect(halves.map(\.half) == [1, 2], "default half order")
        expect(YKReaderFeed.chapterPageIndex(of: splitItems[1], chapterID: c2.id) == 0,
               "insert half keeps page progress")

        var invertedInput = input([c2], current: 0, lists: [c2.id: ["b0"]]) {
            $0.dualPageSplit = true
            $0.dualPageInvert = true
        }
        invertedInput.widePages = [wide]
        let invertedItems = YKReaderFeed.items(invertedInput)
        let invertedHalves = invertedItems.compactMap(\.pageID).filter { $0.pageIndex == 0 }
        expect(invertedHalves.map(\.half) == [2, 1], "inverted half order")

        expect(YKReaderFeed.index(of: YKReaderPageID(chapterID: c2.id, pageIndex: 0), in: splitItems) != nil,
               "whole page finds the first half")
        expect(YKReaderFeed.index(of: YKReaderPageID(chapterID: c2.id, pageIndex: 0, half: 2), in: splitItems) != nil,
               "half 2 is addressable")

        // MARK: Zoom start mapping

        expect(YKZoomStart.position(for: .rightToLeft, start: .automatic) == .right, "RTL auto right")
        expect(YKZoomStart.position(for: .leftToRight, start: .automatic) == .left, "LTR auto left")
        expect(YKZoomStart.position(for: .vertical, start: .automatic) == .center, "vertical auto center")
        expect(YKZoomStart.position(for: .vertical, start: .right) == .right, "explicit start wins")

        // MARK: Page centering

        // Regression: a fitted page once sat at the top of the black letterbox because the
        // scroll view had no centering inset. The inset is the page's source of vertical position.
        let fitted = YKReaderPageCentering.insets(content: CGSize(width: 414, height: 585.4),
                                                  bounds: CGSize(width: 414, height: 818))
        close(fitted.horizontal, 0, "fit page touches both sides")
        close(fitted.vertical, 116.3, "fit page centers in the letterbox")
        expect(fitted.vertical > 0, "fit page is not top-aligned")

        let narrow = YKReaderPageCentering.insets(content: CGSize(width: 200, height: 818),
                                                  bounds: CGSize(width: 414, height: 818))
        close(narrow.horizontal, 107, "narrow page centers horizontally")
        close(narrow.vertical, 0, "full-height page has no vertical inset")

        let zoomed = YKReaderPageCentering.insets(content: CGSize(width: 900, height: 1200),
                                                  bounds: CGSize(width: 414, height: 818))
        expect(zoomed.horizontal == 0 && zoomed.vertical == 0, "zoomed page has no inset")

        let invalid = YKReaderPageCentering.insets(content: CGSize(width: CGFloat.infinity, height: 100),
                                                   bounds: CGSize(width: 414, height: 818))
        expect(invalid.horizontal == 0 && invalid.vertical == 0, "invalid content has no inset")
        let emptyBounds = YKReaderPageCentering.insets(content: CGSize(width: 100, height: 100),
                                                       bounds: .zero)
        expect(emptyBounds.horizontal == 0 && emptyBounds.vertical == 0, "empty bounds has no inset")

        // MARK: Animated page timing, loop and cancel

        let gifURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("reader-check-\(UUID().uuidString).gif")
        defer { try? FileManager.default.removeItem(at: gifURL) }
        makeAnimatedGIF(at: gifURL)
        expect(YKReaderAnimation.isAnimatable(url: gifURL), "two-frame GIF is animatable")

        let animation = YKReaderAnimation()
        var frames = 0
        let started = animation.start(url: gifURL) { _ in frames += 1 }
        expect(started, "CGAnimateImageAtURLWithBlock accepts the GIF")
        expect(animation.lastStatus == 0, "animation status is success")

        let frameDeadline = Date().addingTimeInterval(0.6)
        while Date() < frameDeadline, frames < 4 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        expect(frames >= 3, "animation loops frames on the main queue (got \(frames))")

        animation.stop()
        expect(!animation.isRunning, "stop reports the player stopped")
        let afterStop = frames
        let settleDeadline = Date().addingTimeInterval(0.3)
        while Date() < settleDeadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        expect(frames - afterStop <= 1, "at most one in-flight frame after stop (got \(frames - afterStop))")

        // A second start replaces the first run; frames never double.
        var secondFrames = 0
        animation.start(url: gifURL) { _ in secondFrames += 1 }
        let restartDeadline = Date().addingTimeInterval(0.4)
        while Date() < restartDeadline, secondFrames < 2 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        expect(secondFrames >= 2, "restart delivers frames")
        animation.stop()

        // Tachimanga auto Webtoon: a genre tag switches the default, an explicit mode wins.
        expect(YKReaderSettings.isWebtoonGenre(["Webtoon "]), "genre tag matches with whitespace")
        expect(
            YKReaderSettings.resolvedMode(perSeries: nil, global: 1, autoWebtoon: true, genres: ["Long Strip"]) == .webtoon,
            "auto Webtoon by long-strip tag")
        expect(
            YKReaderSettings.resolvedMode(perSeries: 2, global: 1, autoWebtoon: true, genres: ["Webtoon"]) == .rightToLeft,
            "explicit per-series mode wins over the tag")

        // MARK: Gallery preview dismiss drag

        // A horizontal drag closes only where the pager cannot turn. Otherwise it is a page turn.
        expect(YKGalleryDismissGesture.drag(dx: 40, dy: 2, index: 1, pageCount: 5, isZoomed: false) == nil,
               "a mid-chapter left or right drag pages, it never lifts")
        expect(YKGalleryDismissGesture.drag(dx: 40, dy: 2, index: 0, pageCount: 5, isZoomed: false) == .right,
               "a right drag on the first page closes")
        expect(YKGalleryDismissGesture.drag(dx: -40, dy: 2, index: 4, pageCount: 5, isZoomed: false) == .left,
               "a left drag on the last page closes")
        expect(YKGalleryDismissGesture.drag(dx: -40, dy: 2, index: 0, pageCount: 5, isZoomed: false) == nil,
               "a left drag on the first page pages forward")
        expect(YKGalleryDismissGesture.drag(dx: 40, dy: 2, index: 4, pageCount: 5, isZoomed: false) == nil,
               "a right drag on the last page pages back")

        // A downward drag closes from any page, even at an end.
        expect(YKGalleryDismissGesture.drag(dx: 2, dy: 60, index: 0, pageCount: 5, isZoomed: false) == .down,
               "a downward drag closes on the first page")
        expect(YKGalleryDismissGesture.drag(dx: 2, dy: 60, index: 2, pageCount: 5, isZoomed: false) == .down,
               "a downward drag closes mid-chapter")
        expect(YKGalleryDismissGesture.drag(dx: 30, dy: 12, index: 0, pageCount: 5, isZoomed: false) == .right,
               "a diagonal drag takes the dominant axis")

        // A zoomed page owns both axes, so no drag closes the preview.
        expect(YKGalleryDismissGesture.drag(dx: 40, dy: 2, index: 0, pageCount: 5, isZoomed: true) == nil,
               "a zoomed page never closes by swipe")
        expect(YKGalleryDismissGesture.drag(dx: 2, dy: 90, index: 0, pageCount: 5, isZoomed: true) == nil,
               "a zoomed page never closes by drag")

        // Ties and tiny movements keep the gesture with the pager.
        expect(YKGalleryDismissGesture.drag(dx: 30, dy: 30, index: 0, pageCount: 5, isZoomed: false) == nil,
               "an even diagonal is not a close")
        expect(YKGalleryDismissGesture.drag(dx: 0.2, dy: 0.2, index: 0, pageCount: 5, isZoomed: false) == nil,
               "a still finger is not a close")
        expect(YKGalleryDismissGesture.drag(dx: 40, dy: 2, index: 0, pageCount: 0, isZoomed: false) == nil,
               "an empty chapter never closes by swipe")

        // Travel and speed follow the drag direction, so a left drag uses the left distance.
        let right = YKGalleryDismissDrag.right
        expect(right.offset(CGPoint(x: 44, y: 9)) == 44, "right drag reads its own travel")
        expect(right.travel(CGPoint(x: 44, y: 9)) == CGPoint(x: 44, y: 0), "right drag moves right only")
        expect(YKGalleryDismissDrag.left.offset(CGPoint(x: -44, y: 9)) == 44, "left drag is positive travel")
        expect(YKGalleryDismissDrag.left.travel(CGPoint(x: -44, y: 9)) == CGPoint(x: -44, y: 0),
               "left drag moves left only")
        expect(YKGalleryDismissDrag.down.offset(CGPoint(x: 9, y: 44)) == 44, "down drag reads its own travel")
        expect(YKGalleryDismissDrag.down.offset(CGPoint(x: 9, y: -44)) == 0, "an upward drag never closes")
        expect(YKGalleryDismissDrag.left.speed(CGPoint(x: -900, y: 0)) == 900, "left flick speed is positive")
        expect(YKGalleryDismissDrag.right.speed(CGPoint(x: -900, y: 0)) < 0, "a left flick is not a right flick")

        // A third of the span closes. A fast flick closes from a short drag.
        expect(YKGalleryDismissGesture.shouldDismiss(progress: 0.34, velocity: 0), "a third closes")
        expect(!YKGalleryDismissGesture.shouldDismiss(progress: 0.29, velocity: 0), "a short slow drag restores")
        expect(YKGalleryDismissGesture.shouldDismiss(progress: 0.1, velocity: 900), "a flick closes")
        expect(!YKGalleryDismissGesture.shouldDismiss(progress: 0.1, velocity: 799), "a slow short drag restores")

        // MARK: Pager point remap (tap zones and long-press anchor)

        // A page in slot 3 (LTR): its frame starts 3*bounds into the scroll content. A tap at
        // the page's own right edge must normalize inside 0...1, not to ~3.9.
        do {
            let size = CGSize(width: 400, height: 800)
            for slot in 0...4 {
                let frame = CGRect(x: CGFloat(slot) * 400, y: 0, width: 400, height: 800)
                let origin = CGPoint(x: CGFloat(slot) * 400, y: 0)
                let right = YKReaderPagerPointMapping.normalized(
                    point: CGPoint(x: 0.9, y: 0.5), frame: frame, spreadOrigin: origin, boundsSize: size)
                close(right.x, 0.9, "LTR slot \(slot) tap keeps its page-local x")
                close(right.y, 0.5, "LTR slot \(slot) tap keeps its y")
                let zone = YKReaderTapZones.action(
                    at: right, layout: .rightAndLeft, invert: .none, mode: .leftToRight)
                expect(zone == .right, "LTR slot \(slot) right-edge tap hits the right zone")
            }
            // Vertical pager: the slot offset is on y.
            let vFrame = CGRect(x: 0, y: 3 * 800, width: 400, height: 800)
            let vPoint = YKReaderPagerPointMapping.normalized(
                point: CGPoint(x: 0.5, y: 0.9), frame: vFrame,
                spreadOrigin: CGPoint(x: 0, y: 3 * 800), boundsSize: size)
            close(vPoint.y, 0.9, "vertical slot 3 tap keeps its page-local y")
            // Double spread, second page: local x 0.5 is the spread's right half (0.75 overall).
            let half = YKReaderPagerPointMapping.normalized(
                point: CGPoint(x: 0.5, y: 0.5),
                frame: CGRect(x: 2 * 400 + 200, y: 0, width: 200, height: 800),
                spreadOrigin: CGPoint(x: 2 * 400, y: 0), boundsSize: size)
            close(half.x, 0.75, "double-spread second page maps to the right half")
            let firstHalf = YKReaderPagerPointMapping.normalized(
                point: CGPoint(x: 0.5, y: 0.5),
                frame: CGRect(x: 2 * 400, y: 0, width: 200, height: 800),
                spreadOrigin: CGPoint(x: 2 * 400, y: 0), boundsSize: size)
            close(firstHalf.x, 0.25, "double-spread first page maps to the left half")
        }

        // MARK: Tile slicing in pixel space

        do {
            for scale in [1.0, 2.0, 3.0] {
                let slices = YKReaderTileMath.slices(
                    pixelWidth: 1200, pixelHeight: 9000, scale: scale, tilePixelHeight: 4096)
                expect(slices.count == 3, "9000px at scale \(scale) slices into 3 tiles")
                var coveredPoints: CGFloat = 0
                for (index, slice) in slices.enumerated() {
                    close(slice.pixelRect.minY, CGFloat(index * 4096), "tile \(index) pixel top at scale \(scale)")
                    close(slice.pointRect.minY, coveredPoints, "tile \(index) point top at scale \(scale)")
                    coveredPoints += slice.pointRect.height
                    expect(slice.pixelRect.maxY <= 9000, "tile \(index) stays inside the buffer")
                }
                close(coveredPoints, 9000 / scale, "tiles cover the full point height at scale \(scale)")
                close(slices.last?.pointRect.maxY ?? -1, 9000 / scale, "last tile reaches the bottom at scale \(scale)")
            }
            let short = YKReaderTileMath.slices(pixelWidth: 800, pixelHeight: 1200, scale: 2, tilePixelHeight: 4096)
            expect(short.count == 1, "a short page is one tile")
            close(short.first?.pointRect.height ?? -1, 600, "short tile height is in points")
        }

        // MARK: Transition destination comes from the anchor, not the current index

        do {
            let chapters = [c1, c2, c3]
            let next = YKReaderTransition.next(chapterID: c3.id, gap: 0, destinationExists: true)
            expect(YKReaderFeed.destinationChapter(for: next, in: chapters)?.id == c3.id,
                   "next transition resolves to its anchor chapter")
            let previous = YKReaderTransition.previous(chapterID: c1.id, gap: 0, destinationExists: true)
            expect(YKReaderFeed.destinationChapter(for: previous, in: chapters)?.id == c1.id,
                   "previous transition resolves to its anchor chapter")
            let missing = YKReaderTransition.next(chapterID: c3.id, gap: 0, destinationExists: false)
            expect(YKReaderFeed.destinationChapter(for: missing, in: chapters) == nil,
                   "a transition with no destination resolves to nil")
        }

        // MARK: Source/date reading order never runs descending by accident

        do {
            var settings = YKReaderSettings()
            settings.chapterSort = 0
            // A source returning oldest first stays oldest first.
            expect(YKReaderChapterOrder.readingOrder([c1, c2, c4], settings: settings).map(\.name)
                   == ["one", "two", "four"], "ascending source order is kept, not reversed")
            // Newest-first source still reverses.
            expect(YKReaderChapterOrder.readingOrder([c4, c2, c1], settings: settings).map(\.name)
                   == ["one", "two", "four"], "descending source order is reversed")
            // Upload-date sort with no dates falls back to ascending number.
            settings.chapterSort = 2
            expect(YKReaderChapterOrder.readingOrder([c4, c2, c1], settings: settings).map(\.name)
                   == ["one", "two", "four"], "dateless chapters read in ascending number order")
        }

        // MARK: A tied sort key must not keep a newest-first source order

        // Regression: readingOrder only normalized direction in the SOURCE branch. A source with no
        // usable chapter numbers (all -1, passed straight through by the engine) or with equal
        // numbers ties on every key, so sort 1/2/3 kept the source offset and the reader's "next"
        // (index + 1) loaded the OLDER chapter.
        do {
            func flat(_ index: Int, _ name: String, number: Double = -1) -> YKChapter {
                YKChapter(sourceID: "src#0", mangaURL: "/m", url: "/m/\(index)", name: name,
                          number: number, uploadedAt: nil, scanlator: nil)
            }
            // Index 0 is the oldest chapter, index 2 the newest.
            let newestFirst = [flat(2, "ch10"), flat(1, "ch9"), flat(0, "ch8")]
            let oldestFirst = [flat(0, "ch8"), flat(1, "ch9"), flat(2, "ch10")]
            let oldestFirstURLs = ["/m/0", "/m/1", "/m/2"]

            // 1. All numbers unrecognized.
            var byNumber = YKReaderSettings()
            byNumber.chapterSort = 1
            expect(YKReaderChapterOrder.readingOrder(newestFirst, settings: byNumber).map(\.url)
                   == oldestFirstURLs, "all -1 numbers read oldest first")
            expect(YKReaderChapterOrder.readingOrder(oldestFirst, settings: byNumber).map(\.url)
                   == ["/m/2", "/m/1", "/m/0"],
                   "with no recognized number the newest-first assumption still applies, as in the SOURCE branch")

            // 2. Equal numbers.
            let equalNumbers = [flat(2, "same", number: 0), flat(1, "same", number: 0), flat(0, "same", number: 0)]
            expect(YKReaderChapterOrder.readingOrder(equalNumbers, settings: byNumber).map(\.url)
                   == oldestFirstURLs, "equal numbers read oldest first")

            // 3. Mixed recognized and unrecognized: recognized ascending, unrecognized last. This
            // is a deliberate choice (ascending `compareBy { chapter_number }` would put -1 first);
            // pinned here so it cannot drift silently.
            let mixed = [flat(2, "ten", number: 10), flat(3, "x", number: -1),
                         flat(1, "nine", number: 9), flat(0, "eight", number: 8)]
            expect(YKReaderChapterOrder.readingOrder(mixed, settings: byNumber).map(\.url)
                   == ["/m/0", "/m/1", "/m/2", "/m/3"],
                   "recognized ascending, unrecognized last")

            // 4. Equal names.
            var byName = YKReaderSettings()
            byName.chapterSort = 3
            let sameName = [flat(2, "same"), flat(1, "same"), flat(0, "same")]
            expect(YKReaderChapterOrder.readingOrder(sameName, settings: byName).map(\.url)
                   == oldestFirstURLs, "equal names read oldest first")

            // 5. Upload date: a tied group must follow the source direction, not reverse it
            // unconditionally. The recognized numbers 1 and 2 make the direction detectable.
            var byDate = YKReaderSettings()
            byDate.chapterSort = 2
            func dated(_ index: Int, _ name: String, _ number: Double, _ time: TimeInterval) -> YKChapter {
                YKChapter(sourceID: "src#0", mangaURL: "/m", url: "/m/\(index)", name: name,
                          number: number, uploadedAt: Date(timeIntervalSince1970: time), scanlator: nil)
            }
            let oldestFirstDated = [
                dated(0, "a", 1, 1_000), dated(1, "b", -1, 2_000),
                dated(2, "c", -1, 2_000), dated(3, "d", 2, 3_000),
            ]
            let fourURLs = ["/m/0", "/m/1", "/m/2", "/m/3"]
            expect(YKReaderChapterOrder.readingOrder(oldestFirstDated, settings: byDate).map(\.url)
                   == fourURLs, "equal dates on an oldest-first source are not reversed")
            expect(YKReaderChapterOrder.readingOrder(oldestFirstDated.reversed(), settings: byDate).map(\.url)
                   == fourURLs, "equal dates on a newest-first source are reversed")
            expect(YKReaderChapterOrder.readingOrder(newestFirst, settings: byDate).map(\.url)
                   == oldestFirstURLs, "a dateless newest-first source is reversed")

            // 6. Invariant: whatever the sort and whatever the source direction, the reading order
            // is never descending in recognized chapter number.
            for sort in 0...2 {
                for sourceAscending in [false, true] {
                    for listAscending in [false, true] {
                        var settings = YKReaderSettings()
                        settings.chapterSort = sort
                        settings.chapterSortAscending = listAscending
                        let source = sourceAscending
                            ? [flat(0, "a", number: 8), flat(1, "b", number: 9), flat(2, "c", number: 10)]
                            : [flat(2, "c", number: 10), flat(1, "b", number: 9), flat(0, "a", number: 8)]
                        let numbers = YKReaderChapterOrder
                            .readingOrder(source, settings: settings).map(\.number)
                        expect(numbers == numbers.sorted(),
                               "sort \(sort), source ascending \(sourceAscending), list ascending \(listAscending) never reads descending")
                    }
                }
            }
        }

        // MARK: Boundary composition with unnumbered chapters

        do {
            func unnumbered(_ index: Int) -> YKChapter {
                YKChapter(sourceID: "src#0", mangaURL: "/m", url: "/m/\(index)", name: "ch\(index)",
                          number: -1, uploadedAt: nil, scanlator: nil)
            }
            var settings = YKReaderSettings()
            settings.chapterSort = 1
            // The source lists newest first; index 2 is the newest chapter.
            let newestFirst = [unnumbered(2), unnumbered(1), unnumbered(0)]
            let reading = YKReaderChapterOrder.readingOrder(newestFirst, settings: settings)
            expect(reading.map(\.url) == ["/m/0", "/m/1", "/m/2"], "unnumbered chapters read oldest first")

            let older = reading[0]
            let current = reading[1]
            let newer = reading[2]
            let feed = YKReaderFeed.items(input(reading, current: 1, lists: [
                older.id: ["a0"], current.id: ["b0", "b1"], newer.id: ["c0"],
            ]) { $0.alwaysShowChapterTransition = true })
            let transitions = feed.compactMap(\.transition)
            expect(transitions.contains(.next(chapterID: newer.id, gap: 0, destinationExists: true)),
                   "the next transition anchors the newer chapter")
            expect(transitions.contains(.previous(chapterID: older.id, gap: 0, destinationExists: true)),
                   "the previous transition anchors the older chapter")

            let lastPage = feed.lastIndex { $0.pageID?.chapterID == current.id } ?? -1
            let nextTransition = feed.firstIndex { $0.transition?.isNext == true } ?? -1
            let nextFirstPage = YKReaderFeed.index(
                of: YKReaderPageID(chapterID: newer.id, pageIndex: 0), in: feed) ?? -1
            expect(lastPage < nextTransition,
                   "the current chapter's last page precedes the next transition")
            expect(nextTransition < nextFirstPage,
                   "the next transition precedes the next chapter's first page")
            expect(YKReaderFeed.destinationChapter(for: transitions.first { $0.isNext }!, in: reading)?.id
                   == newer.id, "the next transition resolves to the newer chapter")

            // Right to left: forward is leftward, so the next transition's slot is lower.
            let count = feed.count
            expect(YKReaderPagerSlot.slot(itemIndex: nextTransition, count: count, rightToLeft: true)
                   < YKReaderPagerSlot.slot(itemIndex: lastPage, count: count, rightToLeft: true),
                   "RTL: the next transition sits to the left of the current chapter's last page")

            // Both list boundaries after the fix: no inverted neighbour.
            let firstFeed = YKReaderFeed.items(input(reading, current: 0, lists: [older.id: ["a0"]]))
            expect(firstFeed.compactMap(\.transition).contains(
                .previous(chapterID: older.id, gap: 0, destinationExists: false)),
                   "the first chapter has no previous destination")
            let lastFeed = YKReaderFeed.items(input(reading, current: 2, lists: [newer.id: ["c0"]]))
            expect(lastFeed.compactMap(\.transition).contains(
                .next(chapterID: newer.id, gap: 0, destinationExists: false)),
                   "the last chapter has no next destination")
        }

        print("ReaderBehaviorCheck: \(checks) checks passed")
    }

    /// Writes a real two-frame GIF with a 50 ms delay and an infinite loop.
    private static func makeAnimatedGIF(at url: URL) {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL, "com.compuserve.gif" as CFString, 2, nil
        ) else {
            preconditionFailure("GIF destination")
        }
        let loop: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
        CGImageDestinationSetProperties(destination, loop as CFDictionary)
        let space = CGColorSpaceCreateDeviceRGB()
        let colors: [[CGFloat]] = [[1, 0, 0, 1], [0, 0, 1, 1]]
        for components in colors {
            guard let context = CGContext(
                data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ), let color = CGColor(colorSpace: space, components: components) else {
                preconditionFailure("GIF frame context")
            }
            context.setFillColor(color)
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            guard let image = context.makeImage() else { preconditionFailure("GIF frame image") }
            let frame: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.05]]
            CGImageDestinationAddImage(destination, image, frame as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { preconditionFailure("GIF finalize") }
    }
}
