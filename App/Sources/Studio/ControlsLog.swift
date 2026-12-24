#if SPINDLE_STUDIO_PHONE_TEST
import SwiftUI

/// Phone-test build only: what the car, headphones, Lock Screen and calls asked of the
/// deck and what it did, to see why a steering wheel's button did nothing. Stays on the
/// phone unless it's shared.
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

    static func clear() { try? FileManager.default.removeItem(at: file) }
}

struct ControlsLogView: View {
    @State private var text = ControlsLog.text

    var body: some View {
        List {
            Section {
                ShareLink("Share the log", item: text).disabled(text.isEmpty)
                Button("Clear", role: .destructive) { ControlsLog.clear(); text = "" }
            } footer: {
                Text("Button presses from the car, headphones and Lock Screen, calls, and where the sound went. No songs or names.")
            }
            Section {
                Text(text.isEmpty ? "Nothing yet" : text.split(separator: "\n").reversed().joined(separator: "\n"))
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }
        }
        .navigationTitle("Car and Lock Screen log")
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
