import SwiftUI

/// Sizes the compartment around a cassette and stands it upright when the space is tall.
struct CassetteWindow: View {
    var allowVertical = true
    var onEmptyTap: () -> Void = {}

    var body: some View {
        GeometryReader { geo in
            let ratio = CassetteGeometry.width / CassetteGeometry.height
            let vertical = allowVertical && geo.size.height > geo.size.width * 1.08
            let availLong = vertical ? geo.size.height : geo.size.width
            let availShort = vertical ? geo.size.width : geo.size.height
            let band = CassetteBay.markerBand
            let tapeLong = max(40, min(availLong - 26, (availShort - 26 - band) * ratio))
            let doorLong = tapeLong + 26
            let doorShort = tapeLong / ratio + 26 + band
            CassetteBay(onEmptyTap: onEmptyTap, screenAngle: vertical ? -90 : 0)
                .frame(width: doorLong, height: doorShort)
                .rotationEffect(.degrees(vertical ? -90 : 0))
                .frame(width: vertical ? doorShort : doorLong, height: vertical ? doorLong : doorShort)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

/// The cassette compartment: a smoked-glass door holding the tape, with the heads,
/// pinch roller and drive spindles behind it. The door swings open on EJECT.
struct CassetteBay: View {
    var onEmptyTap: () -> Void = {}
    /// Behind a photographed faceplate: the plate supplies the window frame and markings,
    /// so draw only the tape, the mechanism and the glass.
    var bare = false
    /// How the whole bay is turned on screen (an upright compartment is -90).
    var screenAngle: Double = 0
    @Environment(TapeHand.self) private var hand: TapeHand?
    @Environment(DeckController.self) var deck
    @Environment(MotionLight.self) var light
    @Environment(TapeLibrary.self) var library
    @State var shownSide: Side = .a
    @State var flipAngle: Double = 0
    /// The tape being carried out by a finger; its view stays (invisible) so the drag
    /// carries on after the deck lets go of it.
    @State private var holding: Tape?
    @State private var grab: CGSize = .zero
    /// Held long enough to come loose: the tape lifts a little under the finger.
    @GestureState private var gripped = false
    @State private var lifted = false
    /// A tap only says how to take the tape out; tapping can't take it out or turn it.
    @State private var hint = 0
    /// The tape the door is showing: it follows the deck's, a beat behind, so a new
    /// tape is seen dropping into the open door and an old one lifting out of it.
    @State private var shown: Tape?
    /// Strip of door frame above the tape that carries the SIDE and FWD markings,
    /// so they never sit over the cassette's screws.
    static let markerBand: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let band = bare ? 0 : Self.markerBand
            let inset: CGFloat = bare ? 8 : 26
            let cassetteW = min(w - inset, (h - inset - band) * CassetteGeometry.width / CassetteGeometry.height)
            let cassetteH = cassetteW * CassetteGeometry.height / CassetteGeometry.width
            // Behind a photographed plate the tape is full size and the window shows part
            // of it (a slot shows the reels, a tall window means the tape stands upright).
            let ratio = CassetteGeometry.width / CassetteGeometry.height
            let upright = bare && h > w
            let long = max(upright ? h : w, (upright ? w : h) * ratio) * 1.02
            ZStack {
                BayInterior(cassetteSize: CGSize(width: cassetteW, height: cassetteH), band: band)
                    .drawingGroup()
                door(w: w, h: h, frame: geo.frame(in: .global),
                     cassetteW: bare ? long : cassetteW, cassetteH: bare ? long / ratio : cassetteH,
                     upright: upright)
            }
            // Only behind a plate: a free-standing door swings out past its frame.
            .clipShape(Rectangle().inset(by: bare ? 0 : -2000))
        }
        .onAppear {
            shownSide = deck.faceUp
            shown = deck.tape
        }
        .onChange(of: deck.flipCount) { _, _ in animateFlip() }
        .onChange(of: deck.tape?.id) { _, _ in
            follow(deck.tape)
        }
    }

    private func door(w: CGFloat, h: CGFloat, frame: CGRect, cassetteW: CGFloat, cassetteH: CGFloat, upright: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return ZStack {
            // Door frame.
            if !bare {
                shape.fill(Color(white: 0.07))
                shape.inset(by: 6).fill(Color(white: 0.02).opacity(0.25))
            }
            if let tape = holding ?? (shown?.id == deck.tape?.id ? deck.tape : shown) {
                let carried = hand?.tape != nil && holding != nil
                CassetteView(tape: tape, side: shownSide, onSpindles: !deck.doorOpen, live: true)
                    .frame(width: cassetteW, height: cassetteH)
                    .rotationEffect(.degrees(upright ? -90 : 0))
                    .offset(y: bare ? 0 : Self.markerBand / 2)
                    .rotation3DEffect(.degrees(flipAngle), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
                    .scaleEffect((deck.doorOpen ? 1.03 : 1) * (gripped ? 1.035 : 1))
                    .shadow(color: .black.opacity(0.7), radius: deck.doorOpen || gripped ? 14 : 4, y: deck.doorOpen || gripped ? 10 : 2)
                    .animation(.spring(response: 0.25, dampingFraction: 0.7), value: gripped)
                    .opacity(carried ? 0 : 1)
                    .contentShape(Rectangle())
                    // Nothing happens to a tape by accident: hold it until it comes loose,
                    // then slide it out past the door (playing stops as it leaves the
                    // heads). Let go over the deck and it drops back in. Double-tap turns
                    // it over; a single tap only shows how.
                    .onTapGesture(count: 2) { if holding == nil { deck.flip() } }
                    .onTapGesture { if holding == nil { showHint() } }
                    .gesture(carrying(tape: tape, frame: frame, size: CGSize(width: cassetteW, height: cassetteH), upright: upright))
                    .accessibilityLabel("\(tape.title), side \(shownSide.letter)")
                    .accessibilityHint("Hold it, then slide it out to take it out of the deck. Double-tap to turn it over.")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(named: "Turn the tape over") { deck.flip() }
                    .accessibilityAction(named: "Take the tape out") { deck.unload() }
                    .accessibilityAction(named: "Close the door") { deck.closeDoor() }
                    .id(tape.id)
                    .transition(.offset(x: upright ? -cassetteH * 1.25 : 0, y: upright ? 0 : -cassetteH * 1.25)
                        .combined(with: .opacity))
            } else {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { onEmptyTap() }
                    .accessibilityLabel("Empty cassette compartment")
                    .accessibilityHint("Choose a tape")
            }
            if hint > 0 {
                Text("Hold the tape, then slide it out · double-tap to turn it over")
                    .font(.caption2.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(.black.opacity(0.72)))
                    .padding(.horizontal, 8)
                    .rotationEffect(.degrees(-screenAngle))
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .zIndex(5)
            }
            // Smoked glass with a moving reflection.
            shape.inset(by: 6)
                .fill(LinearGradient(colors: [Color(red: 0.2, green: 0.17, blue: 0.14).opacity(0.28), .black.opacity(0.18)], startPoint: .top, endPoint: .bottom))
                .allowsHitTesting(false)
            shape.inset(by: 6)
                .fill(LinearGradient(stops: [
                    .init(color: .white.opacity(0), location: 0.25 + 0.2 * light.tilt.x),
                    .init(color: .white.opacity(0.16), location: 0.36 + 0.2 * light.tilt.x),
                    .init(color: .white.opacity(0.03), location: 0.42 + 0.2 * light.tilt.x),
                    .init(color: .white.opacity(0), location: 0.55 + 0.2 * light.tilt.x),
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
                .blendMode(.screen)
                .allowsHitTesting(false)
            if !bare {
                shape.inset(by: 6).strokeBorder(.white.opacity(0.18), lineWidth: 1).allowsHitTesting(false)
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.3), .black.opacity(0.8)], startPoint: .top, endPoint: .bottom), lineWidth: 2)
                    .allowsHitTesting(false)
            }
            // Little printed side marker on the door, like real players.
            if !bare { VStack {
                HStack {
                    Button { deck.flip() } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 9, weight: .bold))
                            Text("SIDE \(shownSide.letter)").font(.system(size: 9, weight: .heavy)).tracking(1.2)
                        }
                        .foregroundStyle(.white.opacity(deck.tape == nil ? 0.25 : 0.75))
                        .padding(.horizontal, 7).padding(.vertical, 2.5)
                        .background(Capsule().fill(.white.opacity(0.08)))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                    .disabled(deck.tape == nil)
                    .accessibilityLabel("Turn the tape over, now side \(shownSide.letter)")
                    Spacer()
                    Text(deck.direction == .forward ? "▶ FWD" : "◀ REV")
                        .font(.system(size: 9, weight: .heavy))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(deck.tape == nil ? 0.2 : 0.55))
                }
                .padding(.horizontal, 14)
                .padding(.top, 5)
                Spacer()
            } }
        }
        .frame(width: w, height: h)
        // A photographed plate's door can't swing, so behind one the tape just lifts.
        .rotation3DEffect(.degrees(deck.doorOpen && !bare ? 24 : 0), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.55)
        .offset(y: deck.doorOpen && !bare ? h * 0.05 : 0)
        .shadow(color: .black.opacity(deck.doorOpen && !bare ? 0.6 : 0), radius: 20, y: 18)
    }

    /// Where the bay is on screen, turned the way it shows.
    private func screenRect(_ frame: CGRect) -> CGRect {
        let turned = screenAngle != 0 && frame.width > frame.height
        let w = turned ? frame.height : frame.width, h = turned ? frame.width : frame.height
        // A little reach around it, so a slot of a window is still easy to aim for.
        return CGRect(x: frame.midX - w / 2, y: frame.midY - h / 2, width: w, height: h).insetBy(dx: -18, dy: -18)
    }

    private func showHint() {
        withAnimation(.easeOut(duration: 0.2)) { hint += 1 }
        let mine = hint
        deck.haptics.tap()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            guard hint == mine else { return }
            withAnimation(.easeIn(duration: 0.3)) { hint = 0 }
        }
    }

    /// Hold the tape until it comes loose, then carry it with the finger: past the door
    /// it leaves the deck (and the deck stops); let go over the deck and it goes back in,
    /// anywhere else and it goes to the shelf.
    private func carrying(tape: Tape, frame: CGRect, size: CGSize, upright: Bool) -> some Gesture {
        LongPressGesture(minimumDuration: 0.3)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .updating($gripped) { value, state, _ in
                if case .second(true, _) = value { state = true }
            }
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if !lifted {
                    lifted = true
                    hint = 0
                    deck.haptics.tap()
                }
                if let drag { carry(drag, tape: tape, frame: frame, size: size, upright: upright) }
            }
            .onEnded { value in
                lifted = false
                guard case .second(true, let drag?) = value else {
                    holding = nil
                    return
                }
                drop(drag, tape: tape, frame: frame, upright: upright)
            }
    }

    private func carry(_ g: DragGesture.Value, tape: Tape, frame: CGRect, size: CGSize, upright: Bool) {
        guard let hand else { return }
        let bay = screenRect(frame)
        let centre = CGPoint(x: bay.midX, y: bay.midY)
        let angle = screenAngle + (upright ? -90 : 0)
        if holding == nil {
            // Fingers on the shell: it lifts, still in the deck and still playing.
            holding = tape
            grab = CGSize(width: g.startLocation.x - centre.x, height: g.startLocation.y - centre.y)
            let k = min(1, 280 / max(size.width, 1))
            hand.pick(tape, side: shownSide, at: centre, size: CGSize(width: size.width * k, height: size.height * k), angle: angle)
        }
        hand.location = CGPoint(x: g.location.x - grab.width, y: g.location.y - grab.height)
        if hand.stillInDeck, !bay.contains(g.location) {
            // Past the door: off the heads, the deck stops and lets go of it.
            hand.stillInDeck = false
            deck.takeOut()
        }
    }

    private func drop(_ g: DragGesture.Value, tape: Tape, frame: CGRect, upright: Bool) {
        let bay = screenRect(frame)
        guard let hand, holding != nil else {
            // No hand to carry it with: a long enough slide out of the bay still takes it out.
            holding = nil
            if self.hand == nil, !bay.contains(g.location),
               hypot(g.location.x - g.startLocation.x, g.location.y - g.startLocation.y) > 60 {
                deck.unload()
            }
            return
        }
        let centre = CGPoint(x: bay.midX, y: bay.midY)
        let angle = screenAngle + (upright ? -90 : 0)
        if bay.contains(g.location) {
            let wasIn = hand.stillInDeck
            hand.settle(at: centre, angle: angle) {
                let back = library.tape(tape.id) ?? tape
                quietly {
                    holding = nil
                    if !wasIn { shown = back }
                }
                if !wasIn { deck.insert(back) }
            }
        } else {
            if hand.stillInDeck { deck.takeOut() }
            hand.putAway()
            quietly {
                holding = nil
                shown = deck.tape
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                if deck.tape == nil { deck.closeDoor() }
            }
        }
    }

    /// Keep the door's tape in step with the deck's. By hand the tape is already where
    /// the finger put it; otherwise the old one lifts out of the open door and the new
    /// one drops in as the deck's sounds say.
    private func follow(_ tape: Tape?) {
        guard shown?.id != tape?.id else { return }
        if holding != nil || hand?.tape != nil || !deck.doorOpen {
            quietly {
                shown = tape
                shownSide = deck.faceUp
            }
            return
        }
        let swapping = shown != nil && tape != nil
        if shown != nil {
            withAnimation(.easeIn(duration: 0.3)) { shown = nil }
        }
        guard let tape else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + (swapping ? 0.42 : 0.12)) {
            guard deck.tape?.id == tape.id else { return }
            quietly { shownSide = deck.faceUp }
            withAnimation(.easeOut(duration: 0.34)) { shown = deck.tape }
        }
    }

    private func quietly(_ change: () -> Void) {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t, change)
    }

    /// Turn the cassette about its long axis; the side swaps when it is edge-on.
    private func animateFlip() {
        withAnimation(.easeIn(duration: 0.2)) { flipAngle = 90 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            shownSide = deck.faceUp
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { flipAngle = -90 }
            withAnimation(.easeOut(duration: 0.26)) { flipAngle = 0 }
        }
    }
}

