import SwiftUI

// MARK: - Housing

/// The player's metal body: brushed aluminium (or a supplied photo skin), bevelled
/// edges, corner screws and a sheen that slides across the grain as you tilt.
struct DeckHousing: View {
    var cornerRadius: CGFloat = 34
    @Environment(AppSettings.self) var settings

    var body: some View {
        let m = settings.player
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        BodySurface(material: m.material, color: m.body, skin: m.bodySkinName)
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
    @Environment(\.panelDark) var panelDark

    var body: some View {
        let dark = panelDark ?? settings.player.isDark
        Text(text)
            .font(.system(size: size, weight: weight, design: .default))
            .tracking(tracking)
            .foregroundStyle(dark ? Color.white.opacity(0.82) : Color.black.opacity(0.74))
            .shadow(color: dark ? .black.opacity(0.8) : .white.opacity(0.7), radius: 0, x: 0, y: 0.8)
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
                RoundedRectangle(cornerRadius: settings.player.keyStyle == .round ? h / 2 : 7, style: .continuous)
                    .fill(Color.black.opacity(0.75))
                    .overlay(RoundedRectangle(cornerRadius: settings.player.keyStyle == .round ? h / 2 : 7, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.black.opacity(0.6), .white.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                cap(height: h - travel - 4, isDown: isDown)
                    .padding(.horizontal, 2)
                    .offset(y: isDown ? travel + 2 : 2)
            }
        }
        .contentShape(Rectangle())
        .onPress(down: {
            if !pressed { pressed = true; down() }
        }, up: {
            pressed = false
            up()
        })
        .animation(.spring(response: 0.11, dampingFraction: 0.55), value: isDown)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { down(); up() }
    }

    @ViewBuilder
    private func cap(height: CGFloat, isDown: Bool) -> some View {
        let m = settings.player
        let radius: CGFloat = m.keyStyle == .round ? height / 2 : (m.keyStyle == .rubber ? 10 : 6)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            switch m.keyStyle {
            case .metal:
                if let skin = Skin.image(isDown ? "key_down" : "key_up") ?? Skin.image("key_up") {
                    Image(uiImage: skin).resizable()
                    if m.keyColor.saturationValue > 0.15 || m.keyColor.luminance < 0.75 {
                        m.keyColor.opacity(0.35).blendMode(.multiply)
                    }
                } else {
                    Image(uiImage: Texture.brushedMetal()).resizable().colorMultiply(m.keyColor)
                    LinearGradient(colors: [.white.opacity(isDown ? 0.1 : 0.35), .clear, .black.opacity(0.3)], startPoint: .top, endPoint: .bottom)
                }
            case .chrome:
                LinearGradient(stops: [
                    .init(color: Color(white: 0.98), location: 0),
                    .init(color: Color(white: 0.6), location: 0.45),
                    .init(color: Color(white: 0.9), location: 0.55),
                    .init(color: Color(white: 0.5), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                m.keyColor.opacity(0.2).blendMode(.multiply)
            case .plastic, .round:
                m.keyColor
                LinearGradient(colors: [.white.opacity(isDown ? 0.08 : 0.3), .clear, .black.opacity(0.25)], startPoint: .top, endPoint: .bottom)
                Color.clear.grain(0.08)
            case .rubber:
                m.keyColor
                LinearGradient(colors: [.white.opacity(isDown ? 0.04 : 0.14), .clear, .black.opacity(0.3)], startPoint: .top, endPoint: .bottom)
                Color.clear.grain(0.2)
            }
            if let accent {
                VStack { Spacer(); accent.frame(height: 4).opacity(0.85) }
                    .padding(.horizontal, m.keyStyle == .round ? radius * 0.6 : 0)
            }
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: min(18, height * 0.3), weight: .black))
                Text(label)
                    .font(.system(size: min(8.5, height * 0.13), weight: .heavy))
                    .tracking(0.8)
            }
            .foregroundStyle(m.keyStyle == .metal ? Color.black.opacity(0.72) : m.keyLegend)
            .shadow(color: m.keyLegend.luminance > 0.5 ? .black.opacity(0.5) : .white.opacity(0.55), radius: 0, y: 0.8)
        }
        .frame(height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(m.keyStyle == .rubber ? 0.25 : 0.8), .black.opacity(0.4)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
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

/// Needle VU meter. The face is drawn once; only the needle (a plain shape) moves.
struct VUMeter: View {
    let channel: String
    var lit = true

    var body: some View {
        ZStack {
            VUFace(channel: channel, lit: lit).equatable().drawingGroup()
            VUNeedle(channel: channel)
            VUGlass()
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.black.opacity(0.7), lineWidth: 2.5))
        .overlay(RoundedRectangle(cornerRadius: 7).inset(by: -2).strokeBorder(LinearGradient(colors: [.black.opacity(0.5), .white.opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
        .accessibilityHidden(true)
    }

    // Shared geometry: -20 … +3 VU, position = voltage ratio as on a real meter.
    static func pivot(_ size: CGSize) -> CGPoint { CGPoint(x: size.width / 2, y: size.height * 1.18) }
    static func radius(_ size: CGSize) -> CGFloat { size.height * 0.98 }
    static func angle(_ pos: Double) -> Double { (-130 + 80 * pos) * .pi / 180 }
    static func pos(_ db: Double) -> Double { pow(10, db / 20) / 1.4125 }
}

private struct VUFace: View, Equatable {
    let channel: String
    let lit: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let face = Path(CGRect(x: 0, y: 0, width: w, height: h))
            if let skin = Skin.image("vu_face") {
                ctx.draw(Image(uiImage: skin), in: CGRect(x: 0, y: 0, width: w, height: h))
            } else {
                ctx.fill(face, with: .linearGradient(Gradient(colors: [Color(red: 0.98, green: 0.9, blue: 0.7), Color(red: 0.9, green: 0.76, blue: 0.5)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            }
            if lit {
                ctx.fill(face, with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.75, blue: 0.35).opacity(0.4), .clear]),
                                                     center: CGPoint(x: w / 2, y: h * 1.05), startRadius: 0, endRadius: h * 1.1))
            }
            let pivot = VUMeter.pivot(size), radius = VUMeter.radius(size)
            func point(_ p: Double, _ r: CGFloat) -> CGPoint {
                let a = VUMeter.angle(p)
                return CGPoint(x: pivot.x + cos(a) * r, y: pivot.y + sin(a) * r)
            }
            var arc = Path()
            arc.addArc(center: pivot, radius: radius, startAngle: .radians(VUMeter.angle(VUMeter.pos(-20))), endAngle: .radians(VUMeter.angle(VUMeter.pos(0))), clockwise: false)
            ctx.stroke(arc, with: .color(.black.opacity(0.75)), lineWidth: 1.2)
            var red = Path()
            red.addArc(center: pivot, radius: radius + 1.5, startAngle: .radians(VUMeter.angle(VUMeter.pos(0))), endAngle: .radians(VUMeter.angle(VUMeter.pos(3))), clockwise: false)
            ctx.stroke(red, with: .color(Color(red: 0.8, green: 0.1, blue: 0.08)), lineWidth: 4)
            let marks: [(Double, String)] = [(-20, "20"), (-10, "10"), (-7, "7"), (-5, "5"), (-3, "3"), (-1, "1"), (0, "0"), (1, "+1"), (2, "2"), (3, "3")]
            for (db, txt) in marks {
                let p = VUMeter.pos(db)
                var tick = Path()
                tick.move(to: point(p, radius))
                tick.addLine(to: point(p, radius - (db == 0 ? 8 : 5)))
                let col = db > 0 ? Color(red: 0.75, green: 0.08, blue: 0.06) : Color.black.opacity(0.8)
                ctx.stroke(tick, with: .color(col), lineWidth: 1)
                ctx.draw(Text(txt).font(.system(size: max(6, h * 0.12), weight: .semibold)).foregroundColor(col), at: point(p, radius + h * 0.12))
            }
            ctx.draw(Text("VU").font(.system(size: h * 0.2, weight: .heavy, design: .serif)).foregroundColor(.black.opacity(0.7)),
                     at: CGPoint(x: w / 2, y: h * 0.62))
            ctx.draw(Text(channel).font(.system(size: h * 0.12, weight: .bold)).foregroundColor(.black.opacity(0.55)),
                     at: CGPoint(x: w * 0.12, y: h * 0.82))
        }
    }
}

private struct VUNeedle: View {
    let channel: String
    @Environment(DeckController.self) var deck

    var body: some View {
        let value = channel == "L" ? deck.motion.needleL : deck.motion.needleR
        NeedleShape(angle: VUMeter.angle(value))
            .stroke(Color(white: 0.08), lineWidth: 1.3)
            .shadow(color: .black.opacity(0.2), radius: 0, x: 1.5, y: 2)
    }
}

private struct NeedleShape: Shape {
    var angle: Double
    func path(in rect: CGRect) -> Path {
        let pivot = VUMeter.pivot(rect.size), r = VUMeter.radius(rect.size) + 2
        var p = Path()
        p.move(to: pivot)
        p.addLine(to: CGPoint(x: pivot.x + cos(angle) * r, y: pivot.y + sin(angle) * r))
        return p
    }
}

private struct VUGlass: View {
    @Environment(MotionLight.self) var light
    var body: some View {
        let t = light.tilt.x
        LinearGradient(stops: [
            .init(color: .white.opacity(0.0), location: 0.3),
            .init(color: .white.opacity(0.28), location: 0.42),
            .init(color: .white.opacity(0.0), location: 0.55),
        ], startPoint: UnitPoint(x: 0.2 + 0.3 * t, y: 0), endPoint: UnitPoint(x: 0.6 + 0.3 * t, y: 1))
        .allowsHitTesting(false)
    }
}

// MARK: - LED meters

/// Two rows of LED (or fluorescent) segments.
struct LEDMeters: View {
    var color: Color? = nil

    var body: some View {
        VStack(spacing: 5) {
            LEDRow(channel: "L", color: color)
            LEDRow(channel: "R", color: color)
        }
        .accessibilityHidden(true)
    }
}

private struct LEDRow: View {
    let channel: String
    let color: Color?
    @Environment(DeckController.self) var deck
    @Environment(\.panelDark) var panelDark
    static let count = 16

    var body: some View {
        let value = channel == "L" ? deck.motion.needleL : deck.motion.needleR
        let lit = value.isFinite ? Int((min(2, max(0, value)) * Double(Self.count) * 1.08).rounded(.down)) : 0
        HStack(spacing: 3) {
            Text(channel)
                .font(.system(size: 8, weight: .heavy))
                .foregroundStyle(panelDark == false ? Color.black.opacity(0.6) : Color.white.opacity(0.6))
                .frame(width: 10)
            ForEach(0..<Self.count, id: \.self) { i in
                let c = segmentColor(i)
                RoundedRectangle(cornerRadius: 1.2)
                    .fill(i < lit ? c : c.mix(.black, 0.82))
                    .shadow(color: i < lit ? c.opacity(0.8) : .clear, radius: 3)
            }
        }
    }

    private func segmentColor(_ i: Int) -> Color {
        if let color { return i >= Self.count - 3 ? Color(red: 1, green: 0.25, blue: 0.15) : color }
        if i >= Self.count - 3 { return Color(red: 1, green: 0.22, blue: 0.15) }
        if i >= Self.count - 6 { return Color(red: 1, green: 0.75, blue: 0.15) }
        return Color(red: 0.3, green: 0.95, blue: 0.4)
    }
}

// MARK: - Counter

/// Three-digit mechanical tape counter. It counts reel turns, not seconds, so it
/// runs faster near the start of a side — exactly like the real thing.
struct TapeCounter: View {
    /// Drawn smaller, for the strip under a photographed machine.
    var compact = false
    @Environment(DeckController.self) var deck

    var body: some View {
        let raw = deck.motion.counter - deck.counterOffset
        let value = (raw.truncatingRemainder(dividingBy: 1000) + 1000).truncatingRemainder(dividingBy: 1000)
        let k: CGFloat = compact ? 0.78 : 1
        HStack(spacing: 6 * k) {
            HStack(spacing: 2 * k) {
                ForEach(0..<3, id: \.self) { i in
                    let place = pow(10.0, Double(2 - i))
                    DigitWheel(value: odometer(value, place: place), scale: k)
                }
            }
            .padding(3 * k)
            .background(RoundedRectangle(cornerRadius: 4 * k).fill(Color.black))
            .overlay(RoundedRectangle(cornerRadius: 4 * k).strokeBorder(LinearGradient(colors: [.black, .white.opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
            Button { deck.resetCounter() } label: {
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.92), Color(white: 0.55)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 12 * k))
                    .frame(width: 18 * k, height: 18 * k)
                    .overlay(Circle().strokeBorder(.black.opacity(0.5), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1.5)
            }
            .buttonStyle(PressDim())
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
    var scale: CGFloat = 1

    var body: some View {
        let h: CGFloat = 22 * scale, w: CGFloat = 15 * scale
        ZStack {
            VStack(spacing: 0) {
                ForEach(0..<11, id: \.self) { n in
                    Text("\(n % 10)")
                        .font(.system(size: 17 * scale, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(white: 0.93))
                        .frame(width: w, height: h)
                }
            }
            .frame(width: w, height: h * 11)
            .offset(y: CGFloat(5 - value) * h)
        }
        .frame(width: w, height: h)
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
