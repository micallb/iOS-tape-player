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
    /// Buttons that stand side by side as a pair or a set (Play, Liner notes, More; Back
    /// to the tapes): all one height, so none stands taller than its neighbour.
    static let pairedHeight: CGFloat = 48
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
    // Leaving: Close dismisses something to look at, Cancel drops a change, Done keeps it,
    // Back goes up one page (the system's own back button).
    static let close = "xmark"
    static let lock = "lock.fill"
    static let selected = "checkmark"
    static let copy = "doc.on.doc"
    static let open = "arrow.up.forward.app"
    static let share = "square.and.arrow.up"
    static let retry = "arrow.clockwise"
    static let info = "info.circle"
    static let error = "exclamationmark.triangle"
    static let delete = "trash"
}

/// What a colour means, never only what it looks like: every role also has words, a
/// symbol or a shape beside it. Room colours where a room look is on, system ones otherwise.
enum ChromeRole {
    case primary, secondary, disabled, readOnly, focus, selection, success, warning, destructive

    func color(_ room: RoomAppearance?) -> Color {
        switch self {
        case .primary: room?.ink ?? .primary
        case .secondary: room?.inkSecondary ?? .secondary
        case .disabled: (room?.inkSecondary ?? .secondary).opacity(0.55)
        case .readOnly: room?.inkSecondary ?? .secondary
        case .focus, .selection: room?.olive ?? .accentColor
        case .success: room?.sage ?? .green
        // Amber is for real cautions (and the machines' own lamps), not for selection.
        case .warning: room?.amber ?? .orange
        // Red only for what destroys something, and for recording.
        case .destructive: .red
        }
    }

    /// The symbol that goes with the colour, so the meaning never rests on colour alone.
    var symbol: String? {
        switch self {
        case .success: "checkmark.circle"
        case .warning: "exclamationmark.triangle"
        case .destructive: "trash"
        case .selection: "checkmark"
        default: nil
        }
    }
}

/// The type scale for software text, sized with Dynamic Type. Operational labels stay in
/// the sans (or the system font); the serif is for a page's editorial title only.
enum ChromeType {
    /// A page's editorial title (28 to 34 points).
    static let pageTitle: Font = .largeTitle
    /// A sheet's title (24 to 28).
    static let sheetTitle: Font = .title.weight(.semibold)
    /// A section's heading (18 to 20).
    static let section: Font = .title3.weight(.semibold)
    /// A row or body text (16 to 17).
    static let body: Font = .body
    /// Secondary lines (13 to 14).
    static let secondary: Font = .footnote
    /// A control's label (14 to 16).
    static let control: Font = .subheadline.weight(.semibold)
    /// Times and counts: tabular, so digits don't jump.
    static let numeric: Font = .footnote.monospacedDigit()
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

/// The accent for software controls on the tabletop (the crate's rail, its tabs, its
/// buttons): the room's pale sage where a room look is on, otherwise the warm tabletop
/// orange the crate has always used, now one token instead of a colour per button.
struct TableAccent: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.roomAppearance?.onDarkSage ?? Color(red: 1, green: 0.58, blue: 0.0)
    }
}

extension ShapeStyle where Self == TableAccent {
    static var tableAccent: TableAccent { TableAccent() }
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
/// and a touch smaller while held; dimmer only with Reduce Motion.
struct PressDim: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : ChromeMetrics.transition, value: configuration.isPressed)
    }
}

/// A small text action inside a row (Use, Reset, Select all): the accent colour and the
/// standard press. Styles of our own throughout, because iOS underlines the words of its
/// plain and borderless buttons with Button Shapes on (MB: blue, underlined player names).
struct RowAction: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.tint)
            .opacity(enabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
            .contentShape(Rectangle())
    }
}

/// A software action button in one of four kinds: the one main action (primary), others
/// beside it (secondary), quiet ones, and one that destroys something (destructive).
/// Busy shows progress in place and takes no second tap.
struct ActionButton: View {
    enum Kind { case primary, secondary, quiet, destructive }

