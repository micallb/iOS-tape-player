import SwiftUI
import UIKit
import SceneKit

/// The room Spindle is set in: the surface the machines and the crate stand on, the
/// light over them, the wood of the crate, the ink of the words printed on the table,
/// and how a newly made mixtape is dressed. Chosen once in Settings › Look; everything
/// that draws the room reads it from here, so another room is one more case below.
enum SpindleEnvironment: String, CaseIterable, Identifiable {
    case analogStudio, midnightHiFi
    /// Photographed rooms: a real table seen from a chair, the room behind it.
    case sundayAfternoon, tokyoTapeWorkshop, bedroom96
    /// Spindle Studio's curated rooms, photographed for portrait and landscape.
    case japaneseElectronics, recordShop
    /// A free room from the Spindle website: a walnut listening lounge in late afternoon
    /// light, with its own optional type and colours (RoomAppearance).
    case listeningRoom
    /// The same room in the evening, by the lamp: free, chosen by hand (never switched by
    /// the clock), with the same type and colours.
    case listeningRoomAfterHours
    /// Spindle Studio: a room made from the listener's own photograph (the one chosen in
    /// Settings › Look; see PersonalRooms).
    case personal

    /// Any stored value this version doesn't know, an install from before a room was ever
    /// saved (a backup or settings with no room), a retired room, and the fallback for a
    /// Studio room that isn't unlocked. The Listening Room since Analog Studio was retired.
    static let standard: SpindleEnvironment = .listeningRoom

    /// Rooms no longer offered (MB, 1.29.91: "Get rid of analog studio and midnight hi-fi
    /// as options"). Their cases stay so stored names still read, and a personal room
    /// that borrows their light keeps it; a listener who had one chosen is shown the
    /// standard room instead.
    static let retired: Set<SpindleEnvironment> = [.analogStudio, .midnightHiFi]

    /// A brand-new install only (AppSettings tells a first launch from an old install):
    /// the signature room.
    static let firstLaunch: SpindleEnvironment = .listeningRoom

    /// The two signature rooms, day and evening: one look between them.
    var isListeningRoom: Bool { self == .listeningRoom || self == .listeningRoomAfterHours }

    var id: String { rawValue }

    /// The rooms that come with Spindle, in the order Settings lists them (a personal room
    /// is listed with the listener's own).
    static let curated: [SpindleEnvironment] = [.listeningRoom, .listeningRoomAfterHours,
                                                .sundayAfternoon, .tokyoTapeWorkshop,
                                                .bedroom96, .japaneseElectronics, .recordShop]

    var name: String {
        switch self {
        case .analogStudio: "Analog Studio"
        case .midnightHiFi: "Midnight Hi-Fi"
        case .sundayAfternoon: "Sunday Afternoon"
        case .tokyoTapeWorkshop: "Tokyo Tape Workshop"
        case .bedroom96: "Bedroom ’96"
        case .japaneseElectronics: "Japanese Electronics"
        case .recordShop: "Record Shop"
        case .listeningRoom: "The Listening Room"
        case .listeningRoomAfterHours: "After Hours"
        case .personal: PersonalRooms.shared.active?.name ?? "Your room"
        }
    }

    /// A short line under the name in the room list, where a room has one.
    var subtitle: String? {
        switch self {
        case .listeningRoom: "Warm walnut · afternoon light"
        case .listeningRoomAfterHours: "Warm walnut · evening lamp"
        default: nil
        }
    }

    /// The type and colours that go with the room (Settings › Look › Room › Match room
    /// appearance), where it has its own; nil keeps Spindle's usual look.
    var appearance: RoomAppearance? {
        switch self {
        case .listeningRoom, .listeningRoomAfterHours: .listeningRoom
        default: nil
        }
    }

    /// The table as drawn: with the room's own appearance, or (switched off) the usual
    /// ivory-on-wash look the other photographed rooms use, on the same photographs.
    func tableSurface(matched: Bool) -> TableSurface {
        guard !matched, isListeningRoom else { return surface }
        var s = surface
        s.ink = Color(hex: 0xF6EFE3)
        s.chipEdge = Color(hex: 0xE2D3BF).opacity(0.22)
        s.accent = Color(red: 0.9, green: 0.63, blue: 0.33)
        return s
    }

