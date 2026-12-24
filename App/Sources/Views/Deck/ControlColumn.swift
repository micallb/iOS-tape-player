import SwiftUI

/// Things the player's control column asks the tapes' pane beside it to do on the opened
/// Duo (the pane keeps its own sheets).
extension Notification.Name {
    static let crateNewTape = Notification.Name("spindle.crateNewTape")
    /// One of the crate's views was picked (the crate comes back from the 3D tape).
    static let crateModeChosen = Notification.Name("spindle.crateModeChosen")
    /// Arrange the shelf order by hand.
    static let crateArrange = Notification.Name("spindle.crateArrange")
}

/// One key (or set of keys) in the control column. Its order and which show are a choice
/// in Settings › Display › Control column; the default is the order below.
///
/// Kept few on purpose (MB: fifteen round buttons were overwhelming): PLAY pauses, STOP
/// becomes EJECT once stopped, the crate's views, its sort and Just Listen share one menu,
/// and searching is the field over the tapes.
enum ColumnItem: String, CaseIterable, Identifiable {
    case settings, tapes, keys, record, views, nowPlaying
    var id: String { rawValue }

    var name: String {
        switch self {
        case .settings: "Settings"
        case .tapes: "Tapes"
        case .record: "Record a tape"
        case .views: "Views, sort and Just Listen"
        case .keys: "Player keys"
        case .nowPlaying: "Now playing"
        }
    }

    var symbol: String {
        switch self {
        case .settings: "slider.horizontal.3"
        case .tapes: "square.stack.3d.down.right"
        case .record: "plus"
        case .views: "books.vertical"
        case .keys: "playpause"
        case .nowPlaying: "music.note"
        }
    }

    /// Where it shows, for the Settings list.
    var note: String? {
        switch self {
        case .tapes: "Closed Duo"
        case .record, .views: "Opened Duo"
        case .keys: "Always shown in 2D"
        case .nowPlaying: "Song, waveform, skip and radio"
        case .settings: "Always shown"
        }
    }

    /// Settings can't be switched off: it's the way back to this choice. Nor can the
    /// player's keys: some machines show none of their own from the front.
    var canHide: Bool { self != .settings && self != .keys }

    /// How many round keys it stands for.
    var count: Int { self == .keys ? KeyFunction.column.count : 1 }
}

/// Which of the column's keys have something to do where it's shown, and how they stand.
struct ColumnContents {
    var settings = true
    /// The tapes (cover screen only).
    var tapes = false
    /// The tapes' pane beside the player (opened Duo): record, and its views.
    var crate = false
    /// The player's keys: always in 2D, and in 3D when Settings say so.
    var transport = true
    var nowPlaying = true

    /// From one key's centre to the next: with room to spare, and at the closest.
    static let loose: CGFloat = 50, tight: CGFloat = 40
    /// The room between two groups of keys, in keys.
    static let breath: CGFloat = 0.35

    func has(_ item: ColumnItem) -> Bool {
        switch item {
        case .settings: settings
        case .tapes: tapes
        case .record, .views: crate
        case .keys: transport
        case .nowPlaying: nowPlaying
        }
    }

    func items(_ app: AppSettings) -> [ColumnItem] { app.columnItems.filter(has) }

    /// The column's length, in keys, counting the player's keys and the room round them.
    func length(_ app: AppSettings) -> CGFloat {
        let items = self.items(app)
        return CGFloat(items.reduce(0) { $0 + $1.count }) + (items.contains(.keys) ? 2 * Self.breath : 0)
    }

    /// How far apart the keys stand in a height, so none is ever cut off at the foot.
    func pitch(_ app: AppSettings, height: CGFloat) -> CGFloat {
        min(Self.loose, max(Self.tight, (height / max(1, length(app))).rounded(.down)))
    }
}

/// The one set of controls down the right edge of the screen, between the player and the
/// edge, in reach of the hand that holds the Duo: the same for every player (MB: the
/// Hotline's column is the standard; no bar under the machine, no big keys below it).
///
/// Settings, the tapes (cover screen), the player's keys, record and the tapes' views
/// (opened Duo) and the now playing bar's button, in the order Settings › Display ›
/// Control column keeps.
struct ControlColumn: View {
    var fullBleed: Bool
    var contents = ColumnContents()
    var topPad: CGFloat = 0
    var showTapes: (() -> Void)? = nil
    var justListen: (() -> Void)? = nil
    var showSettings: (() -> Void)? = nil
    /// The now playing bar's button: it's only ever out when asked for.
    var nowPlaying: Binding<Bool>? = nil

    @Environment(DeckController.self) private var deck
    @Environment(AppSettings.self) private var settings
    @AppStorage("browserMode") private var mode: BrowserMode = .rack
    @AppStorage("tapeSort") private var sort: TapeSort = .shelf
    @AppStorage("tapeSortReversed") private var sortReversed = false
    @AppStorage("tapeShelf") private var shelf: TapeShelf = .tapes

    /// One column's width.
    static func width(_ fullBleed: Bool) -> CGFloat { fullBleed ? 54 : 50 }

