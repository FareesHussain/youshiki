import OSLog
import UIKit
import WebKit

/// Mihon's Cloudflare path, on iOS.
///
/// The engine stops a blocked request with `CloudflareChallengeException`, whose message is the
/// page URL. This type turns that into an offer: the alert says what the check is and what to do,
/// and "Open page" shows the system WebView. The user finishes the check there. The cookies the
/// page set (`cf_clearance` and its family) then go into the engine's jar, so the source client
/// sends them, and the caller retries the request.
///
/// The app never solves a check itself and injects no script. It shares the cookie the check set.
enum YKCloudflare {
    private static let logger = Logger(subsystem: "app.farees.youshiki", category: "cloudflare")
    /// The cookie names a Cloudflare front end sets. This is the engine's
    /// `CloudflareInterceptor.Companion.getCOOKIE_NAMES()` list.
    static let cookieNames: [String] = [
        "cf_clearance", "__cfduid", "__cf_bm", "cf_chl_2", "cf_chl_prog", "cf_chl_seq",
        "cf_chl_cc", "cf_chl_rc_i", "cf_chl_rc_ni", "cf_chl_rc_m",
    ]

    /// The blocked page URL when the error is a Cloudflare check, else nil.
    static func challengedURL(in error: Error) -> URL? {
        let message = (error as? EngineFailure)?.message ?? error.localizedDescription
        return YKCloudflareChallenge.pageURL(in: message)
    }

    /// Shows the explanation and the resolve path when the error is a Cloudflare check.
    /// Returns true when it handled the error, so the caller does not show its own message.
    @MainActor
    @discardableResult
    static func offer(for error: Error, from view: UIView?, retry: @escaping @MainActor () -> Void) -> Bool {
        guard let url = challengedURL(in: error) else { return false }
        YKAlert.present(
            title: YKText("Cloudflare check"),
            message: YKText("The source asks for a browser check before it answers. Open the page, finish the check, then the app shares the site cookie with the source."),
            actions: [
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
                YKAlertAction(YKText("Open page")) {
                    resolve(url: url, from: view, retry: retry)
                },
            ],
            from: view)
        return true
    }

    /// Opens the blocked page in the system WebView and writes its cookies into the engine jar.
    @MainActor
    static func resolve(url: URL, from view: UIView?, retry: @escaping @MainActor () -> Void) {
        let page = YKSourceWebViewController(
            urlString: url.absoluteString, title: url.host ?? YKText("Cloudflare check"),
            sharesCookies: true)
        page.onCookies = { [weak page] cookies in
            guard let page else { return }
            Task { @MainActor in
                var stored = 0
                for cookie in cookies {
                    do {
                        if try await YKEngineAPI.putCookie(
                            url: url.absoluteString, name: cookie.name, value: cookie.value,
                            domain: cookie.domain, path: cookie.path.isEmpty ? "/" : cookie.path,
                            secure: cookie.isSecure) {
                            stored += 1
                        }
                    } catch {
                        logger.error(
                            "Cloudflare cookie write failed: \(error.localizedDescription, privacy: .public)")
                    }
                }
                page.dismiss(animated: true)
                guard stored > 0 else {
                    YKAlert.present(
                        title: YKText("The check did not finish"),
                        message: YKText("The page set no cookie. Open the page again and finish the check."),
                        actions: [YKAlertAction("OK")], from: view)
                    return
                }
                retry()
            }
        }
        page.modalPresentationStyle = .fullScreen
        topViewController(from: view)?.present(page, animated: true)
    }

    /// The visible controller to present from: the view's own, else the key window's.
    @MainActor
    private static func topViewController(from view: UIView?) -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = view?.window ?? (scenes.first { $0.activationState == .foregroundActive }
            ?? scenes.first)?.keyWindow
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}
