import Foundation

extension YKSourceReconnect {
    /// Runs the reconnect once at launch, after the engine can list the sources.
    /// A missing engine, a failed write or a read error leaves both files untouched; the
    /// next launch retries. The pass is idempotent, so a second launch writes nothing.
    static func launch(context: YKAppContext) async {
        guard let listing = try? await YKEngineAPI.sourceListing(paths: context.paths),
              !listing.sources.isEmpty else { return }
        do {
            let result = try await run(library: context.library, reading: context.reading,
                                       sources: listing.sources)
            let downloads = try reconnectDownloads(paths: context.paths, sources: listing.sources)
            let rebuilt = try await YKDownloadReconcile.rebuild(context: context)
            guard result.moved || downloads > 0 || rebuilt.added > 0 else { return }
            await MainActor.run {
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                if downloads > 0 || rebuilt.added > 0 {
                    NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
                }
            }
        } catch {
            // Both stores keep their previous file. A later launch retries.
        }
    }
}
