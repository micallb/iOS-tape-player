import SwiftUI

/// The face of the chosen player. It fills whatever it is given: the whole cover screen
/// when the Duo is folded (the phone *is* the player), or its half of the inner screen.
struct PlayerFace: View {
    /// Full-bleed (cover screen) or a free-standing machine (inner screen).
    var fullBleed: Bool
    var showTapes: (() -> Void)? = nil
    var showSettings: () -> Void = {}
    /// The opened Duo only: step into Just Listen (the key beside Settings), and whether
    /// it's on (the header's keys stand aside while it is).
    var justListen: (() -> Void)? = nil
    var listening = false
    /// The opened Duo held upright: the player is in the lower pane, under the tapes.
    var underTapes = false
    @Environment(AppSettings.self) var settings

    var body: some View {
        Group {
            if let plate = PlateAssets.find(settings.player) {
                PhotoFace(assets: plate, fullBleed: fullBleed, showTapes: showTapes, showSettings: showSettings,
                          justListen: justListen, listening: listening, crateControls: justListen != nil, underTapes: underTapes)
            } else {
                // A drawn machine (no photograph): its keys are on its face; Settings, the
                // tapes and Just Listen are in the same column down the right side as on
                // every other player, not in the machine's top strip (MB's review).
                HStack(spacing: 0) {
                    Group {
                        switch settings.player.family {
                        case .portable: PortableFace(fullBleed: fullBleed, showTapes: showTapes, showSettings: showSettings)
                        case .boombox: BoomboxFace(fullBleed: fullBleed, showTapes: showTapes, showSettings: showSettings)
                        case .homeDeck: HomeDeckFace(fullBleed: fullBleed, showTapes: showTapes, showSettings: showSettings)
                        }
                    }
                    // A drawn machine carries its own dark housing under its words.
                    .onFelt()
                    if !listening {
                        ControlColumn(fullBleed: fullBleed,
                                      contents: ColumnContents(tapes: showTapes != nil, crate: justListen != nil, nowPlaying: false),
                                      topPad: FaceMetrics.columnTop(fullBleed: fullBleed, underTapes: underTapes),
                                      showTapes: showTapes, justListen: justListen, showSettings: showSettings)
                            .frame(width: ControlColumn.width(fullBleed))
                    }
                }
            }
        }
        .id(settings.player.id)
        .transition(.opacity)
    }
}

// MARK: - Portable

private struct PortableFace: View {
    let fullBleed: Bool
    let showTapes: (() -> Void)?
    let showSettings: () -> Void
    @Environment(AppSettings.self) var settings

    var body: some View {
        let m = settings.player
        ZStack {
            DeckHousing(cornerRadius: fullBleed ? 0 : 30)
                .ignoresSafeArea()
            if !fullBleed { CornerScrews() }
            VStack(spacing: 12) {
                FaceHeader(showTapes: showTapes, showSettings: showSettings)
                if m.keysOnTop {
                    TransportKeys().frame(height: 70)
                }
                if m.meters != .none {
                    MeterBridge().frame(height: m.meters == .needles ? 66 : 44)
                }
                HStack(spacing: 10) {
                    CassetteWindow(onEmptyTap: showTapes ?? {})
                    VolumeColumn()
                }
                Panel(cornerRadius: 14) {
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            if m.hotline { HotlineButton() }
                            if m.counter { TapeCounter() }
                            SourceStrip(style: m.display)
                        }
                        if !m.keysOnTop {
                            TransportKeys().frame(height: 70)
                        }
                    }
                    .padding(10)
                }
            }
            .padding(.horizontal, fullBleed ? 14 : 20)
            .padding(.top, fullBleed ? 6 : 20)
            .padding(.bottom, fullBleed ? 8 : 18)
        }
    }
}

// MARK: - Boombox

private struct BoomboxFace: View {
    let fullBleed: Bool
    let showTapes: (() -> Void)?
    let showSettings: () -> Void
    @Environment(AppSettings.self) var settings

