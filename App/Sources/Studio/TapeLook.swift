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

    // Sides (1.29.81): side A's label is the tape's own (`label`, `ink`, and this look's
    // paper, lettering and backing), so every tape from before reads as linked.
    /// Side B's own label; nil while both sides share side A's.
    var sideB: SideDesign?
    /// A side's own name, lettered on that side's label in place of the title.
    var sideTitleA: String?
    var sideTitleB: String?
    /// A line about a side, printed under it on the J-card.
    var sideNoteA: String?
    var sideNoteB: String?
    /// A soft panel of the label's paper behind side A's lettering, for a busy label.
    var textBacking: Bool?

    // The shell's surface and wear.
    var finish: ShellFinish?
    var condition: TapeCondition?

    // Packaging.
    /// The case's own plastic (the lid), apart from the tray.
    var casePlastic: CasePlastic?
    /// The tint of a tinted case.
    var caseTint: String?
    /// The back panel: when it was recorded, the year, a label name and a catalogue number,
    /// each left off the card while empty.
    var recorded: String?
    var releaseYear: String?
    var imprint: String?
    var catalogNumber: String?
    var backLayout: BackPanelLayout?
    var jcardFormat: JCardFormat?
    /// The whole photo a cropped cover was cut from, kept to crop it again.
    var coverSource: String?

    var isEmpty: Bool { self == TapeLook() }

    /// A side's own name, if it has one.
    func sideTitle(_ side: Side) -> String? { Self.clean(side == .a ? sideTitleA : sideTitleB) }
    /// A side's own line, if it has one.
    func sideNote(_ side: Side) -> String? { Self.clean(side == .a ? sideNoteA : sideNoteB) }

    private static func clean(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    /// How the tape looks and nothing personal: no words written for it, no dates or
    /// names, no cover photo. What a saved appearance keeps.
    var appearanceOnly: TapeLook {
        var l = self
        l.spineText = nil
        l.dedication = nil
        l.sideTitleA = nil
        l.sideTitleB = nil
        l.sideNoteA = nil
        l.sideNoteB = nil
        l.recorded = nil
        l.releaseYear = nil
        l.imprint = nil
        l.catalogNumber = nil
        l.coverSource = nil
        return l
    }

    /// `appearance`, carrying this look's personal parts across unchanged.
    func keepingPersonal(onto appearance: TapeLook) -> TapeLook {
        var l = appearance.appearanceOnly
        l.spineText = spineText
        l.dedication = dedication
        l.sideTitleA = sideTitleA
        l.sideTitleB = sideTitleB
        l.sideNoteA = sideNoteA
        l.sideNoteB = sideNoteB
        l.recorded = recorded
        l.releaseYear = releaseYear
        l.imprint = imprint
        l.catalogNumber = catalogNumber
        l.coverSource = coverSource
        return l
    }

    /// The back panel's details that are filled in, in print order.
    var backDetails: [String] {
        var out: [String] = []
        if let r = Self.clean(recorded) { out.append("Recorded \(r)") }
        let year = Self.clean(releaseYear)
        let imprint = Self.clean(self.imprint)
        switch (imprint, year) {
        case let (i?, y?): out.append("\u{2117} \(y) \(i)")
        case let (i?, nil): out.append(i)
        case let (nil, y?): out.append("\u{2117} \(y)")
        case (nil, nil): break
        }
        if let c = Self.clean(catalogNumber) { out.append(c.uppercased()) }
        return out
    }
}

/// Side B's own label, when the two sides are dressed apart (Studio). The shell, hubs,
/// tape, screws, window and case are the cassette's, shared by both sides.
struct SideDesign: Codable, Hashable {
    var label: LabelStyle
    var ink: InkStyle
    var labelPaper: String?
    var lettering: String?
    var textBacking: Bool?
}

/// The shell's surface, over the plastic it is moulded in.
enum ShellFinish: String, Codable, CaseIterable, Identifiable {
    case glossy, satin, matte, frosted, smoked
    var id: String { rawValue }
    var name: String {
        switch self {
        case .glossy: "Glossy"
        case .satin: "Satin"
        case .matte: "Matte"
        case .frosted: "Frosted"
        case .smoked: "Smoked"
        }
    }

