import SwiftUI

private typealias G = CassetteGeometry

/// A photoreal-ish Compact Cassette. Drawn in three layers:
/// 1. internals (tape packs, hubs, tape path) – redrawn every frame while it moves
/// 2. the shell and label – rasterised once
/// 3. glass and specular light – follows the phone's tilt
struct CassetteView: View {
    let tape: Tape?
    var side: Side
    /// Live motion from the deck. When nil the tape's stored position is drawn, still.
    var motion: DeckMotion?
    /// Show the deck's drive spindles through the hub holes.
    var onSpindles = false
    /// Follow the deck's live motion. Only the internals layer reads it, so the shell
    /// and label are not rebuilt on every frame.
    var live = false

    @Environment(TapeLibrary.self) var library

    var body: some View {
        // This side's label decides which printed pictures it needs.
        let shown = tape?.dressed(for: side).label
        ZStack {
            CassetteInternals(tape: tape, side: side, motion: motion, live: live, onSpindles: onSpindles)
            CassetteShell(tape: tape, side: side, artwork: library.artwork(for: tape),
                          photo: shown == .photo ? library.originalImage(for: tape, "Medium") : nil,
                          labelArt: shown == .original ? library.originalImage(for: tape, "Label") : nil,
                          palette: library.palette(for: tape))
                .drawingGroup()
            CassetteGlass(shell: tape?.shell ?? .smoke)
        }
        .aspectRatio(G.width / G.height, contentMode: .fit)
    }
}

// MARK: - Paths (in millimetres)

enum CassettePaths {
    static func body() -> Path {
        Path(roundedRect: CGRect(x: 0, y: 0, width: G.width, height: G.height), cornerRadius: 3.2)
    }

    static func window() -> Path {
        var p = Path(roundedRect: CGRect(x: 25, y: 20.6, width: 50.4, height: 14), cornerRadius: 7)
        let r: CGFloat = 8.4
        for c in [G.leftHub, G.rightHub] {
            p = p.union(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)))
        }
        return p
    }

    static func labelRect() -> CGRect { CGRect(x: 9, y: 4.4, width: 82.4, height: 41.4) }

    static func trapezoid() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 17.5, y: 49.2))
        p.addLine(to: CGPoint(x: G.width - 17.5, y: 49.2))
        p.addLine(to: CGPoint(x: G.width - 12.4, y: G.height))
        p.addLine(to: CGPoint(x: 12.4, y: G.height))
        p.closeSubpath()
        return p
    }

    static let screws: [CGPoint] = [
        CGPoint(x: 4.5, y: 4.6), CGPoint(x: G.width - 4.5, y: 4.6),
        CGPoint(x: 4.5, y: G.height - 5.2), CGPoint(x: G.width - 4.5, y: G.height - 5.2),
        CGPoint(x: G.width / 2, y: G.height - 7.0),
    ]
}

private extension GraphicsContext {
    func mm(_ s: CGFloat) -> GraphicsContext {
        var c = self
        c.scaleBy(x: s, y: s)
        return c
    }
}

// MARK: - Internals

/// Packs, hubs and tape path. Built from layers the GPU only has to move: the hubs are
/// images that rotate, the packs only redraw when their radius changes by 0.05 mm.
private struct CassetteInternals: View {
    let tape: Tape?
    let side: Side
    let fixedMotion: DeckMotion?
    let live: Bool
    let onSpindles: Bool
    @Environment(DeckController.self) var deck

    init(tape: Tape?, side: Side, motion: DeckMotion?, live: Bool, onSpindles: Bool) {
        self.tape = tape
        self.side = side
        self.fixedMotion = motion
        self.live = live
        self.onSpindles = onSpindles
    }

    var body: some View {
        let motion: DeckMotion? = live ? deck.motion : fixedMotion
        let minutes = tape?.minutesPerSide ?? 30
        let L = tape?.sideLength ?? 1800
        let x = motion?.x ?? tape?.wound ?? 0
        let right = side == .a ? x : L - x
        let rL = q(G.packRadius(fraction: (L - right) / L, minutesPerSide: minutes))
        let rR = q(G.packRadius(fraction: right / L, minutesPerSide: minutes))
        let aL = motion?.leftAngle ?? 0.4
        let aR = motion?.rightAngle ?? 1.3
        let blur = (min(1, max(0, ((motion?.angularSpeed ?? 0) - 16) / 26)) * 10).rounded() / 10
        let oxide = tape?.tapeType ?? .metal
        let shellOpacity = tape?.shell.opacity ?? 0.8

        GeometryReader { geo in
            let s = geo.size.width / G.width
            ZStack(alignment: .topLeading) {
                InternalsBase(shellOpacity: shellOpacity, rL: rL, rR: rR, type: oxide, ribbon: tape?.look?.ribbon)
                    .equatable()
                ForEach([0, 1], id: \.self) { i in
                    let center = i == 0 ? G.leftHub : G.rightHub
                    let r = i == 0 ? rL : rR
                    PackLayer(radius: r, type: oxide, ribbon: tape?.look?.ribbon)
                        .equatable()
                        .frame(width: r * 2 * s, height: r * 2 * s)
                        .position(x: center.x * s, y: center.y * s)
                    HubLayer(blur: blur, spindle: onSpindles, hubs: tape?.hubs ?? .white)
                        .equatable()
                        .frame(width: G.hubRadius * 2 * s, height: G.hubRadius * 2 * s)
                        .rotationEffect(.radians(i == 0 ? aL : aR))
                        .position(x: center.x * s, y: center.y * s)
                }
            }
        }
    }

    private func q(_ r: CGFloat) -> CGFloat { (r * 20).rounded() / 20 }
}

/// Interior darkness and the tape path. Redrawn only when a pack radius changes.
private struct InternalsBase: View, Equatable {
    let shellOpacity: Double
    let rL: CGFloat
    let rR: CGFloat
    let type: TapeType
    var ribbon: RibbonColor? = nil