    let title: String
    var symbol: String? = nil
    var kind: Kind = .secondary
    var busy = false
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button {
            guard !busy else { return }
            action()
        } label: {
            HStack(spacing: ChromeSpace.s) {
                if busy {
                    ProgressView().controlSize(.small)
                } else if let symbol {
                    Image(systemName: symbol).accessibilityHidden(true)
                }
                Text(title).lineLimit(2).multilineTextAlignment(.center)
            }
            .font(ChromeType.control)
            .frame(maxWidth: kind == .quiet ? nil : .infinity, minHeight: ChromeMetrics.hit)
            .padding(.horizontal, ChromeSpace.l)
            .foregroundStyle(foreground)
            .background(RoundedRectangle(cornerRadius: ChromeMetrics.groupRadius, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: ChromeMetrics.groupRadius, style: .continuous)
                .strokeBorder(kind == .secondary ? Color.primary.opacity(0.18) : .clear, lineWidth: 1))
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressDim())
        .accessibilityLabel(busy ? "\(title), working" : title)
    }

    private var foreground: AnyShapeStyle {
        switch kind {
        case .primary: AnyShapeStyle(Color.white)
        case .secondary, .quiet: AnyShapeStyle(TintShapeStyle())
        case .destructive: AnyShapeStyle(Color.red)
        }
    }

    private var fill: AnyShapeStyle {
        switch kind {
        case .primary: AnyShapeStyle(TintShapeStyle())
        case .secondary: AnyShapeStyle(Color.primary.opacity(0.05))
        case .quiet: AnyShapeStyle(Color.clear)
        case .destructive: AnyShapeStyle(Color.red.opacity(0.1))
        }
    }
}

/// The one main action of a sheet, pinned at its bottom over the content.
struct BottomActionBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: ChromeSpace.s) { content }
            .padding(.horizontal, ChromeSpace.l)
            .padding(.vertical, ChromeSpace.m)
            .frame(maxWidth: .infinity)
            .background(.bar)
            .overlay(alignment: .top) { Divider() }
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
    /// Called when a drag or tap on the slider ends (a sound preview, say).
    var onRelease: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: ChromeSpace.xs) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int((value * 100).rounded()))%")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: 0...1) { editing in
                if !editing { onRelease?() }
            }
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
        .frame(maxWidth: .infinity, minHeight: ChromeMetrics.row, alignment: .leading)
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

/// Where something stands, in one row: working (with real progress where known, and
/// Cancel where it can stop), done, a note, or a problem with what to do about it.
struct StatusRow: View {
    enum Status: Equatable {
        case working(String, progress: Double? = nil)
        case done(String)
        case info(String)
        case problem(String, remedy: String? = nil)
    }

    let state: Status
    var retry: (() -> Void)? = nil
    var cancel: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ChromeSpace.m) {
            icon
            VStack(alignment: .leading, spacing: ChromeSpace.xs) {
                Text(title).font(ChromeType.body)
                if case .problem(_, let remedy?) = state {
                    Text(remedy).font(ChromeType.secondary).foregroundStyle(.secondary)
                }
                if case .working(_, let p?) = state {
                    ProgressView(value: p).accessibilityHidden(true)
                }
            }
            Spacer(minLength: 0)
            if case .working = state, let cancel {
                Button("Cancel", action: cancel).font(ChromeType.control).frame(minHeight: ChromeMetrics.hit)
            }
            if case .problem = state, let retry {
                Button(action: retry) { Label("Try again", systemImage: ChromeSymbol.retry) }
                    .font(ChromeType.control)
                    .frame(minHeight: ChromeMetrics.hit)
            }
        }
        .frame(minHeight: ChromeMetrics.row - 8)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch state {
        case .working(let t, _), .done(let t), .info(let t), .problem(let t, _): t
        }
    }

    @ViewBuilder private var icon: some View {
        switch state {
        case .working: ProgressView().controlSize(.small)
        case .done: Image(systemName: ChromeRole.success.symbol ?? "checkmark").foregroundStyle(.green)
        case .info: Image(systemName: ChromeSymbol.info).foregroundStyle(.secondary)
        case .problem: Image(systemName: ChromeSymbol.error).foregroundStyle(.orange)
        }
    }
}

/// A text field whose label stays above it while you type, with a hint only when one
/// helps, and a message when what's typed won't do.
struct LabeledField: View {
    let label: String
    @Binding var text: String
    var prompt: String? = nil
    var hint: String? = nil
    var problem: String? = nil
    var multiline = false

    var body: some View {
        VStack(alignment: .leading, spacing: ChromeSpace.xs) {
            Text(label).font(ChromeType.secondary).foregroundStyle(.secondary)
            Group {
                if multiline {
                    TextField(prompt ?? label, text: $text, axis: .vertical).lineLimit(3...8)
                } else {
                    TextField(prompt ?? label, text: $text)
                }
            }
            .frame(minHeight: ChromeMetrics.hit)
            .accessibilityLabel(label)
            if let problem {
                Label(problem, systemImage: ChromeSymbol.error).font(ChromeType.secondary).foregroundStyle(.orange)
            } else if let hint {
                Text(hint).font(ChromeType.secondary).foregroundStyle(.secondary)
            }
        }
    }
}

