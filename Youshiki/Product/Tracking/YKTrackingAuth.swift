import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

/// One browser authorization request. The service runs it in ASWebAuthenticationSession and passes
/// the callback back to `complete`.
struct YKTrackerAuthRequest: Sendable {
    let kind: YKTrackerID
    let url: URL
    let callbackScheme: String
    let callbackHost: String
    let state: String?
    let pkceVerifier: String?
}

struct YKTrackerLoginResult: Sendable {
    var token: YKTrackerToken
    var displayName: String
    var accountID: String
    /// AniList `mediaListOptions.scoreFormat`.
    var scoreFormat: String?
    /// Kitsu rating system.
    var ratingSystem: String?
    /// MangaBaka rating step preference.
    var mangaBakaStep: YKMangaBakaScoreStep?
}

@MainActor
enum YKTrackingAuth {
    // Public OAuth clients from Mihon v0.21.2. Client ids are not secrets; no secret is bundled.
    static let malClientID = "c46c9e24640a64dad5be5ca7a1a53a0f"
    static let aniListClientID = "16329"
    static let mangaBakaClientID = "zEZYMHXLWsLsafgbvJHXqzGvqQNOdkpo"
    static let comickClientID = "SGrUojDvbgqfhSCQbwfCjUPIccYMJdBH"

    /// Owner registration pages. Four providers need a client the owner creates.
    static func registrationURL(_ kind: YKTrackerID) -> String? {
        switch kind {
        case .shikimori: "https://shikimori.io/oauth/applications"
        case .bangumi: "https://bgm.tv/dev/app"
        case .hikka: "https://hikka.io/settings/applications"
        case .kitsu: "https://kitsu.app/settings/applications"
        default: nil
        }
    }

    static func requiresRegisteredClient(_ kind: YKTrackerID) -> Bool {
        switch kind {
        case .shikimori, .bangumi, .hikka, .kitsu: true
        default: false
        }
    }

    /// The redirect address the owner must register for a client they create.
    static func redirectURI(_ kind: YKTrackerID) -> String {
        switch kind {
        case .myAnimeList: "mihon://myanimelist-auth"
        case .aniList: "mihon://anilist-auth"
        case .mangaBaka: "mihon://mangabaka-auth"
        case .comick: "app.mihon://comick-auth"
        case .shikimori: "mihon://shikimori-auth"
        case .bangumi: "mihon://bangumi-auth"
        case .hikka: "mihon://hikka-auth"
        case .kitsu, .mangaUpdates, .komga, .kavita, .suwayomi: ""
        }
    }

