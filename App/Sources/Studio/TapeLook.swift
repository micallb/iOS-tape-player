import SwiftUI
import UIKit

/// Studio's finer dressing for one tape: colours picked freely, the case tray, the spine,
/// the inside of the J-card, the tape and window, the formulation's name and the sounds.
/// Every field is optional (nil keeps the usual look), and the whole is optional on
/// `Tape`, so libraries and backups from before it decode as they were.
struct TapeLook: Codable, Hashable {
    /// The label's paper, multiplied over the label so its print and pattern still show.
    var labelPaper: String?
    /// The title and artist lettering.
    var lettering: String?
    /// The J-card's accent: its rules, side badges and type badge.
    var jcardAccent: String?
    var tray: CaseTray?
    /// The tray's colour, for a coloured tray.
    var trayColor: String?
    /// The spine's own words, in place of the title.
    var spineText: String?
    /// The spine's colour, in place of the card's.
    var spineColor: String?
    var inside: InsideLayout?
    /// A message printed inside the J-card.
    var dedication: String?
    var ribbon: RibbonColor?
    /// The frame round the window.
    var windowFrame: String?
    var screws: ScrewFinish?
    /// The formulation's printed name, in place of "TYPE IV".
    var typeName: String?
    var sounds: SoundCharacter?

    var isEmpty: Bool { self == TapeLook() }
}

/// The tray the cassette sits in, inside its case.
enum CaseTray: String, Codable, CaseIterable, Identifiable {
    case clear, smoke, black, colour
    var id: String { rawValue }
    var name: String {
        switch self {
        case .clear: "Clear"
        case .smoke: "Smoke"
        case .black: "Black"
        case .colour: "Colour"
        }
    }
}

/// How the inside of the J-card is laid out.
enum InsideLayout: String, Codable, CaseIterable, Identifiable {
    /// The usual card: side A then side B, side by side where there's room.
    case stacked
    /// Always side by side.
    case sideBySide
    /// The songs, with the dedication large at the top.
    case dedicationFirst
    var id: String { rawValue }
    var name: String {
        switch self {
        case .stacked: "Standard"
        case .sideBySide: "Side by side"
        case .dedicationFirst: "Message first"
        }
    }
}

/// The colour of the tape itself, wound on the hubs.
enum RibbonColor: String, Codable, CaseIterable, Identifiable {
    case brown, black, grey, clearLeader
    var id: String { rawValue }
    var name: String {
        switch self {
        case .brown: "Brown"
        case .black: "Black"
        case .grey: "Silver grey"
        case .clearLeader: "Smoky"
        }
    }
    var color: Color {
        switch self {
        case .brown: Color(red: 0.27, green: 0.17, blue: 0.11)
        case .black: Color(white: 0.08)
        case .grey: Color(red: 0.36, green: 0.36, blue: 0.38)
        case .clearLeader: Color(red: 0.32, green: 0.26, blue: 0.22).opacity(0.75)
        }
    }
    var uiColor: UIColor { UIColor(color) }
}

/// The screws' finish.
enum ScrewFinish: String, Codable, CaseIterable, Identifiable {
    case silver, black, gold
    var id: String { rawValue }
    var name: String {
        switch self {
        case .silver: "Silver"
        case .black: "Black"
        case .gold: "Gold"
        }
    }
    var colors: [Color] {
        switch self {
        case .silver: [Color(white: 0.92), Color(white: 0.6), Color(white: 0.38)]
        case .black: [Color(white: 0.42), Color(white: 0.16), Color(white: 0.05)]
        case .gold: [Color(red: 1, green: 0.9, blue: 0.6), Color(red: 0.82, green: 0.64, blue: 0.28), Color(red: 0.5, green: 0.36, blue: 0.12)]
        }
    }
}

/// How the deck sounds with this tape in it: the same mechanical sounds, voiced.
enum SoundCharacter: String, Codable, CaseIterable, Identifiable {
    case standard, heavy, light, quiet
    var id: String { rawValue }
    var name: String {
        switch self {
        case .standard: "Standard"
        case .heavy: "Heavy"
        case .light: "Light"
        case .quiet: "Quiet"
        }
    }
    /// Playback rate of each sound (lower is deeper) and its loudness.
    var rate: Float {
        switch self {
        case .standard, .quiet: 1
        case .heavy: 0.86
        case .light: 1.14
        }
    }
    var gain: Float {
        switch self {
        case .standard: 1
        case .heavy: 1.1
        case .light: 0.85
        case .quiet: 0.45
        }
    }
}

// MARK: - Colours as text

extension Color {
    /// A colour from "#RRGGBB" (or nil if it isn't one).
    init?(hexString: String?) {
        guard var s = hexString?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(hex: v)
    }

    /// "#RRGGBB", in sRGB.
    var hexString: String {
        let c = UIColor(self).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ x: CGFloat) -> Int { Int((min(1, max(0, x)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }
}

extension Tape {
    /// Reads and writes the Studio look, dropping it when nothing is set.
    var studioLook: TapeLook {
        get { look ?? TapeLook() }
        set { look = newValue.isEmpty ? nil : newValue }
    }

    /// The formulation as printed: the tape's own name for it, or "TYPE IV".
    var typeLabel: String {
        if let n = look?.typeName?.trimmingCharacters(in: .whitespaces), !n.isEmpty { return n.uppercased() }
        return "TYPE \(tapeType.roman)"
    }
}

// MARK: - Lettering colour

extension InkStyle {
    /// The lettering colour of the tape being drawn right now, set round a label's
    /// drawing (which happens all at once on the main thread), so every way of lettering
    /// a label takes it without each being told.
    static var drawingOverride: Color?

    /// Draw `body` with `colour` as the lettering colour, then put it back.
    static func withLettering<T>(_ colour: Color?, _ body: () -> T) -> T {
        let before = drawingOverride
        drawingOverride = colour
        defer { drawingOverride = before }
        return body()
    }
}

private struct LetteringColourKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}

extension EnvironmentValues {
    /// A tape's own lettering colour (Studio), for lettering drawn as views.
    var letteringColour: Color? {
        get { self[LetteringColourKey.self] }
        set { self[LetteringColourKey.self] = newValue }
    }
}