/// A choice shown as a picture: selected with a ring and a check, locked with a lock, its
/// name always read out (and under it where there's room).
struct Swatch<Picture: View>: View {
    let name: String
    var selected = false
    var locked = false
    var showsName = true
    let action: () -> Void
    @ViewBuilder var picture: Picture

    var body: some View {
        Button(action: action) {
            VStack(spacing: ChromeSpace.xs) {
                picture
                    .frame(minWidth: ChromeMetrics.hit, minHeight: ChromeMetrics.hit)
                    .clipShape(RoundedRectangle(cornerRadius: ChromeMetrics.tileRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: ChromeMetrics.tileRadius + 3, style: .continuous)
                        .strokeBorder(selected ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(Color.clear), lineWidth: 2)
                        .padding(-3))
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: ChromeSymbol.selected)
                                .font(.caption2.weight(.bold))
                                .padding(3)
                                .background(.thinMaterial, in: Circle())
                                .padding(2)
                        } else if locked {
                            Image(systemName: ChromeSymbol.lock)
                                .font(.caption2)
                                .padding(3)
                                .background(.thinMaterial, in: Circle())
                                .padding(2)
                        }
                    }
                if showsName {
                    Text(name).font(.caption).lineLimit(1).foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressDim())
        .accessibilityLabel(locked ? "\(name), Spindle Studio" : name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A short note that something worked, with Undo where it means something. One at a time.
struct Toast: View {
    let message: String
    var undo: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: ChromeSpace.m) {
            Text(message).font(ChromeType.control)
            if let undo {
                Button("Undo", action: undo).font(ChromeType.control).frame(minHeight: ChromeMetrics.hit)
            }
        }
        .padding(.horizontal, ChromeSpace.l)
        .frame(minHeight: ChromeMetrics.hit)
        .background(.regularMaterial, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// The software transition, or none with Reduce Motion.
extension View {
    func chromeAnimation<V: Equatable>(_ value: V, reduceMotion: Bool) -> some View {
        animation(reduceMotion ? nil : ChromeMetrics.transition, value: value)
    }
}

// MARK: - The foot of a sheet

/// A sheet's one main action, shown as a full-width filled button at its foot.
struct SheetAction {
    let title: String
    var symbol: String? = nil
    var disabled = false
    var busy = false
    let action: () -> Void
}

/// The round close key every sheet and pane has: the first key of a right-hand column, in
/// the same place and the same size as the player's own column keys (MB, after 1.29.96: no
/// round X floating at the foot of the screen; it belongs in the right-hand column).
struct SheetCloseButton: View {
    var label = "Close"
    var symbol = "xmark"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.primary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(.regularMaterial))
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.14), lineWidth: 1))
                // The circle is 40 points, as in the player's column; the place to tap is 44.
                .frame(width: ChromeMetrics.hit, height: ChromeMetrics.hit)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressDim())
        .accessibilityLabel(label)
    }
}

/// The pages pushed in a pane whose close key stands outside its navigation stack. The
/// system puts its own Back key in the same right-hand column as our close key, one over
/// the other, so there the pane draws both itself: Close, and Back right under it.
@Observable
final class PaneBack {
    private(set) var pages: [(id: UUID, back: () -> Void)] = []

    func show(_ id: UUID, back: @escaping () -> Void) {
        hide(id)
        pages.append((id, back))
    }

    func hide(_ id: UUID) { pages.removeAll { $0.id == id } }
}

/// A page pushed in such a pane: no system Back key (the pane shows ours), and the swipe
/// from the edge still goes back.
private struct PushedPage: ViewModifier {
    @Environment(PaneBack.self) private var pane: PaneBack?
    @Environment(\.dismiss) private var dismiss
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(pane != nil)
            .background { if pane != nil { EdgeSwipeBack().frame(width: 0, height: 0).accessibilityHidden(true) } }
            .onAppear { pane?.show(id) { dismiss() } }
            .onDisappear { pane?.hide(id) }
    }
}