    static func authorizationRequest(
        kind: YKTrackerID, config: YKTrackerClientConfig?
    ) async throws -> YKTrackerAuthRequest {
        switch kind {
        case .myAnimeList:
            let verifier = pkceVerifier()
            guard let url = YKTrackerHTTP.query(
                "https://myanimelist.net/v1/oauth2/authorize",
                [("client_id", malClientID), ("code_challenge", verifier), ("response_type", "code")])
            else { throw YKTrackingError.invalidResponse(kind, detail: "Cannot build the login URL.") }
            return .init(
                kind: kind, url: url, callbackScheme: "mihon", callbackHost: "myanimelist-auth",
                state: nil, pkceVerifier: verifier)

        case .aniList:
            guard let url = YKTrackerHTTP.query(
                "https://anilist.co/api/v2/oauth/authorize",
                [("client_id", aniListClientID), ("response_type", "token")])
            else { throw YKTrackingError.invalidResponse(kind, detail: "Cannot build the login URL.") }
            return .init(
                kind: kind, url: url, callbackScheme: "mihon", callbackHost: "anilist-auth",
                state: nil, pkceVerifier: nil)

        case .mangaBaka:
            let pkce = try s256PKCE()
            let state = randomState()
            let redirect = "mihon://mangabaka-auth"
            guard let url = YKTrackerHTTP.query(
                "https://mangabaka.org/auth/oauth2/authorize",
                [("client_id", mangaBakaClientID), ("code_challenge", pkce.challenge),
                 ("code_challenge_method", "S256"), ("response_type", "code"),
                 ("scope", "library.read library.write offline_access openid"),
                 ("redirect_uri", redirect), ("state", state)])
            else { throw YKTrackingError.invalidResponse(kind, detail: "Cannot build the login URL.") }
            return .init(
                kind: kind, url: url, callbackScheme: "mihon", callbackHost: "mangabaka-auth",
                state: state, pkceVerifier: pkce.verifier)

        case .comick:
            let pkce = try s256PKCE()
            let state = randomState()
            let redirect = "app.mihon://comick-auth"
            guard let url = YKTrackerHTTP.query(
                "https://comick.dev/api/auth/oauth2/authorize",
                [("response_type", "code"), ("client_id", comickClientID), ("redirect_uri", redirect),
                 ("scope", "library:read library:write offline_access"),
                 ("resource", "https://api.comick.dev/integrations/v1"),
                 ("state", state), ("code_challenge", pkce.challenge),
                 ("code_challenge_method", "S256")])
            else { throw YKTrackingError.invalidResponse(kind, detail: "Cannot build the login URL.") }
            return .init(
                kind: kind, url: url, callbackScheme: "app.mihon", callbackHost: "comick-auth",
                state: state, pkceVerifier: pkce.verifier)

        case .shikimori:
            let config = try requireConfig(kind, config)
            guard let url = YKTrackerHTTP.query(
                "https://shikimori.io/oauth/authorize",
                [("client_id", config.clientID), ("redirect_uri", "mihon://shikimori-auth"),
                 ("response_type", "code")])
            else { throw YKTrackingError.invalidResponse(kind, detail: "Cannot build the login URL.") }
            return .init(
                kind: kind, url: url, callbackScheme: "mihon", callbackHost: "shikimori-auth",
                state: nil, pkceVerifier: nil)

        case .bangumi:
            let config = try requireConfig(kind, config)
            guard let url = YKTrackerHTTP.query(
                "https://bgm.tv/oauth/authorize",
                [("client_id", config.clientID), ("response_type", "code"),
                 ("redirect_uri", "mihon://bangumi-auth")])
            else { throw YKTrackingError.invalidResponse(kind, detail: "Cannot build the login URL.") }
            return .init(
                kind: kind, url: url, callbackScheme: "mihon", callbackHost: "bangumi-auth",
                state: nil, pkceVerifier: nil)

        case .hikka:
            let config = try requireConfig(kind, config)
            guard let url = YKTrackerHTTP.query(
                "https://hikka.io/oauth",
                [("reference", config.clientID), ("scope", "readlist,read:user-details")])
            else { throw YKTrackingError.invalidResponse(kind, detail: "Cannot build the login URL.") }
            return .init(
                kind: kind, url: url, callbackScheme: "mihon", callbackHost: "hikka-auth",
                state: nil, pkceVerifier: nil)

        case .kitsu, .mangaUpdates, .komga, .kavita, .suwayomi:
            throw YKTrackingError.configurationRequired(kind, detail: "This provider does not use a browser login.")
        }
    }