    var body: some View {
        let m = settings.player
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height * 1.15
            VStack(spacing: 0) {
                CarryHandle().frame(height: wide ? 34 : 28).padding(.horizontal, geo.size.width * 0.16)
                ZStack {
                    DeckHousing(cornerRadius: fullBleed ? 18 : 28)
                    if wide {
                        let speaker = min(geo.size.height * 0.62, geo.size.width * 0.27)
                        HStack(spacing: 14) {
                            Speaker().frame(width: speaker, height: speaker)
                            VStack(spacing: 10) {
                                FaceHeader(showTapes: showTapes, showSettings: showSettings)
                                if m.radio { RadioDial().frame(height: 30) }
                                MeterBridge().frame(height: m.meters == .needles ? 54 : 40)
                                CassetteWindow(allowVertical: false, onEmptyTap: showTapes ?? {})
                                SourceStrip(style: m.display)
                                TransportKeys().frame(height: 60)
                            }
                            Speaker().frame(width: speaker, height: speaker)
                        }
                        .padding(16)
                    } else {
                        VStack(spacing: 10) {
                            FaceHeader(showTapes: showTapes, showSettings: showSettings)
                            HStack(spacing: 12) {
                                Speaker()
                                if m.radio || m.meters != .none {
                                    VStack(spacing: 8) {
                                        if m.radio { RadioDial().frame(height: 28) }
                                        MeterBridge()
                                    }
                                    .frame(maxWidth: geo.size.width * 0.3)
                                }
                                Speaker()
                            }
                            .frame(height: min(geo.size.width * 0.42, geo.size.height * 0.3))
                            CassetteWindow(allowVertical: false, onEmptyTap: showTapes ?? {})
                            SourceStrip(style: m.display)
                            TransportKeys().frame(height: 64)
                        }
                        .padding(14)
                    }
                }
            }
        }
        .padding(fullBleed ? 6 : 0)
        .background {
            if fullBleed { Color.black.ignoresSafeArea() }
        }
    }
}

// MARK: - Home deck

private struct HomeDeckFace: View {
    let fullBleed: Bool
    let showTapes: (() -> Void)?
    let showSettings: () -> Void
    @Environment(AppSettings.self) var settings

    var body: some View {
        let m = settings.player
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height * 1.15
            ZStack {
                DeckHousing(cornerRadius: fullBleed ? 0 : 14)
                    .ignoresSafeArea()
                if !fullBleed { RackEars() }
                VStack(spacing: 12) {
                    FaceHeader(showTapes: showTapes, showSettings: showSettings)
                    if wide {
                        HStack(spacing: 14) {
                            CassetteWindow(allowVertical: false, onEmptyTap: showTapes ?? {})
                                .frame(width: geo.size.width * 0.48)
                            VStack(spacing: 10) {
                                Panel(cornerRadius: 8) { MeterBridge().padding(8) }
                                HStack(spacing: 10) {
                                    if m.counter { TapeCounter() }
                                    SourceStrip(style: m.display)
                                }
                                Spacer(minLength: 0)
                                VolumeKnob().frame(width: 64, height: 64)
                            }
                        }
                    } else {
                        CassetteWindow(allowVertical: false, onEmptyTap: showTapes ?? {})
                        Panel(cornerRadius: 8) { MeterBridge().padding(8) }
                            .frame(height: m.meters == .needles ? 80 : 60)
                        HStack(spacing: 10) {
                            if m.counter { TapeCounter() }
                            SourceStrip(style: m.display)
                            VolumeKnob().frame(width: 44, height: 44)
                        }
                    }
                    TransportKeys().frame(height: 62)
                }
                .padding(.horizontal, fullBleed ? 14 : 26)
                .padding(.vertical, fullBleed ? 8 : 18)
            }
        }
    }
}

// MARK: - Shared parts

private struct CornerScrews: View {
    var body: some View {
        VStack {
            HStack { Screw(angle: 12); Spacer(); Screw(angle: 70) }
            Spacer()
            HStack { Screw(angle: 40); Spacer(); Screw(angle: 101) }
        }
        .padding(11)
        .allowsHitTesting(false)
    }
}

/// The mounting ears of a rack component, with their screw holes.
private struct RackEars: View {
    var body: some View {
        HStack {
            VStack { Screw(size: 12, angle: 30); Spacer(); Screw(size: 12, angle: 80) }
            Spacer()
            VStack { Screw(size: 12, angle: 55); Spacer(); Screw(size: 12, angle: 5) }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 14)
        .allowsHitTesting(false)
    }
}

private struct FaceHeader: View {
    let showTapes: (() -> Void)?
    let showSettings: () -> Void
    @Environment(DeckController.self) var deck
    @Environment(AppSettings.self) var settings

