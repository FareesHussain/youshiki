import Foundation

/// Fixed locations. User data lives in Application Support; caches are excluded from backup.
struct AppPaths: Sendable {
    let root: URL
    let caches: URL

    static func standard() throws -> AppPaths {
        let support = try FileManager.default.url(for: .applicationSupportDirectory,
                                                  in: .userDomainMask,
                                                  appropriateFor: nil,
                                                  create: true)
        let caches = try FileManager.default.url(for: .cachesDirectory,
                                                 in: .userDomainMask,
                                                 appropriateFor: nil,
                                                 create: true)
        let paths = AppPaths(root: support.appendingPathComponent("Youshiki", isDirectory: true),
                             caches: caches.appendingPathComponent("Youshiki", isDirectory: true))
        for directory in [paths.root, paths.caches, paths.extensions, paths.covers, paths.pages] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        return paths
    }

    var library: URL { file("library.json") }
    var history: URL { file("history.json") }
    var extensionsIndex: URL { file("extensions.json") }
    /// The last successful source listing, so Browse and Extensions paint before the engine runs.
    var sourceListing: URL { file("sources.json") }
    var downloads: URL { file("downloads.json") }
    var settings: URL { file("settings.json") }
    var extensions: URL { directory("Extensions") }
    var covers: URL { caches.appendingPathComponent("Covers", isDirectory: true) }
    var pages: URL { caches.appendingPathComponent("Pages", isDirectory: true) }

    private func file(_ name: String) -> URL { root.appendingPathComponent(name) }
    private func directory(_ name: String) -> URL { root.appendingPathComponent(name, isDirectory: true) }
}
