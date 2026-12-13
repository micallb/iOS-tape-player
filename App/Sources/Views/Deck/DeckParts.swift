import SwiftUI

// MARK: - Housing

/// The player's metal body: brushed aluminium (or a supplied photo skin), bevelled
/// edges, corner screws and a sheen that slides across the grain as you tilt.
struct DeckHousing: View {
    var cornerRadius: CGFloat = 34
    @Environment(AppSettings.self) var settings
    @Environment(MotionLight.self) var light

    var body: some View {
        let finish = settings.finish
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            if let skin = Skin.image("deck_\(finish.rawValue)") {
                Color.clear.overlay(Image(uiImage: skin).resizable().scaledToFill())
                LinearGradient(colors: [.white.opacity(0.12), .clear, .black.opacity(0.18)],
                               startPoint: .top, endPoint: .bottom)
            } else {
                Image(uiImage: Texture.brushedMetal())
                    .resizable()
                    .colorMultiply(finish.tint)
                    .saturation(finish == .silver ? 0.2 : 1)
                LinearGradient(colors: [.white.opacity(0.18), .clear, .black.opacity(0.22)],
                               startPoint: .top, endPoint: .bottom)
            }
            // Anisotropic highlight: brushed metal reflects in a band across the grain.
            LinearGradient(stops: [
                .init(color: .white.opacity(0), location: 0),
                .init(color: .white.opacity(finish.isDark ? 0.10 : 0.22), location: 0.5),
                .init(color: .white.opacity(0), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .frame(height: 220)
            .offset(y: CGFloat(light.tilt.y) * 260 - 120)
            .blendMode(.screen)
        }
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.05), .black.opacity(0.45)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 2)
        )
        .overlay(shape.inset(by: 3).strokeBorder(.black.opacity(0.25), lineWidth: 1))
        .shadow(color: .black.opacity(cornerRadius > 0 ? 0.6 : 0), radius: 18, y: 12)
    }
}

struct Screw: View {
    var size: CGFloat = 11
    var angle: Double = 20
    var body: some View {
        ZStack {
            Circle().fill(Color.black.opacity(0.35)).frame(width: size + 2, height: size + 2)
            Circle().fill(RadialGradient(colors: [Color(white: 0.95), Color(white: 0.62), Color(white: 0.38)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.8))
                .frame(width: size, height: size)
            ZStack {
                Capsule().frame(width: size * 0.62, height: size * 0.15)
                Capsule().frame(width: size * 0.15, height: size * 0.62)
            }
            .foregroundStyle(Color(white: 0.22))
            .rotationEffect(.degrees(angle))
        }
    }
}

/// Text that looks pressed into metal: dark fill with a light lower edge.
struct Engraved: View {
    let text: String
    var size: CGFloat = 10
    var weight: Font.Weight = .bold
    var tracking: CGFloat = 1.5
    @Environment(AppSettings.self) var settings

    var body: some View {
        let color = settings.finish.engraving
        Text(text)
            .font(.system(size: size, weight: weight, design: .default))
            .tracking(tracking)
            .foregroundStyle(color)
            .shadow(color: settings.finish.isDark ? .black.opacity(0.8) : .white.opacity(0.7), radius: 0, x: 0, y: 0.8)
    }
}

// MARK: - LED

struct LED: View {
    var on: Bool
    var color: Color = Color(red: 1, green: 0.25, blue: 0.15)
    var size: CGFloat = 7

    var body: some View {
        Circle()
            .fill(on ? color : color.mix(.black, 0.75))
            .frame(width: size, height: size)
            .overlay(Circle().fill(RadialGradient(colors: [.white.opacity(on ? 0.9 : 0.25), .clear],
                                                  center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.45)))
            .overlay(Circle().strokeBorder(.black.opacity(0.5), lineWidth: 0.8))
            .shadow(color: on ? color.opacity(0.9) : .clear, radius: on ? size * 0.9 : 0)
            .animation(.easeOut(duration: 0.08), value: on)
    }
}

// MARK: - Keys

/// A latching piano key. It goes down under your finger with a clunk and, if the
/// mechanism latches it (PLAY, FF, REW), it stays down until STOP releases it.
struct MechKey: View {
    let symbol: String
    let label: String
    var latched: Bool = false
    var accent: Color? = nil
    var down: () -> Void
    var up: () -> Void = {}

