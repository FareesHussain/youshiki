import Foundation

/// A Foundation-only stand-in for the app's `YKPreferences`. The real type imports MMKV, so it
/// cannot link into a command-line check. Only the members the compiled sources use are here.
final class YKPreferences {
    private var values: [String: Int] = [:]

    func int(_ key: String, default value: Int = 0) -> Int {
        values[key] ?? value
    }

    func set(_ value: Int, for key: String) {
        values[key] = value
    }
}
