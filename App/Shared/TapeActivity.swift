import ActivityKit
import AppIntents
import SwiftUI

/// The tape in the deck, as shown on the Lock Screen and in the Dynamic Island.
/// Shared by the app (which starts and updates it) and the widget extension (which draws it).
struct TapeActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var tapeTitle: String
        var artist: String
        var song: String
        var side: String
        var playing: Bool
        /// When the current song started and will end, so the system can animate progress.
        var songStart: Date?
        var songEnd: Date?
        var progress: Double
        var shellHex: String
        var labelHex: String
        var inkHex: String
    }

    var playerName: String
    var bodyHex: String
    var bandHex: String
    var accentHex: String
    var keyHex: String
    var darkBody: Bool
}

/// A button on the Lock Screen or Dynamic Island. It runs inside the app, which keeps
/// playing in the background, so the deck reacts exactly as if its key was pressed.
struct TapeControlIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Control the tape"
    static var description = IntentDescription("Play, pause, skip or turn over the tape in Spindle.")

    @Parameter(title: "Action")
    var action: String

    init() { action = "toggle" }
    init(_ action: String) { self.action = action }

    func perform() async throws -> some IntentResult {
        let a = action
        await MainActor.run { TapeRemote.handler?(a) }
        return .result()
    }
}

enum TapeRemote {
    /// Set by the app's deck; nil inside the widget extension.
    @MainActor static var handler: ((String) -> Void)?
}

extension Color {
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&v)
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255, opacity: 1)
    }

    var hex: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ x: CGFloat) -> Int { Int((min(1, max(0, x)) * 255).rounded()) }
        return String(format: "%02X%02X%02X", c(r), c(g), c(b))
    }
}