/// Hiding the system's Back key also switches off the swipe from the edge; this keeps it.
private struct EdgeSwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Holder { Holder() }
    func updateUIViewController(_ holder: Holder, context: Context) {}

    final class Holder: UIViewController, UIGestureRecognizerDelegate {
        private weak var before: UIGestureRecognizerDelegate?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let swipe = navigationController?.interactivePopGestureRecognizer, swipe.delegate !== self else { return }
            before = swipe.delegate
            swipe.delegate = self
            swipe.isEnabled = true
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            guard let swipe = navigationController?.interactivePopGestureRecognizer, swipe.delegate === self else { return }
            swipe.delegate = before
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1
        }
    }
}

extension View {
    /// Goes on every page pushed in a pane that has `sheetBottom` outside its navigation
    /// stack (Settings and everything under it), so Back and Close never overlap.
    func pushedPage() -> some View { modifier(PushedPage()) }
}

/// How a sheet or pane is held: its close key at the top of a right-hand column like the
/// player's (on the closed Duo, inside the camera's own column, just under the camera), its
/// main action if it has one as a full-width filled button at its foot, and no clock or
/// status drawn over it.
private struct SheetBottom: ViewModifier {
    let closeLabel: String
    let close: () -> Void
    let primary: SheetAction?
    var closeDisabled = false
    @State private var pane = PaneBack()

    /// The column's width, as the player's (ControlColumn.width).
    static let railWidth: CGFloat = 50

    func body(content: Content) -> some View {
        GeometryReader { geo in
            let held = content.environment(pane).safeAreaInset(edge: .bottom, spacing: 0) {
                if let primary {
                    ActionButton(title: primary.title, symbol: primary.symbol, kind: .primary, busy: primary.busy,
                                 action: primary.action)
                        .frame(height: ChromeMetrics.pairedHeight)
                        .disabled(primary.disabled)
                        .padding(.horizontal, ChromeSpace.l)
                        .padding(.vertical, ChromeSpace.s)
                }
            }
            if let column = SideColumn(geo.safeAreaInsets), column.edge == .trailing {
                // The closed Duo: the camera's column already runs down the right. The key
                // goes in it, below the camera, and the pane keeps all the room it had.
                let top = geo.frame(in: .global).minY
                held.overlay(alignment: .topTrailing) {
                    keys
                        .frame(width: column.width)
                        .padding(.top, max(ChromeSpace.s, Self.cameraDepth - top))
                        .offset(x: column.width)
                }
            } else {
                held.safeAreaInset(edge: .trailing, spacing: 0) {
                    VStack(spacing: 0) {
                        keys
                        Spacer(minLength: 0)
                    }
                    .frame(width: Self.railWidth)
                    .padding(.top, ChromeSpace.s)
                }
            }
        }
        // Panes are full screen: no clock, Wi-Fi or battery over them, as on the player.
        // (The camera itself is the phone's own; nothing is drawn under it.)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    /// How far down the window the camera reaches in the closed Duo's column, with room.
    static let cameraDepth: CGFloat = 96

    /// Close, and under it Back while a page of the pane is open.
    private var keys: some View {
        VStack(spacing: ChromeSpace.s) {
            SheetCloseButton(label: closeLabel, action: close)
                .disabled(closeDisabled)
            if let page = pane.pages.last {
                SheetCloseButton(label: "Back", symbol: "chevron.backward", action: page.back)
                    .transition(.opacity)
            }
        }
        .animation(ChromeMetrics.transition, value: pane.pages.isEmpty)
    }
}

extension View {
    /// A sheet's way out at the top of its right-hand column, and its main action if it has
    /// one at its foot (see SheetBottom).
    func sheetBottom(close label: String = "Close", disabled: Bool = false, primary: SheetAction? = nil,
                     action: @escaping () -> Void) -> some View {
        modifier(SheetBottom(closeLabel: label, close: action, primary: primary, closeDisabled: disabled))
    }
}

// MARK: - A switch between two or three views of one thing

/// Two or three views of one thing in one capsule track: every segment the same width with
/// the same room each side of its words, and the chosen one a filled pill inside the track,
/// so the control keeps one shape whichever side is chosen (MB: the system's segmented
/// control in a bar lost its track and its side room when its second half was chosen).
struct PaneSwitch<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(Value, String)]
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let chosen = option.0 == selection
                Button {
                    withAnimation(.snappy(duration: 0.22)) { selection = option.0 }
                } label: {
                    Text(option.1)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(chosen ? Color.black : Color.white.opacity(0.85))
                        .padding(.horizontal, ChromeSpace.l)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background {
                            if chosen {
                                Capsule().fill(Color.white).matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressDim())
                .accessibilityAddTraits(chosen ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.white.opacity(0.12)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        .fixedSize(horizontal: false, vertical: true)
    }
}