    var body: some View {
        Canvas { ctx, size in
            let c = ctx.mm(size.width / G.width)
            c.fill(CassettePaths.body(), with: .color(.black.opacity(0.35 + 0.4 * shellOpacity)))
            c.fill(CassettePaths.window(), with: .color(Color(white: 0.05).opacity(0.9)))
            let gl = G.leftGuide, gr = G.rightGuide, gR = G.guideRadius
            let tl = G.tangentPoint(from: CGPoint(x: gl.x - gR, y: gl.y), center: G.leftHub, radius: rL, outerLeft: true)
            let tr = G.tangentPoint(from: CGPoint(x: gr.x + gR, y: gr.y), center: G.rightHub, radius: rR, outerLeft: false)
            var p = Path()
            p.move(to: tl)
            p.addLine(to: CGPoint(x: gl.x - gR, y: gl.y))
            p.addArc(center: gl, radius: gR, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
            p.addLine(to: CGPoint(x: gr.x, y: gr.y + gR))
            p.addArc(center: gr, radius: gR, startAngle: .degrees(90), endAngle: .degrees(0), clockwise: true)
            p.addLine(to: tr)
            c.stroke(p, with: .color((ribbon?.color ?? type.oxide).opacity(0.95)), lineWidth: 0.5)
            for g in [gl, gr] {
                let rect = CGRect(x: g.x - gR, y: g.y - gR, width: gR * 2, height: gR * 2)
                c.fill(Path(ellipseIn: rect), with: .color(Color(white: 0.9)))
                c.fill(Path(ellipseIn: rect.insetBy(dx: 1.1, dy: 1.1)), with: .color(Color(white: 0.45)))
            }
        }
    }
}

/// One wound pack of tape. The sheen doesn't rotate with the reel, so it needn't redraw.
private struct PackLayer: View, Equatable {
    let radius: CGFloat
    let type: TapeType
    /// The tape's own colour (Studio), drawn in place of the photographed pack.
    var ribbon: RibbonColor? = nil

    private var oxide: Color { ribbon?.color ?? type.oxide }

    var body: some View {
        if ribbon == nil, let skin = Skin.image("tape_pack") {
            Image(uiImage: skin).resizable().clipShape(Circle())
        } else {
            Canvas { ctx, size in
                let k = size.width / (radius * 2)
                let c = ctx.mm(k)
                let center = CGPoint(x: radius, y: radius)
                let disc = Path(ellipseIn: CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2))
                c.fill(disc, with: .radialGradient(
                    Gradient(stops: [
                        .init(color: oxide, location: 0),
                        .init(color: oxide, location: 0.7),
                        .init(color: Color.black.opacity(0.9), location: 1),
                    ]), center: center, startRadius: G.hubRadius, endRadius: radius))
                var ring = G.hubRadius + 0.5
                var n = 0
                while ring < radius - 0.3 {
                    let rr = CGRect(x: center.x - ring, y: center.y - ring, width: ring * 2, height: ring * 2)
                    c.stroke(Path(ellipseIn: rr), with: .color(.white.opacity(n % 3 == 0 ? 0.05 : 0.025)), lineWidth: 0.12)
                    ring += 0.55 + CGFloat((n * 7) % 5) * 0.12
                    n += 1
                }
                var sheen = c
                sheen.clip(to: disc)
                sheen.fill(disc, with: .conicGradient(Gradient(stops: [
                    .init(color: .white.opacity(0), location: 0),
                    .init(color: .white.opacity(0.16), location: 0.09),
                    .init(color: .white.opacity(0), location: 0.2),
                    .init(color: .white.opacity(0), location: 0.5),
                    .init(color: .white.opacity(0.1), location: 0.59),
                    .init(color: .white.opacity(0), location: 0.7),
                    .init(color: .white.opacity(0), location: 1),
                ]), center: center, angle: .degrees(-120)))
            }
        }
    }
}

/// A hub, drawn upright once; the parent rotates it.
private struct HubLayer: View, Equatable {
    let blur: Double
    let spindle: Bool
    /// The hubs' moulding colour (Studio), multiplied over the white hub.
    var hubs: HubColor = .white

    var body: some View {
        ZStack {
            Group {
                if let skin = Skin.image("hub") {
                    Image(uiImage: skin).resizable()
                } else {
                    HubDrawing(detail: 1 - blur * 0.85)
                }
            }
            .colorMultiply(hubs.tint)
            if blur > 0 {
                Circle().stroke(Color(white: 0.7).opacity(0.55 * blur), lineWidth: 3).padding(5)
            }
            if spindle {
                GeometryReader { geo in
                    let d = geo.size.width * 5.4 / (G.hubRadius * 2)
                    ZStack {
                        Circle().fill(RadialGradient(colors: [Color(white: 0.78), Color(white: 0.35)],
                                                     center: UnitPoint(x: 0.35, y: 0.35), startRadius: 0, endRadius: d * 0.6))
                        ForEach(0..<3, id: \.self) { k in
                            Rectangle().fill(Color(white: 0.55))
                                .frame(width: d * 0.22, height: d * 0.17)
                                .offset(x: d * 0.55)
                                .rotationEffect(.degrees(Double(k) * 120 + 30))
                        }
                    }
                    .frame(width: d, height: d)
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                }
            }
        }
    }
}