    // MARK: The table

    var surface: TableSurface {
        switch self {
        case .analogStudio:
            TableSurface(texture: "env_analog_studio",
                         base: Color(red: 0.9, green: 0.85, blue: 0.78),
                         ink: Color(red: 0.16, green: 0.13, blue: 0.11),
                         isLight: true,
                         chip: Color(red: 0.16, green: 0.13, blue: 0.11).opacity(0.07),
                         chipEdge: Color(red: 0.16, green: 0.13, blue: 0.11).opacity(0.16),
                         row: Color.black.opacity(0.72),
                         accent: Color(red: 0.73, green: 0.29, blue: 0.2),
                         shadow: 0.42,
                         inkFloor: 0.3, inkScale: 0.75)
        case .midnightHiFi:
            TableSurface(texture: "env_midnight_hifi",
                         base: Color(red: 0.14, green: 0.16, blue: 0.2),
                         ink: Color(red: 0.95, green: 0.93, blue: 0.89),
                         isLight: false,
                         chip: Color.black.opacity(0.35),
                         chipEdge: Color.white.opacity(0.12),
                         row: Color.black.opacity(0.3),
                         accent: Color(red: 0.84, green: 0.58, blue: 0.27),
                         shadow: 0.6,
                         inkFloor: 0.12, inkScale: 0.9)
        case .sundayAfternoon:
            // A walnut table by a window: ivory words, a dark wash behind the bright room.
            TableSurface(texture: nil,
                         base: Color(red: 0.4, green: 0.22, blue: 0.12),
                         ink: Color(hex: 0xF7F0E4),
                         isLight: false,
                         chip: Color.black.opacity(0.32),
                         chipEdge: Color(hex: 0xD8C6B4).opacity(0.22),
                         row: Color.black.opacity(0.32),
                         accent: Color(red: 0.9, green: 0.63, blue: 0.33),
                         shadow: 0.5,
                         inkFloor: 0.14, inkScale: 0.88,
                         plates: RoomPlates(name: "sunday_afternoon"),
                         topWash: .black, washStrength: 0.6, washEnd: 0.32)
        case .tokyoTapeWorkshop:
            // A sage cutting mat on a workbench: ivory words, a lighter wash (the mat is darker).
            TableSurface(texture: nil,
                         base: Color(red: 0.34, green: 0.41, blue: 0.29),
                         ink: Color(hex: 0xF6F1E7),
                         isLight: false,
                         chip: Color.black.opacity(0.3),
                         chipEdge: Color(hex: 0xD5DBCA).opacity(0.24),
                         row: Color.black.opacity(0.3),
                         accent: Color(red: 0.93, green: 0.6, blue: 0.32),
                         shadow: 0.45,
                         inkFloor: 0.14, inkScale: 0.88,
                         plates: RoomPlates(name: "tokyo_tape_workshop"),
                         topWash: .black, washStrength: 0.5, washEnd: 0.3)
        case .bedroom96:
            // A birch desk in daylight: charcoal words, a pale wash behind the bright room.
            TableSurface(texture: nil,
                         base: Color(red: 0.76, green: 0.51, blue: 0.32),
                         ink: Color(hex: 0x272727),
                         isLight: true,
                         chip: Color(hex: 0x272727).opacity(0.08),
                         chipEdge: Color(hex: 0x49403B).opacity(0.2),
                         row: Color.black.opacity(0.72),
                         accent: Color(red: 0.7, green: 0.27, blue: 0.18),
                         shadow: 0.42,
                         inkFloor: 0.32, inkScale: 0.72,
                         plates: RoomPlates(name: "bedroom_96"),
                         topWash: Color(hex: 0xF6EEE2), washStrength: 0.6, washEnd: 0.32)
        case .japaneseElectronics:
            // A walnut desk in late daylight under a pale wall: ivory words, a soft dark
            // wash at the top so the toolbar reads over the wall and the window.
            TableSurface(texture: nil,
                         base: Color(red: 0.36, green: 0.2, blue: 0.11),
                         ink: Color(hex: 0xF6EFE3),
                         isLight: false,
                         chip: Color.black.opacity(0.32),
                         chipEdge: Color(hex: 0xE2D3BF).opacity(0.22),
                         row: Color.black.opacity(0.32),
                         accent: Color(red: 0.86, green: 0.62, blue: 0.36),
                         shadow: 0.48,
                         inkFloor: 0.14, inkScale: 0.88,
                         plates: RoomPlates(name: "japanese_electronics", sizes: RoomPlates.studioSizes),
                         topWash: .black, washStrength: 0.55, washEnd: 0.3)
        case .recordShop:
            // A dark shop counter under tungsten lamps: warm ivory words; the room behind
            // is already dark, so only a light wash.
            TableSurface(texture: nil,
                         base: Color(red: 0.24, green: 0.12, blue: 0.06),
                         ink: Color(hex: 0xF7ECDB),
                         isLight: false,
                         chip: Color.black.opacity(0.36),
                         chipEdge: Color(hex: 0xE6C9A2).opacity(0.22),
                         row: Color.black.opacity(0.34),
                         accent: Color(red: 0.95, green: 0.62, blue: 0.3),
                         shadow: 0.55,
                         inkFloor: 0.14, inkScale: 0.88,
                         plates: RoomPlates(name: "record_shop", sizes: RoomPlates.studioSizes),
                         topWash: .black, washStrength: 0.35, washEnd: 0.26)
        case .listeningRoom:
            // A walnut worktop under a warm plaster wall: parchment words (the website's
            // dark-panel companions), a soft dark wash over the bright wall at the top
            // only, ending where the worktop begins (about a quarter of the way down).
            TableSurface(texture: nil,
                         base: Color(hex: 0x503224),
                         ink: RoomAppearance.listeningRoom.onDark,
                         isLight: false,
                         chip: Color.black.opacity(0.32),
                         chipEdge: RoomAppearance.listeningRoom.onDarkSecondary.opacity(0.26),
                         row: Color.black.opacity(0.34),
                         accent: RoomAppearance.listeningRoom.onDarkSage,
                         shadow: 0.5,
                         inkFloor: 0.16, inkScale: 0.86,
                         plates: RoomPlates(name: "listening_room", sizes: RoomPlates.listeningRoomSizes),
                         topWash: .black, washStrength: 0.5, washEnd: 0.3)
        case .listeningRoomAfterHours:
            // The evening room: a darker walnut under a lamp-lit wall. The wall is already
            // dim, so a lighter wash; the open screens' plates are framed in from the
            // bottom so the worktop's back edge sits high, under the machines' feet.
            TableSurface(texture: nil,
                         base: Color(hex: 0x3B281D),
                         ink: RoomAppearance.listeningRoom.onDark,
                         isLight: false,
                         chip: Color.black.opacity(0.34),
                         chipEdge: RoomAppearance.listeningRoom.onDarkSecondary.opacity(0.26),
                         row: Color.black.opacity(0.36),
                         accent: RoomAppearance.listeningRoom.onDarkSage,
                         shadow: 0.56,
                         inkFloor: 0.16, inkScale: 0.86,
                         plates: RoomPlates(name: "listening_room_after_hours", sizes: RoomPlates.afterHoursSizes,
                                            framing: RoomPlates.afterHoursFraming),
                         topWash: .black, washStrength: 0.38, washEnd: 0.28)
        case .personal:
            PersonalRooms.shared.active?.surface ?? SpindleEnvironment.standard.surface
        }
    }