/// What you see behind the door: the transport mechanism.
private struct BayInterior: View {
    let cassetteSize: CGSize
    var band: CGFloat = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        GeometryReader { geo in
            let s = cassetteSize.width / CassetteGeometry.width
            let origin = CGPoint(x: (geo.size.width - cassetteSize.width) / 2, y: (geo.size.height - cassetteSize.height) / 2 + band / 2)
            // Static: with a tape in, the spindles hide behind its hubs, so they needn't turn.
            let la = 0.3, ra = 1.1
            ZStack {
                shape.fill(LinearGradient(colors: [Color(white: 0.1), Color(white: 0.03)], startPoint: .top, endPoint: .bottom))
                    .grain(0.25)
                Canvas { ctx, _ in
                    // Drive spindles.
                    for (hub, angle) in [(CassetteGeometry.leftHub, la), (CassetteGeometry.rightHub, ra)] {
                        let c = CGPoint(x: origin.x + hub.x * s, y: origin.y + hub.y * s)
                        let r = 3.4 * s
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 2.2, y: c.y - r * 2.2, width: r * 4.4, height: r * 4.4)),
                                 with: .color(Color(white: 0.13)))
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                                 with: .radialGradient(Gradient(colors: [Color(white: 0.85), Color(white: 0.35)]), center: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.3), startRadius: 0, endRadius: r * 1.3))
                        for k in 0..<6 {
                            var t = ctx
                            t.translateBy(x: c.x, y: c.y)
                            t.rotate(by: .radians(angle + Double(k) * .pi / 3))
                            t.fill(Path(CGRect(x: r * 0.7, y: -r * 0.16, width: r * 0.55, height: r * 0.32)), with: .color(Color(white: 0.6)))
                        }
                    }
                    // Head block, pinch roller and capstan along the bottom.
                    let baseY = origin.y + 52 * s
                    let head = CGRect(x: origin.x + 44 * s, y: baseY, width: 12.4 * s, height: 7 * s)
                    ctx.fill(Path(roundedRect: head, cornerRadius: 1.5 * s), with: .linearGradient(Gradient(colors: [Color(white: 0.92), Color(white: 0.45)]), startPoint: CGPoint(x: head.minX, y: head.minY), endPoint: CGPoint(x: head.maxX, y: head.maxY)))
                    ctx.fill(Path(CGRect(x: head.midX - 0.3 * s, y: head.minY, width: 0.6 * s, height: head.height)), with: .color(.black.opacity(0.6)))
                    for x in [30.6, 69.0] {
                        let c = CGPoint(x: origin.x + x * s, y: baseY + 3.6 * s)
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3.1 * s, y: c.y - 3.1 * s, width: 6.2 * s, height: 6.2 * s)), with: .color(Color(white: 0.06)))
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 1.1 * s, y: c.y - 1.1 * s, width: 2.2 * s, height: 2.2 * s)), with: .color(Color(white: 0.7)))
                    }
                    // Printed loading guide.
                    let guide = CGRect(x: origin.x, y: origin.y, width: cassetteSize.width, height: cassetteSize.height)
                    ctx.stroke(Path(roundedRect: guide, cornerRadius: 3 * s), with: .color(.white.opacity(0.07)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.black, lineWidth: 2))
        }
    }
}
