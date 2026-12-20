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
    /// The cassette door (fractions of the plate, like the layout): the panel that
    /// opens on the real machine, or failing that the window and a margin round it.
    let door: [Double]
    /// How the door moves and where the keys are, shared with the solid machine.
    let mechanics: PlayerMechanics
    /// Each key's own cap cut out of the photographed strip, by `KeyFunction`.
    let caps: [UIImage]

    /// Which way the door hangs: the machine's own hinge, or the old rule (a tall door
    /// swings like a book from its right edge, a wide one tips forward from its bottom).
    var hinge: PlayerMechanics.Edge {
        if let h = mechanics.hinge { return h }
        let d = door
        guard d.count == 4, layout.size.count == 2 else { return .bottom }
        return d[3] * layout.size[1] > d[2] * layout.size[0] ? .right : .bottom
    }

    func cap(_ f: KeyFunction) -> UIImage? { caps.indices.contains(f.rawValue) ? caps[f.rawValue] : nil }

    /// Its tape counter and level meters, where the photograph has them.
    var instruments: InstrumentSpec? = nil

    private static var capCache: [String: [UIImage]] = [:]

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
        let mech = m.mechanics
        var caps: [UIImage] = []
        if let keys, let keyLayout {
            if let cached = capCache[m.id] {
                caps = cached
            } else {
                caps = KeyCaps.cut(keys, layout: keyLayout)
                capCache[m.id] = caps
            }
        }
        let door = mech.door.flatMap { $0.count == 4 ? $0 : nil } ?? doorRect(layout, plate: img)
        return PlateAssets(plate: img, layout: layout, keys: keys, keyLayout: keyLayout,
                           door: door, mechanics: mech, caps: caps, instruments: InstrumentSpec.find(m.id))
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

/// The photographed key strip cut into one cap per key function.
enum KeyCaps {
    /// Caps by `KeyFunction` raw value: the strip's five, and an EJECT made from the
    /// stop cap with its mark swapped for an eject mark.
    static func cut(_ strip: UIImage, layout: KeyStripLayout) -> [UIImage] {
        guard let cg = strip.cgImage, layout.keys.count >= 5 else { return [] }
        var caps: [UIImage] = []
        for r in layout.keys.prefix(5) {
            guard r.count == 4 else { return [] }
            let px = CGRect(x: r[0] * Double(cg.width), y: r[1] * Double(cg.height),
                            width: r[2] * Double(cg.width), height: r[3] * Double(cg.height)).integral
            guard let crop = cg.cropping(to: px) else { return [] }
            caps.append(UIImage(cgImage: crop))
        }
        caps.append(ejectCap(from: caps[0]))
        return caps
    }

    /// The stop cap with its square covered in the cap's own colour and an eject mark
    /// drawn in the square's colour.
    private static func ejectCap(from stop: UIImage) -> UIImage {
        guard let cg = stop.cgImage else { return stop }
        let body = colour(cg, at: CGPoint(x: 0.2, y: 0.5))
        let mark = colour(cg, at: CGPoint(x: 0.5, y: 0.5))
        let size = CGSize(width: cg.width, height: cg.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIImage(cgImage: cg).draw(in: CGRect(origin: .zero, size: size))
            let side = min(size.width, size.height)
            let cover = CGRect(x: size.width / 2 - side * 0.24, y: size.height / 2 - side * 0.24, width: side * 0.48, height: side * 0.48)
            body.setFill()
            ctx.cgContext.fill(cover)
            let w = side * 0.3, h = side * 0.16
            let top = CGPoint(x: size.width / 2, y: size.height / 2 - h * 0.85)
            let tri = UIBezierPath()
            tri.move(to: top)
            tri.addLine(to: CGPoint(x: top.x + w / 2, y: top.y + h))
            tri.addLine(to: CGPoint(x: top.x - w / 2, y: top.y + h))
            tri.close()
            mark.setFill()
            tri.fill()
            UIBezierPath(rect: CGRect(x: top.x - w / 2, y: top.y + h * 1.3, width: w, height: h * 0.32)).fill()
        }
    }