    /// Validates the callback, exchanges the code or token, and reads the real profile.
    static func complete(
        _ request: YKTrackerAuthRequest, callback: URL, config: YKTrackerClientConfig?,
        http: YKTrackerHTTP = .init()
    ) async throws -> YKTrackerLoginResult {
        let kind = request.kind
        guard callback.scheme?.lowercased() == request.callbackScheme.lowercased(),
              callback.host?.lowercased() == request.callbackHost.lowercased()
        else {
            throw YKTrackingError.oauthRejected(kind, detail: "The redirect address is not the registered one.")
        }
        let values = callbackValues(callback)
        if let error = values["error"] {
            let message = values["error_description"] ?? error
            throw YKTrackingError.oauthDenied(kind, message: message)
        }
        if let expected = request.state {
            guard values["state"] == expected else {
                throw YKTrackingError.oauthStateMismatch(kind)
            }
        }

        switch kind {
        case .aniList:
            guard let access = values["access_token"], !access.isEmpty else {
                throw YKTrackingError.oauthRejected(kind, detail: "No access token was returned.")
            }
            let lifetime = TimeInterval(values["expires_in"] ?? "") ?? 365 * 24 * 60 * 60
            let token = YKTrackerToken(
                accessToken: access, refreshToken: nil, expiresAt: Date().addingTimeInterval(lifetime))
            let user = try await aniListUser(token: token, http: http)
            return .init(
                token: token, displayName: user.name, accountID: String(user.id), scoreFormat: user.scoreFormat)

        case .myAnimeList:
            guard let code = values["code"] else {
                throw YKTrackingError.oauthRejected(kind, detail: "No authorization code was returned.")
            }
            let body = YKTrackerHTTP.formBody([
                "client_id": malClientID, "code": code,
                "code_verifier": request.pkceVerifier ?? "", "grant_type": "authorization_code",
            ])
            let token = try await token(
                kind, url: "https://myanimelist.net/v1/oauth2/token", body: body, http: http)
            let name = try await malUser(token: token, http: http)
            return .init(token: token, displayName: name, accountID: name)

        case .mangaBaka:
            guard let code = values["code"] else {
                throw YKTrackingError.oauthRejected(kind, detail: "No authorization code was returned.")
            }
            let body = YKTrackerHTTP.formBody([
                "client_id": mangaBakaClientID, "code": code,
                "code_verifier": request.pkceVerifier ?? "", "code_challenge_method": "S256",
                "grant_type": "authorization_code", "redirect_uri": "mihon://mangabaka-auth",
                "scope": "library.read library.write offline_access openid",
            ])
            let token = try await token(
                kind, url: "https://mangabaka.org/auth/oauth2/token", body: body, http: http)
            let profile = try await mangaBakaProfile(token: token, http: http)
            return .init(
                token: token, displayName: profile.name, accountID: profile.id,
                mangaBakaStep: profile.step)

        case .comick:
            guard let code = values["code"] else {
                throw YKTrackingError.oauthRejected(kind, detail: "No authorization code was returned.")
            }
            let body = YKTrackerHTTP.formBody([
                "grant_type": "authorization_code", "client_id": comickClientID, "code": code,
                "redirect_uri": "app.mihon://comick-auth", "code_verifier": request.pkceVerifier ?? "",
                "resource": "https://api.comick.dev/integrations/v1",
            ])
            let token = try await token(
                kind, url: "https://comick.dev/api/auth/oauth2/token", body: body, http: http)
            guard (token.scope ?? "").contains("library:write") else {
                throw YKTrackingError.oauthRejected(
                    kind, detail: "Permission to add and remove manga from your library is required.")
            }
            guard token.refreshToken != nil else {
                throw YKTrackingError.oauthRejected(
                    kind, detail: "Permission for ongoing synchronisation is required.")
            }
            let user = try await comickUser(token: token, http: http)
            return .init(token: token, displayName: user.name, accountID: user.id)

        case .shikimori:
            let config = try requireConfig(kind, config)
            guard let code = values["code"] else {
                throw YKTrackingError.oauthRejected(kind, detail: "No authorization code was returned.")
            }
            let body = YKTrackerHTTP.formBody([
                "grant_type": "authorization_code", "client_id": config.clientID,
                "client_secret": config.clientSecret ?? "", "code": code,
                "redirect_uri": "mihon://shikimori-auth",
            ])
            let token = try await token(
                kind, url: "https://shikimori.io/oauth/token", body: body, http: http)
            let user = try await shikimoriUser(token: token, http: http)
            return .init(token: token, displayName: user.name, accountID: user.id)

        case .bangumi:
            let config = try requireConfig(kind, config)
            guard let code = values["code"] else {
                throw YKTrackingError.oauthRejected(kind, detail: "No authorization code was returned.")
            }
            let body = YKTrackerHTTP.formBody([
                "grant_type": "authorization_code", "client_id": config.clientID,
                "client_secret": config.clientSecret ?? "", "code": code,
                "redirect_uri": "mihon://bangumi-auth",
            ])
            let token = try await token(
                kind, url: "https://bgm.tv/oauth/access_token", body: body, http: http)
            let user = try await bangumiUser(token: token, http: http)
            return .init(token: token, displayName: user.name, accountID: user.username)

        case .hikka:
            let config = try requireConfig(kind, config)
            guard let reference = values["reference"], !reference.isEmpty else {
                throw YKTrackingError.oauthRejected(kind, detail: "No request reference was returned.")
            }
            let payload = try YKTrackerHTTP.jsonBody([
                "request_reference": reference, "client_secret": config.clientSecret ?? "",
            ])
            let data = try await http.success(
                kind, URL(string: "https://api.hikka.io/auth/token")!, method: "POST",
                headers: ["Content-Type": "application/json", "accept": "application/json"], body: payload)
            let object = YKTrackerHTTP.parseJSONObject(data) ?? [:]
            guard let secret = object["secret"] as? String, !secret.isEmpty else {
                throw YKTrackingError.oauthRejected(kind, detail: "No token was returned.")
            }
            let expiration = (object["expiration"] as? TimeInterval) ?? 0
            let token = YKTrackerToken(
                accessToken: secret, refreshToken: nil,
                expiresAt: expiration > 0 ? Date(timeIntervalSince1970: expiration) : nil)
            let user = try await hikkaUser(token: token, http: http)
            return .init(token: token, displayName: user.name, accountID: user.reference)

        case .kitsu, .mangaUpdates, .komga, .kavita, .suwayomi:
            throw YKTrackingError.configurationRequired(kind, detail: "This provider does not use a browser login.")
        }
    }

