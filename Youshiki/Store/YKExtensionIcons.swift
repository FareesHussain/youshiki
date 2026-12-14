import CryptoKit
import UIKit

/// Extension icons come from the store index. The icon URL is per package, so one catalog serves
/// the extension rows and their sources. The map is cached on disk; the images live in memory.
@MainActor
enum YKExtensionIcons {
    private static let images = NSCache<NSURL, UIImage>()
    private static var catalog: [String: URL]?
    private static var catalogURL: URL?
    private static var imageFolder: URL?

    static func configure(paths: AppPaths) {
        guard catalogURL == nil else { return }
        let url = paths.root.appendingPathComponent("extension-icons.json")
        catalogURL = url
        catalog = load(from: url)
        let folder = paths.root.appendingPathComponent("extension-icons", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        imageFolder = folder
    }

    static func isCatalogEmpty(paths: AppPaths) -> Bool {
        configure(paths: paths)
        return (catalog ?? [:]).isEmpty
    }

    /// Merges store rows into the package -> icon map. A new URL replaces an old one.
    static func remember(_ listings: [StoreExtension], paths: AppPaths) {
        configure(paths: paths)
        var map = catalog ?? [:]
        var changed = false
        for listing in listings {
            guard let icon = listing.iconURL else { continue }
            if map[listing.packageName] != icon {
                map[listing.packageName] = icon
                changed = true
            }
        }
        guard changed else { return }
        catalog = map
        save(map)
    }

    /// Fetches every store index once and fills the catalog. A store that fails is skipped.
    static func refreshFromStores(paths: AppPaths) async {
        guard let records = try? ExtensionStoreRegistry(root: paths.root).loadOrSeed() else { return }
        for record in records {
            guard !Task.isCancelled else { return }
            guard let listings = try? await ExtensionStore.listings(for: record) else { continue }
            remember(listings, paths: paths)
        }
    }

    static func iconURL(forSourceID sourceID: String, paths: AppPaths) -> URL? {
        configure(paths: paths)
        let package = sourceID.split(separator: "#", maxSplits: 1).first.map(String.init) ?? sourceID
        return catalog?[package]
    }

    static func image(for url: URL) async -> UIImage? {
        if let cached = images.object(forKey: url as NSURL) { return cached }
        // The saved copy paints at once, so a low network never holds the source rows.
        if let file = diskFile(for: url), let data = try? Data(contentsOf: file),
           let saved = UIImage(data: data) {
            images.setObject(saved, forKey: url as NSURL)
            return saved
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let image = UIImage(data: data) else { return nil }
        if let file = diskFile(for: url) { try? data.write(to: file, options: .atomic) }
        images.setObject(image, forKey: url as NSURL)
        return image
    }

    private static func diskFile(for url: URL) -> URL? {
        guard let imageFolder else { return nil }
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return imageFolder.appendingPathComponent(name + ".img")
    }

    private static func load(from url: URL) -> [String: URL] {
        guard let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return raw.compactMapValues { URL(string: $0) }
    }

    private static func save(_ map: [String: URL]) {
        guard let catalogURL else { return }
        let raw = map.mapValues { $0.absoluteString }
        guard let data = try? JSONEncoder().encode(raw) else { return }
        try? data.write(to: catalogURL, options: .atomic)
    }
}