    var body: some View {
        let m = settings.player
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Engraved(text: "SPINDLE", size: 18, weight: .black, tracking: 5)
                    Text(m.code)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(m.accent)
                }
                HStack(spacing: 6) {
                    Engraved(text: m.caption, size: 6.5, weight: .semibold, tracking: 1.2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    LED(on: deck.isRunning, color: Color(red: 1, green: 0.28, blue: 0.18), size: 5)
                }
            }
            OfflineIndicator()
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                Engraved(text: "AUTO REVERSE", size: 6, weight: .heavy, tracking: 1)
                HStack(spacing: 5) {
                    Image(systemName: "arrowtriangle.left.fill")
                        .foregroundStyle(deck.hasTape && deck.direction == .reverse ? Color(red: 1, green: 0.35, blue: 0.2) : m.engraving.opacity(0.35))
                    Image(systemName: "arrowtriangle.right.fill")
                        .foregroundStyle(deck.hasTape && deck.direction == .forward ? Color(red: 1, green: 0.35, blue: 0.2) : m.engraving.opacity(0.35))
                }
                .font(.system(size: 8))
            }
        }
        .padding(.horizontal, 6)
        .clearOfOcclusions()
    }
}

private struct VolumeColumn: View {
    var body: some View {
        VStack(spacing: 6) {
            Engraved(text: "VOL", size: 7, tracking: 1)
            VolumeWheel().frame(width: 18)
            Engraved(text: "MAX", size: 6, tracking: 0.8)
        }
        .frame(maxHeight: 190)
    }
}

/// Rotary volume knob for home decks. Drag up or down.
private struct VolumeKnob: View {
    @Environment(DeckController.self) var deck
    @Environment(AppSettings.self) var settings
    @State var startValue: Double?

    var body: some View {
        let v = settings.volume
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(Color.black.opacity(0.5)).padding(-3)
                Circle().fill(AngularGradient(colors: [Color(white: 0.85), Color(white: 0.45), Color(white: 0.9), Color(white: 0.4), Color(white: 0.85)], center: .center))
                Circle().fill(RadialGradient(colors: [Color(white: 0.75), Color(white: 0.5)], center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: d * 0.4))
                    .padding(d * 0.12)
                Capsule().fill(Color.black.opacity(0.75))
                    .frame(width: 3, height: d * 0.22)
                    .offset(y: -d * 0.28)
                    .rotationEffect(.degrees(-135 + 270 * v))
            }
            .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
            .frame(width: d, height: d)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
            .gesture(DragGesture(minimumDistance: 1)
                .onChanged { g in
                    if startValue == nil { startValue = v }
                    deck.setVolume((startValue ?? v) - Double(g.translation.height / 220))
                }
                .onEnded { _ in startValue = nil; settings.save() })
        }
        .accessibilityElement()
        .accessibilityLabel("Volume")
        .accessibilityValue("\(Int(settings.volume * 10))")
        .accessibilityAdjustableAction { dir in
            deck.setVolume(settings.volume + (dir == .increment ? 0.1 : -0.1))
        }
    }
}

/// Needle VU meters or LED bars, whichever the model had.
private struct MeterBridge: View {
    @Environment(AppSettings.self) var settings
    @Environment(DeckController.self) var deck

    var body: some View {
        let m = settings.player
        switch m.meters {
        case .needles:
            HStack(spacing: 8) {
                VUMeter(channel: "L", lit: deck.hasTape)
                VUMeter(channel: "R", lit: deck.hasTape)
            }
        case .leds:
            LEDMeters(color: m.display == .vfd ? m.accent : nil)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.black.opacity(0.85)))
        case .none:
            EmptyView()
        }
    }
}

/// The orange talk-over button: hold it and the music dips so you can hear the room.
private struct HotlineButton: View {
    @Environment(DeckController.self) var deck
    @Environment(AppSettings.self) var settings
    @State var held = false

    var body: some View {
        let accent = settings.player.accent
        Circle()
            .fill(RadialGradient(colors: [accent.mix(.white, 0.3), accent, accent.mix(.black, 0.35)],
                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 22))
            .overlay(Circle().strokeBorder(.black.opacity(0.4), lineWidth: 1))
            .overlay(Text("HOT\nLINE").font(.system(size: 6.5, weight: .black)).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.9)))
            .frame(width: 38, height: 38)
            .scaleEffect(held ? 0.92 : 1)
            .shadow(color: .black.opacity(0.45), radius: held ? 1 : 3, y: held ? 1 : 3)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !held else { return }
                    held = true
                    deck.duck(true)
                }
                .onEnded { _ in
                    held = false
                    deck.duck(false)
                })
            // The dip is never saved, and never outlives the button.
            .onDisappear { if held { held = false; deck.duck(false) } }
            .accessibilityLabel("Hotline: hold to talk over the music")
    }
}

