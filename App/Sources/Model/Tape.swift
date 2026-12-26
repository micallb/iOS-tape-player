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
    /// Apple Music catalogue ID: the song streams with the listener's subscription.
    var storeID: String?

    var isLibraryItem: Bool { persistentID != nil || storeID != nil }
}

/// Where a recorded podcast episode came from, to find the show's other episodes.
struct PodcastInfo: Codable, Hashable {
    var show: String
    var feedURL: String
    var episodeID: String
    var published: Date?
    var artworkURL: String?
}

enum TapeSource: String, Codable {
    case files, musicLibrary
}

enum ShellStyle: String, Codable, CaseIterable, Identifiable {
    case smoke, black, clear, white, red, cobalt, amber, mint, pink
    /// The clear shell with a sea-glass tint laid over it (the Studio Take label's pairing).
    case frostedBlue = "frosted_blue"
    /// Spindle Studio shells: an existing shell photograph with a native material over it.
    case graphite, tealTint = "teal_tint", champagne, charcoalMatte = "charcoal_matte"
    var id: String { rawValue }

    /// The shell photograph it is drawn from, and the material tint laid over it, if any.
    var skinName: String {
        switch self {
        case .frostedBlue, .tealTint: "shell_clear"
        case .graphite: "shell_smoke"
        case .champagne, .charcoalMatte: "shell_white"
        default: "shell_\(rawValue)"
        }
    }
    var tintName: String? { self == .frostedBlue ? "shell_frosted_blue_tint" : nil }

    /// A Studio shell's material, drawn over its photograph in code.
    var material: ShellMaterial? {
        switch self {
        case .graphite: ShellMaterial(tint: Color(hex: 0x3E4A5C), strength: 0.5, finish: .gloss)
        case .tealTint: ShellMaterial(tint: Color(hex: 0x1F7F7A), strength: 0.46, finish: .gloss)
        case .champagne: ShellMaterial(tint: Color(hex: 0xC9B48A), strength: 0.62, finish: .satin)
        case .charcoalMatte: ShellMaterial(tint: Color(hex: 0x2E2F31), strength: 0.9, finish: .matte)
        default: nil
        }
    }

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
        case .frostedBlue: "Frosted blue"
        case .graphite: "Smoked graphite"
        case .tealTint: "Teal tint"
        case .champagne: "Satin champagne"
        case .charcoalMatte: "Matte charcoal"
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
        case .frostedBlue: Color(hex: 0x6F9FA8)
        case .graphite: Color(hex: 0x3A4352)
        case .tealTint: Color(hex: 0x2A8A84)
        case .champagne: Color(hex: 0xD6C49E)
        case .charcoalMatte: Color(hex: 0x323335)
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
        case .frostedBlue: 0.55
        case .graphite: 0.62
        case .tealTint: 0.5
        case .champagne, .charcoalMatte: 1.0
        }
    }

    var isLight: Bool { [.clear, .white, .mint, .pink, .amber, .frostedBlue, .tealTint, .champagne].contains(self) }

    /// Spindle Studio shells (docs/STUDIO.md).
    var isStudio: Bool { material != nil }
    /// The shells anyone can choose.
    static var free: [ShellStyle] { allCases.filter { !$0.isStudio } }
}

/// The material of a Studio shell: a colour laid over the photograph where the plastic is
/// (its own transparency kept), and the surface it has.
struct ShellMaterial {
    enum Finish { case gloss, satin, matte }
    var tint: Color
    /// How much of the tint covers the photograph's own colour (0...1).
    var strength: Double
    var finish: Finish
}

enum LabelStyle: String, Codable, CaseIterable, Identifiable {
    case original, photo, classic, stripes, kraft, artwork, minimal
    /// The curated designs: finished artwork with the title, side and length set live.
    case hifi, personal, analog, studioTake = "studio_take"
    /// Spindle Studio label families, drawn natively (StudioCassettes.swift).
    case archive, index, meridian, vector
    var id: String { rawValue }
    /// Printed like a shop-bought album cassette rather than written by hand.
    var isPrinted: Bool { self == .original || self == .photo }
    /// The layout of a curated design, if this is one.
    var design: LabelDesign? { LabelDesign.forStyle(self) }
    /// Spindle Studio label families.
    var isStudio: Bool { studioFamily != nil }
    var name: String {
        switch self {
        case .original: "Pre-recorded (printed)"
        case .photo: "Photo of the original cassette"
        case .classic: "Classic"
        case .stripes: "Sunset stripes"
        case .kraft: "Kraft paper"
        case .artwork: "Album art"
        case .minimal: "Printed"
        case .hifi: "Hi-Fi"
        case .personal: "Personal"
        case .analog: "Analog"
        case .studioTake: "Studio Take"
        case .archive: "Archive"
        case .index: "Index"
        case .meridian: "Meridian"
        case .vector: "Vector"
        }
    }
}

