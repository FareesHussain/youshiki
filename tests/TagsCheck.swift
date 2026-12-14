import Foundation

/// Runnable sort-tag check. No test framework.
/// Build with Policy, AppPaths, JSONFile, LibraryStore, YKReadingStore and YKLibraryModel.
///
///   xcrun swiftc -D DEBUG \
///     Youshiki/Policy/YoushikiPolicy.swift Youshiki/Store/AppPaths.swift \
///     Youshiki/Store/JSONFile.swift Youshiki/Store/LibraryStore.swift \
///     Youshiki/Store/YKReadingStore.swift \
///     Youshiki/Product/Tracking/YKTrackerProvider.swift \
///     Youshiki/Product/Tracking/YKTrackingModels.swift \
///     Youshiki/Store/YKLocalization.swift \
///     Youshiki/Product/Library/YKLibraryModel.swift \
///     tests/TagsCheck.swift -o /tmp/tags-check && /tmp/tags-check
@main
struct TagsCheck {
    static func main() throws {
        func expect(_ condition: Bool, _ message: String) {
            precondition(condition, message)
        }

        // 1. An older reading file has no `tags` key and must still decode.
        let old = Data("""
        {"mangas":{},"chapters":{},"progress":{},"history":[],"updates":[],"categories":[],
         "categoryIDs":{},"mangaOptions":{},"notes":{},"fetchedAt":{},"tracks":{}}
        """.utf8)
        let decoded = try JSONDecoder().decode(YKReadingState.self, from: old)
        expect(decoded.tags.isEmpty, "a file without tags decodes to an empty map")

        // 2. Tags survive a write and a read.
        var state = YKReadingState()
        state.tags["m1"] = ["action", "drama"]
        let roundTrip = try JSONDecoder().decode(
            YKReadingState.self, from: JSONEncoder().encode(state))
        expect(roundTrip.tags["m1"] == ["action", "drama"], "tags round-trip")

        // 3. The library filter keeps the entries that carry any selected tag.
        func item(_ id: String, tags: [String]) -> YKLibraryItem {
            YKLibraryItem(id: id, sourceID: "s", mangaURL: "/m/" + id, title: id,
                          tags: tags, addedAt: Date(timeIntervalSince1970: 0))
        }
        let items = [item("a", tags: ["action"]), item("b", tags: ["drama"]), item("c", tags: [])]
        expect(YKLibraryFilterState().apply(to: items).count == 3, "no tag filter keeps every row")
        let filtered = YKLibraryFilterState(tags: ["drama"]).apply(to: items)
        expect(filtered.map(\.id) == ["b"], "one tag keeps one row")
        let both = YKLibraryFilterState(tags: ["action", "drama"]).apply(to: items)
        expect(both.map(\.id) == ["a", "b"], "two tags keep the union")
        expect(YKLibraryFilterState(tags: ["drama"]).hasActiveFilters, "a tag filter is active")
        print("TAGS CHECK PASS")
    }
}
