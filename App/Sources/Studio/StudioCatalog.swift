import SwiftUI

/// Everything Spindle Studio adds, by a stable ID. Each catalogue entry that belongs to
/// Studio names one of these (`studioItem`); free entries name none. The single access
/// rule is `Studio.allows(_:)`, so every gate in the app asks the same question.
///
/// The raw values are stored nowhere that matters for access (access is the verified
/// purchase alone); they appear in docs/STUDIO.md and in the phone-test checklist.
enum StudioItem: String, CaseIterable, Identifiable {
    case japaneseElectronics = "env.japanese_electronics"
    case recordShop = "env.record_shop"
    case personalEnvironment = "env.personal"
    case advancedLighting = "lighting.advanced"
    case crateMaterials = "crate.materials"
    case shells = "cassette.shells"
    case labelFamilies = "cassette.label_families"
    case jcards = "cassette.jcards"
    case coverDesigns = "cassette.cover_designs"
    case tapeDetails = "cassette.details"
    case players = "player.collection"
    case jcardPrint = "export.jcard_pdf"
    case artworkExport = "export.artwork_png"
    case loopVideo = "export.loop_video"
    case journal = "journal"

    var id: String { rawValue }

    /// What it is, for the upgrade sheet.
    var title: String {
        switch self {
        case .japaneseElectronics: "Japanese Electronics room"
        case .recordShop: "Record Shop room"
        case .personalEnvironment: "Your own room"
        case .advancedLighting: "Studio lighting"
        case .crateMaterials: "Crate materials"
        case .shells: "Studio cassette shells"
        case .labelFamilies: "Studio labels and spines"
        case .jcards: "Studio J-cards"
        case .coverDesigns: "Studio cover designs"
        case .tapeDetails: "Every part of a tape, your way"
        case .players: "Studio players"
        case .jcardPrint: "Print-ready J-cards"
        case .artworkExport: "Artwork export"
        case .loopVideo: "Reel loop video"
        case .journal: "Listening journal"
        }
    }

    var symbol: String {
        switch self {
        case .japaneseElectronics, .recordShop: "photo.on.rectangle"
        case .personalEnvironment: "photo.badge.plus"
        case .advancedLighting: "lightbulb.max"
        case .crateMaterials: "square.stack.3d.up"
        case .shells: "recordingtape"
        case .labelFamilies: "tag"
        case .jcards: "doc.richtext"
        case .coverDesigns: "paintpalette"
        case .tapeDetails: "paintbrush.pointed"
        case .players: "hifispeaker"
        case .jcardPrint: "printer"
        case .artworkExport: "photo"
        case .loopVideo: "film"
        case .journal: "book.closed"
        }
    }
}

/// The groups the upgrade sheet lists, each with the items it covers.
enum StudioFeatureGroup: CaseIterable, Identifiable {
    case rooms, light, crates, cassettes, players, exports, journal
    var id: Self { self }

    var title: String {
        switch self {
        case .rooms: "Two curated rooms, and your own"
        case .light: "Studio lighting"
        case .crates: "Four crate materials"
        case .cassettes: "Studio cassettes"
        case .players: "Three Studio players"
        case .exports: "Exports"
        case .journal: "Listening journal"
        }
    }

    var detail: String {
        switch self {
        case .rooms: "Japanese Electronics and Record Shop, plus rooms made from your own photos, framed for every screen."
        case .light: "Intensity, warmth, fill and direction for the 3D stage, with presets that stay readable."
        case .crates: "Dark walnut, pale ash, black-stained ash and brushed aluminium for the shelf and crate."
        case .cassettes: "Four shells, four label and spine families (Archive, Index, Meridian, Vector), four J-cards and eight cover designs. Then every part your way: each side's own label, lettering and colours with palettes and a readability check, the shell's finish and condition, hubs, tape, window and screws, the J-card, its back panel and a fold-out card, the case and tray, spine, a dedication and liner notes, the deck's sounds, and saved looks for new tapes, with a preview that follows what you change."
        case .players: "S-85 Silver, D-82 Component and T-94 Smoked Teal, working like every other deck."
        case .exports: "Print-ready J-card PDFs, high-resolution artwork and short silent reel loops."
        case .journal: "Time listened and most-played tapes, kept on this iPhone only."
        }
    }