private struct HubDrawing: View {
    let detail: Double
    var body: some View {
        Canvas { ctx, size in
            let rh = G.hubRadius, hole = G.spindleHoleRadius
            var h = ctx.mm(size.width / (rh * 2))
            h.translateBy(x: rh, y: rh)
            let hubRect = CGRect(x: -rh, y: -rh, width: rh * 2, height: rh * 2)
            h.fill(Path(ellipseIn: hubRect), with: .radialGradient(
                Gradient(colors: [Color(white: 0.97), Color(white: 0.86), Color(white: 0.72)]),
                center: CGPoint(x: -2, y: -2), startRadius: 0, endRadius: rh * 1.2))
            h.stroke(Path(ellipseIn: hubRect.insetBy(dx: 0.15, dy: 0.15)), with: .color(.black.opacity(0.35)), lineWidth: 0.3)
            h.fill(Path(roundedRect: CGRect(x: rh - 3.2, y: -1.5, width: 3.0, height: 3.0), cornerRadius: 0.4),
                   with: .color(Color(white: 0.62).opacity(detail)))
            for k in 0..<3 {
                let a = Double(k) * 2 * .pi / 3 + .pi / 3
                let p = CGPoint(x: cos(a) * 7.0, y: sin(a) * 7.0)
                h.fill(Path(ellipseIn: CGRect(x: p.x - 1.3, y: p.y - 1.3, width: 2.6, height: 2.6)),
                       with: .color(Color(white: 0.25).opacity(0.85 * detail)))
            }
            h.fill(Path(ellipseIn: CGRect(x: -hole, y: -hole, width: hole * 2, height: hole * 2)), with: .color(Color(white: 0.08)))
            for k in 0..<6 {
                var t = h
                t.rotate(by: .radians(Double(k) * .pi / 3))
                t.fill(Path(roundedRect: CGRect(x: hole - 1.15, y: -0.55, width: 1.3, height: 1.1), cornerRadius: 0.2),
                       with: .color(Color(white: 0.9).opacity(0.4 + 0.6 * detail)))
            }
        }
    }
}

// MARK: - Shell & label

struct CassetteShell: View {
    /// The tape as this side shows it (`Tape.dressed(for:)`): side B's own label where the
    /// sides are dressed apart, and the side's own name.
    let tape: Tape?
    let side: Side
    let artwork: UIImage?
    var photo: UIImage? = nil
    /// A printed label design (an imagined original's), laid on the label area.
    var labelArt: UIImage? = nil
    var palette: TapePalette? = nil
    /// Only the label, on nothing (to print a label to stick on a real cassette).
    var labelOnly = false

    init(tape: Tape?, side: Side, artwork: UIImage?, photo: UIImage? = nil, labelArt: UIImage? = nil,
         palette: TapePalette? = nil, labelOnly: Bool = false) {
        self.tape = tape?.dressed(for: side)
        self.side = side
        self.artwork = artwork
        self.photo = photo
        self.labelArt = labelArt
        self.palette = palette
        self.labelOnly = labelOnly
    }

    var body: some View {
        let shell = tape?.shell ?? .smoke
        let labelStyle = tape?.label ?? .classic
        let shellSkin = Skin.image(shell.skinName)
        let shellTint = shell.tintName.flatMap { Skin.image($0) }
        let labelSkin = labelStyle.isPrinted ? nil : Skin.image(labelStyle.design?.asset ?? "label_\(labelStyle.rawValue)")
        let finish = tape?.shellFinish
        let condition = tape?.look?.condition ?? .fresh
        let labelOnly = self.labelOnly
        Canvas { ctx, size in
            let s = size.width / G.width
            let c = ctx.mm(s)
            if labelStyle == .photo, let photo {
                // A photo of the actual cassette, with its window cut out so the reels show.
                var p = ctx
                let area = labelOnly
                    ? Path(roundedRect: CassettePaths.labelRect(), cornerRadius: 2.2).subtracting(CassettePaths.window())
                    : CassettePaths.body().subtracting(CassettePaths.window())
                p.clip(to: area.applying(CGAffineTransform(scaleX: s, y: s)))
                p.draw(Image(uiImage: photo), in: CGRect(origin: .zero, size: size))
                return
            }
            if labelOnly {
                // Nothing of the shell: the label alone.
            } else if let shellSkin {
                ctx.draw(Image(uiImage: shellSkin), in: CGRect(origin: .zero, size: size))
                if let shellTint {
                    // A material tint, registered to the shell: only where the shell is, its
                    // own transparency kept, under the label.
                    var t = ctx
                    t.blendMode = .sourceAtop
                    t.draw(Image(uiImage: shellTint), in: CGRect(origin: .zero, size: size))
                }
                if let material = shell.material {
                    drawMaterial(ctx, material, size: size)
                }
            } else {
                drawBody(c, shell: shell)
            }
            if !labelOnly, let finish {
                drawFinish(ctx, finish, size: size)
            }
            let look = tape?.look
            // The lettering in the tape's own colour (Studio), wherever the label letters it.
            InkStyle.withLettering(Color(hexString: look?.lettering)) {
                drawLabel(ctx, c, s: s, style: labelStyle, skin: labelSkin)
            }
            if let paper = Color(hexString: look?.labelPaper), !labelStyle.isPrinted {
                // The label's paper in the tape's own colour: multiplied, so its print,
                // pattern and lettering still show through.
                var tint = c
                tint.blendMode = .multiply
                tint.fill(Path(roundedRect: CassettePaths.labelRect(), cornerRadius: 2.2).subtracting(CassettePaths.window()),
                          with: .color(paper))
            }
            if labelOnly { return }
            if condition != .fresh, !labelStyle.isPrinted {
                drawLabelAge(c, condition)
            }
            if let frame = Color(hexString: look?.windowFrame) {
                c.stroke(CassettePaths.window(), with: .color(frame), lineWidth: 1.1)
            }
            if shellSkin == nil || look?.screws != nil {
                drawScrews(c, shell: shell, finish: look?.screws ?? .silver)
            }
            if condition != .fresh {
                drawWear(c, condition)
            }
        }
    }

