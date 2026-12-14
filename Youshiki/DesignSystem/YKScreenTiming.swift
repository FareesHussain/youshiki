import Foundation

/// Debug timing for the parity comparison. One line per tap and per screen with the milliseconds
/// since the first use. The release build compiles the lines out.
enum YKScreenTiming {
    private static let origin = ProcessInfo.processInfo.systemUptime

    static func mark(_ label: String) {
        #if DEBUG
        let milliseconds = Int(((ProcessInfo.processInfo.systemUptime - origin) * 1000).rounded())
        print("YK time \(label) +\(milliseconds)ms")
        #endif
    }
}
