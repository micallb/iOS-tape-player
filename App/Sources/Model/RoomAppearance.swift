import SwiftUI
import UIKit

/// The type and colours that can go with a room (Settings › Look › Room › Match room
/// appearance): set on the room's table by `onTable`, read by the few software-drawn
/// parts that take it (the now playing windows, the model label printed on the table,
/// headings on the shelf). Nil everywhere else, and for rooms without one, so the rest
/// of Spindle, the machines' own printing and every tape's lettering stay as they are.
///
/// Only small values: a font name and a colour are looked up when a view is drawn; nothing
/// is decoded or written per frame.
struct RoomAppearance: Equatable {
    let id: String

    // MARK: Type (PostScript names of the bundled fonts; see App/Resources/Fonts)

    /// Display headings: a collection, a room, an editor's title.
    let serif: String
    let serifItalic: String
    /// Functional text: labels, rows, the song and who it's by.
    let sans: String
    let sansBold: String
    /// Precise numbers: times, track numbers, frequencies, software counters.
    let mono: String

    // MARK: Colours on light surfaces (ivory, parchment)

    let parchment: Color
    let linen: Color
    let cream: Color
    let ink: Color
    let inkSecondary: Color
    let sage: Color
    let olive: Color
    let emphasis: Color
    /// Quiet rules; decoration only (strengthened where it carries meaning).
    let rule: Color
    let walnut: Color
    let amber: Color

    // MARK: Companions on dark surfaces (metal plates, the table, dark glass)

    let onDark: Color
    let onDarkSecondary: Color
    let onDarkSage: Color

    // MARK: A dark lit (fluorescent) window, where the room sets its colour

    let glass: Color
    let glassEdge: Color
    let glow: Color
    let glowSecondary: Color
    let glowProgress: Color

    static let listeningRoom = RoomAppearance(
        id: "listeningRoom",
        // Libre Baskerville (1.29.94): a sturdier book serif than Cormorant Garamond,
        // whose hairlines thinned out at small sizes (MB asked for a better serif).
        serif: "LibreBaskerville-Regular",
        serifItalic: "LibreBaskerville-Italic",
        sans: "DMSans-Regular",
        sansBold: "DMSans-Bold",
        mono: "IBMPlexMono-Regular",
        parchment: Color(hex: 0xF4EFE4),
        linen: Color(hex: 0xF1EBE0),
        cream: Color(hex: 0xF8F3EB),
        ink: Color(hex: 0x302C24),
        inkSecondary: Color(hex: 0x656356),
        sage: Color(hex: 0x69744E),
        olive: Color(hex: 0x545F43),
        emphasis: Color(hex: 0x65734E),
        rule: Color(hex: 0xB3AD9C),
        walnut: Color(hex: 0x503224),
        amber: Color(hex: 0xB87738),
        onDark: Color(hex: 0xF4EFE4),
        onDarkSecondary: Color(hex: 0xD2C8B7),
        onDarkSage: Color(hex: 0xBCC89D),
        glass: Color(hex: 0x171C17),
        glassEdge: Color(hex: 0x21251D),
        glow: Color(hex: 0xD2E0B3),
        glowSecondary: Color(hex: 0xB8C3A8),
        glowProgress: Color(hex: 0xB5BE90))

    /// Every font the appearance names, so a check can see they're all in the app.
    var fontNames: [String] { [serif, serifItalic, sans, sansBold, mono] }

    /// Whether iOS has the fonts registered (UIAppFonts). If not, the fonts below fall
    /// back to the system's own, so nothing is ever missing; this is for diagnostics.
    var fontsAvailable: Bool { fontNames.allSatisfy { UIFont(name: $0, size: 12) != nil } }

    // MARK: Roles

    /// A prominent heading, scaling with Dynamic Type from its style.
    func heading(_ size: CGFloat = 30, relativeTo style: Font.TextStyle = .title) -> Font {
        // Libre Baskerville sets larger and wider than the Cormorant these sizes were
        // chosen for: scaled so headings keep the same footprint.
        .custom(serif, size: size * Self.serifScale, relativeTo: style)
    }
    static let serifScale: CGFloat = 0.8

    /// Body text and labels, scaling with Dynamic Type.
    func body(_ size: CGFloat = 16, bold: Bool = false, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(bold ? sansBold : sans, size: size, relativeTo: style)
    }

    /// Words in a hardware window of fixed height: a set size, as the window it sits in.
    func windowText(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? sansBold : sans, fixedSize: size)
    }

    /// Numbers that tick (times, track numbers, frequencies), monospaced so they don't
    /// jitter. Fixed size: they sit in windows of fixed height.
    func numbers(_ size: CGFloat) -> Font {
        .custom(mono, fixedSize: size)
    }
}

private struct RoomAppearanceKey: EnvironmentKey {
    static let defaultValue: RoomAppearance? = nil
}

extension EnvironmentValues {
    /// The room's own appearance where it has one and Match room appearance is on;
    /// nil keeps Spindle's usual look. Set with the table (`onTable`).
    var roomAppearance: RoomAppearance? {
        get { self[RoomAppearanceKey.self] }
        set { self[RoomAppearanceKey.self] = newValue }
    }
}

// MARK: - Stationery (a scoped paper surface for the creative sheets)

/// Warm ivory paper for the room's creative sheets (the tape editor's page): the
/// parchment colour with the room's unprinted paper photographed over it, faint. Flat
/// parchment instead with Increase Contrast or Reduce Transparency, or if the picture is
/// missing. Never drawn behind a tape's artwork, a J-card or the machines.
struct RoomStationery: View {
    let room: RoomAppearance
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        room.parchment
            .overlay {
                if contrast != .increased, !reduceTransparency, let paper = Skin.thumbnail("listening_room_stationery", maxPixels: 1254) {
                    Image(uiImage: paper)
                        .resizable()
                        .scaledToFill()
                        .opacity(0.16)
                        .allowsHitTesting(false)
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// A sheet set on the room's paper where Match room appearance is on: parchment page,
/// light controls on it (this sheet only, never the app's own setting), olive accents
/// and the title as a serif heading. Without a room look it changes nothing.
private struct RoomStationerySheet: ViewModifier {
    let title: String
    @Environment(\.roomAppearance) private var room

    @ViewBuilder func body(content: Content) -> some View {
        if let room {
            content
                .scrollContentBackground(.hidden)
                .background(RoomStationery(room: room).ignoresSafeArea())
                .environment(\.colorScheme, .light)
                .tint(room.olive)
                .toolbarBackground(room.parchment, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.light, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Text(title)
                            .font(room.heading(23, relativeTo: .headline))
                            .foregroundStyle(room.ink)
                            .lineLimit(1)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
        } else {
            content
        }
    }
}

extension View {
    /// Set this sheet on the room's paper (see RoomStationerySheet).
    func roomStationery(title: String) -> some View {
        modifier(RoomStationerySheet(title: title))
    }
}
