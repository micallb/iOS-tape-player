import SwiftUI

// A machine drawn from a photograph of the real thing (Skin/face_<id>.webp plus the
// layout scripts/import_skin.py measured from it). The plate's cassette window and,
// on decks and boomboxes, its key slot are cut out; the live cassette and working keys
// sit behind the holes, so the real bezel overlaps them the way it does on the machine.

struct PlateLayout: Decodable {
    let size: [Double]
    /// x, y, width, height as fractions of the plate.
    let window: [Double]
    let keys: [Double]?
    var aspect: CGFloat { CGFloat(size[0] / max(size[1], 1)) }
}

struct KeyStripLayout: Decodable {
    let size: [Double]
    /// Five keys left to right: STOP/EJECT, REW, PLAY, FF, PAUSE.
    let keys: [[Double]]
    var aspect: CGFloat { CGFloat(size[0] / max(size[1], 1)) }
}

struct PlateAssets {
    let plate: UIImage
    let layout: PlateLayout
    let keys: UIImage?
    let keyLayout: KeyStripLayout?
    /// The cassette door (fractions of the plate, like the layout): the window and a
    /// margin of the plate round it, which swings open on its hinge.
    let door: [Double]

    static func find(_ m: PlayerModel) -> PlateAssets? {
        guard let img = Skin.image("face_\(m.id)"),
              let layout = Skin.decode(PlateLayout.self, "face_\(m.id)"),
              layout.size.count == 2, layout.window.count == 4 else { return nil }
        var keys = Skin.image("keys_\(m.id)")
        var keyLayout = Skin.decode(KeyStripLayout.self, "keys_\(m.id)")
        let usable = keyLayout.map { l in l.size.count == 2 && l.keys.count >= 5 && l.keys.allSatisfy { r in r.count == 4 } } ?? false
        if !usable {
            keys = nil
            keyLayout = nil
        }
        return PlateAssets(plate: img, layout: layout, keys: keys, keyLayout: keyLayout,
                           door: doorRect(layout, plate: img))
    }

    /// As much of the plate round the window as makes a believable door: clear of the
    /// key slot, inside the picture and on the body (never out over its edge).
    private static func doorRect(_ l: PlateLayout, plate: UIImage) -> [Double] {
        let w = l.window
        guard w.count == 4, l.size.count == 2, l.size[0] > 0, l.size[1] > 0 else { return w }
        let m = 0.035 * min(l.size[0], l.size[1])
        let win = CGRect(x: w[0], y: w[1], width: w[2], height: w[3])
        let slot: CGRect? = l.keys.flatMap { k in k.count == 4 ? CGRect(x: k[0], y: k[1], width: k[2], height: k[3]) : nil }
        let cg = plate.cgImage
        for k in [1.0, 0.6, 0.3, 0.12] {
            let r = win.insetBy(dx: -k * m / l.size[0], dy: -k * m / l.size[1])
            guard r.minX >= 0, r.minY >= 0, r.maxX <= 1, r.maxY <= 1 else { continue }
            if let slot, r.intersects(slot) { continue }
            if let cg {
                let e = 0.004
                let probes = [CGPoint(x: r.minX + e, y: r.minY + e), CGPoint(x: r.maxX - e, y: r.minY + e),
                              CGPoint(x: r.minX + e, y: r.maxY - e), CGPoint(x: r.maxX - e, y: r.maxY - e),
                              CGPoint(x: r.midX, y: r.minY + e), CGPoint(x: r.midX, y: r.maxY - e),
                              CGPoint(x: r.minX + e, y: r.midY), CGPoint(x: r.maxX - e, y: r.midY)]
                if probes.contains(where: { alpha(cg, at: $0) < 200 }) { continue }
            }
            return [Double(r.minX), Double(r.minY), Double(r.width), Double(r.height)]
        }
        return w
    }