    // MARK: The crate

    /// The crate's wood (Skin, flat grain running across); the drawn pine if it's missing.
    var crateWood: String {
        switch self {
        case .analogStudio: "crate_walnut"
        case .midnightHiFi, .tokyoTapeWorkshop: "crate_smoked_ash"
        case .sundayAfternoon, .bedroom96: "crate_walnut"
        case .japaneseElectronics: "crate_pale_ash"
        case .recordShop: "crate_dark_walnut"
        // The website's warm mid-century walnut: Spindle's own walnut grain matches it,
        // so the crate is walnut here whatever the Studio crate editor allows.
        case .listeningRoom, .listeningRoomAfterHours: "crate_walnut"
        case .personal: PersonalRooms.shared.active?.lightFrom.crateWood ?? SpindleEnvironment.standard.crateWood
        }
    }

    // MARK: The light

    var lighting: StageLighting {
        switch self {
        case .analogStudio:
            // A big soft window up to the left on a bright room: a neutral-warm key, a
            // generous fill so nothing goes muddy, shadows that ground without staining.
            StageLighting(key: 830, keyColor: UIColor(red: 1, green: 0.97, blue: 0.93, alpha: 1),
                          shadow: 0.36,
                          rim: 220, rimColor: UIColor(red: 0.94, green: 0.95, blue: 1, alpha: 1),
                          fill: 140, fillColor: UIColor(red: 1, green: 0.98, blue: 0.95, alpha: 1),
                          room: 0.92, clearPlastic: 0.88)
        case .midnightHiFi:
            // A darker room: the same soft key, a stronger cool rim so black machines keep
            // their outline against the slate, and a little less fill.
            StageLighting(key: 800, keyColor: UIColor(red: 1, green: 0.95, blue: 0.88, alpha: 1),
                          shadow: 0.5,
                          rim: 340, rimColor: UIColor(red: 0.86, green: 0.9, blue: 1, alpha: 1),
                          fill: 115, fillColor: UIColor(red: 0.92, green: 0.94, blue: 1, alpha: 1),
                          room: 0.9)
        // The photographed rooms are lit from a window or lamp up to the right, so their
        // machines' shadows fall to the left like the room's own. Starting estimates from
        // the photographs (asset-manifest.json), not measurements: tune on the device.
        case .sundayAfternoon:
            // Soft window light around 4800 K, warm neutral fill about half the key.
            StageLighting(key: 820, keyColor: UIColor(red: 1, green: 0.93, blue: 0.85, alpha: 1),
                          shadow: 0.42,
                          rim: 200, rimColor: UIColor(red: 0.96, green: 0.95, blue: 0.98, alpha: 1),
                          fill: 150, fillColor: UIColor(red: 1, green: 0.96, blue: 0.9, alpha: 1),
                          room: 0.9, keyFromRight: true)
        case .tokyoTapeWorkshop:
            // A warm task lamp around 4600 K; cooler, stronger fill from the window to the left.
            StageLighting(key: 790, keyColor: UIColor(red: 1, green: 0.91, blue: 0.82, alpha: 1),
                          shadow: 0.38,
                          rim: 240, rimColor: UIColor(red: 0.88, green: 0.93, blue: 1, alpha: 1),
                          fill: 175, fillColor: UIColor(red: 0.94, green: 0.97, blue: 1, alpha: 1),
                          room: 0.9, keyFromRight: true)
        case .bedroom96:
            // Daylight around 5000 K on a pale desk: neutral fill, no purple cast.
            StageLighting(key: 830, keyColor: UIColor(red: 1, green: 0.95, blue: 0.89, alpha: 1),
                          shadow: 0.4,
                          rim: 200, rimColor: UIColor(red: 0.97, green: 0.97, blue: 1, alpha: 1),
                          fill: 150, fillColor: UIColor(red: 1, green: 0.98, blue: 0.95, alpha: 1),
                          room: 0.92, clearPlastic: 0.88, keyFromRight: true)
        // The Studio rooms (asset manifest): starting values to tune on the device.
        case .japaneseElectronics:
            // Neutral-warm daylight from the window on the left, a warm desk lamp as fill.
            StageLighting(key: 810, keyColor: UIColor(red: 1, green: 0.95, blue: 0.88, alpha: 1),
                          shadow: 0.42,
                          rim: 210, rimColor: UIColor(red: 0.94, green: 0.95, blue: 1, alpha: 1),
                          fill: 150, fillColor: UIColor(red: 1, green: 0.91, blue: 0.8, alpha: 1),
                          room: 0.9)
        case .recordShop:
            // Tungsten lamps (about 3000 K) in a dark, soft room: a warm key from the lamp
            // up to the left, a warm rim so dark machines keep their edges, a low fill.
            StageLighting(key: 760, keyColor: UIColor(red: 1, green: 0.86, blue: 0.69, alpha: 1),
                          shadow: 0.5,
                          rim: 280, rimColor: UIColor(red: 1, green: 0.86, blue: 0.72, alpha: 1),
                          fill: 115, fillColor: UIColor(red: 1, green: 0.88, blue: 0.75, alpha: 1),
                          room: 0.84)
        case .listeningRoom:
            // Late afternoon sun through the blinds up to the right (about 4200 K) and an
            // amber lamp on the left as a low fill. The key is kept only a little warm so
            // aluminium faces stay silver and tapes keep their colours; soft shadows,
            // falling left like the room's own. A starting point to tune on the Duo.
            StageLighting(key: 800, keyColor: UIColor(red: 1, green: 0.92, blue: 0.83, alpha: 1),
                          shadow: 0.4,
                          rim: 210, rimColor: UIColor(red: 0.97, green: 0.95, blue: 0.97, alpha: 1),
                          fill: 150, fillColor: UIColor(red: 1, green: 0.9, blue: 0.78, alpha: 1),
                          room: 0.88, keyFromRight: true)
        case .listeningRoomAfterHours:
            // The lamp up to the right: a little lower and warmer key, less fill so the
            // machines keep their shape, a stronger neutral rim so black hardware keeps its
            // edges. Kept off orange so displays and silver stay true. Tune on the Duo.
            StageLighting(key: 745, keyColor: UIColor(red: 1, green: 0.87, blue: 0.73, alpha: 1),
                          shadow: 0.47,
                          rim: 255, rimColor: UIColor(red: 0.97, green: 0.94, blue: 0.92, alpha: 1),
                          fill: 125, fillColor: UIColor(red: 1, green: 0.91, blue: 0.83, alpha: 1),
                          room: 0.83, keyFromRight: true)
        case .personal:
            PersonalRooms.shared.active?.lightFrom.lighting ?? SpindleEnvironment.standard.lighting
        }
    }