    /// The finishes a shell can take: a see-through finish only on plastic you can see
    /// through, never forced onto an opaque shell.
    static func options(for shell: ShellStyle) -> [ShellFinish] {
        shell.opacity >= 0.99 ? [.glossy, .satin, .matte] : allCases
    }

    /// The 3D shell's surface roughness.
    var roughness: CGFloat {
        switch self {
        case .glossy: 0.22
        case .satin: 0.42
        case .matte: 0.82
        case .frosted: 0.68
        case .smoked: 0.3
        }
    }
}

/// How worn the cassette is: kept subtle, always the same for the same tape, and never
/// over the lettering or the window.
enum TapeCondition: String, Codable, CaseIterable, Identifiable {
    case fresh, used, vintage
    var id: String { rawValue }
    var name: String {
        switch self {
        case .fresh: "Factory fresh"
        case .used: "Lightly used"
        case .vintage: "Vintage"
        }
    }
}

/// The case's own plastic: the lid over the J-card.
enum CasePlastic: String, Codable, CaseIterable, Identifiable {
    case clear, smoke, tinted, frosted
    var id: String { rawValue }
    var name: String {
        switch self {
        case .clear: "Clear"
        case .smoke: "Smoke"
        case .tinted: "Tinted"
        case .frosted: "Frosted"
        }
    }
}

/// How the J-card's back panel is laid out.
enum BackPanelLayout: String, Codable, CaseIterable, Identifiable {
    case songs, detailsFirst, simple
    var id: String { rawValue }
    var name: String {
        switch self {
        case .songs: "Songs"
        case .detailsFirst: "Details first"
        case .simple: "Simple"
        }
    }
}

/// The printed J-card: the usual three panels, or with a fourth that folds out from
/// behind the front and carries the inside.
enum JCardFormat: String, Codable, CaseIterable, Identifiable {
    case standard, extended
    var id: String { rawValue }
    var name: String {
        switch self {
        case .standard: "Standard"
        case .extended: "Fold-out"
        }
    }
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

extension PlayerModel {
    /// How this player's keys sound when a tape leaves it to the player (Settings): home
    /// decks deep and solid, soft-keyed portables light, the rest as recorded.
    var soundCharacter: SoundCharacter {
        if family == .homeDeck { return .heavy }
        if keyStyle == .rubber || keyStyle == .round { return .light }
        return .standard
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

    /// Whether both sides wear side A's label (every tape until its sides are dressed apart).
    var sidesLinked: Bool { look?.sideB == nil }

    /// The tape as `side` shows it on its label: side B's own label where the sides are
    /// dressed apart, and the side's own name in place of the title. The one place the
    /// 2D cassette, the 3D cassette, the exports and the preview learn which side is which.
    func dressed(for side: Side) -> Tape {
        guard let look else { return self }
        var t = self
        if side == .b, let b = look.sideB {
            t.label = b.label
            t.ink = b.ink
            var l = look
            l.labelPaper = b.labelPaper
            l.lettering = b.lettering
            l.textBacking = b.textBacking
            t.look = l
        }
        if let name = look.sideTitle(side) { t.title = name }
        return t
    }

    /// One side's label, as the editor edits it. Side A's, and side B's while linked, is
    /// the tape's own.
    func sideDesign(_ side: Side) -> SideDesign {
        if side == .b, let b = look?.sideB { return b }
        return SideDesign(label: label, ink: ink, labelPaper: look?.labelPaper, lettering: look?.lettering,
                          textBacking: look?.textBacking)
    }

    /// Set one side's label. While the sides are linked, that's both sides.
    mutating func setSideDesign(_ d: SideDesign, for side: Side) {
        if side == .b, look?.sideB != nil {
            studioLook.sideB = d
            return
        }
        label = d.label
        ink = d.ink
        var l = studioLook
        l.labelPaper = d.labelPaper
        l.lettering = d.lettering
        l.textBacking = d.textBacking
        studioLook = l
    }

    /// The shell's finish, where the shell can take it.
    var shellFinish: ShellFinish? {
        guard let f = look?.finish, ShellFinish.options(for: shell).contains(f) else { return nil }
        return f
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
