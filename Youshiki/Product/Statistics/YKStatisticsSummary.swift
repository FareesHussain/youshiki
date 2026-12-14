import Foundation

/// The three tracker numbers Mihon shows in Statistics: tracked titles, mean score and the titles a
/// global library update would include. Pure so a host check can prove the rule without a device.
struct YKStatisticsSummary: Equatable, Sendable {
    var trackedTitles: Int = 0
    var meanScore: Double?
    var titlesInGlobalUpdate: Int = 0

    /// - Parameters:
    ///   - tracks: the stored tracker rows, keyed by any key.
    ///   - library: the library entries.
    ///   - categoryIDs: reading state `categoryIDs`.
    ///   - included / excluded: the library update category setting.
    static func make(
        tracks: [YKTrack],
        library: [LibraryEntry],
        categoryIDs: [String: [String]],
        included: Set<String>,
        excluded: Set<String>
    ) -> YKStatisticsSummary {
        var summary = YKStatisticsSummary()
        let libraryIDs = Set(library.map(\.id))

        // Mihon counts a title once, however many trackers it has.
        summary.trackedTitles = Set(tracks.map(\.mangaID)).intersection(libraryIDs).count

        // A score of 0 is "not set" in Mihon's scale, so it stays out of the mean.
        let scores = tracks.map(\.score).filter { $0 > 0 }
        if !scores.isEmpty {
            summary.meanScore = scores.reduce(0, +) / Double(scores.count)
        }

        summary.titlesInGlobalUpdate = library.reduce(into: 0) { count, entry in
            let categories = Set(categoryIDs[entry.id] ?? [])
            if YKUpdateRules.categoryMatches(
                categoryIDs: categories, included: included, excluded: excluded) {
                count += 1
            }
        }
        return summary
    }
}