    // MARK: New mixtapes

    /// How a newly made mixtape is dressed. Only the default: every shell, label and
    /// lettering stays free to choose, and tapes already made are never changed.
    var newMixtapeShell: ShellStyle {
        switch self {
        case .analogStudio, .sundayAfternoon, .bedroom96, .japaneseElectronics, .listeningRoom, .listeningRoomAfterHours: return .clear
        case .midnightHiFi, .tokyoTapeWorkshop, .recordShop: return .smoke
        case .personal: return (PersonalRooms.shared.active?.lightFrom ?? .standard).newMixtapeShell
        }
    }
    var newMixtapeLabel: LabelStyle { .classic }
    var newMixtapeInk: InkStyle { .typewriter }
}

/// The surface everything stands on, and how words and small controls printed straight
/// on it are coloured so they read on it.
struct TableSurface {
    /// The photograph of the surface (Skin), aspect-filled, never stretched.
    var texture: String?
    /// Shown under the photograph, and instead of it if it's missing.
    var base: Color
    /// Words and symbols on the table.
    var ink: Color
    var isLight: Bool
    /// The round buttons and fields on the table.
    var chip: Color
    var chipEdge: Color
    /// Behind a row of the plain list, so its white words read on any surface.
    var row: Color
    var accent: Color
    /// How dark a machine's shadow on the table is.
    var shadow: Double
    /// How the faint ink levels are raised on this surface (strength = floor + scale ×
    /// level), so captions keep their contrast on it.
    var inkFloor: Double = 0
    var inkScale: Double = 1
    /// A photographed room instead of a flat texture: one plate per screen shape.
    var plates: RoomPlates? = nil
    /// A soft wash down from the top edge, so words over a bright wall or window read; it
    /// fades out by `washEnd` of the height.
    var topWash: Color? = nil
    var washStrength: Double = 0
    var washEnd: Double = 0.3

