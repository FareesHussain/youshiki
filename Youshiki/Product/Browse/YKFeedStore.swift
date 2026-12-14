import Foundation

/// Komikku `FeedSavedSearch`: one of a source's saved searches, pinned to the Feed page. The feed
/// keeps its own order. The query stays with the source's saved searches, so a rename there changes
/// the feed, and a delete leaves one row that says the search is gone.
struct YKFeedEntry: Codable, Hashable, Identifiable, Sendable {
    var sourceID: String
    var name: String

    var id: String { "\(sourceID)\u{1F}\(name)" }
}

/// The pure list rules. `YKFeedStore` writes them and the self-check reads them.
enum YKFeedOrder {
    /// The new list after the entry goes in, or nil when the feed already holds it.
    static func adding(_ entry: YKFeedEntry, to items: [YKFeedEntry]) -> [YKFeedEntry]? {
        items.contains(entry) ? nil : items + [entry]
    }

    /// The new list after `id` moves to `to`, clamped. Nil when the move changes nothing.
    static func moving(_ items: [YKFeedEntry], id: String, to: Int) -> [YKFeedEntry]? {
        guard let from = items.firstIndex(where: { $0.id == id }) else { return nil }
        let target = min(max(to, 0), items.count - 1)
        guard from != target else { return nil }
        var next = items
        let entry = next.remove(at: from)
        next.insert(entry, at: target)
        return next
    }

    static func removing(_ id: String, from items: [YKFeedEntry]) -> [YKFeedEntry]? {
        guard items.contains(where: { $0.id == id }) else { return nil }
        return items.filter { $0.id != id }
    }
}

enum YKFeedStore {
    /// One JSON string inside preferences, like `YKSavedSearches`, so a backup carries it and no new
    /// store file appears.
    static let key = "feed_searches"
    /// Komikku's Feed source list, in the order the page shows.
    static let sourcesKey = "feed_sources"

    @MainActor
    static func list(preferences: YKPreferences) -> [YKFeedEntry] {
        guard let data = preferences.string(key).data(using: .utf8), !data.isEmpty,
              let items = try? JSONDecoder().decode([YKFeedEntry].self, from: data) else { return [] }
        return items
    }

    /// The Feed holds sources, as Komikku's does. The first run after the change turns the old
    /// saved-search rows into their sources, so the page keeps the user's intent.
    @MainActor
    static func sourceIDs(preferences: YKPreferences) -> [String] {
        if let data = preferences.string(sourcesKey).data(using: .utf8), !data.isEmpty,
           let ids = try? JSONDecoder().decode([String].self, from: data) {
            return ids
        }
        let migrated = list(preferences: preferences).map(\.sourceID)
            .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        if !migrated.isEmpty { setSources(migrated, preferences: preferences) }
        return migrated
    }

    @MainActor
    static func setSources(_ ids: [String], preferences: YKPreferences) {
        let unique = ids.reduce(into: [String]()) {
            if !$1.isEmpty, !$0.contains($1) { $0.append($1) }
        }
        guard let data = try? JSONEncoder().encode(unique),
              let text = String(data: data, encoding: .utf8) else { return }
        preferences.set(text, for: sourcesKey)
    }

    @MainActor
    static func moveSource(_ id: String, to: Int, preferences: YKPreferences) {
        var ids = sourceIDs(preferences: preferences)
        guard let from = ids.firstIndex(of: id) else { return }
        ids.remove(at: from)
        ids.insert(id, at: min(max(to, 0), ids.count))
        setSources(ids, preferences: preferences)
    }

    @MainActor
    static func removeSource(_ id: String, preferences: YKPreferences) {
        setSources(sourceIDs(preferences: preferences).filter { $0 != id }, preferences: preferences)
    }
}