    /// Refreshes one token. nil means the provider has no refresh flow.
    static func refresh(
        kind: YKTrackerID, token: YKTrackerToken, config: YKTrackerClientConfig?,
        http: YKTrackerHTTP = .init()
    ) async throws -> YKTrackerToken? {
        switch kind {
        case .myAnimeList:
            guard let refreshToken = token.refreshToken else { return nil }
            let body = YKTrackerHTTP.formBody([
                "client_id": malClientID, "refresh_token": refreshToken, "grant_type": "refresh_token",
            ])
            return try await self.token(
                kind, url: "https://myanimelist.net/v1/oauth2/token", body: body,
                headers: ["Authorization": "Bearer \(token.accessToken)"], http: http)

        case .mangaBaka:
            guard let refreshToken = token.refreshToken else { return nil }
            let body = YKTrackerHTTP.formBody([
                "grant_type": "refresh_token", "client_id": mangaBakaClientID,
                "refresh_token": refreshToken, "redirect_uri": "mihon://mangabaka-auth",
            ])
            return try await self.token(
                kind, url: "https://mangabaka.org/auth/oauth2/token", body: body, http: http)

        case .comick:
            guard let refreshToken = token.refreshToken else { return nil }
            let body = YKTrackerHTTP.formBody([
                "grant_type": "refresh_token", "client_id": comickClientID,
                "refresh_token": refreshToken, "resource": "https://api.comick.dev/integrations/v1",
            ])
            return try await self.token(
                kind, url: "https://comick.dev/api/auth/oauth2/token", body: body,
                headers: ["Accept": "application/json"], http: http)

        case .kitsu:
            let config = try requireConfig(kind, config)
            guard let refreshToken = token.refreshToken else { return nil }
            let body = YKTrackerHTTP.formBody([
                "grant_type": "refresh_token", "refresh_token": refreshToken,
                "client_id": config.clientID, "client_secret": config.clientSecret ?? "",
            ])
            return try await self.token(
                kind, url: "https://kitsu.app/api/oauth/token", body: body, http: http)

        case .shikimori:
            let config = try requireConfig(kind, config)
            guard let refreshToken = token.refreshToken else { return nil }
            let body = YKTrackerHTTP.formBody([
                "grant_type": "refresh_token", "client_id": config.clientID,
                "client_secret": config.clientSecret ?? "", "refresh_token": refreshToken,
            ])
            return try await self.token(
                kind, url: "https://shikimori.io/oauth/token", body: body, http: http)

        case .bangumi:
            let config = try requireConfig(kind, config)
            guard let refreshToken = token.refreshToken else { return nil }
            let body = YKTrackerHTTP.formBody([
                "grant_type": "refresh_token", "client_id": config.clientID,
                "client_secret": config.clientSecret ?? "", "refresh_token": refreshToken,
                "redirect_uri": "mihon://bangumi-auth",
            ])
            return try await self.token(
                kind, url: "https://bgm.tv/oauth/access_token", body: body, http: http)

        case .hikka:
            let headers = ["auth": token.accessToken, "accept": "application/json"]
            _ = try await http.success(
                kind, URL(string: "https://api.hikka.io/user/me")!, headers: headers)
            let data = try await http.success(
                kind, URL(string: "https://api.hikka.io/auth/token/info")!, headers: headers)
            let object = YKTrackerHTTP.parseJSONObject(data) ?? [:]
            let expiration = (object["expiration"] as? TimeInterval) ?? 0
            guard expiration > 0 else { throw YKTrackingError.loginExpired(kind) }
            return YKTrackerToken(
                accessToken: token.accessToken,
                refreshToken: token.refreshToken,
                expiresAt: Date(timeIntervalSince1970: expiration))

        case .aniList, .mangaUpdates, .komga, .kavita, .suwayomi:
            return nil
        }
    }

