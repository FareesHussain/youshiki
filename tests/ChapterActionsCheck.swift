import Foundation

/// Runnable check for the chapter actions, filters, gaps, release timing, notes and
/// migration matching. No framework. Run from the repo root:
///
///   xcrun swiftc -D DEBUG \
///     Youshiki/Policy/YoushikiPolicy.swift \
///     Youshiki/Store/AppPaths.swift \
///     Youshiki/Store/JSONFile.swift \
///     Youshiki/Store/LibraryStore.swift \
///     Youshiki/Store/YKReadingStore.swift \
///     Youshiki/Product/Tracking/YKTrackerProvider.swift \
///     Youshiki/Product/Tracking/YKTrackingModels.swift \
///     Youshiki/Product/Detail/YKMangaDetailModel.swift \
///     Youshiki/Product/Detail/YKMigrationModel.swift \
///     tests/ChapterActionsCheck.swift -o /tmp/chapter-actions
///     && /tmp/chapter-actions
@main
struct ChapterActionsCheck {
    static func main() {
        var failures = 0
        func expect(_ condition: Bool, _ message: String) {
            if !condition {
                failures += 1
                print("FAIL: \(message)")
            }
        }

        let manga = YKManga(sourceID: "1#0", url: "manga/one", title: "One Piece",
                            author: "Oda", status: 1, sourceName: "Weeb Central")
        let calendar = Calendar(identifier: .gregorian)
        let day0 = Date(timeIntervalSince1970: 1_700_000_000)
        func day(_ offset: Int) -> Date {
            calendar.date(byAdding: .day, value: offset, to: day0) ?? day0
        }
        func chapter(_ number: Double, url: String? = nil, uploadDay: Int? = nil,
                     scanlator: String? = nil) -> YKChapter {
            YKChapter(sourceID: manga.sourceID, mangaURL: manga.url,
                      url: url ?? "chapter/\(number)", name: "Chapter \(number)",
                      number: number, uploadedAt: uploadDay.map(day), scanlator: scanlator)
        }
        func item(_ chapter: YKChapter, index: Int, read: Bool = false, bookmarked: Bool = false,
                  download: YKChapterDownloadState = .notDownloaded, page: Int = 0) -> YKChapterItem {
            YKChapterItem(chapter: chapter, sourceIndex: index,
                          progress: YKChapterProgress(page: page, isRead: read, isBookmarked: bookmarked),
                          download: download)
        }

        // MARK: Flags and filters
        do {
            let flags = YKChapterFlags(unread: .unreadOnly, downloaded: .downloadedOnly,
                                       bookmarked: .bookmarkedOnly, sort: .number, ascending: true,
                                       display: .number, excludedScanlators: ["Scans B"])
            let options = flags.options()
            let restored = YKChapterFlags(options: options)
            expect(restored == flags, "chapter options round trip")

            let defaults = YKChapterDefaults(unread: .readOnly, sort: .alphabet, ascending: true)
            let fromDefaults = YKChapterFlags(options: [:], defaults: defaults)
            expect(fromDefaults.unread == .readOnly, "absent key uses the read default")
            expect(fromDefaults.sort == .alphabet, "absent sort uses the alphabet default")
            expect(fromDefaults.ascending, "absent direction uses the ascending default")
            let shipped = YKChapterFlags(options: [:])
            expect(shipped.sort == .number, "absent sort is by chapter number")
            expect(!shipped.ascending, "absent direction is descending, so the latest chapter is first")
            expect(shipped == YKChapterFlags(), "no options is the shipped default")

            let read = item(chapter(1), index: 0, read: true)
            let unread = item(chapter(2), index: 1, read: false, bookmarked: true, download: .downloaded)
            let excluded = item(chapter(3, scanlator: "Scans B"), index: 2)
            expect(!YKChapterFlags(unread: .unreadOnly).includes(read), "unread filter drops read")
            expect(YKChapterFlags(unread: .unreadOnly).includes(unread), "unread filter keeps unread")
            expect(!YKChapterFlags(unread: .readOnly).includes(unread), "read filter drops unread")
            expect(YKChapterFlags(downloaded: .downloadedOnly).includes(unread), "downloaded filter keeps")
            expect(!YKChapterFlags(downloaded: .notDownloadedOnly).includes(unread), "not downloaded drops")
            expect(YKChapterFlags(bookmarked: .bookmarkedOnly).includes(unread), "bookmark filter keeps")
            expect(!YKChapterFlags(excludedScanlators: ["Scans B"]).includes(excluded), "scanlator excluded")
            expect(YKChapterFlags().isFilterActive == false, "no filter is inactive")
        }

        // MARK: Sort
        do {
            let bySource = [item(chapter(9), index: 0), item(chapter(2), index: 1), item(chapter(5), index: 2)]
            let sourceDesc = YKChapterQuery.sort(bySource, flags: YKChapterFlags(sort: .source))
            expect(sourceDesc.map(\.sourceIndex) == [0, 1, 2], "source sort keeps source order")
            let sourceAsc = YKChapterQuery.sort(bySource, flags: YKChapterFlags(sort: .source, ascending: true))
            expect(sourceAsc.map(\.sourceIndex) == [2, 1, 0], "source ascending reverses")

            let byNumber = [item(chapter(-1), index: 0), item(chapter(10), index: 1),
                            item(chapter(2), index: 2), item(chapter(2), index: 3)]
            let numberDesc = YKChapterQuery.sort(byNumber, flags: YKChapterFlags(sort: .number))
            expect(numberDesc.map(\.chapter.number) == [10, 2, 2, -1], "number descending")
            expect(numberDesc.map(\.sourceIndex) == [1, 2, 3, 0], "equal numbers keep source order")
            let numberAsc = YKChapterQuery.sort(byNumber, flags: YKChapterFlags(sort: .number, ascending: true))
            expect(numberAsc.map(\.chapter.number) == [-1, 2, 2, 10], "number ascending")

            let dates = [item(chapter(1, url: "a"), index: 0), item(chapter(2, url: "b", uploadDay: 5), index: 1),
                         item(chapter(3, url: "c", uploadDay: 2), index: 2)]
            let dateDesc = YKChapterQuery.sort(dates, flags: YKChapterFlags(sort: .uploadDate))
            expect(dateDesc.map(\.sourceIndex) == [1, 2, 0], "upload date descending, nil last")
            let dateAsc = YKChapterQuery.sort(dates, flags: YKChapterFlags(sort: .uploadDate, ascending: true))
            expect(dateAsc.map(\.sourceIndex) == [0, 2, 1], "upload date ascending, nil first")

            let names = [item(chapter(10), index: 0), item(chapter(2), index: 1)]
            let alpha = YKChapterQuery.sort(names, flags: YKChapterFlags(sort: .alphabet, ascending: true))
            expect(alpha.map(\.sourceIndex) == [0, 1], "alphabet compares digit strings like Mihon")
        }

        // MARK: Gaps and missing count
        do {
            expect(YKChapterGaps.count(higher: 5.7, lower: 3.2) == 1, "gap floors both numbers")
            expect(YKChapterGaps.count(higher: 2, lower: 1) == 0, "adjacent chapters have no gap")
            expect(YKChapterGaps.count(higher: -1, lower: 2) == 0, "unrecognized number gives no gap")
            expect(YKChapterGaps.missing([1, 2, 5]) == 2, "missing count")
            expect(YKChapterGaps.missing([-1, -1, 3]) == 2, "unknown numbers are ignored")
            expect(YKChapterGaps.missing([]) == 0, "no chapters no missing")

            let descending = [item(chapter(5), index: 0), item(chapter(3), index: 1)]
            let rows = YKChapterGaps.rows(descending, ascending: false, hideMissing: false)
            expect(rows.count == 3, "descending list inserts one gap")
            if case .gap(let gap) = rows[1] {
                expect(gap.count == 1, "descending gap count")
            } else {
                expect(false, "descending second row is a gap")
            }

            let ascendingFirst = [item(chapter(3), index: 0), item(chapter(5), index: 1)]
            let leading = YKChapterGaps.rows(ascendingFirst, ascending: true, hideMissing: false)
            expect(leading.count == 4, "ascending list adds a leading gap")
            if case .gap(let gap) = leading[0] {
                expect(gap.count == 2, "leading gap counts from zero")
            } else {
                expect(false, "first ascending row is a gap")
            }
            let hidden = YKChapterGaps.rows(descending, ascending: false, hideMissing: true)
            expect(hidden.count == 2, "hidden gaps add no rows")
        }

        // MARK: Selection
        do {
            let ordered = ["a", "b", "c", "d"]
            var selection = YKChapterSelection()
            selection.toggle("a", at: 0, ordered: ordered, fromLongPress: false)
            selection.toggle("c", at: 2, ordered: ordered, fromLongPress: true)
            expect(selection.ids == ["a", "b", "c"], "long press selects the range")
            selection.invert(ordered)
            expect(selection.ids == ["d"], "invert uses every chapter")
            selection.selectAll(ordered)
            expect(selection.ids.count == 4, "select all uses every chapter")
            selection.clear()
            selection.toggle("b", at: 1, ordered: ordered, fromLongPress: true)
            expect(selection.ids == ["b"], "first long press selects one")

            let processed = [item(chapter(4), index: 0), item(chapter(3), index: 1),
                             item(chapter(2), index: 2), item(chapter(1), index: 3)]
            let previous = YKChapterBulk.previousReadTargets(
                pointerID: processed[1].id, processed: processed, ascending: false)
            expect(previous.map(\.chapter.number) == [1, 2], "mark previous read, descending")
            let previousAscending = YKChapterBulk.previousReadTargets(
                pointerID: processed[1].id, processed: processed.reversed(), ascending: true)
            expect(previousAscending.map(\.chapter.number) == [1, 2], "mark previous read, ascending")
        }

        // MARK: Next unread and bulk download
        do {
            let chapters = (1...10).map { item(chapter(Double($0)), index: $0 - 1) }
            let processed = YKChapterQuery.processed(chapters, flags: YKChapterFlags(sort: .number))
            let next = YKChapterBulk.nextUnread(processed, ascending: false)
            expect(next?.chapter.number == 1, "next unread is the earliest unread")

            let flags = YKChapterFlags(sort: .number)
            let next5 = YKChapterBulk.downloadCandidates(
                .next5, all: chapters, filtered: chapters, flags: flags, skipFiltered: true)
            expect(next5.map(\.chapter.number) == [1, 2, 3, 4, 5], "next 5 downloads the earliest unread")

            var withDownload = chapters
            withDownload[0].download = .downloaded
            let next1 = YKChapterBulk.downloadCandidates(
                .next1, all: withDownload, filtered: withDownload, flags: flags, skipFiltered: true)
            expect(next1.map(\.chapter.number) == [2], "downloaded chapters are skipped")

            var bookmarked = chapters
            bookmarked[6].progress.isBookmarked = true
            let marks = YKChapterBulk.downloadCandidates(
                .bookmarked, all: bookmarked, filtered: bookmarked, flags: flags, skipFiltered: true)
            expect(marks.map(\.chapter.number) == [7], "bookmarked download")

            let filtered = Array(chapters.prefix(3))
            let unreadOnly = YKChapterBulk.downloadCandidates(
                .unread, all: chapters, filtered: filtered, flags: flags, skipFiltered: true)
            expect(unreadOnly.count == 3, "skip_filtered limits the download pool")
            let allPool = YKChapterBulk.downloadCandidates(
                .unread, all: chapters, filtered: filtered, flags: flags, skipFiltered: false)
            expect(allPool.count == 10, "skip_filtered off uses every chapter")
        }

        // MARK: Delete policy
        do {
            let downloaded = [item(chapter(1), index: 0, read: true, download: .downloaded),
                              item(chapter(2), index: 1, bookmarked: true, download: .downloaded),
                              item(chapter(3), index: 2, download: .downloaded)]
            let policy = YKDownloadDeletionPolicy()
            let defaultDeleted = policy.deletable(downloaded, mangaCategoryIDs: [])
            expect(defaultDeleted.map(\.chapter.number) == [1, 3], "bookmarked chapters stay by default")

            var removeAll = YKDownloadDeletionPolicy()
            removeAll.removeBookmarked = true
            expect(removeAll.deletable(downloaded, mangaCategoryIDs: []).count == 3,
                   "bookmarked chapters delete when allowed")

            let excludedCategory = YKDownloadDeletionPolicy(
                removeBookmarked: true, excludedCategoryIDs: ["cat-1"])
            let inCategory = excludedCategory.deletable(downloaded, mangaCategoryIDs: ["cat-1"])
            expect(inCategory.map(\.chapter.number) == [2, 3], "excluded category keeps only unread")
        }

        // MARK: Release timing
        do {
            let chapters = [chapter(1, uploadDay: 0), chapter(2, uploadDay: 7), chapter(3, uploadDay: 14)]
            expect(YKReleaseTiming.estimatedIntervalDays(chapters: chapters, now: day(14), calendar: calendar) == 7,
                   "median upload gap")
            expect(YKReleaseTiming.estimatedIntervalDays(chapters: [chapter(1)], now: day(14),
                                                        calendar: calendar) == 7,
                   "one upload falls back to seven days")
            let next = YKReleaseTiming.nextUpdate(chapters: chapters, options: [:], now: day(14), calendar: calendar)
            expect(next.map { calendar.isDate($0, inSameDayAs: day(21)) } == true,
                   "next update is the last release plus the interval")
            expect(YKReleaseTiming.label(next: next, now: day(14), calendar: calendar) == "7 days",
                   "next update label")
            expect(YKReleaseTiming.label(next: day(20), now: day(20), calendar: calendar) == "Soon",
                   "a release due today is soon")
            expect(YKReleaseTiming.label(next: nil) == "N/A", "no anchor is N/A")
            expect(YKReleaseTiming.label(next: day(21), now: day(20), calendar: calendar) == "1 day",
                   "singular day")

            let custom = [YKReleaseTiming.intervalKey: YKValue.int(3)]
            let customNext = YKReleaseTiming.nextUpdate(chapters: chapters, options: custom,
                                                        now: day(14), calendar: calendar)
            expect(customNext.map { calendar.isDate($0, inSameDayAs: day(17)) } == true,
                   "custom interval wins")
            expect(YKReleaseTiming.nextUpdate(chapters: [], options: [:], now: day(14), calendar: calendar) == nil,
                   "no chapter and no interval has no next update")
            let clamped = YKReleaseTiming.customInterval(options: [YKReleaseTiming.intervalKey: .int(90)])
            expect(clamped == nil, "an out-of-range interval is ignored")
        }

        // MARK: Description images
        do {
            let markdown = "Text ![cover](https://example.test/1.png \"title\") "
                + "and ![second](<https://example.test/2.png>) ![again](https://example.test/1.png)"
            let urls = YKDescriptionMarkdown.imageURLs(in: markdown)
            expect(urls == ["https://example.test/1.png", "https://example.test/2.png"],
                   "description image URLs are ordered and deduplicated")
            expect(YKDescriptionMarkdown.imageURLs(in: "no images here").isEmpty,
                   "plain text has no images")
            expect(YKDescriptionMarkdown.imageURLs(in: "![rel](not-a-url)").isEmpty,
                   "relative image targets are not loaded")
        }

        // MARK: Notes formatting
        do {
            let text = "hello world"
            let selection = (text as NSString).range(of: "world")
            let bold = YKNotesFormatter.apply(.bold, to: text, selection: selection)
            expect(bold.text == "hello **world**", "bold wraps the selection")
            let unbold = YKNotesFormatter.apply(.bold, to: bold.text, selection: bold.selection)
            expect(unbold.text == text, "bold toggles off")

            let caret = YKNotesFormatter.apply(.italic, to: "", selection: NSRange(location: 0, length: 0))
            expect(caret.text == "__", "empty italic inserts the pair")
            expect(caret.selection == NSRange(location: 1, length: 0), "caret sits between the markers")
            let caretOff = YKNotesFormatter.apply(.italic, to: caret.text, selection: caret.selection)
            expect(caretOff.text == "", "italic toggles off at the caret")

            let list = "a\nb"
            let bulleted = YKNotesFormatter.apply(.bulleted, to: list, selection: NSRange(location: 0, length: 3))
            expect(bulleted.text == "- a\n- b", "bulleted list prefixes every line")
            let unbulleted = YKNotesFormatter.apply(.bulleted, to: bulleted.text, selection: bulleted.selection)
            expect(unbulleted.text == list, "bulleted list toggles off")
            let numbered = YKNotesFormatter.apply(.numbered, to: list, selection: NSRange(location: 0, length: 3))
            expect(numbered.text == "1. a\n1. b", "numbered list prefixes every line")
        }

        // MARK: Migration matching
        do {
            expect(YKMigrationFlags.from(rawValue: 59) == [.chapter, .category, .customCover,
                                                           .removeDownload, .notes],
                   "default migration flags are every Mihon flag")
            expect(YKMigrationFlags.from(rawValue: 43) == [.chapter, .category, .customCover, .notes],
                   "remove-download is its own bit")
            expect(YKMigrationFlags.from(rawValue: 0b111111) == [.chapter, .category, .customCover,
                                                                 .removeDownload, .notes],
                   "bit 4 stays unused")

            expect(YKMigrationMatcher.similarity("One Piece", "One Piece") == 1, "identical title")
            expect(YKMigrationMatcher.cleanTitle("One Piece (Official Colored)") == "one piece",
                   "brackets are removed")
            expect(YKMigrationMatcher.deepQueries(for: "One Piece").first == "one piece",
                   "deep search starts with the cleaned title")
            expect(YKMigrationMatcher.searchQueries(title: "One Piece", deepSearch: false, extra: "official")
                == ["One Piece official"], "extra query is appended")
            expect(YKMigrationMatcher.searchQueries(title: "One Piece", deepSearch: true, extra: "")
                .count >= 2, "deep search has more than one query")

            let exact = YKManga(sourceID: "2#0", url: "m2", title: "One Piece")
            let close = YKManga(sourceID: "2#0", url: "m3", title: "One Piece Party")
            let unrelated = YKManga(sourceID: "2#0", url: "m4", title: "Blue Lock")
            let ranked = YKMigrationMatcher.rank([unrelated, close, exact], title: "One Piece",
                                                 queryCount: 1, deepSearch: false)
            expect(ranked.first?.manga.title == "One Piece", "exact title ranks first")
            expect(!ranked.contains { $0.manga.title == "Blue Lock" }, "the 0.4 cutoff drops unrelated titles")
            expect(YKMigrationMatcher.rank([unrelated], title: "One Piece",
                                           queryCount: 1, deepSearch: false).count == 1,
                   "a lone search result is accepted, as in Mihon")

            let currentChapters = [item(chapter(1), index: 0, read: true),
                                   item(chapter(2), index: 1, read: true, bookmarked: true),
                                   item(chapter(3), index: 2, read: true),
                                   item(chapter(5), index: 3, bookmarked: true)]
            let target = [chapter(1), chapter(2), chapter(3), chapter(4), chapter(5), chapter(-1)]
            let migrations = YKMigrationTransfer.chapterMigrations(
                current: currentChapters, target: target, flags: [.chapter])
            let byNumber = Dictionary(uniqueKeysWithValues: migrations.map { ($0.chapter.number, $0) })
            expect(byNumber[-1] == nil, "unrecognized target numbers get no update")
            expect(byNumber[4] == nil, "a chapter with no copied state needs no write")
            expect(byNumber[1]?.isRead == true, "chapter at the highest read number is read")
            expect(byNumber[3]?.isRead == true, "chapters below the highest read are read")
            expect(byNumber[2]?.isBookmarked == true, "bookmark copies by number")
            expect(byNumber[1]?.isBookmarked == false, "an unbookmarked chapter stays unbookmarked")
            expect(migrations.count == 4, "only chapters that change get a transfer")
            let noChapterFlag = YKMigrationTransfer.chapterMigrations(
                current: currentChapters, target: target, flags: [.notes])
            expect(noChapterFlag.isEmpty, "the chapter flag controls the transfer")
            expect(YKMigrationTransfer.highestReadNumber(current: currentChapters) == 3,
                   "highest read number")
            expect(YKMigrationTransfer.latestChapter(target) == 5, "latest target chapter")
            expect(YKMigrationTransfer.isWithoutUpdates(currentLatest: 5, targetLatest: 5),
                   "same latest chapter is not an update")
            expect(!YKMigrationTransfer.isWithoutUpdates(currentLatest: 4, targetLatest: 5),
                   "a newer target has updates")

            let byID = YKChapter(sourceID: manga.sourceID, mangaURL: manga.url, url: "same-url",
                                 name: "Chapter 9", number: 9)
            let targetByID = YKChapter(sourceID: "2#0", mangaURL: "m2", url: "same-url",
                                       name: "Chapter 9", number: 9)
            let identity = YKMigrationTransfer.chapterMigrations(
                current: [item(byID, index: 0, bookmarked: true)], target: [targetByID], flags: [.chapter])
            expect(identity.first?.isBookmarked == true, "a matched number copies the bookmark")

            let sources = [
                YKMigrationSourceOption(source: YKSource(id: "a", stableID: "1", packageName: "p",
                                                         name: "Beta", language: "en", baseURL: "https://a",
                                                         supportsLatest: true), isEnabled: true, isPinned: false),
                YKMigrationSourceOption(source: YKSource(id: "b", stableID: "2", packageName: "p",
                                                         name: "Alpha", language: "en", baseURL: "https://b",
                                                         supportsLatest: true), isEnabled: false, isPinned: true),
            ]
            expect(YKMigrationSources.select(.enabled, from: sources) == ["a"], "select enabled")
            expect(YKMigrationSources.select(.pinned, from: sources) == ["b"], "select pinned")
            expect(YKMigrationSources.select(.all, from: sources) == ["a", "b"], "select all")
            let sorted = YKMigrationSources.sorted(sources, sort: .alphabetical, direction: .ascending,
                                                   favoriteCounts: [:])
            expect(sorted.map(\.id) == ["b", "a"], "source name sort")
            let ordered = YKMigrationSources.ordered(sources, selectedIDs: ["b", "a"])
            expect(ordered.map(\.id) == ["b", "a"], "selected order is kept")
        }

        if failures == 0 {
            print("ChapterActionsCheck: all checks passed")
        } else {
            print("ChapterActionsCheck: \(failures) failure(s)")
            exit(1)
        }
    }
}
