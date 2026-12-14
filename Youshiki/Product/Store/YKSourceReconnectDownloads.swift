import Foundation

extension YKSourceReconnect {
    /// Reconnects download manifests whose chapter id is a stub. Download paths are
    /// title-based, so only the chapter id and the manifest file name change; the page
    /// files stay where they are. Returns the number of manifests moved.
    ///
    /// The old manifest is removed only after the new one is written. A failed write leaves
    /// the stub manifest in place, and the next launch retries.
    static func reconnectDownloads(paths: AppPaths, sources: [YKSource]) throws -> Int {
        var byStable: [String: YKSource] = [:]
        for source in sources where !source.stableID.isEmpty {
            byStable[source.stableID] = source
        }
        guard !byStable.isEmpty else { return 0 }
        let directory = YKDownloadStorage.manifests(paths)
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return 0
        }
        var moved = 0
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let manifest = try? YKDownloadStorage.decoder().decode(YKDownloadManifest.self, from: data),
                  file.lastPathComponent == YKDownloadStorage.manifestKey(manifest.chapterID) + ".json",
                  let newID = reconnected(manifest.chapterID, byStable)
            else { continue }
            var mutated = manifest
            mutated.chapterID = newID
            try YKDownloadStorage.writeManifest(mutated, paths: paths)
            if file.lastPathComponent != YKDownloadStorage.manifestKey(newID) + ".json" {
                try? FileManager.default.removeItem(at: file)
            }
            moved += 1
        }
        return moved
    }

    private static func reconnected(_ chapterID: String, _ byStable: [String: YKSource]) -> String? {
        guard let separator = chapterID.firstIndex(of: "\u{1F}") else { return nil }
        let sourceID = String(chapterID[..<separator])
        guard sourceID.hasPrefix("stub#"),
              let source = byStable[String(sourceID.dropFirst(5))] else { return nil }
        return source.id + String(chapterID[separator...])
    }
}