    @State var pressed = false
    @Environment(AppSettings.self) var settings

    var body: some View {
        let isDown = pressed || latched
        GeometryReader { geo in
            let h = geo.size.height
            let travel = h * 0.09
            ZStack(alignment: .top) {
                // The slot the key moves in.
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.black.opacity(0.75))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.black.opacity(0.6), .white.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                cap(height: h - travel - 4, isDown: isDown)
                    .padding(.horizontal, 2)
                    .offset(y: isDown ? travel + 2 : 2)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !pressed { pressed = true; down() }
                }
                .onEnded { _ in
                    pressed = false
                    up()
                }
        )
        .animation(.spring(response: 0.11, dampingFraction: 0.55), value: isDown)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { down(); up() }
    }

    @ViewBuilder
    private func cap(height: CGFloat, isDown: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        ZStack {
            if let skin = Skin.image(isDown ? "key_down" : "key_up") ?? Skin.image("key_up") {
                Image(uiImage: skin).resizable()
            } else {
                Image(uiImage: Texture.brushedMetal())
                    .resizable()
                    .colorMultiply(settings.finish == .sport ? Color(white: 0.3) : Color(white: 0.78))
                LinearGradient(colors: [.white.opacity(isDown ? 0.1 : 0.35), .clear, .black.opacity(0.3)],
                               startPoint: .top, endPoint: .bottom)
            }
            if let accent {
                VStack { Spacer(); accent.frame(height: 4).opacity(0.85) }
            }
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: min(18, height * 0.3), weight: .black))
                Text(label)
                    .font(.system(size: min(8.5, height * 0.13), weight: .heavy))
                    .tracking(0.8)
            }
            .foregroundStyle(Color.black.opacity(0.72))
            .shadow(color: .white.opacity(0.55), radius: 0, y: 0.8)
        }
        .frame(height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.8), .black.opacity(0.4)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .shadow(color: .black.opacity(isDown ? 0.2 : 0.55), radius: isDown ? 1 : 3, y: isDown ? 1 : 4)
        .brightness(isDown ? -0.06 : 0)
    }
}

struct TransportKeys: View {
    @Environment(DeckController.self) var deck

    var body: some View {
        HStack(spacing: 6) {
            MechKey(symbol: "stop.fill", label: deck.transport == .stopped ? "EJECT" : "STOP") { deck.pressStop() }
            MechKey(symbol: "backward.fill", label: "REW", latched: deck.transport == .rewind || deck.cue == -1,
                    down: { deck.pressRewind(down: true) }, up: { deck.pressRewind(down: false) })
            MechKey(symbol: "play.fill", label: "PLAY", latched: deck.transport == .playing,
                    accent: Color(red: 0.2, green: 0.75, blue: 0.35)) { deck.pressPlay() }
            MechKey(symbol: "forward.fill", label: "FF", latched: deck.transport == .fastForward || deck.cue == 1,
                    down: { deck.pressFastForward(down: true) }, up: { deck.pressFastForward(down: false) })
            MechKey(symbol: "pause.fill", label: "PAUSE", latched: deck.isPaused) { deck.togglePause() }
        }
    }
}

// MARK: - VU meter

struct VUMeter: View {
    let channel: String
    @Environment(DeckController.self) var deck
    @Environment(MotionLight.self) var light