/// Speaker: perforated grille over a cone that moves with the music.
private struct Speaker: View {
    @Environment(AppSettings.self) var settings

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(Color(white: 0.04))
                SpeakerCone(d: d)
                SpeakerGrille(dark: settings.player.bandIsDark, d: d)
                    .equatable()
                    .drawingGroup()
                Circle().strokeBorder(LinearGradient(colors: [.black.opacity(0.7), .white.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 3)
            }
            .frame(width: d, height: d)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .accessibilityHidden(true)
    }
}

private struct SpeakerCone: View {
    let d: CGFloat
    @Environment(DeckController.self) var deck

    var body: some View {
        let level = (deck.motion.needleL + deck.motion.needleR) / 2
        ZStack {
            Circle().fill(Color(white: 0.16)).padding(d * 0.08)
            Circle().fill(RadialGradient(colors: [Color(white: 0.22), Color(white: 0.06)], center: .center, startRadius: d * 0.06, endRadius: d * 0.36))
                .padding(d * 0.13)
                .scaleEffect(1 + level * 0.035)
            Circle().fill(RadialGradient(colors: [Color(white: 0.42), Color(white: 0.12)], center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: d * 0.12))
                .frame(width: d * 0.24, height: d * 0.24)
                .scaleEffect(1 + level * 0.08)
        }
    }
}

private struct SpeakerGrille: View, Equatable {
    let dark: Bool
    let d: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let r = size.width / 2
            let center = CGPoint(x: r, y: r)
            var sheet = Path(ellipseIn: CGRect(origin: .zero, size: size))
            let pitch: CGFloat = max(5, size.width / 34)
            let hole = pitch * 0.32
            var y = pitch / 2
            var row = 0
            while y < size.height {
                var x = pitch / 2 + (row % 2 == 0 ? 0 : pitch / 2)
                while x < size.width {
                    if hypot(x - center.x, y - center.y) < r - pitch {
                        sheet.addEllipse(in: CGRect(x: x - hole, y: y - hole, width: hole * 2, height: hole * 2))
                    }
                    x += pitch
                }
                y += pitch * 0.87
                row += 1
            }
            let metal = dark ? Color(white: 0.2) : Color(white: 0.72)
            ctx.fill(sheet, with: .linearGradient(Gradient(colors: [metal.mix(.white, 0.2), metal, metal.mix(.black, 0.25)]),
                                                  startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)),
                     style: FillStyle(eoFill: true))
        }
    }
}

