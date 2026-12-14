import Foundation

/// Runnable check for the tab bar order and the Feed tab order. No framework, no UI.
///
///   xcrun swiftc -D DEBUG \
///     Youshiki/Product/Settings/YKSettingsModel.swift \
///     Youshiki/Product/Browse/YKFeedStore.swift \
///     tests/TabOrderCheck.swift -o /tmp/tab-order-check && /tmp/tab-order-check

/// The feed store only reads and writes one string; the host check needs no MMKV.
final class YKPreferences {
    private var values: [String: String] = [:]
    func string(_ key: String) -> String { values[key] ?? "" }
    func set(_ value: String, for key: String) { values[key] = value }
}

@main
@MainActor
struct TabOrderCheck {
    static func main() {
        var failures = 0
        func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
            if condition() { return }
            failures += 1
            print("FAIL: \(message)")
        }

        let all = ["library", "updates", "history", "browse", "more"]
        let required: Set<String> = ["library", "more"]

        // Empty storage shows every tab, as a fresh install does.
        expect(YKTabConfig.visibleIDs(stored: [], allIDs: all, required: required) == Set(all),
               "empty storage keeps every tab")
        expect(YKTabConfig.visibleOrder(stored: [], allIDs: all, required: required) == all,
               "empty storage keeps the canonical order")

        // A stored list keeps its own order and drops nothing that is visible.
        let stored = ["browse", "history", "library", "more"]
        expect(YKTabConfig.visibleOrder(stored: stored, allIDs: all, required: required) == stored,
               "the saved order is used as written")

        // A hidden tab leaves the bar, and a required tab cannot be hidden.
        let hidden = ["library", "more", "browse"]
        let visible = YKTabConfig.visibleIDs(stored: hidden, allIDs: all, required: required)
        expect(!visible.contains("updates"), "a hidden tab stays out")
        expect(visible.contains("library") && visible.contains("more"), "required tabs stay in")
        expect(YKTabConfig.visibleOrder(stored: hidden, allIDs: all, required: required) == hidden,
               "the bar follows the saved order")

        // An unknown id is ignored, and a stale id never removes a real tab.
        let unknown = ["library", "nope", "more"]
        expect(YKTabConfig.visibleOrder(stored: unknown, allIDs: all, required: required) == ["library", "more"],
               "an unknown id is ignored")
        expect(YKTabConfig.visibleIDs(stored: ["nope"], allIDs: all, required: required) == Set(all),
               "a stored list with no known id falls back to every tab")

        // A duplicate in storage appears once.
        let duplicate = ["browse", "browse", "library", "more"]
        expect(YKTabConfig.visibleOrder(stored: duplicate, allIDs: all, required: required) == ["browse", "library", "more"],
               "a duplicate tab appears once")

        // Customize tabs: shown tabs first, then the hidden ones, all five exactly once.
        let rows = YKTabConfig.rowOrder(stored: hidden, allIDs: all, required: required)
        expect(rows.count == all.count, "the row list holds every tab")
        expect(Set(rows) == Set(all), "the row list holds each tab once")
        expect(Array(rows.prefix(hidden.count)) == hidden, "shown tabs come first")
        expect(rows.suffix(2) == ["updates", "history"], "hidden tabs follow in canonical order")

        // Feed order: add, move, remove.
        let a = YKFeedEntry(sourceID: "1", name: "A")
        let b = YKFeedEntry(sourceID: "2", name: "B")
        let c = YKFeedEntry(sourceID: "3", name: "C")
        expect(YKFeedOrder.adding(a, to: []) == [a], "an entry adds to an empty feed")
        expect(YKFeedOrder.adding(a, to: [a]) == nil, "a duplicate entry is refused")
        expect(YKFeedOrder.moving([a, b, c], id: b.id, to: 2) == [a, c, b], "a feed entry moves down")
        expect(YKFeedOrder.moving([a, b, c], id: c.id, to: 0) == [c, a, b], "a feed entry moves to the front")
        expect(YKFeedOrder.moving([a, b, c], id: b.id, to: 9) == [a, c, b], "a far target clamps to the end")
        expect(YKFeedOrder.moving([a, b, c], id: b.id, to: 1) == nil, "a move to the same slot is a no-op")
        expect(YKFeedOrder.moving([a, b, c], id: "gone", to: 0) == nil, "an unknown id does not move")
        expect(YKFeedOrder.removing(b.id, from: [a, b, c]) == [a, c], "remove drops one entry")
        expect(YKFeedOrder.removing("gone", from: [a, b, c]) == nil, "remove of an unknown id is a no-op")

        // The store round-trips the source list through one preference string.
        let preferences = YKPreferences()
        preferences.set("", for: YKFeedStore.key)
        preferences.set("", for: YKFeedStore.sourcesKey)
        expect(YKFeedStore.sourceIDs(preferences: preferences).isEmpty, "an empty feed reads back empty")
        YKFeedStore.setSources(["1", "2", "3"], preferences: preferences)
        expect(YKFeedStore.sourceIDs(preferences: preferences) == ["1", "2", "3"],
               "the sources survive the round trip")
        YKFeedStore.moveSource("2", to: 0, preferences: preferences)
        expect(YKFeedStore.sourceIDs(preferences: preferences) == ["2", "1", "3"],
               "a source moves to the front")
        YKFeedStore.removeSource("1", preferences: preferences)
        expect(YKFeedStore.sourceIDs(preferences: preferences) == ["2", "3"], "remove drops one source")

        // A saved-search row from before the change becomes its source on the first read.
        preferences.set("", for: YKFeedStore.sourcesKey)
        if let data = try? JSONEncoder().encode([YKFeedEntry(sourceID: "9", name: "Saved search")]),
           let text = String(data: data, encoding: .utf8) {
            preferences.set(text, for: YKFeedStore.key)
            expect(YKFeedStore.sourceIDs(preferences: preferences) == ["9"],
                   "a saved-search row migrates to its source")
        }

        if failures == 0 {
            print("Tab order check passed")
        } else {
            print("\(failures) failure(s)")
            exit(1)
        }
    }
}