    var body: some View {
        let value = channel == "L" ? deck.motion.needleL : deck.motion.needleR
        let lit = deck.hasTape
        let tilt = light.tilt
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let face = Path(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerRadius: 6)
            if let skin = Skin.image("vu_face") {
                ctx.draw(Image(uiImage: skin), in: CGRect(x: 0, y: 0, width: w, height: h))
            } else {
                ctx.fill(face, with: .linearGradient(Gradient(colors: [Color(red: 0.98, green: 0.9, blue: 0.7), Color(red: 0.9, green: 0.76, blue: 0.5)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            }
            // Backlight: warm incandescent glow from below.
            if lit {
                ctx.fill(face, with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.75, blue: 0.35).opacity(0.45), .clear]),
                                                     center: CGPoint(x: w / 2, y: h * 1.05), startRadius: 0, endRadius: h * 1.1))
            }
            let pivot = CGPoint(x: w / 2, y: h * 1.18)
            let radius = h * 0.98
            let a0 = Angle.degrees(-130), a1 = Angle.degrees(-50)
            func angle(_ pos: Double) -> Angle { .radians(a0.radians + (a1.radians - a0.radians) * pos) }
            func point(_ pos: Double, _ r: CGFloat) -> CGPoint {
                let a = angle(pos).radians
                return CGPoint(x: pivot.x + cos(a) * r, y: pivot.y + sin(a) * r)
            }
            // Scale: -20 … +3 VU. Position = voltage ratio, as on a real VU meter.
            let marks: [(Double, String)] = [(-20, "20"), (-10, "10"), (-7, "7"), (-5, "5"), (-3, "3"), (-1, "1"), (0, "0"), (1, "+1"), (2, "2"), (3, "3")]
            func pos(_ db: Double) -> Double { pow(10, db / 20) / 1.4125 }
            var arc = Path()
            arc.addArc(center: pivot, radius: radius, startAngle: angle(pos(-20)), endAngle: angle(pos(0)), clockwise: false)
            ctx.stroke(arc, with: .color(.black.opacity(0.75)), lineWidth: 1.2)
            var red = Path()
            red.addArc(center: pivot, radius: radius + 1.5, startAngle: angle(pos(0)), endAngle: angle(pos(3)), clockwise: false)
            ctx.stroke(red, with: .color(Color(red: 0.8, green: 0.1, blue: 0.08)), lineWidth: 4)
            for (db, txt) in marks {
                let p = pos(db)
                var tick = Path()
                tick.move(to: point(p, radius))
                tick.addLine(to: point(p, radius - (db == 0 ? 8 : 5)))
                ctx.stroke(tick, with: .color(db > 0 ? Color(red: 0.75, green: 0.08, blue: 0.06) : .black.opacity(0.8)), lineWidth: 1)
                ctx.draw(Text(txt).font(.system(size: max(6, h * 0.12), weight: .semibold)).foregroundColor(db > 0 ? Color(red: 0.75, green: 0.08, blue: 0.06) : .black.opacity(0.75)),
                         at: point(p, radius + h * 0.12))
            }
            ctx.draw(Text("VU").font(.system(size: h * 0.2, weight: .heavy, design: .serif)).foregroundColor(.black.opacity(0.7)),
                     at: CGPoint(x: w / 2, y: h * 0.62))
            ctx.draw(Text(channel).font(.system(size: h * 0.12, weight: .bold)).foregroundColor(.black.opacity(0.55)),
                     at: CGPoint(x: w * 0.12, y: h * 0.82))
            // Needle with a soft shadow on the face.
            let tip = point(value, radius + 2)
            var needle = Path()
            needle.move(to: pivot)
            needle.addLine(to: tip)
            var sh = ctx
            sh.translateBy(x: 1.5, y: 2)
            sh.stroke(needle, with: .color(.black.opacity(0.18)), lineWidth: 1.6)
            ctx.stroke(needle, with: .color(Color(white: 0.08)), lineWidth: 1.3)
            // Glass.
            ctx.fill(face, with: .linearGradient(Gradient(stops: [
                .init(color: .white.opacity(0.0), location: 0.3),
                .init(color: .white.opacity(0.28), location: 0.42),
                .init(color: .white.opacity(0.0), location: 0.55),
            ]), startPoint: CGPoint(x: w * (0.2 + 0.3 * tilt.x), y: 0), endPoint: CGPoint(x: w * (0.6 + 0.3 * tilt.x), y: h)))
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.black.opacity(0.7), lineWidth: 2.5))
        .overlay(RoundedRectangle(cornerRadius: 7).inset(by: -2).strokeBorder(LinearGradient(colors: [.black.opacity(0.5), .white.opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
        .accessibilityHidden(true)
    }
}

// MARK: - Counter

/// Three-digit mechanical tape counter. It counts reel turns, not seconds, so it
/// runs faster near the start of a side — exactly like the real thing.
struct TapeCounter: View {
    @Environment(DeckController.self) var deck

    var body: some View {
        let raw = deck.motion.counter - deck.counterOffset
        let value = (raw.truncatingRemainder(dividingBy: 1000) + 1000).truncatingRemainder(dividingBy: 1000)
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { i in
                    let place = pow(10.0, Double(2 - i))
                    DigitWheel(value: odometer(value, place: place))
                }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.black))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(LinearGradient(colors: [.black, .white.opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
            Button { deck.resetCounter() } label: {
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.92), Color(white: 0.55)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 12))
                    .frame(width: 18, height: 18)
                    .overlay(Circle().strokeBorder(.black.opacity(0.5), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1.5)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reset counter")
        }
    }

    /// Digit value for one wheel; it only rolls while the wheel to its right goes 9 → 0.
    private func odometer(_ v: Double, place: Double) -> Double {
        let digit = floor(v / place).truncatingRemainder(dividingBy: 10)
        if place == 1 { return v.truncatingRemainder(dividingBy: 10) }
        let below = v.truncatingRemainder(dividingBy: place)
        let roll = max(0, (below - (place - 1)))
        return digit + roll
    }
}

private struct DigitWheel: View {
    let value: Double // 0..<10, fractional while rolling

    var body: some View {
        let h: CGFloat = 22
        ZStack {
            VStack(spacing: 0) {
                ForEach(0..<11, id: \.self) { n in
                    Text("\(n % 10)")
                        .font(.system(size: 17, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(white: 0.93))
                        .frame(width: 15, height: h)
                }
            }
            .offset(y: CGFloat(5 - value) * h)
        }
        .frame(width: 15, height: h)
        .clipped()
        .background(Color(white: 0.12))
        .overlay(LinearGradient(colors: [.black.opacity(0.85), .clear, .clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
    }
}

// MARK: - Volume wheel

struct VolumeWheel: View {
    @Environment(DeckController.self) var deck
    @Environment(AppSettings.self) var settings
    @State var startValue: Double?

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let v = settings.volume
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color.black.opacity(0.75))
                // Knurled edge scrolls as the wheel turns.
                Canvas { ctx, size in
                    let spacing: CGFloat = 4
                    let shift = CGFloat(v) * 120
                    var y = -spacing + shift.truncatingRemainder(dividingBy: spacing)
                    while y < size.height + spacing {
                        let t = y / size.height
                        let shade = sin(t * .pi)
                        var line = Path()
                        line.move(to: CGPoint(x: 2, y: y))
                        line.addLine(to: CGPoint(x: size.width - 2, y: y))
                        ctx.stroke(line, with: .color(Color(white: 0.15 + 0.6 * shade)), lineWidth: 1.6 * shade + 0.2)
                        y += spacing
                    }
                }
                .padding(.vertical, 3)
                .mask(RoundedRectangle(cornerRadius: 4).padding(2))
                LinearGradient(colors: [.black.opacity(0.7), .clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            .gesture(DragGesture(minimumDistance: 1)
                .onChanged { g in
                    if startValue == nil { startValue = v }
                    deck.setVolume((startValue ?? v) - Double(g.translation.height / (h * 2.2)))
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
