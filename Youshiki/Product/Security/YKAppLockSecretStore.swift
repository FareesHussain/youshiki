import Foundation
import Security

/// The result of an app-lock unlock attempt.
enum YKAppLockUnlock: Sendable, Equatable {
    case unlocked
    /// The owner closed the system prompt. The app stays locked.
    case cancelled
    /// The preference says app lock is on, but its Keychain secret is gone (for example after a
    /// preference restore). The owner can turn the lock off only after real device owner auth.
    case missingSecret
}

enum YKAppLockError: LocalizedError, Equatable {
    case ownerAuthenticationUnavailable

    var errorDescription: String? {
        switch self {
        case .ownerAuthenticationUnavailable:
            "Set an iPhone passcode first. iOS needs it for app lock and Face ID."
        }
    }
}

/// The Keychain side of app lock.
///
/// App lock is not a Boolean gate. The app stores a random token in the Keychain behind
/// `SecAccessControl` with `.userPresence`. Reading the token makes the system ask for Face ID,
/// Touch ID or the iPhone passcode; only a successful read unlocks. A patched Boolean cannot produce
/// the token. The app never sees, stores or checks the device passcode itself.
actor YKAppLockSecretStore {
    static let unlockAccount = "applock.unlock"
    static let recoveryAccount = "applock.recovery"

    private let credentials: YKCredentialStore

    /// A private store instance, not `YKCredentialStore.shared`: a Face ID prompt blocks the actor
    /// that is reading the protected item, and tracker token reads must not wait behind it.
    init(credentials: YKCredentialStore = YKCredentialStore()) {
        self.credentials = credentials
    }

    /// Enables app lock. Writes a fresh token, then reads it: the system prompt is the real
    /// authentication. Cancelling keeps app lock off and removes the token just written.
    func prepareUnlockSecret(prompt: String) async throws -> Bool {
        let token = try Self.randomToken()
        try await credentials.save(token, account: Self.unlockAccount, protection: .userPresence)
        do {
            let read = try await credentials.read(
                account: Self.unlockAccount, protection: .userPresence, prompt: prompt
            )
            guard read == token else {
                try? await credentials.remove(account: Self.unlockAccount)
                return false
            }
            return true
        } catch let failure as YKKeychainFailure where failure.isUserCancelled {
            try? await credentials.remove(account: Self.unlockAccount)
            return false
        }
    }

    /// One system prompt. A success returns the token and unlocks. The token is not compared to a
    /// Boolean and is never written to preferences.
    func unlock(prompt: String) async throws -> YKAppLockUnlock {
        guard YKBiometry.canUseDeviceOwnerAuthentication else {
            throw YKAppLockError.ownerAuthenticationUnavailable
        }
        do {
            let data = try await credentials.read(
                account: Self.unlockAccount, protection: .userPresence, prompt: prompt
            )
            guard let data, data.isEmpty == false else { return .missingSecret }
            return .unlocked
        } catch let failure as YKKeychainFailure where failure.isUserCancelled {
            return .cancelled
        }
    }

    /// A protected setting change, such as the lock delay. The same real prompt guards it.
    /// When the unlock token is missing, device owner auth through a recovery token still proves the
    /// owner; callers must not treat that as a way to read the app lock secret.
    func authenticateOwner(prompt: String) async throws -> Bool {
        guard YKBiometry.canUseDeviceOwnerAuthentication else {
            throw YKAppLockError.ownerAuthenticationUnavailable
        }
        do {
            if let data = try await credentials.read(
                account: Self.unlockAccount, protection: .userPresence, prompt: prompt
            ), data.isEmpty == false {
                return true
            }
            return try await confirmWithRecoveryToken(prompt: prompt)
        } catch let failure as YKKeychainFailure where failure.isUserCancelled {
            return false
        }
    }

    /// Turns app lock off after real owner authentication. Deletes only the app-lock accounts;
    /// tracker credentials and everything else stay.
    func removeAfterOwnerAuthentication(prompt: String) async throws -> Bool {
        guard try await authenticateOwner(prompt: prompt) else { return false }
        try await credentials.remove(account: Self.unlockAccount)
        try await credentials.remove(account: Self.recoveryAccount)
        return true
    }

    /// The app-lock preference is on but its token is gone. Prove the owner with the system prompt,
    /// then clear the app lock. Cancelling stays locked.
    func recoverMissingSecret(prompt: String) async throws -> Bool {
        guard YKBiometry.canUseDeviceOwnerAuthentication else {
            throw YKAppLockError.ownerAuthenticationUnavailable
        }
        do {
            guard try await confirmWithRecoveryToken(prompt: prompt) else { return false }
            try await credentials.remove(account: Self.unlockAccount)
            try await credentials.remove(account: Self.recoveryAccount)
            return true
        } catch let failure as YKKeychainFailure where failure.isUserCancelled {
            return false
        }
    }

    private func confirmWithRecoveryToken(prompt: String) async throws -> Bool {
        let token = try Self.randomToken()
        try await credentials.save(token, account: Self.recoveryAccount, protection: .userPresence)
        let read = try await credentials.read(
            account: Self.recoveryAccount, protection: .userPresence, prompt: prompt
        )
        return read?.isEmpty == false
    }

    private static func randomToken() throws -> Data {
        var data = Data(count: 32)
        let status = data.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, 32, buffer.baseAddress!)
        }
        guard status == errSecSuccess else {
            throw YKKeychainFailure(.save, status: status, detail: "No random bytes for the app lock token.")
        }
        return data
    }
}