    /// The dark felt Spindle had before rooms: kept for the sheets that open over the
    /// player (a case and booklet, liner notes), which stay dark in every room.
    static let felt = TableSurface(texture: nil, base: Color(red: 0.075, green: 0.075, blue: 0.085),
                                   ink: .white, isLight: false,
                                   chip: Color.black.opacity(0.35), chipEdge: Color.white.opacity(0.12),
                                   row: Color.black.opacity(0.25), accent: .orange, shadow: 0.6)
}

/// The lights of a 3D stage (see Objects3D.baseScene).
struct StageLighting {
    var key: CGFloat
    var keyColor: UIColor
    var shadow: CGFloat
    var rim: CGFloat
    var rimColor: UIColor
    var fill: CGFloat
    var fillColor: UIColor
    /// Strength of the room reflected in glossy parts.
    var room: CGFloat
    /// How bright clear plastic (cases, clear shells) is drawn: a little under full on a
    /// light table, where its lit edges would otherwise burn out to white.
    var clearPlastic: CGFloat = 1
    /// The key light comes from up to the right (shadows fall left) rather than the left.
    var keyFromRight = false
}

/// The photographs of one room, one per screen shape (Skin, "<name>_cover", "_portrait",
/// "_landscape"), or one picture of the listener's own for every shape. The one whose
/// shape is nearest the space it fills is used, aspect-filled from the top so the back
/// edge of the table stays high and the table runs to the bottom.
struct RoomPlates: Equatable {
    let name: String
    /// The shapes photographed, with each picture's pixel size.
    var sizes: [Shape: CGSize] = RoomPlates.standardSizes
    /// A personal room's own picture (the same for every shape), and how it's framed.
    var file: URL? = nil
    var framing: [Shape: PlateFraming] = [:]

