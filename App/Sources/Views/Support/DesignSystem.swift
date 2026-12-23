import SwiftUI

// Spindle's software language: one set of spacing, sizes, symbols and a few controls for
// everything that isn't a machine. RoomAppearance stays the authority for a room's own
// colours and type; this layer is neutral and takes the room's accent where one is on.
// The machines, their printing, tape artwork and the system's own sheets never use it.

/// Spacing steps (points).
enum ChromeSpace {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32

    /// Side margin: compact width, regular width.
    static func margin(_ regular: Bool) -> CGFloat { regular ? xl : l }
}

/// Fixed sizes shared by software controls.
enum ChromeMetrics {
    /// The smallest hit area for anything tappable.
    static let hit: CGFloat = 44
    /// A row's minimum height.
    static let row: CGFloat = 48
    /// Corners: paper groups, small tiles.
    static let groupRadius: CGFloat = 10
    static let tileRadius: CGFloat = 7
    /// A software transition: short, no bounce.
    static let transition: Animation = .easeOut(duration: 0.18)
}

/// One meaning per symbol, so the same action looks the same everywhere.
enum ChromeSymbol {
    static let undo = "arrow.uturn.backward"
    static let redo = "arrow.uturn.forward"
    static let designs = "swatchpalette"
    static let fit = "arrow.up.left.and.arrow.down.right"
    static let reset = "arrow.counterclockwise"
    static let cassette = "recordingtape"
    static let tapeCase = "rectangle.portrait"
    static let jcard = "book.closed"
    static let contents = "list.bullet"
    static let listeningSpace = "sofa"
    static let display = "rectangle.on.rectangle"
    static let playback = "waveform"
    static let music = "music.note"
    static let studio = "recordingtape"
    static let about = "info.circle"
}

/// The accent for ordinary software actions and selections: the room's (olive on paper,
/// pale sage on dark) where a room look is on, the app's own otherwise.
struct ChromeAccent: ShapeStyle {
    var onDark = true

    func resolve(in environment: EnvironmentValues) -> Color {
        guard let room = environment.roomAppearance else { return Color.accentColor }
        return onDark ? room.onDarkSage : room.olive
    }
}

extension ShapeStyle where Self == ChromeAccent {
    static func chromeAccent(onDark: Bool = true) -> ChromeAccent { ChromeAccent(onDark: onDark) }
}

// MARK: - Buttons

/// A labelled icon button with a hit area of at least 44 × 44, a quiet fill, a clear
/// disabled state and a press that dims rather than jumps.
struct IconButton: View {
    let symbol: String
    let label: String
    var showsLabel = false
    var selected = false
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: ChromeSpace.xs + 2) {
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                if showsLabel { Text(label).font(.subheadline.weight(.semibold)).lineLimit(1) }
            }
            .padding(.horizontal, showsLabel ? ChromeSpace.m : 0)
            .frame(minWidth: ChromeMetrics.hit, minHeight: ChromeMetrics.hit)
            .background(RoundedRectangle(cornerRadius: ChromeMetrics.tileRadius, style: .continuous)
                .fill(selected ? AnyShapeStyle(TintShapeStyle().opacity(0.22)) : AnyShapeStyle(Color.primary.opacity(0.06))))
            .overlay(RoundedRectangle(cornerRadius: ChromeMetrics.tileRadius, style: .continuous)
                .strokeBorder(selected ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(Color.primary.opacity(0.12)), lineWidth: 1))
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressDim())
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The standard press feedback for software controls (not the machines): a little dimmer
/// while held.
struct PressDim: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(ChromeMetrics.transition, value: configuration.isPressed)
    }
}

// MARK: - Settings rows

/// A row that opens a page: an icon, a title, a one-line summary of where it stands.
struct SettingsNavRow: View {
    let symbol: String
    let title: String
    var summary: String? = nil

    var body: some View {
        HStack(spacing: ChromeSpace.m) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(.chromeAccent())
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let summary, !summary.isEmpty {
                    Text(summary).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
        .frame(minHeight: ChromeMetrics.row - 8)
        .accessibilityElement(children: .combine)
    }
}

/// A slider with its title and its value as a percentage, both read out.
struct PercentSlider: View {
    let title: String
    @Binding var value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: ChromeSpace.xs) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int((value * 100).rounded()))%")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: 0...1)
                .accessibilityLabel(title)
                .accessibilityValue("\(Int((value * 100).rounded())) percent")
        }
        .padding(.vertical, 2)
    }
}

/// A picture tile at the top of Settings (the room, the player): the real picture, its
/// kind and the current choice.
struct SettingsTile<Picture: View>: View {
    let kind: String
    let value: String
    @ViewBuilder var picture: Picture

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            picture
                .frame(maxWidth: .infinity)
                .frame(height: 96)
                .clipped()
            VStack(alignment: .leading, spacing: 2) {
                Text(kind).font(.footnote).foregroundStyle(.secondary)
                Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
            }
            .padding(.horizontal, ChromeSpace.m)
            .padding(.vertical, ChromeSpace.s)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.primary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: ChromeMetrics.groupRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: ChromeMetrics.groupRadius, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(kind): \(value)")
    }
}

// MARK: - Flow rows and states

/// A choice in a flow (record a tape, a picker): its symbol, what it does, one line
/// more. At least a row's height, the whole row tappable.
struct FlowRow: View {
    let symbol: String
    let title: String
    var subtitle: String? = nil

    var body: some View {
        HStack(spacing: ChromeSpace.m) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(.chromeAccent())
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .frame(minHeight: ChromeMetrics.row, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Nothing to show yet, or no results: what's there and what to do, the same everywhere.
struct EmptyStateView: View {
    let symbol: String
    let title: String
    var message: String? = nil

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            if let message { Text(message) }
        }
    }
}
