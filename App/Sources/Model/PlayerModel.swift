import SwiftUI

/// How a player is built, which decides its face layout.
enum PlayerFamily: String, CaseIterable {
    case portable, boombox, homeDeck
    var name: String {
        switch self {
        case .portable: "Portables"
        case .boombox: "Boomboxes"
        case .homeDeck: "Home decks"
        }
    }
    /// One of them, for a caption: "1979 · portable player".
    var single: String {
        switch self {
        case .portable: "portable player"
        case .boombox: "boombox"
        case .homeDeck: "home deck"
        }
    }
}

enum BodyMaterial { case brushed, anodized, plastic, gloss, chrome, rubber, translucent }
enum KeyStyle { case metal, chrome, plastic, rubber, round }
enum MeterKind { case none, needles, leds }
enum DisplayKind { case maskingTape, vfd, lcd }

/// A cassette player you can pick as your deck: Spindle's own designs, in the spirit of
/// the eras they come from, with no real maker's names, badges or model numbers.
struct PlayerModel: Identifiable, Equatable {
    let id: String
    /// Our name for it.
    let name: String
    let year: Int
    let family: PlayerFamily
    let material: BodyMaterial
    let body: Color
    /// Second tone: a lower band, a meter panel or the speaker baffle.
    let band: Color
    let bandMaterial: BodyMaterial
    let accent: Color
    let keyStyle: KeyStyle
    let keyColor: Color
    var keysOnTop = false
    var meters: MeterKind = .none
    var counter = false
    var hotline = false
    var radio = false
    var display: DisplayKind = .maskingTape
    /// Model number printed on the face.
    let code: String
    var caption = "STEREO CASSETTE PLAYER"
    /// Optional photographic texture for the body in Resources/Skin.
    var skin: String? = nil
    /// One of the Spindle Studio collection (see StudioCatalog).
    var isStudio = false

    static func == (a: PlayerModel, b: PlayerModel) -> Bool { a.id == b.id }

    var isDark: Bool { body.luminance < 0.45 }
    var bandIsDark: Bool { band.luminance < 0.45 }
    var engraving: Color { isDark ? Color.white.opacity(0.82) : Color.black.opacity(0.74) }
    var keyLegend: Color { keyColor.luminance < 0.5 ? Color.white.opacity(0.85) : Color.black.opacity(0.72) }
    var bodySkinName: String { skin ?? "player_\(id)" }

    static let defaultID = "hotline79"

    static func find(_ id: String) -> PlayerModel {
        all.first { $0.id == id } ?? all[0]
    }

    /// The free players (all twenty), and the Studio collection.
    static var free: [PlayerModel] { all.filter { !$0.isStudio } }
    static var studio: [PlayerModel] { all.filter(\.isStudio) }