    // MARK: - Token exchange

    private static func token(
        _ kind: YKTrackerID, url: String, body: Data,
        headers: [String: String] = [:], http: YKTrackerHTTP
    ) async throws -> YKTrackerToken {
        var allHeaders = headers
        allHeaders["Content-Type"] = "application/x-www-form-urlencoded"
        allHeaders["Accept"] = "application/json"
        guard let endpoint = URL(string: url) else {
            throw YKTrackingError.invalidResponse(kind, detail: "The token URL is invalid.")
        }
        let data = try await http.success(kind, endpoint, method: "POST", headers: allHeaders, body: body)
        let object = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        guard let access = object["access_token"] as? String, !access.isEmpty else {
            throw YKTrackingError.oauthRejected(kind, detail: "No access token was returned.")
        }
        let refresh = object["refresh_token"] as? String
        let expiresAt: Date?
        if let expiresAtEpoch = object["expires_at"] as? TimeInterval, expiresAtEpoch > 0 {
            expiresAt = Date(timeIntervalSince1970: expiresAtEpoch)
        } else if let lifetime = object["expires_in"] as? TimeInterval, lifetime > 0 {
            let created = (object["created_at"] as? TimeInterval).map(Date.init(timeIntervalSince1970:)) ?? Date()
            expiresAt = created.addingTimeInterval(lifetime)
        } else {
            expiresAt = nil
        }
        return YKTrackerToken(
            accessToken: access, refreshToken: refresh, expiresAt: expiresAt,
            scope: object["scope"] as? String)
    }

    // MARK: - Profiles

    private static func malUser(token: YKTrackerToken, http: YKTrackerHTTP) async throws -> String {
        let data = try await http.success(
            .myAnimeList, URL(string: "https://api.myanimelist.net/v2/users/@me")!,
            headers: authorization(token))
        guard let name = YKTrackerHTTP.parseJSONObject(data)?["name"] as? String, !name.isEmpty else {
            throw YKTrackingError.invalidResponse(.myAnimeList, detail: "No user name was returned.")
        }
        return name
    }