    /// The colour at a point given as fractions of the picture.
    private static func colour(_ cg: CGImage, at p: CGPoint) -> UIColor {
        let x = min(cg.width - 1, max(0, Int(p.x * CGFloat(cg.width))))
        let y = min(cg.height - 1, max(0, Int(p.y * CGFloat(cg.height))))
        guard let one = cg.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else { return .gray }
        var px = [UInt8](repeating: 0, count: 4)
        px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.draw(one, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let a = max(CGFloat(px[3]) / 255, 0.01)
        return UIColor(red: CGFloat(px[0]) / 255 / a, green: CGFloat(px[1]) / 255 / a, blue: CGFloat(px[2]) / 255 / a, alpha: 1)
    }
}

/// The whole face when the chosen player has a photographed plate.
struct PhotoFace: View {
    /// The now playing bar, slid out of the side drawer.
    @State private var nowPlayingOut = false
    let assets: PlateAssets
    let fullBleed: Bool
    let showTapes: (() -> Void)?
    let showSettings: () -> Void
    @Environment(AppSettings.self) var settings
    @Environment(\.tableSurface) private var surface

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
                    } else if plan.keysAside, !keysDrawer, assets.keys != nil, let layout = assets.keyLayout {
                        HStack(alignment: .center, spacing: FaceMetrics.gap + 4) {
                            VStack(spacing: FaceMetrics.gap) {
                                plate(plan)
                                if !stripDrawer {
                                    SourceStrip(style: m.display, plate: true).frame(width: plan.plate.width, height: FaceMetrics.strip)
                                }
                            }
                            PhotoKeyColumn(assets: assets)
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
                                if assets.keys != nil, let layout = assets.keyLayout {
                                    PhotoKeys(assets: assets)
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
                // One drawer at the right edge: the side keys (where the machine has them),
                // and the Now Playing button, which slides the bar out beside them.
                let keysHere = plan.keysAside && keysDrawer && assets.keys != nil && assets.keyLayout != nil
                if !spatial, keysHere || stripDrawer {
                    let expanded = settings.nowPlayingRibbon == .expanded
                    let barWidth = min(max(220, inner.width - FaceMetrics.column - 56), 560)
                    EdgeDrawer(side: .trailing, depth: FaceMetrics.column + 26,
                               label: keysHere ? "Transport keys" : "Now playing",
                               hint: keysHere
                                   ? "Swipe in from the right edge, or double-tap, to show the play, stop and wind keys"
                                   : "Swipe in from the right edge, or double-tap, to show the Now Playing button",
                               topInset: FaceMetrics.header + (fullBleed ? 8 : 4),
                               edgeOutset: fullBleed ? 0 : FaceMetrics.studioInset,
                               accessory: stripDrawer
                                   ? AnyView(SourceStrip(style: m.display, plate: true, expanded: expanded)
                                       .frame(width: barWidth, height: FaceMetrics.stripHeight(expanded: expanded)))
                                   : nil,
                               accessoryOpen: $nowPlayingOut) {
                        VStack(spacing: 10) {
                            if keysHere, let layout = assets.keyLayout {
                                PhotoKeyColumn(assets: assets)
                                    .frame(width: FaceMetrics.column,
                                           height: min(inner.height - (stripDrawer ? 70 : 0), FaceMetrics.columnHeight(layout)))
                            }
                            if stripDrawer {
                                NowPlayingButton(open: $nowPlayingOut)
                            }
                        }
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
                    .foregroundStyle(.tableInk(0.75))
                Text(m.name.uppercased() + " · \(String(m.year))")
                    .font(.system(size: 9, weight: .semibold)).tracking(1.5)
                    .foregroundStyle(.tableInk(0.4))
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
            // Standing on the table: a softer shadow on a light one.
            .shadow(color: .black.opacity(surface.shadow), radius: 18, y: 12)
    }
}

/// Fixed sizes of the parts around a photographed plate.
enum FaceMetrics {
    static let header: CGFloat = 50
    static let gap: CGFloat = 10
    static let strip: CGFloat = 58
    /// The now playing bar slid out of the side drawer: compact, or expanded with room
    /// for the song, its artist and its time.
    static func stripHeight(expanded: Bool) -> CGFloat { expanded ? 136 : strip }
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
    @Environment(\.tableSurface) private var surface
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.tableInk(0.8))
                .frame(width: 38, height: 38)
                .background(Circle().fill(surface.chip))
                .overlay(Circle().strokeBorder(surface.chipEdge))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The plate itself with the tape (and keys) behind its cut-outs. The door is the
/// panel that opens on the real machine, hung from its own hinge; the tape rides in it,
/// or stays on the transport while only the lid lifts away.
struct PhotoPlate: View {
    let assets: PlateAssets
    var onEmptyTap: () -> Void = {}
    @Environment(DeckController.self) private var deck

    var body: some View {
        let mech = assets.mechanics
        let hinge = assets.hinge
        let carried = mech.carry == .door
        let logic = KeyLogic(deck: deck, mechanics: mech)
        GeometryReader { geo in
            let s = geo.size
            // Grow the openings a little so the plate's bezel always overlaps their edges.
            let win = frac(assets.layout.window, in: s).insetBy(dx: -3, dy: -3)
            let door = frac(assets.door, in: s)
            ZStack(alignment: .topLeading) {
                // The recessed bay the door closes over, seen when it opens.
                Self.backing(mech)
                    .frame(width: door.width, height: door.height)
                    .clipped()
                    .offset(x: door.minX, y: door.minY)
                if !carried {
                    // The tape sits on the spindles; the lid lifts off it.
                    Color.black
                        .frame(width: win.width, height: win.height)
                        .offset(x: win.minX, y: win.minY)
                    CassetteBay(onEmptyTap: onEmptyTap, bare: true)
                        .frame(width: win.width, height: win.height)
                        .offset(x: win.minX, y: win.minY)
                }
                if let k = assets.layout.keys {
                    let slot = frac(k, in: s).insetBy(dx: -3, dy: -3)
                    Color.black
                        .frame(width: slot.width, height: slot.height)
                        .offset(x: slot.minX, y: slot.minY)
                    Group {
                        if assets.keys != nil, assets.keyLayout != nil {
                            PhotoKeys(assets: assets)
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
                // Its counter and meters, working.
                if let spec = assets.instruments {
                    PlateInstrumentsView(spec: spec)
                        .frame(width: s.width, height: s.height)
                }
                // The door: its piece of the plate (and, on a holder, the tape behind
                // its window), turning on its hinge when the deck ejects.
                ZStack(alignment: .topLeading) {
                    if carried {
                        Color.black
                            .frame(width: win.width, height: win.height)
                            .offset(x: win.minX - door.minX, y: win.minY - door.minY)
                        CassetteBay(onEmptyTap: onEmptyTap, bare: true)
                            .frame(width: win.width, height: win.height)
                            .offset(x: win.minX - door.minX, y: win.minY - door.minY)
                    }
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
                .rotation3DEffect(.degrees(deck.doorOpen ? Self.swing(mech, hinge) : 0), axis: Self.axis(hinge),
                                  anchor: Self.anchor(hinge), perspective: 0.5)
                .shadow(color: .black.opacity(deck.doorOpen ? 0.55 : 0), radius: 8, y: 6)
                .transaction { t in
                    // A damped holder glides open instead of springing.
                    if mech.damped, t.animation != nil { t.animation = .easeInOut(duration: 0.65) }
                }
                .allowsHitTesting(carried)
                .offset(x: door.minX, y: door.minY)
                // Keys that are part of the plate's own artwork: printed on the face, or
                // the bumps along an edge.
                if let spots = mech.spots {
                    ForEach(Array(zip(mech.fitted, spots).enumerated()), id: \.offset) { _, pair in
                        let f: KeyFunction = pair.0
                        let r = frac(pair.1, in: s)
                        Group {
                            if mech.spotSide == .front, let cap = assets.cap(f) {
                                PhotoKey(cap: cap, label: logic.label(f), latched: logic.latched(f),
                                         down: { logic.down(f) }, up: { logic.up(f) })
                            } else {
                                PlateButton(label: logic.label(f), latched: logic.latched(f),
                                            down: { logic.down(f) }, up: { logic.up(f) })
                            }
                        }
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                    }
                }
                if let e = mech.eject {
                    let r = frac(e, in: s)
                    PlateButton(label: KeyFunction.eject.label, latched: false,
                                down: { logic.down(.eject) }, up: {})
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                }
            }
            .frame(width: s.width, height: s.height, alignment: .topLeading)
        }
    }

    /// How far the door turns on screen: the real opening, eased a little so a lid
    /// that lifts right up still reads as a lid rather than vanishing edge-on.
    static func swing(_ m: PlayerMechanics, _ hinge: PlayerMechanics.Edge) -> Double {
        let base = m.angle.map { min($0 * 0.75, 60) } ?? (hinge == .right || hinge == .left ? 26 : 22)
        return hinge == .left || hinge == .top ? -base : base
    }

    static func axis(_ hinge: PlayerMechanics.Edge) -> (x: CGFloat, y: CGFloat, z: CGFloat) {
        hinge == .left || hinge == .right ? (0, 1, 0) : (1, 0, 0)
    }

    static func anchor(_ hinge: PlayerMechanics.Edge) -> UnitPoint {
        switch hinge {
        case .top: .top
        case .bottom: .bottom
        case .left: .leading
        case .right: .trailing
        }
    }

    /// The moulded or pressed floor of the bay.
    @ViewBuilder static func backing(_ m: PlayerMechanics) -> some View {
        if let img = Skin.image(m.backing) {
            Image(uiImage: img)
                .resizable()
                .overlay(Color.black.opacity(0.2))
        } else {
            LinearGradient(colors: [Color(white: 0.1), Color(white: 0.02)], startPoint: .top, endPoint: .bottom)
        }
    }
}

/// What each key does, and whether the mechanism holds it down.
private struct KeyLogic {
    let deck: DeckController
    let mechanics: PlayerMechanics

    func label(_ f: KeyFunction) -> String {
        f == .stop && !mechanics.stopEjects ? "Stop" : f.label
    }

    func latched(_ f: KeyFunction) -> Bool {
        switch f {
        case .rewind: deck.transport == .rewind || deck.cue == -1
        case .play: deck.transport == .playing
        case .fastForward: deck.transport == .fastForward || deck.cue == 1
        case .pause: deck.isPaused
        case .stop, .eject: false
        }
    }

    func down(_ f: KeyFunction) {
        switch f {
        case .stop: deck.pressStop()
        case .rewind: deck.pressRewind(down: true)
        case .play: deck.pressPlay()
        case .fastForward: deck.pressFastForward(down: true)
        case .pause: deck.togglePause()
        case .eject: deck.pressEject()
        }
    }

    func up(_ f: KeyFunction) {
        if f == .rewind { deck.pressRewind(down: false) }
        if f == .fastForward { deck.pressFastForward(down: false) }
    }
}

/// Photographed transport keys laid out in a row (stretched into a key slot cut in a
/// plate), in the machine's own order. They go down when pressed and stay down when
/// latched.
struct PhotoKeys: View {
    let assets: PlateAssets
    @Environment(DeckController.self) var deck

    var body: some View {
        let logic = KeyLogic(deck: deck, mechanics: assets.mechanics)
        GeometryReader { geo in
            let s = geo.size
            ZStack(alignment: .topLeading) {
                ForEach(Array(places.enumerated()), id: \.offset) { _, place in
                    let r = frac(place.rect, in: s)
                    if let f = place.key, let cap = assets.cap(f) {
                        PhotoKey(cap: cap, label: logic.label(f), latched: logic.latched(f),
                                 down: { logic.down(f) }, up: { logic.up(f) })
                            .frame(width: r.width, height: r.height)
                            .offset(x: r.minX, y: r.minY)
                    }
                }
            }
            .frame(width: s.width, height: s.height, alignment: .topLeading)
        }
    }

    /// Each place along the strip (fractions of it) and the key fitted there: as
    /// photographed, or evenly spaced in the machine's own order.
    private var places: [(key: KeyFunction?, rect: [Double])] {
        guard let layout = assets.keyLayout, layout.keys.count >= 5 else { return [] }
        let mech = assets.mechanics
        if mech.isStandardKeys {
            return (0..<5).map { (KeyFunction(rawValue: $0), layout.keys[$0]) }
        }
        let n = max(1, mech.keys.count)
        let first = layout.keys[0]
        let gap = 0.012
        let w = (1 - gap * Double(n + 1)) / Double(n)
        return mech.keys.enumerated().map { i, k in (k, [gap + Double(i) * (w + gap), first[1], w, first[3]]) }
    }
}

/// The same keys stacked in a column, for machines whose keys are on their edge.
struct PhotoKeyColumn: View {
    let assets: PlateAssets
    @Environment(DeckController.self) var deck

    var body: some View {
        let logic = KeyLogic(deck: deck, mechanics: assets.mechanics)
        GeometryReader { geo in
            let w = geo.size.width
            VStack(spacing: 10) {
                ForEach(assets.mechanics.fitted, id: \.self) { f in
                    if let cap = assets.cap(f) {
                        PhotoKey(cap: cap, label: logic.label(f), latched: logic.latched(f),
                                 down: { logic.down(f) }, up: { logic.up(f) })
                            .frame(width: w, height: w * cap.size.height / max(cap.size.width, 1))
                    }
                }
            }
            .frame(width: w, height: geo.size.height)
        }
    }
}

/// One photographed key cap that goes down when pressed and stays down when latched.
private struct PhotoKey: View {
    let cap: UIImage
    let label: String
    let latched: Bool
    let down: () -> Void
    let up: () -> Void
    @State private var pressed = false

    var body: some View {
        let isDown = pressed || latched
        Image(uiImage: cap)
            .resizable()
            .scaledToFit()
            .brightness(isDown ? -0.09 : 0)
            .scaleEffect(isDown ? 0.975 : 1, anchor: .bottom)
            .offset(y: isDown ? 2 : 0)
            .shadow(color: .black.opacity(isDown ? 0.25 : 0.55), radius: isDown ? 1 : 3, y: isDown ? 1 : 3)
            .contentShape(Rectangle())
            .onPress(down: { if !pressed { pressed = true; down() } },
                     up: { pressed = false; up() })
            .animation(.spring(response: 0.11, dampingFraction: 0.55), value: isDown)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { down(); up() }
    }
}

/// A key that is part of the plate's own picture (a bump on its edge, an eject button
/// on a deck's face): it darkens under the finger, since the picture can't move.
private struct PlateButton: View {
    let label: String
    let latched: Bool
    let down: () -> Void
    let up: () -> Void
    @State private var pressed = false

    var body: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(Color.black.opacity(pressed || latched ? 0.3 : 0.001))
            .contentShape(Rectangle().inset(by: -8))
            .onPress(down: { if !pressed { pressed = true; down() } },
                     up: { pressed = false; up() })
            .animation(.easeOut(duration: 0.1), value: pressed || latched)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { down(); up() }
    }
}


/// The button in the side drawer that slides the now playing bar out beside it.
struct NowPlayingButton: View {
    @Binding var open: Bool
    @Environment(DeckController.self) var deck
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            deck.fx.play(.click, gain: 0.5)
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.86)) { open.toggle() }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: deck.radio.isOn ? "dot.radiowaves.left.and.right" : "music.note")
                    .font(.system(size: 17, weight: .semibold))
                Text(open ? "HIDE" : "NOW")
                    .font(.system(size: 8, weight: .heavy))
                    .tracking(1.2)
            }
            .foregroundStyle(open ? Color(red: 1, green: 0.55, blue: 0.2) : Color.white.opacity(0.9))
            .frame(width: 58, height: 52)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(open ? 0.16 : 0.08)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(open ? "Hide now playing" : "Now playing")
        .accessibilityHint("The song, the tape and radio switch and skip")
    }
}
