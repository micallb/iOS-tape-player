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
            CassetteBay(onEmptyTap: onEmptyTap)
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
    @Environment(DeckController.self) var deck
    @Environment(MotionLight.self) var light
    @State var shownSide: Side = .a
    @State var flipAngle: Double = 0
    /// How far the cassette has been pulled up out of the open door by a finger.
    @State var pull: CGFloat = 0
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
                door(w: w, h: h,
                     cassetteW: bare ? long : cassetteW, cassetteH: bare ? long / ratio : cassetteH,
                     upright: upright)
            }
            // Only behind a plate: a free-standing door swings out past its frame.
            .clipShape(Rectangle().inset(by: bare ? 0 : -2000))
        }
        .onAppear { shownSide = deck.faceUp }
        .onChange(of: deck.flipCount) { _, _ in animateFlip() }
        .onChange(of: deck.tape?.id) { _, _ in
            shownSide = deck.faceUp
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { pull = 0 }
        }
    }

    private func door(w: CGFloat, h: CGFloat, cassetteW: CGFloat, cassetteH: CGFloat, upright: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return ZStack {
            // Door frame.
            if !bare {
                shape.fill(Color(white: 0.07))
                shape.inset(by: 6).fill(Color(white: 0.02).opacity(0.25))
            }
            if let tape = deck.tape {
                CassetteView(tape: tape, side: shownSide, onSpindles: !deck.doorOpen, live: true)
                    .frame(width: cassetteW, height: cassetteH)
                    .rotationEffect(.degrees(upright ? -90 : 0))
                    .offset(y: bare ? 0 : Self.markerBand / 2)
                    .rotation3DEffect(.degrees(flipAngle), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
                    .scaleEffect(deck.doorOpen ? 1.03 : 1)
                    .shadow(color: .black.opacity(0.7), radius: deck.doorOpen ? 14 : 4, y: deck.doorOpen ? 10 : 2)
                    .offset(y: pull)
                    .contentShape(Rectangle())
                    // Tap, or swipe sideways, to turn the tape over. Push up to eject; with
                    // the door open, pull the cassette up and out, or push the door shut.
                    .onTapGesture { deck.flip() }
                    .gesture(handling(cassetteH: cassetteH))
                    .accessibilityLabel("\(tape.title), side \(shownSide.letter)")
                    .accessibilityHint("Turns the tape over. Swipe up to eject it.")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(named: deck.doorOpen ? "Take the tape out" : "Eject") {
                        if deck.doorOpen { deck.unload() } else { deck.eject() }
                    }
                    .accessibilityAction(named: "Close the door") { deck.closeDoor() }
            } else {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { onEmptyTap() }
                    .accessibilityLabel("Empty cassette compartment")
                    .accessibilityHint("Choose a tape")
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

    /// The hand on the cassette: sideways turns it over; up ejects, and with the door
    /// open the tape follows the finger out and comes away past a third of its height;
    /// down pushes the open door shut.
    private func handling(cassetteH: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { g in
                let dy = g.translation.height
                guard abs(dy) > abs(g.translation.width) else { return }
                if deck.doorOpen {
                    // Up follows the finger; down only gives a little against the door.
                    pull = dy < 0 ? dy : dy * 0.12
                } else {
                    // A shut door resists: the tape only rocks in its seat.
                    pull = max(-6, min(3, dy * 0.08))
                }
            }
            .onEnded { g in
                let dx = g.translation.width, dy = g.translation.height
                let vy = g.predictedEndTranslation.height
                if abs(dx) > abs(dy) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { pull = 0 }
                    if abs(dx) > 24 { deck.flip() }
                    return
                }
                if dy < -24 || vy < -80 {
                    if deck.doorOpen, -dy > cassetteH * 0.33 || vy < -cassetteH * 0.9 {
                        withAnimation(.easeIn(duration: 0.22)) { pull = -cassetteH * 1.6 }
                        deck.unload()
                        // If the deck refused (mid-flip), the tape drops back in.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                            if deck.tape != nil { withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { pull = 0 } }
                        }
                    } else if deck.doorOpen {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { pull = 0 }
                    } else {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { pull = 0 }
                        deck.eject()
                    }
                } else if (dy > 24 || vy > 80), deck.doorOpen {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { pull = 0 }
                    deck.closeDoor()
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { pull = 0 }
                }
            }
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
