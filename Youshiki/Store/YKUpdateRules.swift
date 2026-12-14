import Foundation

// MARK: - Rules shared by the updater, Upcoming and Statistics

enum YKUpdateRules {
    static let systemCategoryID = "0"

    nonisolated static func categoryMatches(
        categoryIDs: Set<String>,
        included: Set<String>,
        excluded: Set<String>
    ) -> Bool {
        let categories = categoryIDs.isEmpty ? [systemCategoryID] : Array(categoryIDs)
        if !excluded.isDisjoint(with: categories) { return false }
        if included.isEmpty { return true }
        return !included.isDisjoint(with: categories)
    }

    /// The four Mihon smart-update restrictions, with the exact Mihon source constants.
    nonisolated static func passesSmartRestrictions(
        manga: YKManga,
        unreadCount: Int,
        totalChapters: Int,
        hasStarted: Bool,
        nextUpdate: Date?,
        restrictions: Set<String>,
        now: Date
    ) -> Bool {
        let today = Calendar.current.startOfDay(for: now)
        let upper = Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
        if restrictions.contains("manga_fully_read"), unreadCount != 0 { return false }
        if restrictions.contains("manga_ongoing"), manga.status == 2 { return false }
        if restrictions.contains("manga_started"), totalChapters > 0, !hasStarted { return false }
        if restrictions.contains("manga_outside_release_period"),
           let nextUpdate, nextUpdate > upper { return false }
        return true
    }
}
