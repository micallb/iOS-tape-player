#if SPINDLE_STUDIO_PHONE_TEST
import Foundation

/// Phone-test build only: what the car, headphones, Lock Screen and calls asked of the
/// deck and what it did, to see why a steering wheel's button did nothing. Stays on the
/// phone unless it's shared (hold the version in Settings › About & support).
enum ControlsLog {
    private static let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("controls-log.txt")

    static var text: String { (try? String(contentsOf: file, encoding: .utf8)) ?? "" }

    static func add(_ line: String) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM d HH:mm:ss.SSS"
        let lines = text.split(separator: "\n").suffix(299).map(String.init) + [f.string(from: Date()) + "  " + line]
        try? lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
    }
}
#endif