    /// The plate's opacity at a point given as fractions of it (top-down).
    private static func alpha(_ cg: CGImage, at p: CGPoint) -> UInt8 {
        let x = min(cg.width - 1, max(0, Int(p.x * CGFloat(cg.width))))
        let y = min(cg.height - 1, max(0, Int(p.y * CGFloat(cg.height))))
        guard let one = cg.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else { return 255 }
        var px = [UInt8](repeating: 0, count: 4)
        px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.draw(one, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return px[3]
    }
}

private func frac(_ r: [Double], in size: CGSize) -> CGRect {
    guard r.count == 4 else { return .zero }
    return CGRect(x: r[0] * size.width, y: r[1] * size.height, width: r[2] * size.width, height: r[3] * size.height)
}

/// The whole face when the chosen player has a photographed plate.
struct PhotoFace: View {
    let assets: PlateAssets
    let fullBleed: Bool
    let showTapes: (() -> Void)?
    let showSettings: () -> Void
    @Environment(AppSettings.self) var settings

    var body: some View {
        // The machine as a solid, to spin round and look at closely: chosen in Settings.
        let spatial = settings.playerStyle == .threeD
        let m = settings.player
        GeometryReader { geo in
            let inner = CGSize(width: geo.size.width - FaceMetrics.hPad(fullBleed) * 2,
                               height: geo.size.height - FaceMetrics.header - FaceMetrics.vPad(fullBleed))
            // Handheld players may lie on their side; ones with a carrying handle stand up.
            let canLieDown = m.family == .portable && !["first87", "playroom80"].contains(m.id)
            // In 2D the side keys and the now playing bar can wait in drawers at the edges
            // (Settings), leaving the room they took to the machine.
            let keysDrawer = settings.keysInDrawer
            let stripDrawer = settings.nowPlayingInDrawer
            let plan = FacePlan.best(for: assets, portable: canLieDown, in: inner,
                                     keysInDrawer: keysDrawer, stripInDrawer: stripDrawer)
            VStack(spacing: FaceMetrics.gap) {
                header(m).frame(height: FaceMetrics.header - FaceMetrics.gap)
                Group {
                    if spatial {
                        VStack(spacing: FaceMetrics.gap) {
                            PlayerSpace(model: m, onEmptyWindow: showTapes ?? {})
                            SourceStrip(style: m.display, plate: true).frame(height: FaceMetrics.strip)
                        }
                        .transition(.opacity)
                    } else if plan.keysAside, !keysDrawer, let img = assets.keys, let layout = assets.keyLayout {
                        HStack(alignment: .center, spacing: FaceMetrics.gap + 4) {
                            VStack(spacing: FaceMetrics.gap) {
                                plate(plan)
                                if !stripDrawer {
                                    SourceStrip(style: m.display, plate: true).frame(width: plan.plate.width, height: FaceMetrics.strip)
                                }
                            }
                            PhotoKeyColumn(image: img, layout: layout)
                                .frame(width: FaceMetrics.column, height: min(inner.height, FaceMetrics.columnHeight(layout)))
                        }
                    } else {
                        VStack(spacing: FaceMetrics.gap) {
                            plate(plan)
                            if !stripDrawer {
                                SourceStrip(style: m.display, plate: true)
                                    .frame(maxWidth: plan.keysAside ? plan.plate.width : .infinity)
                                    .frame(height: FaceMetrics.strip)
                            }
                            if plan.keysBelow {
                                if let img = assets.keys, let layout = assets.keyLayout {
                                    PhotoKeys(image: img, layout: layout)
                                        .aspectRatio(layout.aspect, contentMode: .fit)
                                        .frame(height: FaceMetrics.keyRow)
                                } else {
                                    TransportKeys().frame(height: 70)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, FaceMetrics.hPad(fullBleed))
            .padding(.top, fullBleed ? 8 : 4)
            .padding(.bottom, fullBleed ? 10 : 4)
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay {
                if !spatial, stripDrawer {
                    EdgeDrawer(side: .bottom, depth: FaceMetrics.strip + 26,
                               label: "Now playing",
                               hint: "Swipe up from the bottom edge, or double-tap, to show the song, the tape and radio switch and skip",
                               edgeOutset: fullBleed ? 0 : FaceMetrics.studioInset) {
                        SourceStrip(style: m.display, plate: true)
                            .frame(width: min(inner.width - 20, 560), height: FaceMetrics.strip)
                    }
                }
            }
            .overlay {
                if !spatial, plan.keysAside, keysDrawer, let img = assets.keys, let layout = assets.keyLayout {
                    EdgeDrawer(side: .trailing, depth: FaceMetrics.column + 26,
                               label: "Transport keys",
                               hint: "Swipe in from the right edge, or double-tap, to show the play, stop and wind keys",
                               topInset: FaceMetrics.header + (fullBleed ? 8 : 4),
                               edgeOutset: fullBleed ? 0 : FaceMetrics.studioInset) {
                        PhotoKeyColumn(image: img, layout: layout)
                            .frame(width: FaceMetrics.column, height: min(inner.height, FaceMetrics.columnHeight(layout)))
                    }
                }
            }
        }
        // On the cover screen the machine takes the whole width, edge to edge.
        .ignoresSafeArea(.container, edges: fullBleed ? .horizontal : [])
        .animation(.easeInOut(duration: 0.35), value: spatial)
    }

    private func header(_ m: PlayerModel) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("SPINDLE \(m.code)")
                    .font(.system(size: 12, weight: .black)).tracking(3)
                    .foregroundStyle(.white.opacity(0.75))
                Text(m.name.uppercased() + " · \(String(m.year))")
                    .font(.system(size: 9, weight: .semibold)).tracking(1.5)
                    .foregroundStyle(.white.opacity(0.4))
            }
            .accessibilityElement(children: .combine)
            OfflineIndicator()
            Spacer()
            if let showTapes { RoundIcon(symbol: "square.stack.3d.down.right", label: "Tapes", action: showTapes) }
            RoundIcon(symbol: "slider.horizontal.3", label: "Settings", action: showSettings)
        }
        .padding(.horizontal, 4)
        .clearOfOcclusions()
    }

    /// The plate at the planned size, turned on its side when that suits the screen.
    @ViewBuilder private func plate(_ plan: FacePlan) -> some View {
        let upright = plan.rotated ? CGSize(width: plan.plate.height, height: plan.plate.width) : plan.plate
        PhotoPlate(assets: assets, onEmptyTap: showTapes ?? {})
            .frame(width: upright.width, height: upright.height)
            .rotationEffect(.degrees(plan.rotated ? -90 : 0))
            .frame(width: plan.plate.width, height: plan.plate.height)
            .shadow(color: .black.opacity(0.6), radius: 18, y: 12)
    }
}

/// Fixed sizes of the parts around a photographed plate.
enum FaceMetrics {
    static let header: CGFloat = 50
    static let gap: CGFloat = 10
    static let strip: CGFloat = 48
    static let keyRow: CGFloat = 88
    static let column: CGFloat = 70
    /// The margin the opened Duo's layout leaves round the player.
    static let studioInset: CGFloat = 12
    static func hPad(_ fullBleed: Bool) -> CGFloat { fullBleed ? 14 : 8 }
    static func vPad(_ fullBleed: Bool) -> CGFloat { fullBleed ? 18 : 8 }

    /// Height of the five keys stacked at column width.
    static func columnHeight(_ layout: KeyStripLayout) -> CGFloat {
        let widest = layout.keys.prefix(5).map { $0[2] * layout.size[0] }.max() ?? 1
        let k = column / CGFloat(widest)
        let total = layout.keys.prefix(5).map { CGFloat($0[3] * layout.size[1]) * k }.reduce(0, +)
        return total + 4 * 10
    }
}

/// Where the plate and its keys go in a given space: the arrangement that shows the
/// machine biggest wins. Keys go below on tall screens; machines whose keys are on their
/// edge can keep them in a drawer swiped in from the right edge instead, which leaves the
/// whole width to the machine. A handheld player may lie on its side if that makes it
/// much bigger (a boombox or a hi-fi deck always stays upright).
struct FacePlan {
    var plate: CGSize
    var rotated: Bool
    /// The keys are stacked at the side: in the drawer at the right edge, hidden until
    /// swiped in, or (with the drawer off) in a column beside the machine.
    var keysAside: Bool
    var keysBelow: Bool

    static func best(for assets: PlateAssets, portable: Bool, in space: CGSize,
                     keysInDrawer: Bool = true, stripInDrawer: Bool = true) -> FacePlan {
        let keysOnPlate = assets.layout.keys != nil
        // Stacked at the side, the keys need the height of their column.
        let canAside = !keysOnPlate && assets.keyLayout != nil
            && space.height >= min(FaceMetrics.columnHeight(assets.keyLayout!), 300)
        var best: (score: CGFloat, plan: FacePlan)?
        for rotated in portable ? [false, true] : [false] {
            for aside in canAside ? [false, true] : [false] {
                let aspect = rotated ? 1 / assets.layout.aspect : assets.layout.aspect
                let below = !keysOnPlate && !aside
                // In the drawer the keys take no width; in a column they take its width.
                let w = space.width - (aside && !keysInDrawer ? FaceMetrics.column + FaceMetrics.gap + 4 : 0)
                let h = space.height - (stripInDrawer ? 0 : FaceMetrics.strip + FaceMetrics.gap)
                    - (below ? (assets.keyLayout != nil ? FaceMetrics.keyRow : 70) + FaceMetrics.gap : 0)
                guard w > 40, h > 40 else { continue }
                let pw = min(w, h * aspect)
                let size = CGSize(width: pw, height: pw / aspect)
                // Upright reads most naturally, so lying down must earn it. Keys at the side
                // have to win a little room to be worth it: when keys below cost the
                // machine nothing, they stay below, in view.
                let score = size.width * size.height * (rotated ? 0.7 : 1) * (aside ? 0.98 : 1)
                if best == nil || score > best!.score {
                    best = (score, FacePlan(plate: size, rotated: rotated, keysAside: aside, keysBelow: below))
                }
            }
        }
        return best?.plan ?? FacePlan(plate: CGSize(width: max(40, space.width), height: max(40, space.width) / assets.layout.aspect),
                                      rotated: false, keysAside: false, keysBelow: !keysOnPlate)
    }

    /// How much of a screen a studio layout should give the player so the plate fills it
    /// (used to split the opened Duo between the tapes and the machine). A tall machine's
    /// keys in their drawer take no width, and the now playing bar in its drawer no
    /// height; otherwise (and always in 3D) they get their room.
    static func idealExtent(for assets: PlateAssets, wide: Bool, across: CGFloat,
                            keysInDrawer: Bool = true, stripInDrawer: Bool = true) -> CGFloat {
        let keysOnPlate = assets.layout.keys != nil
        let a = assets.layout.aspect
        let chrome = FaceMetrics.header + FaceMetrics.vPad(false) + (stripInDrawer ? 0 : FaceMetrics.strip + FaceMetrics.gap)
        if wide {
            // `across` is the height: the plate takes the height. A tall machine's keys go
            // in the drawer (in 3D, in a column beside it).
            let drawer = !keysOnPlate && a < 1.2
            let below = !keysOnPlate && !drawer
            let plateH = across - chrome - (below ? FaceMetrics.keyRow + FaceMetrics.gap : 0)
            let column = drawer && !keysInDrawer ? FaceMetrics.column + FaceMetrics.gap + 4 : 0
            return plateH * a + FaceMetrics.hPad(false) * 2 + column + 24
        } else {
            // `across` is the width: the plate takes the width, keys go below.
            let plateH = (across - FaceMetrics.hPad(false) * 2 - 24) / a
            return plateH + chrome + (keysOnPlate ? 0 : FaceMetrics.keyRow + FaceMetrics.gap) + 24
        }
    }
}

private struct RoundIcon: View {
    let symbol: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 38, height: 38)
                .background(Circle().fill(.black.opacity(0.35)))
                .overlay(Circle().strokeBorder(.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The plate itself with the tape (and keys) behind its cut-outs.
struct PhotoPlate: View {
    let assets: PlateAssets
    var onEmptyTap: () -> Void = {}
    @Environment(DeckController.self) private var deck

    var body: some View {
        GeometryReader { geo in
            let s = geo.size
            // Grow the openings a little so the plate's bezel always overlaps their edges.
            let win = frac(assets.layout.window, in: s).insetBy(dx: -3, dy: -3)
            let door = frac(assets.door, in: s)
            let upright = door.height > door.width
            let hinge: (x: CGFloat, y: CGFloat, z: CGFloat) = upright ? (0, 1, 0) : (1, 0, 0)
            ZStack(alignment: .topLeading) {
                // The compartment the door closes over, seen when it swings open.
                LinearGradient(colors: [Color(white: 0.1), Color(white: 0.02)], startPoint: .top, endPoint: .bottom)
                    .frame(width: door.width, height: door.height)
                    .offset(x: door.minX, y: door.minY)
                if let k = assets.layout.keys {
                    let slot = frac(k, in: s).insetBy(dx: -3, dy: -3)
                    Color.black
                        .frame(width: slot.width, height: slot.height)
                        .offset(x: slot.minX, y: slot.minY)
                    Group {
                        if let img = assets.keys, let layout = assets.keyLayout {
                            PhotoKeys(image: img, layout: layout)
                        } else {
                            TransportKeys().padding(4)
                        }
                    }
                    .frame(width: slot.width, height: slot.height)
                    .offset(x: slot.minX, y: slot.minY)
                }
                // The plate, with the door cut out of it.
                Image(uiImage: assets.plate)
                    .resizable()
                    .frame(width: s.width, height: s.height)
                    .mask {
                        Path { p in
                            p.addRect(CGRect(origin: .zero, size: s))
                            p.addRect(door)
                        }
                        .fill(style: FillStyle(eoFill: true))
                    }
                    .allowsHitTesting(false)
                // The door: its piece of the plate, holding the tape behind its window,
                // tipping out on its hinge when the deck ejects.
                ZStack(alignment: .topLeading) {
                    Color.black
                        .frame(width: win.width, height: win.height)
                        .offset(x: win.minX - door.minX, y: win.minY - door.minY)
                    CassetteBay(onEmptyTap: onEmptyTap, bare: true)
                        .frame(width: win.width, height: win.height)
                        .offset(x: win.minX - door.minX, y: win.minY - door.minY)
                    Image(uiImage: assets.plate)
                        .resizable()
                        .frame(width: s.width, height: s.height)
                        .offset(x: -door.minX, y: -door.minY)
                        .allowsHitTesting(false)
                    // The seam round the door: shut, it's flush and you don't see it.
                    Rectangle()
                        .strokeBorder(.black.opacity(deck.doorOpen ? 0.3 : 0), lineWidth: 1)
                        .mask {
                            Image(uiImage: assets.plate)
                                .resizable()
                                .frame(width: s.width, height: s.height)
                                .offset(x: -door.minX, y: -door.minY)
                                .frame(width: door.width, height: door.height, alignment: .topLeading)
                        }
                        .allowsHitTesting(false)
                }
                .frame(width: door.width, height: door.height, alignment: .topLeading)
                .clipped()
                .rotation3DEffect(.degrees(deck.doorOpen ? (upright ? 26 : 22) : 0), axis: hinge,
                                  anchor: upright ? .trailing : .bottom, perspective: 0.5)
                .shadow(color: .black.opacity(deck.doorOpen ? 0.55 : 0), radius: 8, y: 6)
                .offset(x: door.minX, y: door.minY)
            }
            .frame(width: s.width, height: s.height, alignment: .topLeading)
        }
    }
}

/// What each of the five photographed keys does, and whether the mechanism holds it down.
private struct KeyLogic {
    let deck: DeckController

    func label(_ i: Int) -> String {
        ["Stop / eject", "Rewind", "Play", "Fast forward", "Pause"][i]
    }

    func latched(_ i: Int) -> Bool {
        switch i {
        case 1: deck.transport == .rewind || deck.cue == -1
        case 2: deck.transport == .playing
        case 3: deck.transport == .fastForward || deck.cue == 1
        case 4: deck.isPaused
        default: false
        }
    }

    func down(_ i: Int) {
        switch i {
        case 0: deck.pressStop()
        case 1: deck.pressRewind(down: true)
        case 2: deck.pressPlay()
        case 3: deck.pressFastForward(down: true)
        default: deck.togglePause()
        }
    }

    func up(_ i: Int) {
        if i == 1 { deck.pressRewind(down: false) }
        if i == 3 { deck.pressFastForward(down: false) }
    }
}

/// Photographed transport keys laid out as photographed (in a row, or stretched into a
/// key slot cut in a plate). They go down when pressed and stay down when latched.
struct PhotoKeys: View {
    let image: UIImage
    let layout: KeyStripLayout
    @Environment(DeckController.self) var deck

    var body: some View {
        let logic = KeyLogic(deck: deck)
        GeometryReader { geo in
            let s = geo.size
            let kx = s.width / CGFloat(layout.size[0]), ky = s.height / CGFloat(layout.size[1])
            ZStack(alignment: .topLeading) {
                ForEach(0..<5, id: \.self) { i in
                    let r = frac(layout.keys[i], in: s)
                    PhotoKey(image: image, norm: layout.keys[i], strip: layout.size, kx: kx, ky: ky,
                             label: logic.label(i), latched: logic.latched(i),
                             down: { logic.down(i) }, up: { logic.up(i) })
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                }
            }
            .frame(width: s.width, height: s.height, alignment: .topLeading)
        }
    }
}

/// The same keys stacked in a column, for machines whose keys are on their edge.
struct PhotoKeyColumn: View {
    let image: UIImage
    let layout: KeyStripLayout
    @Environment(DeckController.self) var deck

    var body: some View {
        let logic = KeyLogic(deck: deck)
        GeometryReader { geo in
            let w = geo.size.width
            // Scale so the widest key fills the column.
            let widest = layout.keys.prefix(5).map { $0[2] * layout.size[0] }.max() ?? 1
            let k = w / CGFloat(widest)
            VStack(spacing: 10) {
                ForEach(0..<5, id: \.self) { i in
                    let r = layout.keys[i]
                    PhotoKey(image: image, norm: r, strip: layout.size, kx: k, ky: k,
                             label: logic.label(i), latched: logic.latched(i),
                             down: { logic.down(i) }, up: { logic.up(i) })
                        .frame(width: CGFloat(r[2] * layout.size[0]) * k, height: CGFloat(r[3] * layout.size[1]) * k)
                }
            }
            .frame(width: w, height: geo.size.height)
        }
    }
}

private struct PhotoKey: View {
    let image: UIImage
    /// The key's rectangle as fractions of the strip, and the strip's size in pixels.
    let norm: [Double]
    let strip: [Double]
    /// Points per strip pixel, horizontally and vertically.
    let kx: CGFloat
    let ky: CGFloat
    let label: String
    let latched: Bool
    let down: () -> Void
    let up: () -> Void
    @State private var pressed = false

    var body: some View {
        let isDown = pressed || latched
        let sw = CGFloat(strip[0]) * kx, sh = CGFloat(strip[1]) * ky
        let x = CGFloat(norm[0]) * sw, y = CGFloat(norm[1]) * sh
        let w = CGFloat(norm[2]) * sw, h = CGFloat(norm[3]) * sh
        Image(uiImage: image)
            .resizable()
            .frame(width: sw, height: sh)
            .offset(x: -x, y: -y)
            .frame(width: w, height: h, alignment: .topLeading)
            .clipped()
            .brightness(isDown ? -0.09 : 0)
            .scaleEffect(isDown ? 0.975 : 1, anchor: .bottom)
            .offset(y: isDown ? h * 0.06 : 0)
            .shadow(color: .black.opacity(isDown ? 0.25 : 0.55), radius: isDown ? 1 : 3, y: isDown ? 1 : 3)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !pressed { pressed = true; down() } }
                    .onEnded { _ in pressed = false; up() }
            )
            .animation(.spring(response: 0.11, dampingFraction: 0.55), value: isDown)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { down(); up() }
    }
}
