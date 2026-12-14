import Foundation

/// The security and privacy keys. Mihon names where Mihon has one, under the `yk.` namespace.
///
/// `use_biometric_lock` contains "biometric", so `YKPreferences` keeps it out of public backup
/// values: a restore can never turn app lock on without its Keychain token.
@MainActor
struct YKSecuritySettings {
    enum Key {
        /// Mihon `SecurityPreferences.useAuthenticator`.
        static let appLock = "use_biometric_lock"
        /// Mihon `SecurityPreferences.lockAppAfter`.
        static let lockAfter = "lock_app_after"
        /// Mihon `SecurityPreferences.secureScreen`.
        static let secureScreen = "secure_screen_v2"
        /// Mihon `SecurityPreferences.hideNotificationContent`.
        static let hideNotificationContent = "hide_notification_content"
        /// Owned by More, Security and the reader.
        static let incognito = "incognito_mode"
        /// The value the owner picked on the Require unlock row. The key carries "biometric", so a
        /// restore never turns app lock on behind a missing Keychain token.
        static let requireUnlockMethod = "use_biometric_lock_method"
    }

    private let preferences: YKPreferences

    init(preferences: YKPreferences) {
        self.preferences = preferences
    }

    var appLock: Bool {
        get { preferences.bool(Key.appLock, default: false) }
        nonmutating set { preferences.set(newValue, for: Key.appLock) }
    }

    var lockAfter: YKLockAfter {
        get { YKLockAfter.resolve(preferences.int(Key.lockAfter, default: YKLockAfter.immediately.rawValue)) }
        nonmutating set { preferences.set(newValue.rawValue, for: Key.lockAfter) }
    }

    var secureScreenMode: YKSecureScreenMode {
        get {
            YKSecureScreenMode.resolve(
                preferences.string(Key.secureScreen, default: YKSecureScreenMode.shippedDefault.rawValue)
            )
        }
        nonmutating set { preferences.set(newValue.rawValue, for: Key.secureScreen) }
    }

    var hidesNotificationContent: Bool {
        get { preferences.bool(Key.hideNotificationContent, default: false) }
        nonmutating set { preferences.set(newValue, for: Key.hideNotificationContent) }
    }

    var isIncognito: Bool {
        get { preferences.bool(Key.incognito, default: false) }
        nonmutating set { preferences.set(newValue, for: Key.incognito) }
    }

    /// What to ask for when the app opens. The system chooses the prompt: a Face ID or Touch ID
    /// device shows the biometric first and offers the iPhone passcode as the fallback, and a device
    /// without an enrolled biometric shows the passcode. No iOS API asks for "passcode only".
    var requireUnlock: YKRequireUnlock {
        get {
            guard appLock else { return .off }
            let stored = preferences.string(Key.requireUnlockMethod)
            guard let method = YKRequireUnlock(rawValue: stored), method != .off else {
                return YKBiometry.availability().hasBiometrics ? .biometrics : .passcode
            }
            return method
        }
        nonmutating set {
            preferences.set(newValue.rawValue, for: Key.requireUnlockMethod)
        }
    }
}

/// Off, Face ID · Touch ID, or Passcode. Picking a method never writes the app-lock gate: the gate
/// stays `YKSecuritySettings.appLock`, and only a real Keychain prompt sets it.
enum YKRequireUnlock: String, CaseIterable, Sendable {
    case off = "OFF"
    case biometrics = "BIOMETRICS"
    case passcode = "PASSCODE"

    @MainActor
    func title(_ availability: YKBiometry.Availability) -> String {
        switch self {
        case .off: YKText("Off")
        case .biometrics: availability.hasBiometrics
            ? availability.name
            : YKText("Face ID or Touch ID")
        case .passcode: YKText("Passcode")
        }
    }

    /// One plain line. No promise that iOS cannot keep.
    @MainActor
    func help(_ availability: YKBiometry.Availability) -> String {
        switch self {
        case .off:
            return YKText("The app opens without a prompt.")
        case .biometrics:
            return availability.hasBiometrics
                ? String(
                    format: YKText("iOS asks for %@, then the iPhone passcode if it fails."),
                    availability.name)
                : YKText("No biometric is enrolled. Set one up in iOS Settings first.")
        case .passcode:
            return YKText("iOS asks for the iPhone passcode when no biometric is enrolled.")
        }
    }
}
