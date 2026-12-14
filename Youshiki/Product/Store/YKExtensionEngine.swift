import Foundation

struct ExtensionRemoval: Sendable, Hashable {
    var packageName: String
    var registryUpdated: Bool
    var filesRemoved: Bool
    /// Set when the registry no longer names the package but the files could not all be deleted.
    var partialError: String?
}

struct SourceRefreshResult: Sendable, Hashable {
    var warning: String?
    var failures: [YKSourceFailure]
    var sources: [YKSource]
}

struct CookieClearResult: Sendable, Hashable {
    var cleared: Int
    var failures: [String]

    @MainActor
    var summary: String {
        var text = YKExtensionStrings.clearedCookies(cleared)
        if !failures.isEmpty {
            text += " " + YKText("Some sources failed:") + " " + failures.joined(separator: " ")
        }
        return text
    }
}

/// The extension calls on the Java engine. Every call runs off-main through the serial engine queue.
enum YKExtensionEngine {
    static func installed(paths: AppPaths) async throws -> [InstalledExtension] {
        let payload = try await EngineClient.call("listExtensions", [paths.root.path])
        return try ExtensionPayload.installedList(from: payload)
    }

    /// Removes one package. When the engine updated the registry but left files, the outcome says so.
    static func remove(packageName: String, paths: AppPaths) async throws -> ExtensionRemoval {
        defer { YKEngineAPI.invalidateSourceCache() }
        do {
            let payload = try await EngineClient.call("removeExtension", [paths.root.path, packageName])
            return ExtensionRemoval(
                packageName: payload["package"] as? String ?? packageName,
                registryUpdated: payload["registryUpdated"] as? Bool ?? false,
                filesRemoved: payload["filesRemoved"] as? Bool ?? false,
                partialError: nil
            )
        } catch {
            if let remaining = try? await installed(paths: paths),
               !remaining.contains(where: { $0.packageName == packageName }) {
                return ExtensionRemoval(packageName: packageName, registryUpdated: true, filesRemoved: false,
                                        partialError: error.localizedDescription)
            }
            throw error
        }
    }

    /// Clears cookies for these source ids. An empty list clears the whole jar, as the Settings action asks.
    static func clearCookies(sourceIDs: [String]) async throws -> CookieClearResult {
        let ids = Array(Set(sourceIDs)).sorted()
        let targets = ids.isEmpty ? [""] : ids
        var cleared = 0
        var failures: [String] = []
        for id in targets {
            do {
                let payload = try await EngineClient.call("clearCookies", [id])
                cleared += (payload["cleared"] as? NSNumber)?.intValue ?? 0
            } catch {
                failures.append(ids.isEmpty ? error.localizedDescription : "\(id): \(error.localizedDescription)")
            }
        }
        if cleared == 0, failures.count == targets.count, let first = failures.first {
            throw ExtensionEngineError.cookieFailure(first)
        }
        return CookieClearResult(cleared: cleared, failures: failures)
    }

    /// Asks the engine whether a source has a preference screen. It constructs the source but loads no new code.
    static func sourceConfiguration(sourceID: String) async -> SourceConfiguration {
        do {
            _ = try await EngineClient.call("preferences", [sourceID])
            return .configurable
        } catch {
            let message = error.localizedDescription
            if message.localizedCaseInsensitiveContains("no preferences") {
                return .notConfigurable
            }
            return .failed(message)
        }
    }

    /// Refreshes the cached source metadata and reports per-package load failures.
    /// It returns an error text instead of hiding a failed refresh.
    static func refreshSources(paths: AppPaths) async -> SourceRefreshResult {
        do {
            let listing = try await YKEngineAPI.cachedSourceListing(paths: paths)
            return SourceRefreshResult(warning: nil, failures: listing.failures, sources: listing.sources)
        } catch {
            return SourceRefreshResult(warning: error.localizedDescription, failures: [], sources: [])
        }
    }
}

enum SourceConfiguration: Sendable, Hashable {
    case configurable
    case notConfigurable
    case failed(String)
}

enum ExtensionEngineError: LocalizedError {
    case cookieFailure(String)

    var errorDescription: String? {
        switch self {
        case .cookieFailure(let detail): "Cannot clear cookies. \(detail)"
        }
    }
}
