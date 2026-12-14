import Foundation

/// Runnable chapter-sync check, no framework:
/// xcrun swiftc Youshiki/Product/Updates/YKChapterDiff.swift tests/LibraryUpdateCheck.swift -o /tmp/library-update-check && /tmp/library-update-check
@main
struct LibraryUpdateCheck {
    static func main() {
        func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
            precondition(condition(), message)
        }
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        func incoming(
            _ number: Int, url: String? = nil, scanlator: String? = nil, upload: Date? = nil
        ) -> YKChapterIncoming {
            YKChapterIncoming(
                url: url ?? "/chapter/\(number)", name: "Chapter \(number)", number: Double(number),
                uploadedAt: upload ?? base.addingTimeInterval(Double(number) * 86_400), scanlator: scanlator)
        }

        // A first fetch records the back catalogue and creates no update entries.
        let first = YKChapterDiff.apply(
            existing: [], incoming: [incoming(1), incoming(2), incoming(3)], now: base)
        expect(first.firstFetch, "first fetch flag")
        expect(first.chapters.count == 3, "first fetch stores every chapter")
        expect(first.updateURLs.isEmpty, "first fetch never marks the list as new")
        expect(first.releaseURLs.isEmpty, "first fetch has no new release")
        expect(first.chapters.allSatisfy { $0.fetchedAt == nil }, "first fetch has no update time")

        var stored = first.chapters
        stored[2].isRead = true
        stored[2].isBookmarked = true
        stored[2].page = 7
        stored[2].pageCount = 20
        stored[2].secondsRead = 42
        stored[2].fetchedAt = base

        // A later fetch adds one real release and preserves every reader field.
        let secondDate = base.addingTimeInterval(10_000)
        let second = YKChapterDiff.apply(
            existing: stored, incoming: [incoming(1), incoming(2), incoming(3), incoming(4)], now: secondDate)
        expect(!second.firstFetch, "later fetch is not first")
        expect(second.addedURLs == ["/chapter/4"], "one added chapter")
        expect(second.updateURLs == ["/chapter/4"], "one update entry")
        expect(second.releaseURLs == ["/chapter/4"], "one unseen release")
        let kept = second.chapters.first { $0.url == "/chapter/3" }
        expect(kept?.isRead == true && kept?.isBookmarked == true, "read and bookmark survive a sync")
        expect(kept?.page == 7 && kept?.secondsRead == 42, "page and duration survive a sync")

        // The source removes a read, bookmarked chapter. Its state is kept by number.
        let removedDate = base.addingTimeInterval(20_000)
        let removed = YKChapterDiff.apply(
            existing: second.chapters, incoming: [incoming(1), incoming(2), incoming(4)], now: removedDate)
        expect(removed.removedURLs == ["/chapter/3"], "removed chapter URL")
        expect(removed.tombstones.readNumbers.contains(3), "removed read number")
        expect(removed.tombstones.bookmarkedNumbers.contains(3), "removed bookmark number")
        expect(removed.tombstones.fetchDates[3] != nil, "removed fetch date")

        // The same number comes back under a new URL: state and update time return, and it is not new.
        let readdedDate = base.addingTimeInterval(30_000)
        let readded = YKChapterDiff.apply(
            existing: removed.chapters,
            incoming: [incoming(1), incoming(2), incoming(4), incoming(3, url: "/chapter/3-new")],
            now: readdedDate, tombstones: removed.tombstones)
        let recovered = readded.chapters.first { $0.url == "/chapter/3-new" }
        expect(recovered?.isRead == true, "re-added chapter restores read")
        expect(recovered?.isBookmarked == true, "re-added chapter restores bookmark")
        expect(recovered?.fetchedAt == base, "re-added chapter restores its stored update date, not now")
        expect(readded.restoredURLs == ["/chapter/3-new"], "re-added chapter is restored")
        expect(readded.releaseURLs.isEmpty, "re-added chapter is not a new release")
        expect(readded.tombstones.readNumbers.isEmpty, "restored tombstone is cleared")

        // A repeated URL in a source response is stored once.
        let duplicate = YKChapterDiff.apply(
            existing: [], incoming: [incoming(1), incoming(1), incoming(2)], now: base)
        expect(duplicate.chapters.count == 2, "duplicate URL is stored once")

        // The duplicate-read rule marks a new chapter read but never counts it as unseen.
        let duplicateRead = YKChapterDiff.apply(
            existing: [YKChapterRecord(url: "/a", name: "A", number: 9, uploadedAt: base, scanlator: nil, isRead: true)],
            incoming: [incoming(9, url: "/b")], now: secondDate, markDuplicateNewAsRead: true)
        expect(duplicateRead.chapters.first?.isRead == true, "duplicate number is read")
        expect(duplicateRead.releaseURLs.isEmpty, "duplicate read is not unseen")

        // An excluded scanlator chapter is stored and shown in updates, but is not an unseen release.
        let excluded = YKChapterDiff.apply(
            existing: first.chapters, incoming: [incoming(1), incoming(2), incoming(3), incoming(5, scanlator: "X")],
            now: secondDate, excludedScanlators: ["X"])
        expect(excluded.chapters.count == 4, "excluded scanlator is stored")
        expect(excluded.releaseURLs.isEmpty, "excluded scanlator is not unseen")
        expect(excluded.updateURLs == ["/chapter/5"], "excluded scanlator still gets an update row")

        print("LibraryUpdateCheck: 24 assertions passed")
    }
}
