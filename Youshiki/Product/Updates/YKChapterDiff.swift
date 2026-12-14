import Foundation

/// One stored chapter with the reader state that must survive a source refresh.
struct YKChapterRecord: Equatable, Sendable {
    var url: String
    var name: String
    var number: Double
    var uploadedAt: Date?
    var scanlator: String?
    var page: Int = 0
    var pageCount: Int = 0
    var isRead: Bool = false
    var isBookmarked: Bool = false
    var lastReadAt: Date?
    var secondsRead: Double = 0
    /// The update entry time, or nil when the chapter was never shown in Updates.
    var fetchedAt: Date?

    var isRecognizedNumber: Bool { number >= 0 }
}

/// A chapter as the source lists it. Reader state is never taken from the source.
struct YKChapterIncoming: Equatable, Sendable {
    var url: String
    var name: String
    var number: Double
    var uploadedAt: Date?
    var scanlator: String?
}

/// Removed chapter state, kept by recognized chapter number so a re-added URL gets its state back.
struct YKChapterTombstones: Equatable, Sendable {
    var readNumbers: Set<Double> = []
    var bookmarkedNumbers: Set<Double> = []
    var fetchDates: [Double: Date] = [:]
}

struct YKChapterDiffResult: Equatable, Sendable {
    var chapters: [YKChapterRecord]
    var addedURLs: [String]
    var removedURLs: [String]
    /// Added chapters that need an update entry. Empty on the first fetch.
    var updateURLs: [String]
    /// Added chapters that are not new releases: re-added, duplicate-read or excluded scanlator.
    var restoredURLs: [String]
    /// New chapters that count as unseen releases.
    var releaseURLs: [String]
    var firstFetch: Bool
    var tombstones: YKChapterTombstones
    var latestUploadedAt: Date?
}

/// Pure chapter sync. The first fetch records the back catalogue but never marks it as new.
/// A re-added chapter number recovers its read flag, bookmark flag and update date.
enum YKChapterDiff {
    static func apply(
        existing: [YKChapterRecord],
        incoming: [YKChapterIncoming],
        now: Date,
        tombstones: YKChapterTombstones = .init(),
        markDuplicateNewAsRead: Bool = false,
        excludedScanlators: Set<String> = [],
        maximumTombstones: Int = 500
    ) -> YKChapterDiffResult {
        let firstFetch = existing.isEmpty
        let oldByURL = Dictionary(existing.map { ($0.url, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        let source = incoming.filter { !$0.url.isEmpty && seen.insert($0.url).inserted }
        let sourceURLs = Set(source.map(\.url))
        let removed = existing.filter { !sourceURLs.contains($0.url) }

        var nextTombstones = tombstones
        for chapter in removed {
            guard chapter.isRecognizedNumber else { continue }
            if chapter.isRead { nextTombstones.readNumbers.insert(chapter.number) }
            if chapter.isBookmarked { nextTombstones.bookmarkedNumbers.insert(chapter.number) }
            nextTombstones.fetchDates[chapter.number] = chapter.fetchedAt ?? now
        }

        let readNumbers = Set(existing.lazy.filter { $0.isRead && $0.isRecognizedNumber }.map(\.number))
        var maxSeenUploadDate: Date?
        var chapters: [YKChapterRecord] = []
        var addedURLs: [String] = []
        var updateURLs: [String] = []
        var restoredURLs: [String] = []
        var releaseURLs: [String] = []

        chapters.reserveCapacity(source.count)
        for item in source {
            if var old = oldByURL[item.url] {
                old.name = item.name
                old.number = item.number
                if let uploaded = item.uploadedAt { old.uploadedAt = uploaded }
                old.scanlator = item.scanlator
                if let date = old.uploadedAt {
                    maxSeenUploadDate = max(maxSeenUploadDate ?? date, date)
                }
                chapters.append(old)
                continue
            }

            let recognized = item.number >= 0
            let restoresRead = recognized && nextTombstones.readNumbers.contains(item.number)
            let restoresBookmark = recognized && nextTombstones.bookmarkedNumbers.contains(item.number)
            let restoredDate = recognized ? nextTombstones.fetchDates[item.number] : nil
            let restoresState = restoresRead || restoresBookmark || restoredDate != nil
            let duplicateRead = !restoresState && markDuplicateNewAsRead && recognized && readNumbers.contains(item.number)

            let uploadDate: Date
            if let uploaded = item.uploadedAt {
                maxSeenUploadDate = max(maxSeenUploadDate ?? uploaded, uploaded)
                uploadDate = uploaded
            } else {
                uploadDate = maxSeenUploadDate ?? now
            }

            let record = YKChapterRecord(
                url: item.url,
                name: item.name,
                number: item.number,
                uploadedAt: uploadDate,
                scanlator: item.scanlator,
                isRead: restoresRead || duplicateRead,
                isBookmarked: restoresBookmark,
                fetchedAt: firstFetch ? nil : (restoredDate ?? now)
            )
            chapters.append(record)
            addedURLs.append(item.url)

            if !firstFetch, !restoresState {
                updateURLs.append(item.url)
            }
            if restoresState {
                restoredURLs.append(item.url)
                if recognized {
                    nextTombstones.readNumbers.remove(item.number)
                    nextTombstones.bookmarkedNumbers.remove(item.number)
                    nextTombstones.fetchDates[item.number] = nil
                }
            } else if !firstFetch, !duplicateRead {
                let scanlator = item.scanlator ?? ""
                if !excludedScanlators.contains(scanlator) {
                    releaseURLs.append(item.url)
                }
            }
        }

        nextTombstones = capped(nextTombstones, maximum: maximumTombstones)
        return YKChapterDiffResult(
            chapters: chapters,
            addedURLs: addedURLs,
            removedURLs: removed.map(\.url),
            updateURLs: updateURLs,
            restoredURLs: restoredURLs,
            releaseURLs: releaseURLs,
            firstFetch: firstFetch,
            tombstones: nextTombstones,
            latestUploadedAt: chapters.compactMap(\.uploadedAt).max()
        )
    }

    /// Keeps the most recently fetched tombstones, so the state cannot grow without bound.
    private static func capped(_ tombstones: YKChapterTombstones, maximum: Int) -> YKChapterTombstones {
        guard maximum > 0 else { return YKChapterTombstones() }
        let numbers = tombstones.readNumbers
            .union(tombstones.bookmarkedNumbers)
            .union(tombstones.fetchDates.keys)
        guard numbers.count > maximum else { return tombstones }
        let kept = numbers.sorted {
            let left = tombstones.fetchDates[$0] ?? .distantPast
            let right = tombstones.fetchDates[$1] ?? .distantPast
            return left == right ? $0 < $1 : left < right
        }.suffix(maximum)
        let keep = Set(kept)
        return YKChapterTombstones(
            readNumbers: tombstones.readNumbers.filter(keep.contains),
            bookmarkedNumbers: tombstones.bookmarkedNumbers.filter(keep.contains),
            fetchDates: tombstones.fetchDates.filter { keep.contains($0.key) }
        )
    }
}