    /// The shell's own surface over its plastic, only where the plastic is (sourceAtop
    /// keeps the window and any clear plastic see-through): a glossy shine, a satin sheen,
    /// a matte grain, a frosted haze or a smoked tint.
    private func drawFinish(_ ctx: GraphicsContext, _ f: ShellFinish, size: CGSize) {
        let all = Path(CGRect(origin: .zero, size: size))
        let rect = CGRect(origin: .zero, size: size)
        var g = ctx
        g.blendMode = .sourceAtop
        switch f {
        case .glossy:
            g.fill(all, with: .linearGradient(Gradient(stops: [
                .init(color: .white.opacity(0), location: 0),
                .init(color: .white.opacity(0.2), location: 0.18),
                .init(color: .white.opacity(0), location: 0.34),
                .init(color: .white.opacity(0), location: 0.62),
                .init(color: .white.opacity(0.1), location: 0.74),
                .init(color: .white.opacity(0), location: 0.86),
            ]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
        case .satin:
            g.fill(all, with: .linearGradient(Gradient(stops: [
                .init(color: .white.opacity(0), location: 0.15),
                .init(color: .white.opacity(0.16), location: 0.42),
                .init(color: .white.opacity(0.03), location: 0.6),
                .init(color: .white.opacity(0), location: 0.85),
            ]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
        case .matte:
            g.fill(all, with: .color(Color(white: 0.5).opacity(0.07)))
            var grain = ctx
            grain.blendMode = .sourceAtop
            grain.opacity = 0.18
            grain.draw(Image(uiImage: Texture.noise()), in: rect)
        case .frosted:
            g.fill(all, with: .color(.white.opacity(0.24)))
            var grain = ctx
            grain.blendMode = .sourceAtop
            grain.opacity = 0.12
            grain.draw(Image(uiImage: Texture.noise()), in: rect)
        case .smoked:
            g.fill(all, with: .color(.black.opacity(0.3)))
        }
    }

    /// The label's paper yellowed a little with age, and a touch more fibre.
    private func drawLabelAge(_ c: GraphicsContext, _ condition: TapeCondition) {
        let vintage = condition == .vintage
        let path = Path(roundedRect: CassettePaths.labelRect(), cornerRadius: 2.2).subtracting(CassettePaths.window())
        var t = c
        t.blendMode = .multiply
        t.fill(path, with: .color(vintage ? Color(red: 0.96, green: 0.9, blue: 0.77) : Color(red: 0.99, green: 0.97, blue: 0.92)))
        var g = c
        g.clip(to: path)
        g.blendMode = .multiply
        g.opacity = vintage ? 0.1 : 0.05
        g.draw(Image(uiImage: Texture.noise()), in: CassettePaths.labelRect())
    }

    /// Handling marks on the plastic: the edges rubbed paler and a few fine scratches,
    /// always the same for the same tape, kept off the label and the window.
    private func drawWear(_ c: GraphicsContext, _ condition: TapeCondition) {
        let vintage = condition == .vintage
        var rng = WearRandom(seed: tape?.id)
        let rim = Path(roundedRect: CGRect(x: 0.45, y: 0.45, width: G.width - 0.9, height: G.height - 0.9), cornerRadius: 2.9)
        let dash: [CGFloat] = (0..<6).map { _ in rng.next(1.5, vintage ? 9 : 6) }
        c.stroke(rim, with: .color(.white.opacity(vintage ? 0.17 : 0.09)),
                 style: StrokeStyle(lineWidth: vintage ? 0.7 : 0.45, lineCap: .round, dash: dash))
        var marks = c
        marks.clip(to: CassettePaths.body()
            .subtracting(Path(roundedRect: CassettePaths.labelRect().insetBy(dx: -0.6, dy: -0.6), cornerRadius: 2.6))
            .subtracting(CassettePaths.window()))
        for _ in 0..<(vintage ? 14 : 6) {
            let x = rng.next(2, G.width - 2), y = rng.next(2, G.height - 2)
            let length = rng.next(1.6, vintage ? 8 : 5), angle = rng.next(-0.7, 0.7)
            var p = Path()
            p.move(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x + cos(angle) * length, y: y + sin(angle) * length))
            marks.stroke(p, with: .color(.white.opacity(Double(rng.next(0.07, vintage ? 0.2 : 0.13)))),
                         lineWidth: rng.next(0.08, 0.16))
        }
    }

    /// A Studio shell's material over its photograph: the tint only where the plastic is
    /// (sourceAtop keeps the photograph's own transparency, so the window stays clear), then
    /// its surface: a soft satin sheen, or a fine matte grain.
    private func drawMaterial(_ ctx: GraphicsContext, _ m: ShellMaterial, size: CGSize) {
        let all = Path(CGRect(origin: .zero, size: size))
        var t = ctx
        t.blendMode = .sourceAtop
        t.opacity = m.strength
        t.fill(all, with: .color(m.tint))
        switch m.finish {
        case .gloss:
            break
        case .satin:
            var sheen = ctx
            sheen.blendMode = .sourceAtop
            sheen.fill(all, with: .linearGradient(Gradient(stops: [
                .init(color: .white.opacity(0), location: 0.15),
                .init(color: .white.opacity(0.22), location: 0.42),
                .init(color: .white.opacity(0.04), location: 0.6),
                .init(color: .white.opacity(0), location: 0.85),
            ]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
        case .matte:
            var grain = ctx
            grain.blendMode = .sourceAtop
            grain.opacity = 0.16
            grain.draw(Image(uiImage: Texture.noise()), in: CGRect(origin: .zero, size: size))
        }
    }

    private func drawBody(_ c: GraphicsContext, shell: ShellStyle) {
        var body = CassettePaths.body()
        body = body.subtracting(CassettePaths.window())
        let base = shell.color
        c.fill(body, with: .linearGradient(
            Gradient(colors: [base.opacity(shell.opacity), base.opacity(shell.opacity).mix(.black, 0.25)]),
            startPoint: .zero, endPoint: CGPoint(x: G.width * 0.4, y: G.height)))
        // Moulded rim and the raised head area.
        let rim = Path(roundedRect: CGRect(x: 1.1, y: 1.1, width: G.width - 2.2, height: G.height - 2.2), cornerRadius: 2.4)
        c.stroke(rim, with: .color(.white.opacity(shell.isLight ? 0.35 : 0.14)), lineWidth: 0.35)
        c.stroke(CassettePaths.body(), with: .color(.black.opacity(0.55)), lineWidth: 0.4)
        let trap = CassettePaths.trapezoid()
        c.fill(trap, with: .color(base.opacity(min(1, shell.opacity + 0.12)).mix(.black, 0.12)))
        c.stroke(trap, with: .color(.white.opacity(shell.isLight ? 0.4 : 0.16)), lineWidth: 0.35)
        // Openings for pinch roller, head and capstans.
        let dark = GraphicsContext.Shading.color(Color(white: 0.05).opacity(0.85))
        for x in [31.0, 69.4] {
            c.fill(Path(ellipseIn: CGRect(x: x - 1.6, y: 54.7, width: 3.2, height: 3.2)), with: dark)
        }
        for x in [38.6, 57.8] {
            c.fill(Path(roundedRect: CGRect(x: x, y: 53.6, width: 4.0, height: 4.6), cornerRadius: 0.5), with: dark)
        }
        // Write-protect tabs.
        for x in [9.4, G.width - 13.4] {
            c.fill(Path(CGRect(x: x, y: 0, width: 4, height: 1.4)), with: .color(.black.opacity(0.45)))
        }
        // Guide ribs across the top edge.
        for i in 0..<14 {
            let x = 30 + CGFloat(i) * 3.1
            c.fill(Path(CGRect(x: x, y: 1.3, width: 1.1, height: 1.6)), with: .color(.black.opacity(0.12)))
        }
    }

    private func drawScrews(_ c: GraphicsContext, shell: ShellStyle, finish: ScrewFinish = .silver) {
        for p in CassettePaths.screws {
            let r: CGFloat = 1.55
            let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
            c.fill(Path(ellipseIn: rect.insetBy(dx: -0.35, dy: -0.35)), with: .color(.black.opacity(0.35)))
            c.fill(Path(ellipseIn: rect), with: .radialGradient(
                Gradient(colors: finish.colors),
                center: CGPoint(x: p.x - 0.5, y: p.y - 0.5), startRadius: 0, endRadius: r * 1.4))
            var cross = Path()
            cross.move(to: CGPoint(x: p.x - 0.95, y: p.y)); cross.addLine(to: CGPoint(x: p.x + 0.95, y: p.y))
            cross.move(to: CGPoint(x: p.x, y: p.y - 0.95)); cross.addLine(to: CGPoint(x: p.x, y: p.y + 0.95))
            c.stroke(cross, with: .color(Color(white: 0.2)), lineWidth: 0.38)
        }
    }

    /// A shop-bought album cassette: printed in the album's colours, with the side's
    /// songs, the label and catalogue number in small type.
    private func drawPrinted(_ ctx: GraphicsContext, _ c: GraphicsContext, s: CGFloat) {
        let lr = CassettePaths.labelRect()
        let labelPath = Path(roundedRect: lr, cornerRadius: 1.6).subtracting(CassettePaths.window())
        let pal = palette ?? TapePalette(background: Color(white: 0.92), accent: Color(red: 0.8, green: 0.15, blue: 0.1))
        let ink = pal.ink
        if let labelArt {
            // The printed label, with the window punched through and this side's letter.
            var a = ctx
            a.clip(to: labelPath.applying(CGAffineTransform(scaleX: s, y: s)))
            a.draw(Image(uiImage: labelArt), in: CGRect(x: lr.minX * s, y: lr.minY * s, width: lr.width * s, height: lr.height * s))
            c.stroke(CassettePaths.window(), with: .color(.black.opacity(0.3)), lineWidth: 0.3)
            let artPal = LabelPalettes.palette(for: labelArt)
            let dot = CGRect(x: 11.6, y: 24.0, width: 7.2, height: 7.2)
            c.fill(Path(ellipseIn: dot), with: .color(artPal.ink.opacity(0.85)))
            ctx.draw(Text(side.letter).font(.system(size: 5.2 * s, weight: .black)).foregroundColor(artPal.isDark ? .black : .white),
                     at: CGPoint(x: dot.midX * s, y: dot.midY * s))
            var g = c
            g.clip(to: labelPath)
            g.opacity = 0.05
            g.blendMode = .multiply
            g.draw(Image(uiImage: Texture.noise()), in: lr)
            return
        }
        c.fill(labelPath, with: .color(pal.background))
        var deco = c
        deco.clip(to: labelPath)
        deco.fill(Path(CGRect(x: lr.minX, y: 35.4, width: lr.width, height: 0.7)), with: .color(pal.accent))
        deco.stroke(CassettePaths.window(), with: .color(ink.opacity(0.35)), lineWidth: 0.3)
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }

        var textX: CGFloat = G.width / 2
        var textW: CGFloat = 76
        if let artwork {
            var a = ctx
            let r = CGRect(x: 11.2 * s, y: 5.6 * s, width: 13.2 * s, height: 13.2 * s)
            a.clip(to: Path(r))
            a.draw(Image(uiImage: artwork), in: r)
            textX = 57.5
            textW = 60
        }
        let artist = (tape?.original?.artist ?? tape?.artist ?? "").uppercased()
        let title = tape?.original?.title ?? tape?.title ?? ""
        ctx.draw(Text(artist).font(.system(size: 4.2 * s, weight: .black)).foregroundColor(ink),
                 in: CGRect(x: (textX - textW / 2) * s, y: 6.0 * s, width: textW * s, height: 5.4 * s))
        ctx.draw(Text(title).font(.system(size: 3.1 * s, weight: .semibold)).foregroundColor(ink.opacity(0.85)),
                 in: CGRect(x: (textX - textW / 2) * s, y: 11.9 * s, width: textW * s, height: 4.2 * s))

        // Side marker.
        let dot = CGRect(x: 11.0, y: 23.2, width: 8.6, height: 8.6)
        c.fill(Path(ellipseIn: dot), with: .color(pal.accent))
        ctx.draw(Text(side.letter).font(.system(size: 6.0 * s, weight: .black)).foregroundColor(pal.accent.luminance < 0.55 ? .white : .black),
                 at: P(dot.midX, dot.midY))
        // Noise reduction box and catalogue number.
        let nr = CGRect(x: 81.2, y: 22.2, width: 8.8, height: 4.0)
        c.stroke(Path(roundedRect: nr, cornerRadius: 0.6), with: .color(ink.opacity(0.7)), lineWidth: 0.25)
        ctx.draw(Text("NR · B").font(.system(size: 1.9 * s, weight: .heavy)).foregroundColor(ink.opacity(0.8)), at: P(nr.midX, nr.midY))
        if let cat = tape?.original?.catalog {
            ctx.draw(Text(cat).font(.system(size: 1.6 * s, weight: .semibold)).foregroundColor(ink.opacity(0.75)),
                     in: CGRect(x: 77 * s, y: 27.6 * s, width: 13.6 * s, height: 6 * s))
        } else {
            ctx.draw(Text(tape?.typeLabel ?? "TYPE IV").font(.system(size: 1.8 * s, weight: .bold)).foregroundColor(ink.opacity(0.7)), at: P(85.6, 29.4))
        }

        // This side's songs, as printed under the window.
        let songs = tape?.tracks(side) ?? []
        let perColumn = 4
        for (i, song) in songs.prefix(perColumn * 2).enumerated() {
            let col = CGFloat(i / perColumn), row = CGFloat(i % perColumn)
            let line = i == perColumn * 2 - 1 && songs.count > perColumn * 2 ? "…" : "\(i + 1). \(song.title)"
            ctx.draw(Text(line).font(.system(size: 1.5 * s, weight: .medium)).foregroundColor(ink.opacity(0.85)),
                     in: CGRect(x: (12.5 + col * 38.5) * s, y: (36.8 + row * 1.95) * s, width: 37 * s, height: 2.2 * s))
        }
        let release = tape?.original.map { o in
            "℗ " + [o.year, o.label].compactMap { $0 }.joined(separator: " ")
        } ?? ""
        if !release.isEmpty {
            ctx.draw(Text(release).font(.system(size: 1.25 * s, weight: .semibold)).foregroundColor(ink.opacity(0.6)),
                     at: P(G.width / 2, 44.9))
        }
        var g = c
        g.clip(to: labelPath)
        g.opacity = 0.05
        g.blendMode = .multiply
        g.draw(Image(uiImage: Texture.noise()), in: lr)
    }

    private func drawLabel(_ ctx: GraphicsContext, _ c: GraphicsContext, s: CGFloat, style: LabelStyle, skin: UIImage?) {
        if style.isPrinted {
            drawPrinted(ctx, c, s: s)
            return
        }
        if let design = style.design {
            drawDesignedLabel(ctx, s: s, design: design, art: skin)
            return
        }
        if let family = style.studioFamily {
            // A Studio family: its paper and pattern in code, then the live lettering laid
            // out like a curated design's, with the artist under the title.
            ctx.drawStudioLabelArt(family, s: s)
            let design = family.labelDesign
            drawDesignedLabel(ctx, s: s, design: design, art: nil, paperDrawn: true,
                              backingBox: design.title.rect.union(family.artistLine.rect))
            ctx.drawStudioArtist(family, artist: tape?.artist ?? "", ink: tape?.ink ?? StudioFamily.defaultInk, s: s)
            return
        }
        let lr = CassettePaths.labelRect()
        let labelPath = Path(roundedRect: lr, cornerRadius: 2.2).subtracting(CassettePaths.window())
        let ink = tape?.ink ?? .typewriter
        let paper: Color
        switch style {
        case .classic, .stripes: paper = Color(red: 0.95, green: 0.92, blue: 0.84)
        case .kraft: paper = Color(red: 0.74, green: 0.6, blue: 0.43)
        case .artwork: paper = Color(white: 0.12)
        case .minimal, .original, .photo, .hifi, .personal, .analog, .studioTake,
             .archive, .index, .meridian, .vector: paper = Color(white: 0.97)
        }

        if let skin {
            var clipped = ctx
            clipped.clip(to: labelPath.applying(CGAffineTransform(scaleX: s, y: s)))
            clipped.draw(Image(uiImage: skin), in: CGRect(x: lr.minX * s, y: lr.minY * s, width: lr.width * s, height: lr.height * s))
        } else {
            c.fill(labelPath, with: .color(paper))
            var deco = c
            deco.clip(to: labelPath)
            switch style {
            case .classic:
                deco.fill(Path(CGRect(x: lr.minX, y: 37.2, width: lr.width, height: 2.4)), with: .color(Color(red: 0.78, green: 0.16, blue: 0.12)))
                deco.fill(Path(CGRect(x: lr.minX, y: 39.6, width: lr.width, height: 1.0)), with: .color(Color(red: 0.12, green: 0.2, blue: 0.45)))
                for y in [9.0, 13.6, 18.2] {
                    deco.stroke(Path { p in p.move(to: CGPoint(x: 12, y: y)); p.addLine(to: CGPoint(x: G.width - 12, y: y)) },
                                with: .color(Color(red: 0.55, green: 0.62, blue: 0.8).opacity(0.55)), lineWidth: 0.18)
                }
            case .stripes:
                let colors: [Color] = [Color(red: 0.93, green: 0.42, blue: 0.18), Color(red: 0.97, green: 0.66, blue: 0.22),
                                       Color(red: 0.98, green: 0.84, blue: 0.4)]
                for (i, col) in colors.enumerated() {
                    deco.fill(Path(CGRect(x: lr.minX, y: 36.2 + CGFloat(i) * 1.8, width: lr.width, height: 1.8)), with: .color(col))
                }
                for y in [9.0, 13.6, 18.2] {
                    deco.stroke(Path { p in p.move(to: CGPoint(x: 12, y: y)); p.addLine(to: CGPoint(x: G.width - 12, y: y)) },
                                with: .color(.black.opacity(0.12)), lineWidth: 0.18)
                }
            case .kraft:
                deco.stroke(Path(roundedRect: lr.insetBy(dx: 1.4, dy: 1.4), cornerRadius: 1.4),
                            with: .color(.black.opacity(0.35)), style: StrokeStyle(lineWidth: 0.25, dash: [1.2, 0.8]))
            case .artwork:
                if let artwork {
                    let img = Image(uiImage: artwork)
                    var a = ctx
                    a.clip(to: labelPath.applying(CGAffineTransform(scaleX: s, y: s)))
                    a.opacity = 0.9
                    let w = lr.width * s
                    a.draw(img, in: CGRect(x: lr.minX * s, y: (lr.midY * s) - w / 2, width: w, height: w))
                    a.opacity = 1
                    a.fill(Path(CGRect(x: lr.minX * s, y: lr.minY * s, width: lr.width * s, height: 15.4 * s)),
                           with: .color(Color(white: 0.97).opacity(0.92)))
                } else {
                    deco.fill(Path(CGRect(x: lr.minX, y: 19, width: lr.width, height: 27)),
                              with: .linearGradient(Gradient(colors: [Color(red: 0.2, green: 0.25, blue: 0.5), Color(red: 0.6, green: 0.2, blue: 0.4)]),
                                                    startPoint: CGPoint(x: lr.minX, y: 19), endPoint: CGPoint(x: lr.maxX, y: 46)))
                    deco.fill(Path(CGRect(x: lr.minX, y: lr.minY, width: lr.width, height: 15)), with: .color(Color(white: 0.97)))
                }
            case .original, .photo, .hifi, .personal, .analog, .studioTake, .archive, .index, .meridian, .vector:
                break
            case .minimal:
                deco.stroke(Path { p in p.move(to: CGPoint(x: lr.minX, y: 37)); p.addLine(to: CGPoint(x: lr.maxX, y: 37)) },
                            with: .color(.black.opacity(0.8)), lineWidth: 0.3)
            }
            // Printed frame around the window.
            deco.stroke(CassettePaths.window(), with: .color(.black.opacity(0.35)), lineWidth: 0.3)
        }
        // A whisper of paper fibre.
        var g = c
        g.clip(to: labelPath)
        g.opacity = style == .kraft ? 0.16 : 0.07
        g.blendMode = .multiply
        g.draw(Image(uiImage: Texture.noise()), in: lr)

        // A soft panel behind the lettering, for a busy label (Studio).
        if !ink.isLabelTape {
            drawBacking(ctx, s: s, box: CGRect(x: 14, y: 8.4, width: 72, height: 12.2), ink: ink.color)
        }

        // Printing & lettering (drawn unscaled for crisp glyphs).
        let printColor: Color = style == .artwork && artwork == nil ? .black : (style == .kraft ? Color(red: 0.2, green: 0.13, blue: 0.08) : Color(red: 0.12, green: 0.12, blue: 0.14))
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
        ctx.draw(Text(side.letter).font(.system(size: 8.6 * s, weight: .heavy, design: .rounded)).foregroundColor(printColor.opacity(0.85)),
                 at: P(15, 27.6))
        ctx.draw(Text(tape?.lengthName ?? "C60").font(.system(size: 3.6 * s, weight: .heavy, design: .rounded)).foregroundColor(printColor.opacity(0.8)),
                 at: P(85.6, 24.6))
        ctx.draw(Text(tape?.typeLabel ?? "TYPE I").font(.system(size: 2.0 * s, weight: .bold)).foregroundColor(printColor.opacity(0.7)),
                 at: P(85.6, 29.4))
        ctx.draw(Text((tape?.tapeType.bias ?? TapeType.normal.bias)).font(.system(size: 1.55 * s, weight: .semibold)).kerning(0.25 * s)
                    .foregroundColor(printColor.opacity(0.6)), at: P(G.width / 2, 43.4))

        let title = tape?.title ?? "Blank"
        var line = ctx
        line.translateBy(x: G.width / 2 * s, y: 12.4 * s)
        // Label-maker strips are pressed on by hand, never quite straight; typing is.
        if ink.isLabelTape { line.rotate(by: .degrees(-0.8)) }
        // A long title keeps a readable size (at least 72% of its own) and ends in an
        // ellipsis, rather than shrinking to fit.
        let titleSize = (ink.isLabelTape ? 5.0 : 5.6) * s
        line.letter(ctx.fittedTitle(title, ink, size: titleSize, maxWidth: 72 * s), ink, size: titleSize, maxWidth: 72 * s)
        if let artist = tape?.artist, !artist.isEmpty {
            var a = ctx
            a.translateBy(x: G.width / 2 * s, y: 17.6 * s)
            if ink.isLabelTape { a.rotate(by: .degrees(0.5)) }
            let artistSize = (ink.isLabelTape ? 3.3 : 3.5) * s
            a.letter(ctx.fittedTitle(artist, ink, size: artistSize, maxWidth: 60 * s), ink, size: artistSize, maxWidth: 60 * s, opacity: 0.85)
        }
    }
}

extension CassetteShell {
    /// A curated design: its finished artwork at the label area exactly (transparent where it
    /// is, the window cut out), then the live title, side and length in its own type. The 2D
    /// cassette and the 3D shell (Objects3D.shellImage) both draw through here.
    fileprivate func drawDesignedLabel(_ ctx: GraphicsContext, s: CGFloat, design: LabelDesign, art: UIImage?, paperDrawn: Bool = false,
                                       backingBox: CGRect? = nil) {
        let lr = CassettePaths.labelRect()
        let clip = Path(roundedRect: lr, cornerRadius: 1.6).subtracting(CassettePaths.window())
        if let art {
            var a = ctx
            a.clip(to: clip.applying(CGAffineTransform(scaleX: s, y: s)))
            a.draw(Image(uiImage: art), in: CGRect(x: lr.minX * s, y: lr.minY * s, width: lr.width * s, height: lr.height * s))
        } else if !paperDrawn {
            // The artwork is missing from the bundle: plain paper, so the lettering still reads.
            ctx.fill(clip.applying(CGAffineTransform(scaleX: s, y: s)), with: .color(Color(red: 0.95, green: 0.92, blue: 0.84)))
        }

        let title = tape?.title ?? "Blank"
        let ink = tape?.ink ?? design.ink
        // The lettering's own colour (Studio) over the design's, for the title.
        var titleLine = design.title
        if let o = InkStyle.drawingOverride { titleLine.color = o }
        if !ink.isLabelTape {
            drawBacking(ctx, s: s, box: backingBox ?? design.title.rect, ink: ink == design.ink ? titleLine.color : ink.color)
        }
        if ink == design.ink {
            ctx.designedLine(title, titleLine, s: s)
        } else {
            // Another lettering chosen on purpose: that ink, in the same box.
            let box = design.title.rect
            switch ink {
            case .precisionPrint, .ballpoint, .feltTip:
                let font: String = ink == .precisionPrint ? LabelFont.printBold : (ink == .ballpoint ? LabelFont.hand : LabelFont.handBold)
                let handwritten = ink != .precisionPrint
                let size = min(box.height * (handwritten ? 0.85 : 0.55), handwritten ? 6.0 : 2.2)
                let line = LabelDesign.Line(rect: box, align: design.title.align, font: font, size: size,
                                            tracking: handwritten ? 0 : size * 0.17, uppercase: !handwritten, color: ink.color)
                ctx.designedLine(title, line, s: s)
            case .typewriter, .labelMaker, .labelMakerRed, .rubOn, .listeningRoom:
                let size = min(box.height * 0.8, 5.0) * s
                let fitted = ctx.fittedTitle(title, ink, size: size, maxWidth: box.width * s * 0.96)
                var line = ctx
                line.translateBy(x: box.midX * s, y: box.midY * s)
                if ink.isLabelTape { line.rotate(by: .degrees(-0.8)) }
                line.letter(fitted, ink, size: size, maxWidth: box.width * s * 0.96)
            }
        }
        if let side = design.side {
            ctx.designedLine(self.side.letter, side, s: s, minScale: 1)
        }
        if let length = design.length {
            ctx.designedLine(design.lengthText(tape, side: self.side), length, s: s, minScale: 0.8)
        }
    }
}

extension CassetteShell {
    /// A soft panel behind the lettering where the tape asks for one (Studio): light under
    /// dark lettering, dark under light, so a busy pattern quiets down behind the words
    /// and the design itself is left as it is.
    fileprivate func drawBacking(_ ctx: GraphicsContext, s: CGFloat, box: CGRect, ink: Color) {
        guard tape?.look?.textBacking == true else { return }
        let r = box.insetBy(dx: -1.4, dy: -0.7)
        let fill: Color = ink.luminance > 0.5 ? .black.opacity(0.5) : Color(white: 0.98).opacity(0.78)
        ctx.fill(Path(roundedRect: CGRect(x: r.minX * s, y: r.minY * s, width: r.width * s, height: r.height * s),
                      cornerRadius: 1.4 * s), with: .color(fill))
    }
}

/// A repeatable sequence of numbers from a tape's ID, so its wear never moves.
struct WearRandom {
    private var state: UInt64

    init(seed: UUID?) {
        var h: UInt64 = 1_469_598_103_934_665_603
        for b in (seed?.uuidString ?? "spindle").utf8 { h = (h ^ UInt64(b)) &* 1_099_511_628_211 }
        state = h
    }

    mutating func next() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 11) / 9_007_199_254_740_992.0
    }

    mutating func next(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat { lo + (hi - lo) * CGFloat(next()) }
}

extension Color {
    /// Blend toward another colour (0 = self, 1 = other).
    func mix(_ other: Color, _ amount: Double) -> Color {
        let a = UIColor(self), b = UIColor(other)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = CGFloat(amount)
        return Color(.sRGB, red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t,
                     opacity: a1 + (a2 - a1) * t)
    }
}

// MARK: - Glass & light

private struct CassetteGlass: View {
    let shell: ShellStyle
    @Environment(MotionLight.self) var light

    var body: some View {
        let t = light.tilt
        Canvas { ctx, size in
            let s = size.width / G.width
            let c = ctx.mm(s)
            // Window plastic: faint tint + a moving reflection streak.
            let win = CassettePaths.window()
            c.fill(win, with: .color(.white.opacity(0.04)))
            var w = c
            w.clip(to: win)
            let off = CGFloat(t.x) * 30
            w.fill(win, with: .linearGradient(
                Gradient(stops: [
                    .init(color: .white.opacity(0), location: 0.25),
                    .init(color: .white.opacity(0.22), location: 0.38),
                    .init(color: .white.opacity(0.05), location: 0.45),
                    .init(color: .white.opacity(0), location: 0.6),
                ]),
                startPoint: CGPoint(x: 20 + off, y: 18), endPoint: CGPoint(x: 60 + off, y: 40)))
            c.stroke(win, with: .color(.black.opacity(0.4)), lineWidth: 0.25)

            // Broad specular sheen across the whole shell.
            var all = c
            all.clip(to: CassettePaths.body())
            all.blendMode = .screen
            let cx = G.width * (0.3 + 0.35 * CGFloat(t.x))
            let cy = G.height * (0.15 + 0.3 * CGFloat(t.y))
            all.fill(CassettePaths.body(), with: .radialGradient(
                Gradient(colors: [.white.opacity(shell.isLight ? 0.18 : 0.13), .white.opacity(0)]),
                center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: G.width * 0.55))
            // Crisp highlight along the top edge, darker bottom edge.
            all.blendMode = .normal
            all.stroke(Path { p in p.move(to: CGPoint(x: 3, y: 0.5)); p.addLine(to: CGPoint(x: G.width - 3, y: 0.5)) },
                       with: .color(.white.opacity(0.35 + 0.2 * Double(-t.y))), lineWidth: 0.5)
            all.stroke(Path { p in p.move(to: CGPoint(x: 3, y: G.height - 0.4)); p.addLine(to: CGPoint(x: G.width - 3, y: G.height - 0.4)) },
                       with: .color(.black.opacity(0.35)), lineWidth: 0.6)
        }
        .allowsHitTesting(false)
    }
}

/// Colours read from a printed label, worked out once per picture rather than on every
/// frame the cassette is drawn.
private enum LabelPalettes {
    private final class Box { let palette: TapePalette; init(_ p: TapePalette) { palette = p } }
    private static let cache = NSCache<UIImage, Box>()

    static func palette(for image: UIImage) -> TapePalette {
        if let hit = cache.object(forKey: image) { return hit.palette }
        let p = TapePalette(image: image)
        cache.setObject(Box(p), forKey: image)
        return p
    }
}
