import SwiftUI

/// A surface of the player: metal, plastic, chrome… Light moves across it with tilt.
struct BodySurface: View {
    let material: BodyMaterial
    let color: Color
    /// Optional photographic texture (Resources/Skin) used for brushed and anodized metal.
    var skin: String? = nil
    @Environment(MotionLight.self) var light

    var body: some View {
        let tilt = light.tilt
        ZStack {
            switch material {
            case .brushed, .anodized:
                if let name = skin, let img = Skin.image(name) {
                    Color.clear.overlay(Image(uiImage: img).resizable().scaledToFill())
                    if material == .anodized { color.opacity(0.35).blendMode(.color) }
                } else {
                    Image(uiImage: Texture.brushedMetal())
                        .resizable()
                        .colorMultiply(material == .anodized ? color.mix(.white, 0.25) : color)
                    if material == .anodized { color.opacity(0.35) }
                }
                LinearGradient(colors: [.white.opacity(0.14), .clear, .black.opacity(0.2)], startPoint: .top, endPoint: .bottom)
                // Brushed metal throws a band of light across the grain.
                GeometryReader { geo in
                    LinearGradient(stops: [
                        .init(color: .white.opacity(0), location: 0),
                        .init(color: .white.opacity(color.luminance < 0.4 ? 0.08 : 0.2), location: 0.5),
                        .init(color: .white.opacity(0), location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                    .frame(height: min(220, geo.size.height * 0.5))
                    .offset(y: geo.size.height * (0.35 + 0.35 * tilt.y) - 110)
                    .blendMode(.screen)
                }
            case .plastic, .rubber:
                color
                LinearGradient(colors: [.white.opacity(material == .rubber ? 0.05 : 0.12), .clear, .black.opacity(0.16)],
                               startPoint: .top, endPoint: .bottom)
                Color.clear.grain(material == .rubber ? 0.22 : 0.1)
                RadialGradient(colors: [.white.opacity(material == .rubber ? 0.04 : 0.12), .clear],
                               center: UnitPoint(x: 0.3 + 0.3 * tilt.x, y: 0.15 + 0.2 * tilt.y), startRadius: 0, endRadius: 420)
                    .blendMode(.screen)
            case .gloss:
                color
                LinearGradient(colors: [.white.opacity(0.1), .clear, .black.opacity(0.25)], startPoint: .top, endPoint: .bottom)
                LinearGradient(stops: [
                    .init(color: .white.opacity(0), location: 0.25 + 0.15 * tilt.x),
                    .init(color: .white.opacity(0.22), location: 0.33 + 0.15 * tilt.x),
                    .init(color: .white.opacity(0.04), location: 0.38 + 0.15 * tilt.x),
                    .init(color: .white.opacity(0), location: 0.5 + 0.15 * tilt.x),
                ], startPoint: .topLeading, endPoint: .bottomTrailing)
                .blendMode(.screen)
            case .chrome:
                LinearGradient(stops: [
                    .init(color: Color(white: 0.97), location: 0),
                    .init(color: Color(white: 0.62), location: 0.28 + 0.1 * tilt.y),
                    .init(color: Color(white: 0.95), location: 0.46 + 0.1 * tilt.y),
                    .init(color: Color(white: 0.35), location: 0.5 + 0.1 * tilt.y),
                    .init(color: Color(white: 0.78), location: 0.72),
                    .init(color: Color(white: 0.55), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                color.opacity(0.25).blendMode(.multiply)
            case .translucent:
                Color(white: 0.06)
                CircuitHint()
                color.opacity(0.62)
                LinearGradient(colors: [.white.opacity(0.18), .clear, .black.opacity(0.2)], startPoint: .top, endPoint: .bottom)
                LinearGradient(stops: [
                    .init(color: .white.opacity(0), location: 0.3 + 0.15 * tilt.x),
                    .init(color: .white.opacity(0.2), location: 0.38 + 0.15 * tilt.x),
                    .init(color: .white.opacity(0), location: 0.48 + 0.15 * tilt.x),
                ], startPoint: .topLeading, endPoint: .bottomTrailing)
                .blendMode(.screen)
            }
        }
    }
}

/// The insides you glimpse through a see-through shell.
private struct CircuitHint: View {
    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 7
            func rnd() -> CGFloat {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
            }
            let trace = GraphicsContext.Shading.color(Color(red: 0.75, green: 0.62, blue: 0.3).opacity(0.35))
            for _ in 0..<40 {
                var p = Path()
                var pt = CGPoint(x: rnd() * size.width, y: rnd() * size.height)
                p.move(to: pt)
                for k in 0..<3 {
                    pt = k % 2 == 0 ? CGPoint(x: pt.x + (rnd() - 0.5) * 160, y: pt.y) : CGPoint(x: pt.x, y: pt.y + (rnd() - 0.5) * 160)
                    p.addLine(to: pt)
                }
                ctx.stroke(p, with: trace, lineWidth: 1.2)
            }
            for _ in 0..<14 {
                let r = CGRect(x: rnd() * size.width, y: rnd() * size.height, width: 16 + rnd() * 30, height: 8 + rnd() * 14)
                ctx.fill(Path(roundedRect: r, cornerRadius: 1.5), with: .color(.black.opacity(0.7)))
            }
            for _ in 0..<10 {
                let c = CGPoint(x: rnd() * size.width, y: rnd() * size.height)
                let r = 6 + rnd() * 8
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                         with: .color(Color(red: 0.2, green: 0.3, blue: 0.7).opacity(0.6)))
            }
        }
        .drawingGroup()
    }
}

/// Tells engraved text it sits on a dark (or light) panel rather than the main body.
private struct PanelDarkKey: EnvironmentKey { static let defaultValue: Bool? = nil }
extension EnvironmentValues {
    var panelDark: Bool? {
        get { self[PanelDarkKey.self] }
        set { self[PanelDarkKey.self] = newValue }
    }
}

/// A recessed panel in the player's second tone (meter bridge, lower band, speaker baffle).
struct Panel<Content: View>: View {
    var cornerRadius: CGFloat = 12
    var inset = true
    @ViewBuilder var content: Content
    @Environment(AppSettings.self) var settings

    var body: some View {
        let m = settings.player
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .environment(\.panelDark, m.bandIsDark)
            .background(BodySurface(material: m.bandMaterial, color: m.band).clipShape(shape))
            .overlay(shape.strokeBorder(LinearGradient(colors: inset ? [.black.opacity(0.55), .white.opacity(0.4)] : [.white.opacity(0.4), .black.opacity(0.5)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
    }
}