/// The hubs inside the shell (Studio): white as most cassettes had, or moulded in a colour.
enum HubColor: String, Codable, CaseIterable, Identifiable {
    case white, black, smoke, red, cobalt, gold
    var id: String { rawValue }

    var name: String {
        switch self {
        case .white: "White"
        case .black: "Black"
        case .smoke: "Smoke"
        case .red: "Red"
        case .cobalt: "Cobalt"
        case .gold: "Gold"
        }
    }

    /// Multiplied over the white hub, so its moulding and teeth still show.
    var tint: Color {
        switch self {
        case .white: .white
        case .black: Color(white: 0.22)
        case .smoke: Color(red: 0.55, green: 0.55, blue: 0.6)
        case .red: Color(red: 0.86, green: 0.2, blue: 0.18)
        case .cobalt: Color(red: 0.2, green: 0.36, blue: 0.82)
        case .gold: Color(red: 0.9, green: 0.72, blue: 0.32)
        }
    }

    var uiColor: UIColor {
        switch self {
        case .white: UIColor(white: 0.93, alpha: 1)
        case .black: UIColor(white: 0.16, alpha: 1)
        case .smoke: UIColor(red: 0.46, green: 0.46, blue: 0.5, alpha: 1)
        case .red: UIColor(red: 0.78, green: 0.16, blue: 0.14, alpha: 1)
        case .cobalt: UIColor(red: 0.16, green: 0.3, blue: 0.74, alpha: 1)
        case .gold: UIColor(red: 0.85, green: 0.66, blue: 0.27, alpha: 1)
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

/// How a home-made tape is lettered: typed, punched on a label maker or rubbed on
/// letter by letter, the ways people who cared made a tape look finished.
enum InkStyle: String, Codable, CaseIterable, Identifiable {
    /// The label-maker tapes (black and red) were retired in 1.29.93 (MB: "get rid of
    /// those"): a tape stored with either decodes as typewriter, below.
    case typewriter, rubOn
    /// The curated labels' lettering, each selectable on any label. The ballpoint's stored
    /// value is not "ballpoint": that was a pre-1.6 ink, and those tapes still read as typed.
    case precisionPrint, ballpoint = "ballpointPen", feltTip
    /// The Listening Room's serif, free on any label: set in upper and lower case as
    /// written, like a title on a quiet printed card. Since 1.29.94 it's Libre Baskerville,
    /// a sturdy book serif made for reading at small sizes (Cormorant's hairlines looked
    /// cheap at label size, and New York read the same; MB asked for another typeface).
    /// The stored value is unchanged.
    case listeningRoom
    var id: String { rawValue }

    /// Tapes from before 1.6 were handwritten (ballpoint, marker, felt-tip, pencil): they read as typed.
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = InkStyle(rawValue: raw) ?? .typewriter
    }

    var name: String {
        switch self {
        case .typewriter: "Typewriter"
        case .rubOn: "Rub-on letters"
        case .precisionPrint: "Precision print"
        case .ballpoint: "Ballpoint pen"
        case .feltTip: "Felt-tip pen"
        case .listeningRoom: "Listening Room serif"
        }
    }
    /// What the lettering reads as from across the room: its ink. A tape's own lettering
    /// colour (Studio) takes the ink's place while it's drawn.
    var color: Color {
        if let o = InkStyle.drawingOverride { return o }
        return baseColor
    }

    private var baseColor: Color {
        switch self {
        case .typewriter: Color(red: 0.11, green: 0.11, blue: 0.13)
        case .rubOn: Color(red: 0.05, green: 0.05, blue: 0.06)
        case .precisionPrint: Color(hex: 0x24272F)
        case .ballpoint: Color(hex: 0x263B67)
        case .feltTip: Color(hex: 0x272821)
        case .listeningRoom: Color(hex: 0x302C24)
        }
    }
    func font(_ size: CGFloat) -> Font {
        switch self {
        case .typewriter: .custom("AmericanTypewriter", size: size * 0.86)
        case .rubOn: .custom("HelveticaNeue-CondensedBlack", size: size * 0.92)
        case .precisionPrint: .custom(LabelFont.printBold, size: size * 0.82)
        case .ballpoint: .custom(LabelFont.hand, size: size * 1.12)
        case .feltTip: .custom(LabelFont.handBold, size: size * 1.12)
        case .listeningRoom: .custom(RoomAppearance.listeningRoom.serif, size: size * 0.82)
        }
    }
    /// Transfer sheets and the compact print only came in capitals.
    func text(_ s: String) -> String {
        switch self {
        case .typewriter, .ballpoint, .feltTip, .listeningRoom: s
        case .rubOn, .precisionPrint: s.uppercased()
        }
    }
    /// Letter spacing, as a fraction of the size.
    var tracking: CGFloat {
        switch self {
        case .typewriter: 0
        case .rubOn: 0.03
        case .precisionPrint: 0.16
        case .ballpoint, .feltTip: 0
        case .listeningRoom: 0.02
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
    var ink: InkStyle = .typewriter
    var artworkFile: String?
    /// The cover is the listener's own: a photo they picked, or one of Spindle's designs.
    /// Nil for one that came with the music (and for tapes from before this was kept).
    var ownCover: Bool?
    var created = Date()
    /// When it was last put in the deck.
    var lastPlayed: Date?
    /// The real cassette edition this tape is modelled on, if one was found.
    var original: OriginalRelease?
    /// Set once the original-cassette lookup has run, found or not.
    var originalChecked: Bool?
    /// A podcast episode recorded off the air onto this tape.
    var podcast: PodcastInfo?
    /// A Spindle Studio J-card (and spine) the tape is dressed in; nil for the usual card.
    /// Optional, so libraries and backups from before it decode as they were.
    var jcard: JCardStyle?
    /// Studio: the colour of the hubs the tape winds on; nil for the usual white.
    var hubs: HubColor?
    /// Studio: notes of your own, printed as a page of the tape's booklet.
    var linerNotes: String?
    /// Studio: colours picked freely, the case tray, spine, J-card inside, tape, window,
    /// formulation name and sounds (see `TapeLook`).
    var look: TapeLook?

    // Physical state — a tape remembers where it was left, like the real thing.
    /// Seconds of tape wound onto the side-A take-up reel.
    var wound: Double = 0
    var faceUp: Side = .a
    var reversed = false

    var sideLength: Double { minutesPerSide * 60 }
    /// Everything the printed shell, label, J-card and spine show: when it changes, pictures
    /// made of the tape are out of date.
    var lookKey: String {
        "\(title)|\(artist)|\(label.rawValue)|\(shell.rawValue)|\(ink.rawValue)|\(tapeType.rawValue)|\(minutesPerSide)|\(artworkFile ?? "")|\(jcard?.rawValue ?? "")|\(hubs?.rawValue ?? "")|\(look.map { String(describing: $0) } ?? "")"
    }
    var lengthName: String { "C\(Int((minutesPerSide * 2).rounded()))" }

    /// What's on it, in words: "12 songs", "1 song", or a podcast's running time.
    var contentsName: String {
        let n = allTracks.count
        if podcast != nil {
            let mins = Int((allTracks.reduce(0) { $0 + $1.duration } / 60).rounded())
            if mins <= 0 { return n == 1 ? "1 episode" : "\(n) episodes" }
            return mins >= 60 ? "\(mins / 60) h \(mins % 60) min" : "\(mins) min"
        }
        return n == 1 ? "1 song" : "\(n) songs"
    }

    func tracks(_ side: Side) -> [TrackRef] { side == .a ? sideA : sideB }
    func musicLength(_ side: Side) -> Double { tracks(side).reduce(0) { $0 + $1.duration } }
    var allTracks: [TrackRef] { sideA + sideB }

    /// The cover came with Apple Music, library or podcast content, so it may be shown in
    /// Spindle but not sent out of it: Apple keeps its artwork to playback and playlists.
    var hasSuppliedCover: Bool {
        artworkFile != nil && ownCover != true
            && (source != .files || podcast != nil || allTracks.contains(where: \.isLibraryItem))
    }

    /// The tape as it's exported: with Spindle's own printed cover in place of a supplied one.
    var forExport: Tape {
        guard hasSuppliedCover else { return self }
        var t = self
        t.artworkFile = nil
        return t
    }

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