    var symbol: String {
        switch self {
        case .rooms: "photo.on.rectangle"
        case .light: "lightbulb.max"
        case .crates: "square.stack.3d.up"
        case .cassettes: "recordingtape"
        case .players: "hifispeaker"
        case .exports: "square.and.arrow.up"
        case .journal: "book.closed"
        }
    }

    var items: [StudioItem] {
        switch self {
        case .rooms: [.japaneseElectronics, .recordShop, .personalEnvironment]
        case .light: [.advancedLighting]
        case .crates: [.crateMaterials]
        case .cassettes: [.shells, .labelFamilies, .jcards, .coverDesigns, .tapeDetails]
        case .players: [.players]
        case .exports: [.jcardPrint, .artworkExport, .loopVideo]
        case .journal: [.journal]
        }
    }
}

// MARK: - Which catalogue entries are Studio

extension SpindleEnvironment {
    var studioItem: StudioItem? {
        switch self {
        case .japaneseElectronics: .japaneseElectronics
        case .recordShop: .recordShop
        case .personal: .personalEnvironment
        case .analogStudio, .midnightHiFi, .sundayAfternoon, .tokyoTapeWorkshop, .bedroom96,
             .listeningRoom, .listeningRoomAfterHours: nil
        }
    }
}

extension PlayerModel {
    var studioItem: StudioItem? { isStudio ? .players : nil }
}

extension ShellStyle {
    var studioItem: StudioItem? { isStudio ? .shells : nil }
}

extension LabelStyle {
    var studioItem: StudioItem? { isStudio ? .labelFamilies : nil }
}

// MARK: - The lock mark

/// The small, consistent mark on a Studio entry while Studio isn't unlocked.
struct StudioMark: View {
    var compact = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "lock.fill").font(.system(size: compact ? 8 : 9, weight: .bold))
            if !compact { Text("STUDIO").font(.system(size: 9, weight: .heavy)).tracking(0.8) }
        }
        .foregroundStyle(Color(red: 0.86, green: 0.72, blue: 0.46))
        .padding(.horizontal, compact ? 4 : 6)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(Color.black.opacity(0.55)))
        .overlay(Capsule().strokeBorder(Color(red: 0.86, green: 0.72, blue: 0.46).opacity(0.5), lineWidth: 0.6))
        .accessibilityLabel("Spindle Studio")
    }
}

extension View {
    /// Studio's options while Studio isn't unlocked: greyed out, and a tap on one opens
    /// the Studio sheet to say what it is and how to get it (MB, 1.29.91: a greyed-out
    /// control with no reason looked like a glitch). Unlocked, nothing changes.
    func studioOnly(_ locked: Bool, item: StudioItem = .tapeDetails) -> some View {
        disabled(locked)
            .overlay {
                if locked {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { Studio.shared.gate(item) {} }
                        .accessibilityHidden(true)
                }
            }
    }

    /// The Studio mark in a corner, shown only while the item is locked.
    func studioLocked(_ item: StudioItem?, alignment: Alignment = .topTrailing, compact: Bool = true) -> some View {
        modifier(StudioLockedMark(item: item, alignment: alignment, compact: compact))
    }
}

private struct StudioLockedMark: ViewModifier {
    let item: StudioItem?
    let alignment: Alignment
    let compact: Bool

    func body(content: Content) -> some View {
        content.overlay(alignment: alignment) {
            if !Studio.shared.allows(item) {
                StudioMark(compact: compact).padding(3)
            }
        }
    }
}
