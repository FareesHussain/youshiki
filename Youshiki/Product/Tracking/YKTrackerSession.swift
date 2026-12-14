import Foundation

/// A provider token. It is a Keychain value, never a UserDefaults value and never a backup field.
struct YKTrackerToken: Codable, Hashable, Sendable {
    var accessToken: String
    var refreshToken: String?
    var expiresAt: Date?
    /// Comick returns the granted scopes with the token.
    var scope: String?

    func needsRefresh(kind: YKTrackerID, now: Date = Date()) -> Bool {
        guard let expiresAt else { return false }
        return expiresAt.timeIntervalSince(now) <= Self.skew(kind)
    }

    /// The minute/hour margin Mihon uses before it refreshes a token.
    private static func skew(_ kind: YKTrackerID) -> TimeInterval {
        switch kind {
        case .myAnimeList, .aniList, .mangaBaka, .comick: 60
        case .kitsu, .shikimori, .bangumi: 3_600
        case .hikka: 300
        case .mangaUpdates, .komga, .kavita, .suwayomi: 0
        }
    }
}

/// Owner-registered OAuth client values. Public client ids are not secrets, but the pair lives in
/// the Keychain with the provider account so a backup can never carry it.
struct YKTrackerClientConfig: Codable, Hashable, Sendable {
    var clientID: String
    var clientSecret: String?

    /// The Kavita server URL (id) and API key (secret).
    var serverURL: String? { clientID.isEmpty ? nil : clientID }
    var apiKey: String? { clientSecret?.isEmpty == false ? clientSecret : nil }
}

enum YKTrackerCredentialAccount {
    /// One stable Keychain account per provider session, removed only on that provider's logout.
    static func account(_ kind: YKTrackerID) -> String { "tracker.\(kind.rawValue)" }
}

/// Everything one provider session keeps. Security owns the Keychain; Tracking owns this payload.
struct YKTrackerCredentialBlob: Codable, Sendable {
    var token: YKTrackerToken?
    var username: String = ""
    var displayName: String = ""
    var client: YKTrackerClientConfig?
    var server: YKTrackerClientConfig?
    var isExpired: Bool = false
}

/// Per-provider credential state. One actor serializes reads and the single refresh of an expired token.
actor YKTrackerSession {
    let kind: YKTrackerID
    private let store: YKCredentialStore
    private var cached: YKTrackerCredentialBlob?
    private var didLoad = false

    init(kind: YKTrackerID, store: YKCredentialStore = .shared) {
        self.kind = kind
        self.store = store
    }

    func blob() async throws -> YKTrackerCredentialBlob {
        if didLoad, let cached { return cached }
        do {
            let data = try await store.read(account: YKTrackerCredentialAccount.account(kind))
            let value = try data.flatMap { try JSONDecoder().decode(YKTrackerCredentialBlob.self, from: $0) }
                ?? YKTrackerCredentialBlob()
            cached = value
            didLoad = true
            return value
        } catch let error as YKTrackingError {
            throw error
        } catch {
            throw YKTrackingError.storage(error.localizedDescription)
        }
    }

    func isConnected() async -> Bool {
        guard let blob = try? await blob() else { return false }
        return blob.token != nil && !blob.isExpired
    }

    func storedToken() async throws -> YKTrackerToken? {
        try await blob().token
    }

    /// A token that is valid now. It refreshes once and throws an honest error when that fails.
    func validToken() async throws -> YKTrackerToken {
        var value = try await blob()
        guard let token = value.token else { throw YKTrackingError.notLoggedIn(kind) }
        if value.isExpired { throw YKTrackingError.loginExpired(kind) }
        guard token.needsRefresh(kind: kind) else { return token }
        let refreshed: YKTrackerToken?
        do {
            refreshed = try await YKTrackingAuth.refresh(
                kind: kind, token: token, config: value.client)
        } catch {
            value.isExpired = true
            try? await save(value)
            throw YKTrackingError.loginExpired(kind)
        }
        guard let refreshed else {
            value.isExpired = true
            try await save(value)
            throw YKTrackingError.loginExpired(kind)
        }
        value.token = refreshed
        value.isExpired = false
        try await save(value)
        return refreshed
    }

    func setToken(_ token: YKTrackerToken?) async throws {
        var value = try await blob()
        value.token = token
        value.isExpired = false
        try await save(value)
    }

    func markExpired() async throws {
        var value = try await blob()
        value.isExpired = true
        try await save(value)
    }

    func clear() async throws {
        do {
            try await store.remove(account: YKTrackerCredentialAccount.account(kind))
            cached = YKTrackerCredentialBlob()
            didLoad = true
        } catch {
            throw YKTrackingError.storage(error.localizedDescription)
        }
    }

    func username() async -> String {
        ((try? await blob())?.username) ?? ""
    }

    func setUsername(_ name: String) async throws {
        var value = try await blob()
        value.username = name
        try await save(value)
    }

    func displayName() async -> String {
        ((try? await blob())?.displayName) ?? ""
    }

    func setDisplayName(_ name: String) async throws {
        var value = try await blob()
        value.displayName = name
        try await save(value)
    }

    func clientConfig() async -> YKTrackerClientConfig? {
        (try? await blob())?.client
    }

    func setClientConfig(_ config: YKTrackerClientConfig?) async throws {
        var value = try await blob()
        value.client = config
        try await save(value)
    }

    func enhancedServer() async -> YKTrackerClientConfig? {
        (try? await blob())?.server
    }

    func setEnhancedServer(_ config: YKTrackerClientConfig?) async throws {
        var value = try await blob()
        value.server = config
        try await save(value)
    }

    private func save(_ value: YKTrackerCredentialBlob) async throws {
        do {
            let data = try JSONEncoder().encode(value)
            try await store.save(data, account: YKTrackerCredentialAccount.account(kind))
            cached = value
            didLoad = true
        } catch {
            throw YKTrackingError.storage(error.localizedDescription)
        }
    }
}