/// AM/FM tuning scale with its pointer.
private struct RadioDial: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 4), with: .color(Color(white: 0.06)))
            let fm = ["88", "92", "96", "100", "104", "108"], am = ["530", "600", "800", "1000", "1400", "1600"]
            for (i, f) in fm.enumerated() {
                let x = w * (0.08 + 0.84 * CGFloat(i) / CGFloat(fm.count - 1))
                ctx.draw(Text(f).font(.system(size: h * 0.26, weight: .semibold)).foregroundColor(Color(red: 0.95, green: 0.85, blue: 0.6)), at: CGPoint(x: x, y: h * 0.28))
                ctx.draw(Text(am[i]).font(.system(size: h * 0.22, weight: .semibold)).foregroundColor(Color(white: 0.75)), at: CGPoint(x: x, y: h * 0.75))
            }
            for k in 0...40 {
                let x = w * (0.08 + 0.84 * CGFloat(k) / 40)
                ctx.fill(Path(CGRect(x: x, y: h * 0.46, width: 0.8, height: k % 4 == 0 ? h * 0.12 : h * 0.07)), with: .color(.white.opacity(0.6)))
            }
            ctx.draw(Text("FM").font(.system(size: h * 0.22, weight: .black)).foregroundColor(.white.opacity(0.7)), at: CGPoint(x: w * 0.03, y: h * 0.28))
            ctx.draw(Text("AM").font(.system(size: h * 0.22, weight: .black)).foregroundColor(.white.opacity(0.7)), at: CGPoint(x: w * 0.03, y: h * 0.75))
            let px = w * 0.57
            ctx.fill(Path(CGRect(x: px - 1, y: 2, width: 2, height: h - 4)), with: .color(Color(red: 1, green: 0.2, blue: 0.1)))
        }
        .drawingGroup()
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(LinearGradient(colors: [.black.opacity(0.6), .white.opacity(0.4)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

/// Chrome carry handle across the top of a boombox.
private struct CarryHandle: View {
    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            ZStack(alignment: .top) {
                Capsule()
                    .fill(LinearGradient(stops: [
                        .init(color: Color(white: 0.95), location: 0),
                        .init(color: Color(white: 0.55), location: 0.45),
                        .init(color: Color(white: 0.85), location: 0.6),
                        .init(color: Color(white: 0.4), location: 1),
                    ], startPoint: .top, endPoint: .bottom))
                    .frame(height: h * 0.42)
                HStack {
                    post(h)
                    Spacer()
                    post(h)
                }
                .padding(.horizontal, h * 0.4)
            }
            .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
        }
        .accessibilityHidden(true)
    }

    private func post(_ h: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(LinearGradient(colors: [Color(white: 0.3), Color(white: 0.12)], startPoint: .leading, endPoint: .trailing))
            .frame(width: h * 0.5, height: h)
    }
}

struct EngravedButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    @Environment(AppSettings.self) var settings

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(settings.player.engraving)
                .frame(width: 34, height: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.12)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(LinearGradient(colors: [.black.opacity(0.35), .white.opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        }
        .buttonStyle(PressDim())
        .accessibilityLabel(label)
    }
}

/// Where the current song is shown: a paper index card under clear plastic in a window
/// recessed into the metal, a fluorescent display or an LCD, with the AMS rocker beside it
/// for the next or last song. Tap the window for the tape itself: its songs, or the
/// cassette, J-card and booklet in your hands.
struct TrackStrip: View {
    var style: DisplayKind = .maskingTape
    /// The expanded ribbon: the window fills the bar's height, with the song on its own
    /// line, the artist under it and the time.
    var expanded = false
    var onTap: (() -> Void)? = nil
    @Environment(DeckController.self) var deck
    @Environment(AppSettings.self) var settings
    /// The room's own type and colours (Match room appearance): only the words and the
    /// glass behind them change; the window, its bezel and the rocker stay the machine's.
    @Environment(\.roomAppearance) var room
    @State private var showTape = false
    /// Where a finger dragging across the window has put the song, 0 to 1, until it lifts.
    @State private var scrubTo: Double?
    @State private var scrubFrom: Double = 0
    @State private var windowWidth: CGFloat = 1

    var body: some View {
        let ink = deck.tape?.ink ?? .typewriter
        let canScrub = settings.scrubNowPlaying && deck.currentTrack != nil && !deck.radio.isOn
        let text: String = {
            guard let tape = deck.tape else { return style == .maskingTape ? "no tape — tap the window" : "NO TAPE" }
            if let t = deck.currentTrackRef {
                return "\(t.title)" + (t.artist.isEmpty || t.artist == tape.artist ? "" : " — \(t.artist)")
            }
            return deck.isRunning ? "· · · blank tape · · ·" : "\(tape.title) · side \(deck.playingSide.letter)"
        }()
        let number = deck.currentTrack.map { "\($0 + 1)." } ?? ""
        // The song alone, and what goes under it: its artist, or the tape and side.
        let title: String = {
            guard deck.tape != nil, let t = deck.currentTrackRef else { return text }
            return t.title
        }()
        let detail: String = {
            guard let tape = deck.tape, let t = deck.currentTrackRef else { return "" }
            let who = t.artist.isEmpty ? tape.artist : t.artist
            return [who, "\(tape.title) · side \(deck.playingSide.letter)"].filter { !$0.isEmpty }.joined(separator: "  ·  ")
        }()
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                face
                Group {
                    switch style {
                    case .maskingTape:
                        IndexCardLine(number: number, title: title, detail: detail, ink: ink, expanded: expanded, room: room)
                    case .vfd:
                        // A fluorescent readout: the room's pale luminous sage in its mono,
                        // with less bloom; Spindle's own cyan glow otherwise.
                        let glow = room?.glow ?? Color(red: 0.4, green: 1, blue: 0.88)
                        Text((number + " " + text).uppercased())
                            .font(room?.numbers(expanded ? 17 : 12) ?? .system(size: expanded ? 17 : 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(glow)
                            .shadow(color: glow.opacity(room == nil ? 0.8 : 0.4), radius: room == nil ? 4 : 2.5)
                            .lineLimit(expanded ? 2 : 1).minimumScaleFactor(0.6)
                    case .lcd:
                        // A grey LCD keeps its own glass (the machine's); only its type and
                        // ink follow the room.
                        Text((number + " " + text).uppercased())
                            .font(room?.numbers(expanded ? 17 : 12) ?? .system(size: expanded ? 17 : 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(room.map { $0.ink.opacity(0.9) } ?? Color.black.opacity(0.78))
                            .shadow(color: .black.opacity(0.15), radius: 0, x: 1, y: 1)
                            .lineLimit(expanded ? 2 : 1).minimumScaleFactor(0.6)
                    }
                }
                .padding(.horizontal, 12)
                // The clear cover over the window catches the light.
                LinearGradient(stops: [.init(color: .white.opacity(0.22), location: 0), .init(color: .white.opacity(0.04), location: 0.42),
                                       .init(color: .clear, location: 0.5), .init(color: .white.opacity(0.05), location: 1)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .allowsHitTesting(false)
                    .padding(3)
                if canScrub {
                    ScrubLine(dragging: scrubTo, fill: progressColour, font: room.map { $0.numbers(10) })
                        .allowsHitTesting(false)
                }
            }
            .frame(height: expanded ? nil : 30)
            .frame(maxHeight: expanded ? CGFloat.infinity : nil)
            .overlay(alignment: .bottomTrailing) {
                if expanded, style == .maskingTape { TrackTime(room: room).padding(.trailing, 12).padding(.bottom, 10) }
            }
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { windowWidth = max(1, g.size.width) }
                    .onChange(of: g.size.width) { _, w in windowWidth = max(1, w) }
            })
            // Set into the metal: shadow along the top inside edge, light along the bottom.
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.black.opacity(0.85), .black.opacity(0.4), .white.opacity(0.35)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture {
                if let onTap { onTap() } else if deck.tape != nil { deck.fx.play(.click, gain: 0.6); showTape = true }
            }
            // Drag across the window to wind through the song (Settings can turn it off).
            .gesture(DragGesture(minimumDistance: 8)
                .onChanged { g in
                    if scrubTo == nil { scrubFrom = deck.trackProgress ?? 0 }
                    scrubTo = min(1, max(0, scrubFrom + Double(g.translation.width / windowWidth)))
                }
                .onEnded { _ in
                    if let f = scrubTo { deck.scrub(to: f) }
                    scrubTo = nil
                }, including: canScrub ? .all : .subviews)
            .accessibilityElement(children: .combine)
            .accessibilityHint(deck.tape == nil ? "" : "Shows the tape's songs, case and booklet")
            .accessibilityAddTraits(.isButton)
            .accessibilityAdjustableAction { dir in
                guard canScrub, let p = deck.trackProgress else { return }
                deck.scrub(to: p + (dir == .increment ? 0.1 : -0.1))
            }
            AMSRocker()
        }
        .fullScreenCover(isPresented: $showTape) { TapeInHandSheet() }
    }

    /// The line of progress along the window's foot: the room's sage (lit sage behind
    /// fluorescent glass), or Spindle's orange.
    private var progressColour: Color {
        guard let room else { return Color(red: 1, green: 0.4, blue: 0.2) }
        switch style {
        case .maskingTape: return room.sage
        case .vfd: return room.glowProgress
        case .lcd: return room.olive
        }
    }

    /// What's behind the window glass.
    @ViewBuilder private var face: some View {
        switch style {
        case .maskingTape:
            // A white index card, typed on, a little dark at the edges where the window's lip
            // shades it; in the room, the website's warm cream card.
            ZStack {
                Color.black.opacity(0.85)
                (room?.cream ?? Color(red: 0.95, green: 0.94, blue: 0.91))
                    .grain(0.12, blend: .multiply)
                    .padding(2.5)
                    .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
            }
        case .vfd:
            room?.glass ?? Color(red: 0.02, green: 0.05, blue: 0.05)
        case .lcd:
            LinearGradient(colors: [Color(red: 0.66, green: 0.71, blue: 0.6), Color(red: 0.56, green: 0.62, blue: 0.5)], startPoint: .top, endPoint: .bottom)
        }
    }
}

/// How far through the song the tape is, as a thin line along the bottom of the window:
/// thicker, with the time, while a finger is dragging it somewhere else. Its own view, so
/// following the tape every frame redraws only the line.
private struct ScrubLine: View {
    let dragging: Double?
    var fill: Color = Color(red: 1, green: 0.4, blue: 0.2)
    /// The time's type while dragging: the room's mono, or the system's.
    var font: Font? = nil
    @Environment(DeckController.self) var deck

    var body: some View {
        let p = dragging ?? deck.trackProgress ?? 0
        GeometryReader { g in
            ZStack(alignment: .bottomLeading) {
                Capsule().fill(Color.black.opacity(dragging == nil ? 0.12 : 0.3))
                    .frame(height: dragging == nil ? 2 : 4)
                Capsule().fill(fill.opacity(dragging == nil ? 0.6 : 0.95))
                    .frame(width: max(2, g.size.width * p), height: dragging == nil ? 2 : 4)
            }
            .padding(.horizontal, 5)
            .padding(.bottom, 3)
            .frame(width: g.size.width, height: g.size.height, alignment: .bottom)
            .overlay(alignment: .trailing) {
                if let dragging, let i = deck.currentTrack, i < deck.sideDurations.count {
                    let total = deck.sideDurations[i]
                    Text("\(Self.time(total * dragging)) / \(Self.time(total))")
                        .font(font ?? .system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(.black.opacity(0.7)))
                        .padding(.trailing, 6)
                }
            }
        }
        .animation(.easeOut(duration: 0.15), value: dragging == nil)
    }

    static func time(_ s: Double) -> String {
        let t = Int(max(0, s).rounded())
        return "\(t / 60):" + String(format: "%02d", t % 60)
    }
}

/// The AMS rocker (automatic music sensor) Walkmans had for skipping songs: a little metal
/// bar that tips toward ◂◂ or ▸▸ under your thumb and snaps back.
struct AMSRocker: View {
    @Environment(DeckController.self) var deck
    @Environment(AppSettings.self) var settings
    @State private var tilt = 0

    var body: some View {
        let m = settings.player
        VStack(spacing: 1) {
            Text("SKIP")
                .font(.system(size: 5.5, weight: .heavy)).tracking(1)
                .foregroundStyle(.white.opacity(0.55))
            HStack(spacing: 0) {
                half(-1, "backward.end.fill", "Previous song")
                Rectangle().fill(.black.opacity(0.35)).frame(width: 0.8)
                half(1, "forward.end.fill", "Next song")
            }
            .frame(width: 58, height: 22)
            .background(
                ZStack {
                    LinearGradient(stops: [.init(color: Color(white: 0.95), location: 0), .init(color: Color(white: 0.6), location: 0.5),
                                           .init(color: Color(white: 0.82), location: 0.62), .init(color: Color(white: 0.5), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                    m.keyColor.opacity(0.3).blendMode(.multiply)
                    // The end pressed down sits in shade.
                    LinearGradient(colors: [.black.opacity(tilt < 0 ? 0.22 : 0), .clear, .black.opacity(tilt > 0 ? 0.22 : 0)],
                                   startPoint: .leading, endPoint: .trailing)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .black.opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
            .rotation3DEffect(.degrees(Double(tilt) * -10), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .shadow(color: .black.opacity(0.55), radius: 1.5, y: 1.5)
            // The slot it rocks in.
            .padding(2)
            .background(RoundedRectangle(cornerRadius: 6.5, style: .continuous).fill(Color.black.opacity(0.7)))
        }
        .animation(.spring(response: 0.12, dampingFraction: 0.6), value: tilt)
    }

    private func half(_ d: Int, _ symbol: String, _ label: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 8, weight: .black))
            .foregroundStyle(.black.opacity(0.62))
            .shadow(color: .white.opacity(0.6), radius: 0, y: 0.7)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard tilt != d else { return }
                    tilt = d
                    deck.fx.play(.click)
                    deck.skip(d)
                }
                .onEnded { _ in tilt = 0 })
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { deck.skip(d) }
    }
}

/// The tape in the deck, taken in hand: its songs on the J-card, or the cassette, case
/// and booklet to turn over and read.
struct TapeInHandSheet: View {
    enum Look: String, CaseIterable, Identifiable {
        case songs, objects
        var id: String { rawValue }
    }
    @Environment(\.dismiss) private var dismiss
    @Environment(DeckController.self) private var deck
    @Environment(TapeLibrary.self) private var library
    @AppStorage("tapeInHandLook") private var look: Look = .songs

    var body: some View {
        NavigationStack {
            Group {
                if let t = deck.tape {
                    switch look {
                    case .songs: JCardTracklist().padding(.horizontal, 4)
                    case .objects: TapeObjectViewer(tape: library.tape(t.id) ?? t)
                    }
                } else {
                    Text("No tape in the deck").foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Kept to the left of the camera's column on the closed Duo, which now holds the
            // close key under the camera (MB: the J-card's corner ran in under the camera).
            .background(CatalogBackground())
            // A sheet over the player: the dark felt in every room.
            .onFelt()
            // The switch in the pane itself, not in a bar, where the system would put its own
            // glass round it and draw its halves differently.
            .safeAreaInset(edge: .top, spacing: ChromeSpace.s) {
                PaneSwitch(selection: $look, options: [
                    (Look.songs, deck.tape?.podcast != nil ? "Episode" : "Songs"),
                    (Look.objects, "Case & booklet"),
                ])
                .frame(maxWidth: 320)
                .padding(.horizontal, ChromeSpace.l)
                .padding(.top, ChromeSpace.s)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Show")
            }
            .sheetBottom(close: "Done") { dismiss() }
            .toolbar(.hidden, for: .navigationBar)
        }
        .presentationDetents([.large])
        .presentationBackground(.black)
    }
}


/// The song on the window's index card, set in print: its number in red, the title, and
/// the artist (or the tape and side) after it, or under it on the expanded ribbon. Pen
/// lettering stays handwritten; nothing is set as strips of label-maker tape.
private struct IndexCardLine: View {
    let number: String
    let title: String
    let detail: String
    let ink: InkStyle
    let expanded: Bool
    /// The room's type and colours: the song in its bold sans, who it's by in its regular,
    /// the number in its mono and deep olive. A tape lettered by hand keeps its hand.
    var room: RoomAppearance? = nil

    private var written: Bool { ink == .ballpoint || ink == .feltTip }
    private var printInk: Color { room?.ink ?? Color(hex: 0x23262D) }
    private var red: Color { room?.olive ?? Color(hex: 0xC8452B) }
    /// Who it's by: the room's secondary ink (readable on its own), or the print faded.
    private var detailInk: Color { room?.inkSecondary ?? printInk.opacity(0.5) }

    var body: some View {
        VStack(alignment: .leading, spacing: expanded ? 5 : 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if !number.isEmpty {
                    Text(number)
                        .font(room?.numbers(expanded ? 16 : 12.5) ?? .custom(LabelFont.printBold, size: expanded ? 18 : 14))
                        .foregroundStyle(red)
                }
                titleText
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .layoutPriority(1)
                if !expanded, !detail.isEmpty {
                    Text(detail)
                        .font(room?.windowText(12.5) ?? .custom(LabelFont.print, size: 13))
                        .foregroundStyle(detailInk)
                        .lineLimit(1)
                }
            }
            if expanded, !detail.isEmpty {
                Text(detail)
                    .font(room?.windowText(13.5) ?? .custom(LabelFont.print, size: 15))
                    .foregroundStyle(room?.inkSecondary ?? printInk.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var titleText: some View {
        if written {
            Lettering(text: title, style: ink, size: expanded ? 24 : 17)
        } else {
            Text(title)
                .font(room?.windowText(expanded ? 19 : 14.5, bold: true) ?? .custom(LabelFont.printBold, size: expanded ? 24 : 17))
                .tracking(room == nil ? 0.3 : 0)
                .foregroundStyle(printInk)
        }
    }
}

/// How far into the song, and how long it is, on the expanded ribbon.
private struct TrackTime: View {
    var room: RoomAppearance? = nil
    @Environment(DeckController.self) var deck

    var body: some View {
        if let i = deck.currentTrack, i < deck.sideDurations.count {
            let total = deck.sideDurations[i]
            let done = total * (deck.trackProgress ?? 0)
            Text("\(done.mmss) / \(total.mmss)")
                .font(room?.numbers(12) ?? .system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(room?.inkSecondary ?? Color(hex: 0x23262D).opacity(0.55))
        }
    }
}