    static let all: [PlayerModel] = [
        // MARK: Portables
        PlayerModel(id: "hotline79", name: "Hotline", year: 1979,
                    family: .portable, material: .brushed,
                    body: Color(red: 0.83, green: 0.84, blue: 0.86), band: Color(red: 0.2, green: 0.34, blue: 0.62), bandMaterial: .anodized,
                    accent: Color(red: 0.97, green: 0.47, blue: 0.1), keyStyle: .metal, keyColor: Color(white: 0.85),
                    keysOnTop: true, hotline: true, code: "P-100", caption: "STEREO CASSETTE PLAYER · TWO HEADPHONES", skin: "deck_silver"),
        PlayerModel(id: "pocket81", name: "Pocket II", year: 1981,
                    family: .portable, material: .brushed,
                    body: Color(red: 0.8, green: 0.8, blue: 0.82), band: Color(white: 0.12), bandMaterial: .plastic,
                    accent: Color(red: 0.86, green: 0.12, blue: 0.12), keyStyle: .chrome, keyColor: Color(white: 0.86),
                    code: "P-110", skin: "deck_silver"),
        PlayerModel(id: "ten83", name: "Ten", year: 1983,
                    family: .portable, material: .anodized,
                    body: Color(red: 0.62, green: 0.1, blue: 0.11), band: Color(white: 0.1), bandMaterial: .plastic,
                    accent: Color(white: 0.92), keyStyle: .chrome, keyColor: Color(white: 0.85),
                    code: "P-120", caption: "CASSETTE-SIZE STEREO PLAYER"),
        PlayerModel(id: "gold83", name: "Gold Drive", year: 1983,
                    family: .portable, material: .anodized,
                    body: Color(red: 0.82, green: 0.72, blue: 0.5), band: Color(red: 0.24, green: 0.19, blue: 0.14), bandMaterial: .anodized,
                    accent: Color(red: 0.8, green: 0.16, blue: 0.1), keyStyle: .metal, keyColor: Color(red: 0.9, green: 0.82, blue: 0.62),
                    code: "P-130", caption: "DIRECT DRIVE · QUARTZ LOCKED"),
        PlayerModel(id: "sports84", name: "Sports", year: 1984,
                    family: .portable, material: .plastic,
                    body: Color(red: 0.98, green: 0.79, blue: 0.08), band: Color(white: 0.2), bandMaterial: .rubber,
                    accent: Color(red: 0.86, green: 0.14, blue: 0.1), keyStyle: .rubber, keyColor: Color(white: 0.24),
                    code: "P-140", caption: "WATER-RESISTANT · STEREO", skin: "deck_sport"),
        PlayerModel(id: "fieldpro84", name: "Field Pro", year: 1984,
                    family: .portable, material: .plastic,
                    body: Color(white: 0.13), band: Color(white: 0.2), bandMaterial: .plastic,
                    accent: Color(red: 0.9, green: 0.15, blue: 0.12), keyStyle: .plastic, keyColor: Color(white: 0.32),
                    meters: .leds, counter: true, code: "P-150", caption: "PROFESSIONAL STEREO CASSETTE RECORDER"),
        PlayerModel(id: "mirror85", name: "Mirror", year: 1985,
                    family: .portable, material: .chrome,
                    body: Color(white: 0.86), band: Color(white: 0.16), bandMaterial: .gloss,
                    accent: Color(red: 0.2, green: 0.48, blue: 0.95), keyStyle: .chrome, keyColor: Color(white: 0.9),
                    code: "P-160"),
        PlayerModel(id: "reporter80", name: "Reporter", year: 1980,
                    family: .portable, material: .brushed,
                    body: Color(red: 0.8, green: 0.8, blue: 0.79), band: Color(white: 0.1), bandMaterial: .plastic,
                    accent: Color(red: 0.95, green: 0.55, blue: 0.1), keyStyle: .metal, keyColor: Color(white: 0.84),
                    meters: .needles, counter: true, code: "P-170", caption: "STEREO CASSETTE RECORDER · METAL", skin: "deck_silver"),
        PlayerModel(id: "titanium89", name: "Titanium", year: 1989,
                    family: .portable, material: .anodized,
                    body: Color(red: 0.5, green: 0.5, blue: 0.52), band: Color(red: 0.78, green: 0.66, blue: 0.42), bandMaterial: .anodized,
                    accent: Color(red: 0.85, green: 0.7, blue: 0.4), keyStyle: .metal, keyColor: Color(white: 0.7),
                    code: "P-180", caption: "QUARTZ DIRECT DRIVE · AUTO REVERSE", skin: "deck_graphite"),
        PlayerModel(id: "slim91", name: "Slim", year: 1991,
                    family: .portable, material: .anodized,
                    body: Color(red: 0.86, green: 0.83, blue: 0.76), band: Color(red: 0.7, green: 0.67, blue: 0.6), bandMaterial: .brushed,
                    accent: Color(red: 0.15, green: 0.62, blue: 0.4), keyStyle: .chrome, keyColor: Color(white: 0.88),
                    display: .lcd, code: "P-190", caption: "ULTRA SLIM · AUTO REVERSE", skin: "deck_pearl"),
        PlayerModel(id: "clear98", name: "Translucent", year: 1998,
                    family: .portable, material: .translucent,
                    body: Color(red: 0.25, green: 0.45, blue: 0.88), band: Color(red: 0.75, green: 0.78, blue: 0.84), bandMaterial: .chrome,
                    accent: Color(red: 0.95, green: 0.9, blue: 0.3), keyStyle: .plastic, keyColor: Color(red: 0.78, green: 0.8, blue: 0.86),
                    display: .lcd, code: "P-200", caption: "DEEP BASS · AUTO REVERSE"),
        PlayerModel(id: "first87", name: "First", year: 1987,
                    family: .portable, material: .plastic,
                    body: Color(red: 0.86, green: 0.13, blue: 0.12), band: Color(red: 0.12, green: 0.3, blue: 0.72), bandMaterial: .plastic,
                    accent: Color(red: 1, green: 0.8, blue: 0.08), keyStyle: .round, keyColor: Color(red: 1, green: 0.8, blue: 0.08),
                    code: "P-210", caption: "CASSETTE PLAYER"),
        PlayerModel(id: "playroom80", name: "Playroom", year: 1980,
                    family: .portable, material: .plastic,
                    body: Color(red: 0.92, green: 0.86, blue: 0.72), band: Color(red: 0.42, green: 0.27, blue: 0.15), bandMaterial: .plastic,
                    accent: Color(red: 0.95, green: 0.48, blue: 0.1), keyStyle: .round, keyColor: Color(red: 0.95, green: 0.48, blue: 0.1),
                    code: "B-300", caption: "TAPE RECORDER"),

        // MARK: Boomboxes
        PlayerModel(id: "chrome80", name: "Chrome Blaster", year: 1980,
                    family: .boombox, material: .brushed,
                    body: Color(red: 0.8, green: 0.8, blue: 0.82), band: Color(white: 0.1), bandMaterial: .plastic,
                    accent: Color(red: 1, green: 0.62, blue: 0.15), keyStyle: .metal, keyColor: Color(white: 0.85),
                    meters: .needles, radio: true, code: "B-310", caption: "STEREO RADIO CASSETTE RECORDER", skin: "deck_silver"),
        PlayerModel(id: "giant83", name: "Twin Giant", year: 1983,
                    family: .boombox, material: .brushed,
                    body: Color(red: 0.62, green: 0.63, blue: 0.65), band: Color(white: 0.08), bandMaterial: .plastic,
                    accent: Color(red: 0.95, green: 0.2, blue: 0.15), keyStyle: .metal, keyColor: Color(white: 0.8),
                    meters: .leds, radio: true, code: "B-320", caption: "4-SPEAKER STEREO SYSTEM", skin: "deck_graphite"),
        PlayerModel(id: "street85", name: "Street", year: 1985,
                    family: .boombox, material: .gloss,
                    body: Color(white: 0.07), band: Color(white: 0.78), bandMaterial: .chrome,
                    accent: Color(red: 0.98, green: 0.25, blue: 0.45), keyStyle: .chrome, keyColor: Color(white: 0.85),
                    meters: .leds, radio: true, display: .vfd, code: "B-330", caption: "STEREO RADIO CASSETTE · GRAPHIC EQ"),
        PlayerModel(id: "bass93", name: "Bass", year: 1993,
                    family: .boombox, material: .plastic,
                    body: Color(white: 0.15), band: Color(white: 0.22), bandMaterial: .rubber,
                    accent: Color(red: 0.1, green: 0.72, blue: 0.92), keyStyle: .rubber, keyColor: Color(white: 0.3),
                    meters: .leds, display: .lcd, code: "B-340", caption: "BASS BOOST · STEREO"),

        // MARK: Home decks
        PlayerModel(id: "dragon82", name: "Azimuth", year: 1982,
                    family: .homeDeck, material: .anodized,
                    body: Color(white: 0.11), band: Color(white: 0.05), bandMaterial: .gloss,
                    accent: Color(red: 1, green: 0.68, blue: 0.18), keyStyle: .plastic, keyColor: Color(white: 0.2),
                    meters: .leds, counter: true, display: .vfd, code: "D-400", caption: "AUTO AZIMUTH · 3 HEAD"),
        PlayerModel(id: "silver79", name: "Silver Deck", year: 1979,
                    family: .homeDeck, material: .brushed,
                    body: Color(red: 0.82, green: 0.82, blue: 0.83), band: Color(white: 0.08), bandMaterial: .gloss,
                    accent: Color(red: 0.25, green: 0.85, blue: 0.5), keyStyle: .metal, keyColor: Color(white: 0.86),
                    meters: .needles, counter: true, code: "D-410", caption: "STEREO CASSETTE DECK · DIRECT DRIVE", skin: "deck_silver"),
        PlayerModel(id: "es88", name: "Reference", year: 1988,
                    family: .homeDeck, material: .anodized,
                    body: Color(white: 0.16), band: Color(white: 0.07), bandMaterial: .gloss,
                    accent: Color(red: 0.86, green: 0.72, blue: 0.42), keyStyle: .plastic, keyColor: Color(white: 0.26),
                    meters: .leds, counter: true, display: .vfd, code: "D-420", caption: "3 HEAD · CLOSED LOOP DUAL CAPSTAN"),

        // MARK: Spindle Studio
        // Original designs (Studio asset package), each with its own measured door, keys
        // and relief; nothing taken from a real product.
        PlayerModel(id: "s85", name: "S-85 Silver", year: 1985,
                    family: .portable, material: .brushed,
                    body: Color(red: 0.74, green: 0.73, blue: 0.71), band: Color(red: 0.62, green: 0.61, blue: 0.6), bandMaterial: .brushed,
                    accent: Color(red: 0.2, green: 0.2, blue: 0.22), keyStyle: .metal, keyColor: Color(white: 0.72),
                    code: "S-85", caption: "STEREO", isStudio: true),
        PlayerModel(id: "d82", name: "D-82 Component", year: 1982,
                    family: .homeDeck, material: .brushed,
                    body: Color(red: 0.72, green: 0.7, blue: 0.67), band: Color(white: 0.16), bandMaterial: .anodized,
                    accent: Color(red: 0.78, green: 0.22, blue: 0.16), keyStyle: .metal, keyColor: Color(white: 0.78),
                    meters: .needles, code: "D-82", caption: "STEREO", isStudio: true),
        PlayerModel(id: "t94", name: "T-94 Smoked Teal", year: 1994,
                    family: .portable, material: .translucent,
                    body: Color(red: 0.16, green: 0.34, blue: 0.34), band: Color(white: 0.22), bandMaterial: .rubber,
                    accent: Color(white: 0.85), keyStyle: .rubber, keyColor: Color(white: 0.26),
                    code: "T-94", caption: "STEREO CASSETTE PLAYER", isStudio: true),
    ]
}

extension Color {
    /// Perceived brightness, 0…1.
    var luminance: Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b)
    }

    var saturationValue: Double {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Double(s)
    }
}
