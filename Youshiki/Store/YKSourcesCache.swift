import Foundation

/// The last source listing, kept so the Browse sources and the Extensions screen paint at once on a
/// cold launch. The engine listing replaces it when it lands; a failure keeps the old one.
enum YKSourcesCache {
    static func load(paths: AppPaths) -> YKSourceListing? {
        try? JSONFile<YKSourceListing>(url: paths.sourceListing, schemaVersion: 1).load()
    }

    static func save(_ listing: YKSourceListing, paths: AppPaths) {
        guard !listing.sources.isEmpty else { return }
        try? JSONFile<YKSourceListing>(url: paths.sourceListing, schemaVersion: 1).save(listing)
    }
}