    private static func aniListUser(
        token: YKTrackerToken, http: YKTrackerHTTP
    ) async throws -> (id: Int, name: String, scoreFormat: String) {
        let query = """
        query { Viewer { id name mediaListOptions { scoreFormat } } }
        """
        let object = try await graphQL(
            kind: .aniList, url: "https://graphql.anilist.co", query: query,
            variables: [:], token: token, http: http)
        guard let viewer = object["Viewer"] as? [String: Any],
              let id = viewer["id"] as? Int,
              let name = viewer["name"] as? String
        else { throw YKTrackingError.invalidResponse(.aniList, detail: "No viewer was returned.") }
        let scoreFormat = (viewer["mediaListOptions"] as? [String: Any])?["scoreFormat"] as? String
            ?? "POINT_10_DECIMAL"
        return (id, name, scoreFormat)
    }

    private static func mangaBakaProfile(
        token: YKTrackerToken, http: YKTrackerHTTP
    ) async throws -> (id: String, name: String, step: YKMangaBakaScoreStep) {
        let data = try await http.success(
            .mangaBaka, URL(string: "https://api.mangabaka.org/v1/my/profile")!,
            headers: authorization(token))
        guard let root = YKTrackerHTTP.parseJSONObject(data),
              let profile = root["data"] as? [String: Any]
        else { throw YKTrackingError.invalidResponse(.mangaBaka, detail: "No profile was returned.") }
        let id = String(describing: profile["id"] ?? "")
        let name = (profile["nickname"] as? String)
            ?? (profile["preferred_username"] as? String)
            ?? id
        let steps = profile["rating_steps"] as? Int ?? 1
        guard let step = YKMangaBakaScoreStep(rawValue: steps) else {
            throw YKTrackingError.invalidResponse(
                .mangaBaka, detail: "Unknown rating step size \(steps).")
        }
        return (id, name, step)
    }

    private static func comickUser(
        token: YKTrackerToken, http: YKTrackerHTTP
    ) async throws -> (id: String, name: String) {
        let data = try await http.success(
            .comick, URL(string: "https://api.comick.dev/integrations/v1/me")!, headers: authorization(token))
        guard let object = YKTrackerHTTP.parseJSONObject(data) else {
            throw YKTrackingError.invalidResponse(.comick, detail: "No user was returned.")
        }
        let id = String(describing: object["id"] ?? "")
        guard !id.isEmpty else { throw YKTrackingError.invalidResponse(.comick, detail: "No user was returned.") }
        return (id, (object["username"] as? String) ?? id)
    }

    private static func shikimoriUser(
        token: YKTrackerToken, http: YKTrackerHTTP
    ) async throws -> (id: String, name: String) {
        let query = "query { currentUser { id nickname } }"
        let object = try await graphQL(
            kind: .shikimori, url: "https://shikimori.io/api/graphql", query: query,
            variables: [:], token: token, http: http)
        guard let user = object["currentUser"] as? [String: Any],
              let id = user["id"].map({ String(describing: $0) }),
              let name = user["nickname"] as? String
        else { throw YKTrackingError.invalidResponse(.shikimori, detail: "No user was returned.") }
        return (id, name)
    }

    private static func bangumiUser(
        token: YKTrackerToken, http: YKTrackerHTTP
    ) async throws -> (username: String, name: String) {
        let data = try await http.success(
            .bangumi, URL(string: "https://api.bgm.tv/v0/me")!, headers: authorization(token))
        guard let object = YKTrackerHTTP.parseJSONObject(data),
              let username = object["username"] as? String
        else { throw YKTrackingError.invalidResponse(.bangumi, detail: "No user was returned.") }
        let nickname = object["nickname"] as? String
        return (username, (nickname?.isEmpty == false) ? nickname! : username)
    }

    private static func hikkaUser(
        token: YKTrackerToken, http: YKTrackerHTTP
    ) async throws -> (reference: String, name: String) {
        let data = try await http.success(
            .hikka, URL(string: "https://api.hikka.io/user/me")!,
            headers: ["auth": token.accessToken, "accept": "application/json"])
        guard let object = YKTrackerHTTP.parseJSONObject(data),
              let reference = object["reference"] as? String,
              let username = object["username"] as? String
        else { throw YKTrackingError.invalidResponse(.hikka, detail: "No user was returned.") }
        return (reference, username)
    }

