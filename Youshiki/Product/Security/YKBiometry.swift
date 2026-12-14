import Foundation
import LocalAuthentication

/// What iOS will ask for. The app cannot choose "device passcode only": the system owns that prompt.
enum YKBiometry {
    struct Availability: Sendable, Equatable {
        /// Face ID, Touch ID, Optic ID, or the device passcode when no biometry is enrolled.
        let name: String
        /// At least one enrolled biometric.
        let hasBiometrics: Bool
        /// The device has a passcode, so `.userPresence` Keychain items can be created and read.
        let canAuthenticate: Bool
    }

    static func availability() -> Availability {
        let context = LAContext()
        var error: NSError?
        let canAuthenticate = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
        let name: String
        let hasBiometrics: Bool
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) {
            hasBiometrics = true
            switch context.biometryType {
            case .faceID: name = "Face ID"
            case .touchID: name = "Touch ID"
            case .opticID: name = "Optic ID"
            default: name = "Biometrics"
            }
        } else {
            hasBiometrics = false
            name = "iPhone passcode"
        }
        return Availability(name: name, hasBiometrics: hasBiometrics, canAuthenticate: canAuthenticate)
    }

    static var canUseDeviceOwnerAuthentication: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }
}
