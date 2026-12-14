import Foundation
import UIKit

/// Extension-store links from the OS. The two routes match Mihon v0.21.2:
/// `mihon://extension-store?url=<index URL>` and the legacy `tachiyomi://add-repo?url=<index URL>`.
/// The target is always an explicit HTTP(S) store index. A link never adds a store without
/// fetching and showing the signer first.
@MainActor
enum YKExtensionDeepLink {
    struct Route: Sendable, Hashable {
        var scheme: String
        var host: String
    }

    static let routes = [
        Route(scheme: "mihon", host: "extension-store"),
        Route(scheme: "tachiyomi", host: "add-repo"),
    ]

    /// The exact allowed URL route. SceneDelegate calls this before it routes any URL.
    static func storeIndexURL(from url: URL) -> URL? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              routes.contains(where: { $0.scheme == scheme && $0.host == host }),
              let raw = components.queryItems?.first(where: { $0.name == "url" })?.value,
              let store = URL(string: raw),
              let storeScheme = store.scheme?.lowercased(),
              storeScheme == "https" || storeScheme == "http",
              store.host?.isEmpty == false else { return nil }
        return store
    }

    /// The screen SceneDelegate pushes. It opens the add sheet with the URL and fetches metadata;
    /// the owner still sees the signer and presses Add.
    static func viewController(for url: URL, context: YKAppContext) -> UIViewController? {
        guard let store = storeIndexURL(from: url) else { return nil }
        return YKExtensionStoresViewController(context: context, pendingStoreURL: store)
    }
}
