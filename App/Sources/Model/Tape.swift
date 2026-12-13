import SwiftUI

enum Side: String, Codable, CaseIterable {
    case a, b
    var flipped: Side { self == .a ? .b : .a }
    var letter: String { rawValue.uppercased() }
}

/// One song on a tape. Either a file the user imported (`fileName`, stored in the app's
/// Music folder) or a song from the system music library (`persistentID`).
struct TrackRef: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var artist: String
    var duration: Double
    var fileName: String?
    var persistentID: UInt64?

    var isLibraryItem: Bool { persistentID != nil }
}

enum TapeSource: String, Codable {
    case files, musicLibrary
}

enum ShellStyle: String, Codable, CaseIterable, Identifiable {
    case smoke, black, clear, white, red, cobalt, amber, mint, pink
    var id: String { rawValue }

    var name: String {
        switch self {
        case .smoke: "Smoke"
        case .black: "Black"
        case .clear: "Clear"
        case .white: "White"
        case .red: "Cherry"
        case .cobalt: "Cobalt"
        case .amber: "Amber"
        case .mint: "Mint"
        case .pink: "Bubblegum"
        }
    }

    var color: Color {
        switch self {
        case .smoke: Color(red: 0.22, green: 0.21, blue: 0.24)
        case .black: Color(red: 0.08, green: 0.08, blue: 0.09)
        case .clear: Color(red: 0.86, green: 0.88, blue: 0.9)
        case .white: Color(red: 0.94, green: 0.93, blue: 0.9)
        case .red: Color(red: 0.72, green: 0.1, blue: 0.12)
        case .cobalt: Color(red: 0.12, green: 0.26, blue: 0.62)
        case .amber: Color(red: 0.86, green: 0.52, blue: 0.1)
        case .mint: Color(red: 0.55, green: 0.85, blue: 0.74)
        case .pink: Color(red: 0.95, green: 0.55, blue: 0.72)
        }
    }

    /// How much of the internals show through the plastic (1 = opaque).
    var opacity: Double {
        switch self {
        case .smoke: 0.78
        case .black, .white: 1.0
        case .clear: 0.32
        case .red, .cobalt, .amber: 0.72
        case .mint, .pink: 0.82
        }
    }

    var isLight: Bool { [.clear, .white, .mint, .pink, .amber].contains(self) }
}

enum LabelStyle: String, Codable, CaseIterable, Identifiable {
    case original, photo, classic, stripes, kraft, artwork, minimal
    var id: String { rawValue }
    /// Printed like a shop-bought album cassette rather than written by hand.
    var isPrinted: Bool { self == .original || self == .photo }
    var name: String {
        switch self {
        case .original: "Pre-recorded (printed)"
        case .photo: "Photo of the original cassette"
        case .classic: "Classic"
        case .stripes: "Sunset stripes"
        case .kraft: "Kraft paper"
        case .artwork: "Album art"
        case .minimal: "Printed"
        }
    }
}

enum TapeType: String, Codable, CaseIterable, Identifiable {
    case normal, chrome, metal
    var id: String { rawValue }
    var roman: String { switch self { case .normal: "I"; case .chrome: "II"; case .metal: "IV" } }
    var name: String { switch self { case .normal: "Normal"; case .chrome: "Chrome"; case .metal: "Metal" } }
    var bias: String { switch self { case .normal: "NORMAL POSITION · 120µs EQ"; case .chrome: "HIGH POSITION · 70µs EQ"; case .metal: "METAL POSITION · 70µs EQ" } }
    /// Oxide colour of the tape pack seen through the window.
    var oxide: Color {
        switch self {
        case .normal: Color(red: 0.30, green: 0.19, blue: 0.11)
        case .chrome: Color(red: 0.17, green: 0.13, blue: 0.11)
        case .metal: Color(red: 0.13, green: 0.12, blue: 0.12)
        }
    }
}

enum InkStyle: String, Codable, CaseIterable, Identifiable {
    case ballpoint, marker, felt, pencil, typewriter
    var id: String { rawValue }
    var name: String {
        switch self {
        case .ballpoint: "Blue ballpoint"
        case .marker: "Black marker"
        case .felt: "Red felt-tip"
        case .pencil: "Pencil"
        case .typewriter: "Typewriter"
        }
    }
    var color: Color {
        switch self {
        case .ballpoint: Color(red: 0.1, green: 0.17, blue: 0.5)
        case .marker: Color(red: 0.07, green: 0.07, blue: 0.08)
        case .felt: Color(red: 0.7, green: 0.1, blue: 0.12)
        case .pencil: Color(red: 0.33, green: 0.33, blue: 0.35)
        case .typewriter: Color(red: 0.12, green: 0.12, blue: 0.12)
        }
    }
    func font(_ size: CGFloat) -> Font {
        switch self {
        case .ballpoint: .custom("Noteworthy-Bold", size: size)
        case .marker: .custom("MarkerFelt-Wide", size: size)
        case .felt: .custom("BradleyHandITCTT-Bold", size: size * 1.05)
        case .pencil: .custom("Noteworthy-Light", size: size)
        case .typewriter: .custom("AmericanTypewriter", size: size * 0.86)
        }
    }
}

struct Tape: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var artist: String
    var source: TapeSource
    var sideA: [TrackRef]
    var sideB: [TrackRef]
    /// Length of one side, in minutes (C60 = 30).
    var minutesPerSide: Double
    var shell: ShellStyle = .smoke
    var label: LabelStyle = .classic
    var tapeType: TapeType = .metal
    var ink: InkStyle = .ballpoint
    var artworkFile: String?
    var created = Date()
    /// The real cassette edition this tape is modelled on, if one was found.
    var original: OriginalRelease?
    /// Set once the original-cassette lookup has run, found or not.
    var originalChecked: Bool?

    // Physical state — a tape remembers where it was left, like the real thing.
    /// Seconds of tape wound onto the side-A take-up reel.
    var wound: Double = 0
    var faceUp: Side = .a
    var reversed = false

    var sideLength: Double { minutesPerSide * 60 }
    var lengthName: String { "C\(Int((minutesPerSide * 2).rounded()))" }

    func tracks(_ side: Side) -> [TrackRef] { side == .a ? sideA : sideB }
    func musicLength(_ side: Side) -> Double { tracks(side).reduce(0) { $0 + $1.duration } }
    var allTracks: [TrackRef] { sideA + sideB }

    /// Smallest standard cassette that fits both sides (with a few seconds of leader).
    static func standardMinutes(fitting seconds: Double) -> Double {
        let needed = (seconds + 8) / 60
        for m in [23.0, 30, 45, 60] where needed <= m { return m }
        return ceil(needed)
    }

    /// Split a track list into two sides as evenly as possible (side A gets the extra).
    static func balancedSplit(_ tracks: [TrackRef]) -> Int {
        guard tracks.count > 1 else { return tracks.count }
        let total = tracks.reduce(0) { $0 + $1.duration }
        var best = tracks.count, bestDiff = Double.infinity, run = 0.0
        for (i, t) in tracks.enumerated() {
            run += t.duration
            let diff = abs(run - (total - run))
            if diff < bestDiff { bestDiff = diff; best = i + 1 }
        }
        return best
    }
}

extension Double {
    var mmss: String {
        guard isFinite, self >= 0 else { return "0:00" }
        let s = Int(self.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