    var body: some View {
        GeometryReader { geo in
            let pitch = contents.pitch(settings, height: geo.size.height - topPad)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(contents.items(settings)) { item in
                        key(item)
                            // The player's keys stand together, a little apart from the rest.
                            .padding(.vertical, item == .keys ? pitch * ColumnContents.breath : 0)
                    }
                }
                .frame(width: geo.size.width)
                // Below the header row and the camera, never under them.
                .padding(.top, topPad)
            }
            .environment(\.columnPitch, pitch)
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.trailing, fullBleed ? 6 : 0)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Player controls")
    }

    @ViewBuilder private func key(_ item: ColumnItem) -> some View {
        switch item {
        case .settings:
            if let showSettings { ColumnButton(symbol: "slider.horizontal.3", label: "Settings", action: showSettings) }
        case .tapes:
            if let showTapes { ColumnButton(symbol: "square.stack.3d.down.right", label: "Tapes", action: showTapes) }
        case .record:
            ColumnButton(symbol: shelf == .podcasts ? "dot.radiowaves.up.forward" : "plus",
                         label: shelf == .podcasts ? "Record a podcast" : "Record a new tape") {
                NotificationCenter.default.post(name: .crateNewTape, object: nil)
            }
        case .views:
            viewsMenu
        case .keys:
            VStack(spacing: 0) {
                ForEach(shownKeys, id: \.self) { f in transportKey(f) }
            }
            .animation(.easeOut(duration: 0.2), value: shownKeys)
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

    /// Winding needs a tape: without one there's only PLAY and the door.
    private var shownKeys: [KeyFunction] {
        KeyFunction.column.filter { deck.tape != nil || ($0 != .rewind && $0 != .fastForward) }
    }

    /// One of the player's keys. PLAY pauses while the tape plays; STOP opens (and shuts)
    /// the door of every machine once it's stopped, and shows it will.
    private func transportKey(_ f: KeyFunction) -> some View {
        let logic = KeyLogic(deck: deck, mechanics: settings.player.mechanics)
        let sounding = deck.transport == .playing && !deck.isPaused
        let symbol: String, label: String
        switch f {
        case .play:
            symbol = sounding ? "pause.fill" : "play.fill"
            label = sounding ? "Pause" : "Play"
        case .stop:
            symbol = deck.transport == .stopped ? "eject.fill" : "stop.fill"
            label = deck.transport == .stopped ? (deck.doorOpen ? "Close the door" : "Open the door") : "Stop"
        default:
            symbol = Self.symbol(f)
            label = f.label
        }
        return TransportColumnKey(symbol: symbol, label: label, latched: logic.latched(f),
                                  down: {
                                      switch f {
                                      case .play: if deck.transport == .playing { deck.togglePause() } else { deck.pressPlay() }
                                      case .stop: deck.pressColumnStop()
                                      default: logic.down(f)
                                      }
                                  },
                                  up: { logic.up(f) })
    }

    /// How the tapes are shown, their order, and Just Listen, in one menu.
    private var viewsMenu: some View {
        Menu {
            Section {
                ForEach(BrowserMode.offered) { m in
                    Button {
                        deck.fx.play(.click)
                        mode = m
                        NotificationCenter.default.post(name: .crateModeChosen, object: nil)
                    } label: {
                        Label(m.name, systemImage: mode == m ? "checkmark" : m.symbol)
                    }
                }
            }
            Section {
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
                    Label("Sort: \(sort.name)", systemImage: "arrow.up.arrow.down")
                }
            }
            if let justListen {
                Section {
                    Button(action: justListen) { Label("Just Listen", systemImage: "headphones") }
                }
            }
        } label: {
            ColumnFace(symbol: mode.symbol)
        }
        .menuStyle(.button)
        .buttonStyle(PressDim())
        .accessibilityLabel("Views, sort and Just Listen")
    }

    static func symbol(_ f: KeyFunction) -> String {
        switch f {
        case .stop: "stop.fill"
        case .rewind: "backward.fill"
        case .play: "play.fill"
        case .fastForward: "forward.fill"
        case .pause: "pause.fill"
        case .eject: "eject.fill"
        case .record: "record.circle"
        }
    }
}

/// How far apart the column's keys stand (see ColumnContents.pitch).
private struct ColumnPitchKey: EnvironmentKey {
    static let defaultValue = ChromeMetrics.hit
}

extension EnvironmentValues {
    var columnPitch: CGFloat {
        get { self[ColumnPitchKey.self] }
        set { self[ColumnPitchKey.self] = newValue }
    }
}

/// The round face every button in the column shares: one size, one look.
struct ColumnFace: View {
    let symbol: String
    var on = false
    @Environment(\.columnPitch) private var pitch
    @Environment(\.tableSurface) private var surface

    var body: some View {
        // A little smaller where the keys stand close, so there's always air between them.
        let side = min(40, pitch - 4)
        return Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(on ? AnyShapeStyle(TableAccent()) : AnyShapeStyle(.tableInk(0.85)))
            .frame(width: side, height: side)
            .background(Circle().fill(on ? Color.black.opacity(0.55) : surface.chip))
            .overlay(Circle().strokeBorder(on ? AnyShapeStyle(TableAccent().opacity(0.7)) : AnyShapeStyle(surface.chipEdge), lineWidth: 1))
            // The place to tap reaches past the circle, to the next key's.
            .frame(width: ChromeMetrics.hit, height: pitch)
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
