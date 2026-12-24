import SwiftUI

/// Things the player's control column asks the tapes' pane beside it to do on the opened
/// Duo (the pane keeps its own search field and its sheets).
extension Notification.Name {
    static let crateStartSearch = Notification.Name("spindle.crateStartSearch")
    static let crateNewTape = Notification.Name("spindle.crateNewTape")
    /// One of the crate's views was picked (the crate comes back from the 3D tape).
    static let crateModeChosen = Notification.Name("spindle.crateModeChosen")
    /// Arrange the shelf order by hand.
    static let crateArrange = Notification.Name("spindle.crateArrange")
}

/// One key (or set of keys) in the control column. Its order and which show are a choice
/// in Settings › Display › Control column; the default is the order below.
enum ColumnItem: String, CaseIterable, Identifiable {
    case settings, tapes, justListen, search, record, views, sort, keys, nowPlaying
    var id: String { rawValue }

    var name: String {
        switch self {
        case .settings: "Settings"
        case .tapes: "Tapes"
        case .justListen: "Just Listen"
        case .search: "Search"
        case .record: "Record a tape"
        case .views: "Crate views"
        case .sort: "Sort"
        case .keys: "Player keys"
        case .nowPlaying: "Now playing"
        }
    }

    var symbol: String {
        switch self {
        case .settings: "slider.horizontal.3"
        case .tapes: "square.stack.3d.down.right"
        case .justListen: "headphones"
        case .search: "magnifyingglass"
        case .record: "plus"
        case .views: "books.vertical"
        case .sort: "arrow.up.arrow.down"
        case .keys: "playpause"
        case .nowPlaying: "music.note"
        }
    }

    /// Where it shows, for the Settings list.
    var note: String? {
        switch self {
        case .tapes: "Closed Duo"
        case .justListen, .search, .record, .views, .sort: "Opened Duo"
        case .keys: "Players with keys on their side"
        case .nowPlaying: "When the bar is out of the way"
        case .settings: "Always shown"
        }
    }

    /// Settings can't be switched off: it's the way back to this choice.
    var canHide: Bool { self != .settings }
}

/// The one column of controls down the right edge of the screen, between the player and
/// the edge, in reach of the hand that holds the Duo (MB: one column of matching round
/// buttons, no slide-out drawer, nothing split between the top and the side).
///
/// Top to bottom: Settings, the tapes (cover screen), Just Listen (opened Duo); on the
/// opened Duo the tapes' own controls (search, record, the four views, sort); then the
/// machine's keys when they aren't on its face, and the now playing bar's button.
struct ControlColumn: View {
    var fullBleed: Bool
    var showTapes: (() -> Void)? = nil
    var justListen: (() -> Void)? = nil
    var showSettings: (() -> Void)? = nil
    /// The opened Duo: the tapes' pane beside the player has its controls here.
    var crateControls = false
    /// The machine's keys, when they have no place on its face.
    var transport: PlayerMechanics? = nil
    /// The now playing bar's button, when the bar waits off the screen.
    var nowPlaying: Binding<Bool>? = nil

    @Environment(DeckController.self) private var deck
    @Environment(AppSettings.self) private var settings
    @AppStorage("browserMode") private var mode: BrowserMode = .rack
    @AppStorage("tapeSort") private var sort: TapeSort = .shelf
    @AppStorage("tapeSortReversed") private var sortReversed = false
    @AppStorage("tapeShelf") private var shelf: TapeShelf = .tapes

    static func width(_ fullBleed: Bool) -> CGFloat { fullBleed ? 54 : 50 }

