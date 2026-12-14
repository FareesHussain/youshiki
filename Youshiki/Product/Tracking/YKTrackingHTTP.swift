import Foundation

/// Small HTTP layer for tracker APIs. It validates HTTP status, keeps response bodies bounded, and
/// never logs or stores a request header, token or manga title.
/// URLSession is documented thread-safe, and the struct holds no mutable state.
struct YKTrackerHTTP: @unchecked Sendable {
    static let userAgent = "Youshiki/0.21.2 (iOS)"
    private static let redirects = YKTrackerRedirectPolicy()

    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = YoushikiPolicy.readTimeout
        configuration.timeoutIntervalForResource = YoushikiPolicy.callTimeout
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration)
    }

    func data(
        _ kind: YKTrackerID, _ url: URL, method: String = "GET",
        headers: [String: String] = [:], body: Data? = nil
    ) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (field, value) in headers { request.setValue(value, forHTTPHeaderField: field) }
        let (bytes, response) = try await session.bytes(for: request, delegate: Self.redirects)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        let limit = YoushikiPolicy.engineResponseLimitBytes
        guard response.expectedContentLength <= Int64(limit) else {
            throw YKTrackingError.invalidResponse(kind, detail: "The response is too large.")
        }
        var data = Data()
        if response.expectedContentLength > 0 { data.reserveCapacity(Int(response.expectedContentLength)) }
        for try await byte in bytes {
            guard data.count < limit else {
                throw YKTrackingError.invalidResponse(kind, detail: "The response is too large.")
            }
            data.append(byte)
        }
        return (data, http.statusCode)
    }

    /// Sends a request and throws a provider error for every non-2xx status.
    func success(
        _ kind: YKTrackerID, _ url: URL, method: String = "GET",
        headers: [String: String] = [:], body: Data? = nil
    ) async throws -> Data {
        let (data, status) = try await self.data(kind, url, method: method, headers: headers, body: body)
        switch status {
        case 200...299:
            return data
        case 401:
            throw YKTrackingError.loginExpired(kind)
        case 404:
            throw YKTrackingError.http(kind, status: 404, message: "Not found")
        case 429:
            throw YKTrackingError.rateLimited(kind)
        default:
            throw YKTrackingError.http(
                kind, status: status, message: Self.message(from: data, kind: kind))
        }
    }

    static func jsonBody(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object)
    }

    static func formBody(_ fields: [String: String]) -> Data {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=")
        return fields
            .map { key, value in
                let encodedKey = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
                let encodedValue = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
                return encodedKey + "=" + encodedValue
            }
            .sorted()
            .joined(separator: "&")
            .data(using: .utf8) ?? Data()
    }

    static func query(_ base: String, _ items: [(String, String)]) -> URL? {
        guard var components = URLComponents(string: base) else { return nil }
        components.queryItems = (components.queryItems ?? []) + items.map { URLQueryItem(name: $0.0, value: $0.1) }
        return components.url
    }

    static func parseJSONObject(_ data: Data) -> [String: Any]? {
        try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    static func parseJSONArray(_ data: Data) -> [[String: Any]]? {
        try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
    }

    private static func message(from data: Data, kind: YKTrackerID) -> String {
        if let object = parseJSONObject(data) {
            if let message = object["error_description"] as? String, !message.isEmpty { return clean(message) }
            if let message = object["message"] as? String, !message.isEmpty { return clean(message) }
            if let error = object["error"] as? String, !error.isEmpty { return clean(error) }
            if let errors = object["errors"] as? [[String: Any]],
               let message = errors.compactMap({ $0["message"] as? String }).first {
                return clean(message)
            }
            if let error = object["error"] as? [String: Any],
               let message = error["message"] as? String {
                return clean(message)
            }
        }
        return clean(String(data: data.prefix(200), encoding: .utf8) ?? "")
    }

    private static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

}

/// API endpoints are fixed. Browser authentication keeps its own native redirect flow.
private final class YKTrackerRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        // ponytail: API calls refuse redirects. Use the final endpoint to keep account data on its server.
        completionHandler(nil)
    }
}