    static func graphQL(
        kind: YKTrackerID, url: String, query: String, variables: [String: Any],
        token: YKTrackerToken, http: YKTrackerHTTP
    ) async throws -> [String: Any] {
        let body = try YKTrackerHTTP.jsonBody(["query": query, "variables": variables])
        let data = try await http.success(
            kind, URL(string: url)!, method: "POST",
            headers: authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
        guard let root = YKTrackerHTTP.parseJSONObject(data) else {
            throw YKTrackingError.invalidResponse(kind, detail: "The GraphQL response is not JSON.")
        }
        if let errors = root["errors"] as? [[String: Any]],
           let message = errors.first?["message"] as? String {
            throw YKTrackingError.http(kind, status: 200, message: message)
        }
        guard let payload = root["data"] as? [String: Any] else {
            throw YKTrackingError.invalidResponse(kind, detail: "The GraphQL response has no data.")
        }
        return payload
    }

    static func authorization(_ token: YKTrackerToken) -> [String: String] {
        ["Authorization": "Bearer \(token.accessToken)"]
    }

    private static func requireConfig(
        _ kind: YKTrackerID, _ config: YKTrackerClientConfig?
    ) throws -> YKTrackerClientConfig {
        guard let config, !config.clientID.isEmpty,
              !(config.clientSecret ?? "").isEmpty
        else {
            throw YKTrackingError.clientRegistrationRequired(
                kind, registerURL: registrationURL(kind) ?? "the provider website")
        }
        return config
    }

    private static func callbackValues(_ callback: URL) -> [String: String] {
        var values: [String: String] = [:]
        let sources = [callback.query, callback.fragment].compactMap { $0 }
        for source in sources {
            for pair in source.split(separator: "&") {
                let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard let name = parts.first?.removingPercentEncoding else { continue }
                let value = parts.count > 1 ? (parts[1].removingPercentEncoding ?? "") : ""
                values[name] = value
            }
        }
        return values
    }

    private static func randomState() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URLNoPadding
    }

    private static func pkceVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URLNoPadding
    }

    private static func s256PKCE() throws -> (verifier: String, challenge: String) {
        let verifier = pkceVerifier()
        guard let data = verifier.data(using: .utf8) else {
            throw YKTrackingError.invalidResponse(.mangaBaka, detail: "Cannot create a PKCE value.")
        }
        let digest = SHA256.hash(data: data)
        return (verifier, Data(digest).base64URLNoPadding)
    }
}

private extension Data {
    var base64URLNoPadding: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Runs a real ASWebAuthenticationSession. The system browser owns cookies and 2FA; the app never sees a password.
@MainActor
final class YKTrackerWebLogin: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let kind: YKTrackerID
    private let anchor: ASPresentationAnchor
    private var session: ASWebAuthenticationSession?

    init(kind: YKTrackerID, anchor: ASPresentationAnchor) {
        self.kind = kind
        self.anchor = anchor
        super.init()
    }

    func run(url: URL, scheme: String) async throws -> URL {
        let kind = self.kind
        return try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: url, callbackURLScheme: scheme
            ) { callback, error in
                if let error = error as? ASWebAuthenticationSessionError,
                   error.code == .canceledLogin {
                    continuation.resume(throwing: YKTrackingError.cancelled(kind))
                    return
                }
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let callback else {
                    continuation.resume(throwing: YKTrackingError.invalidResponse(
                        kind, detail: "The browser returned no address."))
                    return
                }
                continuation.resume(returning: callback)
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = true
            self.session = session
            guard session.start() else {
                continuation.resume(throwing: YKTrackingError.configurationRequired(
                    kind, detail: "The system browser did not start."))
                return
            }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        anchor
    }
}
