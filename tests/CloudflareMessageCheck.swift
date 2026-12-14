import Foundation

/// Host check for the Cloudflare error text. No engine jar, no device.
///
///     swiftc -O Youshiki/Policy/YoushikiPolicy.swift Youshiki/Engine/EngineClient.swift \
///            tests/CloudflareMessageCheck.swift -o /tmp/cloudflare-message-check
///
/// The engine error starts with the Java class name, then the blocked page. The alert opens that
/// page, so the parse must give the exact URL and must not fire on an unrelated error.

final class YKEngine {
    static func call(_ method: String, arguments: [String]) throws -> String {
        "{\"ok\":true}"
    }
}

enum YKPreferences {
    static var isVerboseLoggingEnabled: Bool { false }
}

@main
struct CloudflareMessageCheck {
    static func main() {
        var failures = 0
        func expect(_ condition: Bool, _ name: String) {
            if condition { print("[check] ok: \(name)") }
            else { print("[check] FAIL: \(name)"); failures += 1 }
        }

        // The exact text `Engine.describe` builds for the new exception.
        let challenge = """
        eu.kanade.tachiyomi.network.interceptor.CloudflareChallengeException: https://weebcentral.com/series/123
        """
        expect(YKCloudflareChallenge.pageURL(in: challenge)?.absoluteString
            == "https://weebcentral.com/series/123", "the challenge page parses")

        // A wrapped chain puts the cause on a later line with indent.
        let wrapped = """
        java.io.IOException: failed to load
          eu.kanade.tachiyomi.network.interceptor.CloudflareChallengeException: https://mangadex.org/title/abc
        """
        expect(YKCloudflareChallenge.pageURL(in: wrapped)?.absoluteString
            == "https://mangadex.org/title/abc", "the page inside a chain parses")

        // A plain failure has no page.
        expect(YKCloudflareChallenge.pageURL(in: "java.io.IOException: timeout") == nil,
               "a plain error gives no page")
        expect(YKCloudflareChallenge.pageURL(in: "CloudflareChallengeException") == nil,
               "a marker with no page gives no page")
        expect(YKCloudflareChallenge.pageURL(in: "CloudflareChallengeException: not-a-url") == nil,
               "a page with no host gives no page")

        if failures == 0 {
            print("[check] ok: all Cloudflare message checks pass")
        } else {
            print("[check] FAIL: \(failures) check(s)")
            exit(1)
        }
    }
}
