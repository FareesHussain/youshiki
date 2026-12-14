import Foundation

/// Komikku saved searches for one source: a name and the query it runs.
/// Stored per source as one JSON string inside preferences, so a backup carries it and no new
/// store file appears. Komikku also stores the filter state; this app keeps the query only and
/// restores the source defaults on a chip tap.
struct YKSavedSearch: Codable, Hashable, Identifiable, Sendable {
    var name: String
    var query: String

    var id: String { name }
}

enum YKSavedSearches {
    static func key(_ sourceID: String) -> String { "saved_searches.\(sourceID)" }

    @MainActor
    static func list(sourceID: String, preferences: YKPreferences) -> [YKSavedSearch] {
        let raw = preferences.string(key(sourceID))
        guard let data = raw.data(using: .utf8), !data.isEmpty,
              let list = try? JSONDecoder().decode([YKSavedSearch].self, from: data) else { return [] }
        return list.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Every saved search of every source, for the feed picker. A source with none adds no rows.
    @MainActor
    static func all(preferences: YKPreferences,
                    sources: [YKSource]) -> [(source: YKSource, search: YKSavedSearch)] {
        sources
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            .flatMap { source in
                list(sourceID: source.id, preferences: preferences).map { (source, $0) }
            }
    }

    /// Refuses a blank name and a name this source already has, as Komikku's dialog does.
    @MainActor
    @discardableResult
    static func save(_ search: YKSavedSearch, sourceID: String, preferences: YKPreferences) -> Bool {
        let name = search.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let query = search.query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !query.isEmpty else { return false }
        var items = list(sourceID: sourceID, preferences: preferences)
        guard !items.contains(where: { $0.name == name }) else { return false }
        items.append(YKSavedSearch(name: name, query: query))
        write(items, sourceID: sourceID, preferences: preferences)
        return true
    }

    @MainActor
    static func remove(id: String, sourceID: String, preferences: YKPreferences) {
        var items = list(sourceID: sourceID, preferences: preferences)
        items.removeAll { $0.id == id }
        write(items, sourceID: sourceID, preferences: preferences)
    }

    @MainActor
    private static func write(_ items: [YKSavedSearch], sourceID: String, preferences: YKPreferences) {
        guard let data = try? JSONEncoder().encode(items),
              let text = String(data: data, encoding: .utf8) else { return }
        preferences.set(text, for: key(sourceID))
    }
}
