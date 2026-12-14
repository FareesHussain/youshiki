import Foundation

/// Runs on the Mac. No test framework.
///
///   xcrun swiftc -parse-as-library \
///     Youshiki/Product/Security/YKSecurityPolicy.swift \
///     tests/CredentialStateCheck.swift -o /tmp/credential-state-check
///     && /tmp/credential-state-check
///
/// The Keychain itself needs a signed app on a device with a passcode. This check covers the state
/// machine and the bounds that decide whether private content is covered.
@main
struct CredentialStateCheck {
    static func main() {
        func expect(_ condition: Bool, _ message: String) {
            precondition(condition, message)
        }

        // A new process with app lock on starts locked.
        var lock = YKLockState(isLocked: true)
        expect(lock.isLocked, "a locked state starts locked")

        // A cancelled Face ID prompt and a failed passcode keep the app locked.
        expect(lock.resolve(.cancelled) == true, "a cancelled prompt stays locked")
        expect(lock.resolve(.rejected) == true, "a failed unlock stays locked")
        expect(lock.isLocked, "lock state survives a failure")

        // Only a successful Keychain read unlocks.
        expect(lock.resolve(.success) == false, "success unlocks")
        expect(lock.isLocked == false, "unlocked after success")
        lock.requireUnlock()
        expect(lock.isLocked, "lockNow locks again")

        // Mihon lock delays: never, always, minutes, and exact threshold.
        typealias Delay = YKLockDelay
        let now = Date(timeIntervalSince1970: 1_000_000)
        expect(
            Delay.shouldLockOnForeground(lockAfterMinutes: -1, lastClosedAt: now, now: now) == false,
            "Never does not lock"
        )
        expect(
            Delay.shouldLockOnForeground(lockAfterMinutes: 0, lastClosedAt: now, now: now),
            "Immediately locks"
        )
        expect(
            Delay.shouldLockOnForeground(lockAfterMinutes: 1, lastClosedAt: now.addingTimeInterval(-59.9), now: now) == false,
            "59.9 seconds does not reach a 1 minute delay"
        )
        expect(
            Delay.shouldLockOnForeground(lockAfterMinutes: 1, lastClosedAt: now.addingTimeInterval(-60), now: now),
            "exactly 1 minute locks"
        )
        expect(
            Delay.shouldLockOnForeground(lockAfterMinutes: 10, lastClosedAt: now.addingTimeInterval(-599), now: now) == false,
            "10 minutes needs 600 seconds"
        )
        expect(
            Delay.shouldLockOnForeground(lockAfterMinutes: 10, lastClosedAt: now.addingTimeInterval(-600), now: now),
            "600 seconds reaches the 10 minute delay"
        )
        expect(
            Delay.shouldLockOnForeground(lockAfterMinutes: 5, lastClosedAt: nil, now: now),
            "a missing close time counts as passed, as Mihon does"
        )
        expect(
            Delay.shouldLockOnForeground(lockAfterMinutes: -5, lastClosedAt: now, now: now),
            "an unknown negative delay must not leave the app open"
        )

        // Stored enum values: exact Mihon names, with a safe fallback.
        expect(YKLockAfter.resolve(0) == .immediately, "0 is Immediately")
        expect(YKLockAfter.resolve(2) == .twoMinutes, "2 is two minutes")
        expect(YKLockAfter.resolve(-1) == .never, "minus one is Never")
        expect(YKLockAfter.resolve(3) == .immediately, "unknown delays fall back to Immediately")
        expect(YKLockAfter.choices.map(\.rawValue) == [0, 1, 2, 5, 10, -1], "the order Mihon shows")
        expect(YKSecureScreenMode.resolve("ALWAYS") == .always, "stored Always")
        expect(YKSecureScreenMode.resolve("INCOGNITO") == .incognito, "stored Incognito")
        expect(YKSecureScreenMode.resolve("NEVER") == .never, "stored Never")
        expect(YKSecureScreenMode.resolve("broken") == .incognito, "an unknown mode uses the shipped Incognito")

        // Secure screen bounds. The app is covered in the switcher (inactive) and during capture,
        // never while it is active and not captured. Screenshots are not blocked on any setting.
        func covers(
            _ mode: YKSecureScreenMode, incognito: Bool = false, captured: Bool = false, active: Bool = true
        ) -> Bool {
            YKSecureScreenMode.shouldCover(
                mode, incognito: incognito, isCaptured: captured, isActive: active
            )
        }
        expect(covers(.always, active: true) == false, "active, not captured: visible")
        expect(covers(.always, active: false), "Always covers in the app switcher")
        expect(covers(.always, captured: true), "Always covers while recording")
        expect(covers(.incognito, active: false) == false, "Incognito stays visible when incognito is off")
        expect(covers(.incognito, incognito: true, active: false), "Incognito covers when incognito is on")
        expect(covers(.incognito, incognito: true, captured: true), "Incognito covers a recording too")
        expect(covers(.never, captured: true) == false, "Never covers nothing")
        expect(covers(.never, active: false) == false, "Never covers nothing in the switcher")

        print("PASS credential state: locked on cancel/failure, unlock only on success, lock delay bounds, secure screen bounds")
    }
}
