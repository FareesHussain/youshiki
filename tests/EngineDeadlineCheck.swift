import Foundation

/// Host check for the engine call deadline. No engine jar, no device.
///
///     swiftc -O Youshiki/Policy/YoushikiPolicy.swift Youshiki/Engine/EngineClient.swift \
///            tests/EngineDeadlineCheck.swift -o /tmp/engine-deadline-check
///
/// `YKEngine` and `YKPreferences` stand in for the Objective-C bridge. A slow call must fail at the
/// deadline, and a fast call must return the engine answer.

final class YKEngine {
    static var delay: TimeInterval = 0
    static var calls = 0
    static func call(_ method: String, arguments: [String]) throws -> String {
        calls += 1
        if delay > 0 { Thread.sleep(forTimeInterval: delay) }
        return "{\"ok\":true,\"echo\":\"\(method)\"}"
    }
}

enum YKPreferences {
    static var isVerboseLoggingEnabled: Bool { false }
}

@main
struct EngineDeadlineCheck {
    static func main() async {
        var failures = 0
        func expect(_ condition: Bool, _ name: String) {
            if condition { print("[check] ok: \(name)") }
            else { print("[check] FAIL: \(name)"); failures += 1 }
        }

        // A fast call returns the engine answer.
        YKEngine.delay = 0
        do {
            let answer = try await EngineClient.call("details", ["source", "url"], deadline: 5)
            expect(answer["ok"] as? Bool == true, "fast call returns ok")
            expect(answer["echo"] as? String == "details", "fast call keeps the answer")
        } catch {
            expect(false, "fast call returns ok")
        }

        // A slow call fails at the deadline, not later.
        YKEngine.delay = 3
        let started = Date()
        do {
            _ = try await EngineClient.call("popular", ["source", "1"], deadline: 1)
            expect(false, "slow call times out")
        } catch let failure as EngineFailure {
            let elapsed = Date().timeIntervalSince(started)
            expect(failure.message.contains("did not answer within 1 s"), "slow call names the deadline")
            expect(elapsed < 2.5, "slow call returns near the deadline, took \(String(format: "%.2f", elapsed)) s")
        } catch {
            expect(false, "slow call times out with an engine failure")
        }

        print(failures == 0 ? "[check] PASS: engine deadline" : "[check] FAILED: \(failures)")
        exit(failures == 0 ? 0 : 1)
    }
}