    enum Shape: String, CaseIterable, Codable {
        case cover, portrait, landscape

        /// The proportions of the space each shape is for (cover screen, upright inner
        /// screen, wide inner screen).
        var aspect: CGSize {
            switch self {
            case .cover: CGSize(width: 1440, height: 3120)
            case .portrait: CGSize(width: 2100, height: 3000)
            case .landscape: CGSize(width: 3000, height: 2100)
            }
        }

        var name: String {
            switch self {
            case .cover: "Closed (cover screen)"
            case .portrait: "Open, upright"
            case .landscape: "Open, wide"
            }
        }
    }

    /// The free rooms' photographs (asset-manifest.json).
    static let standardSizes: [Shape: CGSize] = [
        .cover: CGSize(width: 1440, height: 3120),
        .portrait: CGSize(width: 2100, height: 3000),
        .landscape: CGSize(width: 3000, height: 2100),
    ]
    /// The Studio rooms: an upright and a wide plate (the cover screen uses the upright).
    static let studioSizes: [Shape: CGSize] = [
        .portrait: CGSize(width: 1024, height: 1536),
        .landscape: CGSize(width: 1536, height: 1024),
    ]
    /// The Listening Room: an upright plate and a squarer wide one (the cover screen uses
    /// the upright; the wide one suits the open Duo's nearly square inner screen).
    static let listeningRoomSizes: [Shape: CGSize] = [
        .cover: CGSize(width: 941, height: 1672),
        .portrait: CGSize(width: 1024, height: 1536),
        .landscape: CGSize(width: 1448, height: 1086),
    ]
    /// After Hours: its own cover-screen plate, and upright and wide plates whose worktop
    /// edge is lower in the picture (about 39% and 42% down).
    static let afterHoursSizes: [Shape: CGSize] = listeningRoomSizes
    /// After Hours' open screens: filled from the bottom and zoomed in a little (a bounded
    /// 1.2), so the worktop's back edge lands near 27% and 30% of the height, above where
    /// the crate and machine stand, rather than leaving them in front of the wall. Never
    /// stretched; the cover plate fills from the top as it comes.
    static let afterHoursFraming: [Shape: PlateFraming] = [
        .portrait: PlateFraming(zoom: 1.2, focusX: 0.5, focusY: 1),
        .landscape: PlateFraming(zoom: 1.2, focusX: 0.5, focusY: 1),
    ]

    func file(_ shape: Shape) -> String { "\(name)_\(shape.rawValue)" }

    func pixels(_ shape: Shape) -> CGSize { sizes[shape] ?? sizes.values.first ?? shape.aspect }

    /// The plate nearest in shape to a space (by aspect ratio, compared as a ratio), from
    /// the shapes this room has.
    func shape(for size: CGSize) -> Shape {
        let have = Shape.allCases.filter { sizes[$0] != nil }
        guard size.width > 0, size.height > 0, !have.isEmpty else { return have.first ?? .portrait }
        let r = log(size.height / size.width)
        func d(_ s: Shape) -> CGFloat { abs(log(s.aspect.height / s.aspect.width) - r) }
        return have.min { d($0) < d($1) } ?? .portrait
    }