    var body: some View {
        GeometryReader { geo in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: ChromeSpace.s) {
                    // In the order Settings › Display › Control column keeps, without the
                    // keys switched off there (Settings itself is always shown).
                    ForEach(settings.columnItems.filter(available), id: \.self) { item in
                        key(item)
                    }
                }
                .frame(width: geo.size.width)
                // Below the header row and the camera, never under them.
                .padding(.top, FaceMetrics.header + (fullBleed ? 8 : 4))
                .padding(.bottom, ChromeSpace.m)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.trailing, fullBleed ? 6 : 0)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Player controls")
    }

    /// Whether a key has something to do here: the tapes only on the cover screen, Just
    /// Listen only beside the tapes, the crate's keys only on the opened Duo, the machine's
    /// keys only when they aren't on its face.
    private func available(_ item: ColumnItem) -> Bool {
        switch item {
        case .settings: showSettings != nil
        case .tapes: showTapes != nil
        case .justListen: justListen != nil
        case .search, .record, .views, .sort: crateControls
        case .keys: transport != nil
        case .nowPlaying: nowPlaying != nil
        }
    }

    @ViewBuilder private func key(_ item: ColumnItem) -> some View {
        switch item {
        case .settings:
            if let showSettings { ColumnButton(symbol: "slider.horizontal.3", label: "Settings", action: showSettings) }
        case .tapes:
            if let showTapes { ColumnButton(symbol: "square.stack.3d.down.right", label: "Tapes", action: showTapes) }
        case .justListen:
            if let justListen { ColumnButton(symbol: "headphones", label: "Just Listen", action: justListen) }
        case .search:
            ColumnButton(symbol: "magnifyingglass", label: "Search tapes and songs") {
                NotificationCenter.default.post(name: .crateStartSearch, object: nil)
            }
        case .record:
            ColumnButton(symbol: shelf == .podcasts ? "dot.radiowaves.up.forward" : "plus",
                         label: shelf == .podcasts ? "Record a podcast" : "Record a new tape") {
                NotificationCenter.default.post(name: .crateNewTape, object: nil)
            }
        case .views:
            ForEach(BrowserMode.offered) { m in
                ColumnButton(symbol: m.symbol, label: m.name, on: mode == m) {
                    deck.fx.play(.click)
                    mode = m
                    NotificationCenter.default.post(name: .crateModeChosen, object: nil)
                }
            }
        case .sort:
            sortMenu
        case .keys:
            if let transport {
                let logic = KeyLogic(deck: deck, mechanics: transport)
                ForEach(transport.fitted, id: \.self) { f in
                    TransportColumnKey(symbol: Self.symbol(f, stopEjects: transport.stopEjects),
                                       label: logic.label(f), latched: logic.latched(f),
                                       down: { logic.down(f) }, up: { logic.up(f) })
                }
            }
        case .nowPlaying:
            if let nowPlaying {
                ColumnButton(symbol: "music.note", label: nowPlaying.wrappedValue ? "Hide now playing" : "Now playing",
                             on: nowPlaying.wrappedValue) {
                    deck.fx.play(.click, gain: 0.5)
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { nowPlaying.wrappedValue.toggle() }
                }
            }
        }
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort by", selection: $sort) {
                ForEach(TapeSort.allCases) { o in
                    Label(o.name, systemImage: o.symbol).tag(o)
                }
            }
            Divider()
            Toggle(isOn: $sortReversed) {
                Label("Reverse order", systemImage: "arrow.up.arrow.down")
            }
            Divider()
            Button {
                NotificationCenter.default.post(name: .crateArrange, object: nil)
            } label: {
                Label("Arrange the shelf", systemImage: "line.3.horizontal")
            }
        } label: {
            ColumnFace(symbol: "arrow.up.arrow.down", on: sort != .shelf || sortReversed)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Sort tapes: \(sort.name)")
    }

    static func symbol(_ f: KeyFunction, stopEjects: Bool) -> String {
        switch f {
        case .stop: "stop.fill"
        case .rewind: "backward.fill"
        case .play: "play.fill"
        case .fastForward: "forward.fill"
        case .pause: "pause.fill"
        case .eject: "eject.fill"
        }
    }
}

/// The round face every button in the column shares: one size, one look.
struct ColumnFace: View {
    let symbol: String
    var on = false
    @Environment(\.tableSurface) private var surface

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(on ? AnyShapeStyle(TableAccent()) : AnyShapeStyle(.tableInk(0.85)))
            .frame(width: 40, height: 40)
            .background(Circle().fill(on ? Color.black.opacity(0.55) : surface.chip))
            .overlay(Circle().strokeBorder(on ? AnyShapeStyle(TableAccent().opacity(0.7)) : AnyShapeStyle(surface.chipEdge), lineWidth: 1))
            // The circle is 40 points; the place to tap reaches the full 44.
            .frame(width: ChromeMetrics.hit, height: ChromeMetrics.hit)
            .contentShape(Rectangle())
    }
}

/// One round button in the column.
struct ColumnButton: View {
    let symbol: String
    let label: String
    var on = false
    let action: () -> Void

    var body: some View {
        Button(action: action) { ColumnFace(symbol: symbol, on: on) }
            .buttonStyle(PressDim())
            .accessibilityLabel(label)
            .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A machine key as a round button: down the instant the finger lands, up when it lifts
/// (so a held rewind or fast forward winds for as long as it's held), lit while latched.
private struct TransportColumnKey: View {
    let symbol: String
    let label: String
    let latched: Bool
    let down: () -> Void
    let up: () -> Void
    @State private var pressed = false

    var body: some View {
        ColumnFace(symbol: symbol, on: latched || pressed)
            .scaleEffect(pressed ? 0.93 : 1)
            .animation(.spring(response: 0.12, dampingFraction: 0.6), value: pressed)
            .onPress(down: { if !pressed { pressed = true; down() } },
                     up: { pressed = false; up() })
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(latched ? .isSelected : [])
            .accessibilityAction { down(); up() }
    }
}
