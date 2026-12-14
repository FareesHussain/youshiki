import Foundation

// MARK: - Lock state

/// The outcome of one unlock attempt.
enum YKUnlockResult: Sendable, Equatable {
    case success
    case rejected
    case cancelled
}

/// The lock gate. Only `.success` unlocks; a rejection or a cancelled prompt keeps the app locked and
/// keeps every credential in place.
struct YKLockState: Sendable, Equatable {
    private(set) var isLocked: Bool

    init(isLocked: Bool) {
        self.isLocked = isLocked
    }

    mutating func requireUnlock() {
        isLocked = true
    }

    /// Returns the new lock state.
    @discardableResult
    mutating func resolve(_ result: YKUnlockResult) -> Bool {
        guard result == .success else { return isLocked }
        isLocked = false
        return isLocked
    }
}

// MARK: - Lock delay

/// `SecurityPreferences.lockAppAfter` from Mihon v0.21.2: 0 always, 1/2/5/10 minutes, -1 never.
enum YKLockDelay {
    static let immediate = 0
    static let never = -1

    /// `SecureActivityDelegate.onApplicationStart`: lock on foreground when the close time plus the
    /// delay has passed. A missing close time counts as passed, as in the source. A new process
    /// always starts locked when app lock is on; that rule is separate.
    static func shouldLockOnForeground(lockAfterMinutes: Int, lastClosedAt: Date?, now: Date) -> Bool {
        switch lockAfterMinutes {
        case never:
            return false
        case immediate:
            return true
        case let minutes where minutes > 0:
            guard let lastClosedAt else { return true }
            return now.timeIntervalSince(lastClosedAt) >= Double(minutes) * 60
        default:
            // An unknown stored value must not leave the app open.
            return true
        }
    }
}

/// `LockAfterValues` from `SettingsSecurityScreen`.
enum YKLockAfter: Int, CaseIterable, Sendable {
    case immediately = 0
    case oneMinute = 1
    case twoMinutes = 2
    case fiveMinutes = 5
    case tenMinutes = 10
    case never = -1

    static let choices: [YKLockAfter] = [.immediately, .oneMinute, .twoMinutes, .fiveMinutes, .tenMinutes, .never]

    static func resolve(_ raw: Int) -> YKLockAfter {
        YKLockAfter(rawValue: raw) ?? .immediately
    }

}

// MARK: - Secure screen

/// `SecurityPreferences.SecureScreenMode`.
enum YKSecureScreenMode: String, CaseIterable, Sendable {
    // Stored names match the Mihon enum and its `secure_screen_v2` value.
    case always = "ALWAYS"
    case incognito = "INCOGNITO"
    case never = "NEVER"

    static let shippedDefault: YKSecureScreenMode = .incognito

    static func resolve(_ raw: String) -> YKSecureScreenMode {
        YKSecureScreenMode(rawValue: raw) ?? .incognito
    }

    /// iOS cannot block screenshots, unlike Android `FLAG_SECURE`. This covers the app in the
    /// app switcher and while the screen is captured.
    static func shouldCover(
        _ mode: YKSecureScreenMode,
        incognito: Bool,
        isCaptured: Bool,
        isActive: Bool
    ) -> Bool {
        guard isCaptured || isActive == false else { return false }
        switch mode {
        case .always:
            return true
        case .incognito:
            return incognito
        case .never:
            return false
        }
    }
}