    /// The shape it is next to: what folding or unfolding is likely to need next.
    func neighbour(_ shape: Shape) -> Shape? {
        let want: Shape = shape == .portrait ? .cover : .portrait
        if sizes[want] != nil, want != shape { return want }
        return Shape.allCases.first { $0 != shape && sizes[$0] != nil }
    }
}

/// How a personal room's picture sits in one screen shape: how far it's zoomed in past
/// filling the space, and which point of the picture is kept at the middle.
struct PlateFraming: Codable, Equatable {
    /// 1 fills the space exactly; up to 3.
    var zoom: CGFloat = 1
    /// The picture's point (fractions, top-left origin) aimed at the space's centre.
    var focusX: CGFloat = 0.5
    var focusY: CGFloat = 0.45

    static let standard = PlateFraming()

    /// Where to draw a picture of `image` size so it fills `space` at this framing: never
    /// leaving a gap at any edge.
    func rect(image: CGSize, in space: CGSize) -> CGRect {
        guard image.width > 0, image.height > 0 else { return CGRect(origin: .zero, size: space) }
        let z = min(3, max(1, zoom))
        let k = max(space.width / image.width, space.height / image.height) * z
        let w = image.width * k, h = image.height * k
        var x = space.width / 2 - min(1, max(0, focusX)) * w
        var y = space.height / 2 - min(1, max(0, focusY)) * h
        x = min(0, max(space.width - w, x))
        y = min(0, max(space.height - h, y))
        return CGRect(x: x, y: y, width: w, height: h)
    }
}

// MARK: - Handing it down the view tree

private struct SpindleEnvironmentKey: EnvironmentKey {
    static let defaultValue = SpindleEnvironment.standard
}

private struct TableSurfaceKey: EnvironmentKey {
    static let defaultValue = TableSurface.felt
}

extension EnvironmentValues {
    /// The room chosen in Settings (lights and crate wood in 3D).
    var spindleEnvironment: SpindleEnvironment {
        get { self[SpindleEnvironmentKey.self] }
        set { self[SpindleEnvironmentKey.self] = newValue }
    }

    /// The surface the current view is drawn on. The dark felt unless a view is set on
    /// the room's table (RootView), so sheets and anything not on the table keep their look.
    var tableSurface: TableSurface {
        get { self[TableSurfaceKey.self] }
        set { self[TableSurfaceKey.self] = newValue }
    }
}

extension View {
    /// Draw this on the room's table: its background, and ink for words on it.
    func onTable(_ env: SpindleEnvironment, matched: Bool = true) -> some View {
        environment(\.spindleEnvironment, env)
            .environment(\.tableSurface, env.tableSurface(matched: matched))
            .environment(\.roomAppearance, matched ? env.appearance : nil)
            .environment(\.stageLook, StudioLook.shared.stage(for: env))
    }

    /// Back on the dark felt (for sheets over the table).
    func onFelt() -> some View {
        environment(\.tableSurface, .felt)
    }
}

/// Ink for words and symbols printed straight on the table. `level` is how strong it
/// is on the dark felt (what `.white.opacity(level)` was); each room raises the faint
/// levels as its surface needs, so captions still read.
struct TableInk: ShapeStyle {
    var level: Double = 1

    func resolve(in environment: EnvironmentValues) -> Color {
        let s = environment.tableSurface
        return s.ink.opacity(min(1, s.inkFloor + s.inkScale * level))
    }
}

extension ShapeStyle where Self == TableInk {
    static func tableInk(_ level: Double = 1) -> TableInk { TableInk(level: level) }
}

// MARK: - 3D

extension Objects3D {
    /// The room's own crate wood.
    @MainActor static func crateWood(for env: SpindleEnvironment) -> UIImage {
        crateTexture(env.crateWood)
    }

    static let woodMaterialName = "spindle.wood"
    static let clearMaterialName = "spindle.clear"
    /// The room's level for clear plastic made from now on (set by apply).
    static var clearPlasticLevel: CGFloat = SpindleEnvironment.standard.lighting.clearPlastic

    /// Light a stage built by baseScene for a room as it comes (no Studio adjustments).
    @MainActor static func apply(_ env: SpindleEnvironment, to scene: SCNScene?) {
        apply(StageLook.plain(env), to: scene)
    }
}
