import Foundation
import LocalAuthentication
import Security

/// The protection class of a Keychain item.
///
/// - `standard`: readable by the app without a prompt. Used for tracker credentials.
/// - `userPresence`: readable only after device owner authentication. The system asks for Face ID,
///   Touch ID or the iPhone passcode; the item data is the proof, not a Boolean.
enum YKCredentialProtection: Sendable {
    case standard
    case userPresence
}

/// An exact Keychain status. Never drop a status: a caller can tell a cancelled prompt from a missing item.
struct YKKeychainFailure: Error, LocalizedError, Equatable, Sendable {
    enum Operation: String, Sendable {
        case read
        case save
        case remove
        case accessControl
    }

    let operation: Operation
    let status: OSStatus
    let detail: String?

    init(_ operation: Operation, status: OSStatus, detail: String? = nil) {
        self.operation = operation
        self.status = status
        self.detail = detail
    }

    var errorDescription: String? {
        let message = SecCopyErrorMessageString(status, nil) as String? ?? "Unknown Keychain error"
        if let detail { return "Keychain \(operation.rawValue) failed (\(status)): \(message). \(detail)" }
        return "Keychain \(operation.rawValue) failed (\(status)): \(message)."
    }

    /// The prompt closed without a result. The caller keeps its current state and can try again.
    var isUserCancelled: Bool {
        status == errSecUserCanceled
            || status == errSecAuthFailed
            || status == errSecInteractionNotAllowed
    }

    var isMissing: Bool { status == errSecItemNotFound }
}

/// The only place that reads or writes Keychain items.
///
/// An actor, so every `SecItem*` IPC round trip to `securityd` leaves the main thread.
/// Add-or-update, a fully scoped query on every call, an explicit accessibility class and an exact
/// `OSStatus` on every failure. There is no delete-all and no first-launch purge: tracker tokens and
/// the app lock survive a signed reinstall, as the owner asked.
actor YKCredentialStore {
    static let shared = YKCredentialStore()
    static let service = "app.farees.youshiki"

    private let service: String

    init(service: String = YKCredentialStore.service) {
        self.service = service
    }

    // MARK: Contract API

    /// The data for `account`, or nil when no item exists.
    func read(account: String) throws -> Data? {
        try read(account: account, protection: .standard, prompt: "")
    }

    /// Adds the item, or updates its data when it already exists.
    func save(_ data: Data, account: String) throws {
        try save(data, account: account, protection: .standard)
    }

    /// Deletes only the item of `account` in this service.
    func remove(account: String) throws {
        try validate(account: account, operation: .remove)
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        switch status {
        case errSecSuccess, errSecItemNotFound:
            return
        default:
            throw YKKeychainFailure(.remove, status: status)
        }
    }

    // MARK: Protected items (app lock)

    /// Reads an item and, for a protected class, lets the system prompt for authentication.
    ///
    /// The returned data is the proof: a patched Boolean cannot produce it. On a cancelled prompt this
    /// throws a `YKKeychainFailure` whose `isUserCancelled` is true; the item stays in place.
    func read(account: String, protection: YKCredentialProtection, prompt: String) throws -> Data? {
        try validate(account: account, operation: .read)
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        if protection != .standard {
            let context = LAContext()
            context.localizedReason = prompt
            context.localizedFallbackTitle = nil
            // Giving the context a reason shows the system prompt; the default policy allows UI.
            query[kSecUseAuthenticationContext as String] = context
        }
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data else {
                throw YKKeychainFailure(.read, status: errSecDecode, detail: "The item did not return data.")
            }
            return data
        case errSecItemNotFound:
            return nil
        default:
            throw YKKeychainFailure(.read, status: status)
        }
    }

    /// Adds a protected item, or replaces its data. The protection class of an account never changes.
    func save(_ data: Data, account: String, protection: YKCredentialProtection) throws {
        try validate(account: account, operation: .save)
        if protection != .standard {
            guard data.isEmpty == false else {
                throw YKKeychainFailure(.save, status: errSecParam, detail: "A protected item needs data.")
            }
        }
        var add = baseQuery(account: account)
        add[kSecValueData as String] = data
        switch protection {
        case .standard:
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        case .userPresence:
            add[kSecAttrAccessControl as String] = try accessControl(for: protection)
        }
        let status = SecItemAdd(add as CFDictionary, nil)
        switch status {
        case errSecSuccess:
            return
        case errSecDuplicateItem:
            var update: [String: Any] = [kSecValueData as String: data]
            if protection != .standard {
                // An older standard item with the same account must never keep its unprotected
                // class. If the system refuses to change the ACL, the save fails instead.
                update[kSecAttrAccessControl as String] = try accessControl(for: protection)
            }
            let updated = SecItemUpdate(baseQuery(account: account) as CFDictionary, update as CFDictionary)
            guard updated == errSecSuccess else {
                throw YKKeychainFailure(.save, status: updated)
            }
        default:
            throw YKKeychainFailure(.save, status: status)
        }
    }

    // MARK: Queries

    /// Class, service and account. A delete or an update can never reach another item.
    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private func accessControl(for protection: YKCredentialProtection) throws -> SecAccessControl {
        let flags: SecAccessControlCreateFlags
        switch protection {
        case .userPresence:
            // Face ID / Touch ID, with the iPhone passcode as the system fallback.
            flags = [.userPresence]
        case .standard:
            flags = []
        }
        var error: Unmanaged<CFError>?
        guard let control = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, flags, &error
        ) else {
            let message = error?.takeRetainedValue().localizedDescription
            throw YKKeychainFailure(.accessControl, status: errSecParam, detail: message)
        }
        return control
    }

    private func validate(account: String, operation: YKKeychainFailure.Operation) throws {
        guard service.isEmpty == false else {
            throw YKKeychainFailure(operation, status: errSecParam, detail: "The service is empty.")
        }
        guard account.isEmpty == false, account.utf8.count <= 512, account.contains("\u{0}") == false else {
            throw YKKeychainFailure(operation, status: errSecParam, detail: "The account is not valid.")
        }
    }
}
