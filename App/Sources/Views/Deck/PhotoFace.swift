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
    /// The body's outline, openings filled in: what shows through the door opening is
    /// trimmed to it.
    var silhouette: UIImage? = nil
    private static var silhouetteCache: [String: UIImage] = [:]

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
        let body: UIImage?
        if let cached = silhouetteCache[m.id] {
            body = cached
        } else {
            body = silhouette(of: img)
            if let body { silhouetteCache[m.id] = body }
        }
        return PlateAssets(plate: img, layout: layout, keys: keys, keyLayout: keyLayout,
                           door: door, mechanics: mech, caps: caps, instruments: InstrumentSpec.find(m.id),
                           silhouette: body)
    }

    /// The plate's outline as an opaque shape: everything inside its outer edge, the
    /// window and key openings included (only the transparent outside is left out).
    /// Worked out on a small copy and scaled up.
    static func silhouette(of plate: UIImage) -> UIImage? {
        guard let cg = plate.cgImage else { return nil }
        let k = max(1, max(cg.width, cg.height) / 360)
        let w = max(1, cg.width / k), h = max(1, cg.height / k)
        var alpha = [UInt8](repeating: 0, count: w * h)
        let drawn: Bool = alpha.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)
            else { return false }
            ctx.interpolationQuality = .low
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        // Flood the outside in from the edges: transparent pixels reachable from the border.
        var outside = [Bool](repeating: false, count: w * h)
        var stack: [Int] = []
        func push(_ i: Int) { if !outside[i] && alpha[i] < 128 { outside[i] = true; stack.append(i) } }
        for x in 0..<w { push(x); push((h - 1) * w + x) }
        for y in 0..<h { push(y * w); push(y * w + w - 1) }
        while let i = stack.popLast() {
            let x = i % w, y = i / w
            if x > 0 { push(i - 1) }
            if x < w - 1 { push(i + 1) }
            if y > 0 { push(i - w) }
            if y < h - 1 { push(i + w) }
        }
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        for i in 0..<(w * h) where !outside[i] {
            rgba[i * 4] = 255; rgba[i * 4 + 1] = 255; rgba[i * 4 + 2] = 255; rgba[i * 4 + 3] = 255
        }
        let image: CGImage? = rgba.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
        return image.map { UIImage(cgImage: $0) }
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
    /// Just Listen (opened Duo): the key that starts it, and whether it's on.
    var justListen: (() -> Void)? = nil
    var listening = false
    @Environment(AppSettings.self) var settings
    @Environment(\.tableSurface) private var surface
    @Environment(\.roomAppearance) private var room

    /// The opened Duo, where the tapes' pane beside the player has its controls in the
    /// player's column.
    var crateControls = false

    /// How the machine is laid out in a space, and whether its keys go to the column.
    private struct Parts {
        var plan: FacePlan
        /// The keys have no place on the face (they used to wait in a drawer): they're
        /// round buttons in the control column instead.
        var keysInColumn: Bool
    }

    private func parts(_ size: CGSize, spatial: Bool) -> Parts {
        let m = settings.player
        let inner = CGSize(width: size.width - FaceMetrics.hPad(fullBleed) * 2,
                           height: size.height - FaceMetrics.header - FaceMetrics.vPad(fullBleed))
        let canLieDown = m.family == .portable && !["first87", "playroom80"].contains(m.id)
        let expanded = settings.nowPlayingRibbon == .expanded
        let plan = FacePlan.best(for: assets, portable: canLieDown, in: inner,
                                 keysInDrawer: settings.keysInDrawer, stripInDrawer: settings.nowPlayingInDrawer,
                                 ribbon: FaceMetrics.stripHeight(expanded: expanded))
        let column = !spatial && plan.keysAside && settings.keysInDrawer && assets.keys != nil && assets.keyLayout != nil
        return Parts(plan: plan, keysInColumn: column)
    }

    var body: some View {
        // The machine as a solid, to spin round and look at closely: chosen in Settings.
        let spatial = settings.playerStyle == .threeD
        GeometryReader { outer in
            let columnW = ControlColumn.width(fullBleed)
            let withColumn = parts(CGSize(width: outer.size.width - columnW, height: outer.size.height), spatial: spatial)
            // In Just Listen the column steps aside, unless it holds the machine's keys.
            let showColumn = !listening || withColumn.keysInColumn
            let faceW = outer.size.width - (showColumn ? columnW : 0)
            let p = showColumn ? withColumn : parts(CGSize(width: faceW, height: outer.size.height), spatial: spatial)
            let stripInColumn = p.keysInColumn && settings.nowPlayingInDrawer
            HStack(spacing: 0) {
                face(p, size: CGSize(width: faceW, height: outer.size.height), spatial: spatial, stripInColumn: stripInColumn)
                    .frame(width: faceW, height: outer.size.height)
                if showColumn {
                    ControlColumn(fullBleed: fullBleed,
                                  showTapes: listening ? nil : showTapes,
                                  justListen: listening ? nil : justListen,
                                  showSettings: listening ? nil : showSettings,
                                  crateControls: crateControls && !listening,
                                  transport: p.keysInColumn ? assets.mechanics : nil,
                                  nowPlaying: stripInColumn ? $nowPlayingOut : nil)
                        .frame(width: columnW, height: outer.size.height)
                }
            }
        }
        // On the cover screen the machine takes the whole width, edge to edge.
        .ignoresSafeArea(.container, edges: fullBleed ? .horizontal : [])
        .animation(.easeInOut(duration: 0.35), value: spatial)
    }

    @ViewBuilder
    private func face(_ p: Parts, size: CGSize, spatial: Bool, stripInColumn: Bool) -> some View {
        let m = settings.player
        let inner = CGSize(width: size.width - FaceMetrics.hPad(fullBleed) * 2,
                           height: size.height - FaceMetrics.header - FaceMetrics.vPad(fullBleed))
        // In 2D the side keys and the now playing bar can wait off the face (Settings),
        // leaving the room they took to the machine.
        let keysDrawer = settings.keysInDrawer
        let stripDrawer = settings.nowPlayingInDrawer
        let expanded = settings.nowPlayingRibbon == .expanded
        let ribbonH = FaceMetrics.stripHeight(expanded: expanded)
        let plan = p.plan
        let barWidth = min(max(300, inner.width - 24), 560)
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
                            SourceStrip(style: m.display, plate: true, expanded: stripDrawer && expanded)
                                .frame(width: max(plan.plate.width, 280),
                                       height: stripDrawer ? ribbonH : FaceMetrics.strip)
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
                        // The keys aren't in the column to keep it company: the bar goes
                        // under the machine and its keys, compact or expanded as set.
                        if stripDrawer && !stripInColumn {
                            SourceStrip(style: m.display, plate: true, expanded: expanded)
                                .frame(maxWidth: min(inner.width, max(plan.plate.width, 320)))
                                .frame(height: ribbonH)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, FaceMetrics.hPad(fullBleed))
        .padding(.top, fullBleed ? 8 : 4)
        .padding(.bottom, fullBleed ? 10 : 4)
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .bottom) {
            // The now playing bar, out on request from its button in the column: over the
            // foot of the face, put away by the same button.
            if stripInColumn && nowPlayingOut && !spatial {
                SourceStrip(style: m.display, plate: true, expanded: expanded)
                    .frame(width: barWidth, height: ribbonH)
                    .padding(.bottom, fullBleed ? 14 : 8)
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private func header(_ m: PlayerModel) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                // Printed on the table, not the machine: in the room's sans where it has its
                // own type (model in bold capitals, name and year smaller in regular).
                Text("SPINDLE \(m.code)")
                    .font(room?.windowText(13.5, bold: true) ?? .system(size: 12, weight: .black))
                    .tracking(room == nil ? 3 : 1.2)
                    .foregroundStyle(.tableInk(0.75))
                Text(room == nil ? m.name.uppercased() + " · \(String(m.year))" : "\(m.name) · \(String(m.year))")
                    .font(room?.windowText(11.5) ?? .system(size: 9, weight: .semibold))
                    .tracking(room == nil ? 1.5 : 0.5)
                    .foregroundStyle(.tableInk(room == nil ? 0.4 : 0.62))
            }
            .accessibilityElement(children: .combine)
            OfflineIndicator()
            Spacer()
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
    /// The now playing bar: compact, or expanded with the album art, the song, its
    /// waveform to drag through and its times.
    /// The now playing bar's height: compact, or expanded at the full 150 points its
    /// art, song, waveform and times need (a shorter bar pushed the times out of it).
    static func stripHeight(expanded: Bool) -> CGFloat { expanded ? 150 : strip }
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

    /// `ribbon` is the height of the now playing bar at the size chosen in Settings. It
    /// waits in the right-hand drawer only beside keys that are in that drawer; anywhere
    /// else it sits under the machine (below its keys), so the drawer never holds a lone
    /// Now Playing button floating at the edge.
    static func best(for assets: PlateAssets, portable: Bool, in space: CGSize,
                     keysInDrawer: Bool = true, stripInDrawer: Bool = true,
                     ribbon: CGFloat = FaceMetrics.strip) -> FacePlan {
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
                let stripCost: CGFloat = !stripInDrawer ? FaceMetrics.strip + FaceMetrics.gap
                    : (aside && keysInDrawer ? 0 : ribbon + FaceMetrics.gap)
                let h = space.height - stripCost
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
                            keysInDrawer: Bool = true, stripInDrawer: Bool = true,
                            ribbon: CGFloat = FaceMetrics.strip) -> CGFloat {
        let keysOnPlate = assets.layout.keys != nil
        let a = assets.layout.aspect
        let chrome = FaceMetrics.header + FaceMetrics.vPad(false) + (stripInDrawer ? 0 : FaceMetrics.strip + FaceMetrics.gap)
        // The bar in its drawer when the keys are in the drawer, else under the machine.
        let inline = ribbon + FaceMetrics.gap
        if wide {
            // `across` is the height: the plate takes the height. A tall machine's keys go
            // in the drawer (in 3D, in a column beside it).
            let drawer = !keysOnPlate && a < 1.2
            let below = !keysOnPlate && !drawer
            let ribbonH = stripInDrawer && !(drawer && keysInDrawer) ? inline : 0
            let plateH = across - chrome - ribbonH - (below ? FaceMetrics.keyRow + FaceMetrics.gap : 0)
            let column = drawer && !keysInDrawer ? FaceMetrics.column + FaceMetrics.gap + 4 : 0
            return plateH * a + FaceMetrics.hPad(false) * 2 + column + 24
        } else {
            // `across` is the width: the plate takes the width, keys go below.
            let plateH = (across - FaceMetrics.hPad(false) * 2 - 24) / a
            return plateH + chrome + (stripInDrawer ? inline : 0) + (keysOnPlate ? 0 : FaceMetrics.keyRow + FaceMetrics.gap) + 24
        }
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
        // The tape always stays seated in its well; only the door moves in front of it
        // (MB: on every player the cassette is one solid object, never carried off in the
        // door's window or cropped by it).
        let logic = KeyLogic(deck: deck, mechanics: mech)
        GeometryReader { geo in
            let s = geo.size
            // Grow the openings a little so the plate's bezel always overlaps their edges.
            let win = frac(assets.layout.window, in: s).insetBy(dx: -3, dy: -3)
            let door = frac(assets.door, in: s)
            let well = Self.well(window: win, door: door)
            ZStack(alignment: .topLeading) {
                // The recessed bay the door closes over, seen when it opens, and the whole
                // cassette seated in it: the same tape, at the same size, before, while and
                // after the door moves. The window only ever shows part of it. Both are
                // trimmed to the body's own outline, so no square corner of the bay shows
                // past a rounded body (MB: the strip at the P-180's corners).
                ZStack(alignment: .topLeading) {
                    Self.backing(mech)
                        .frame(width: door.width, height: door.height)
                        .clipped()
                        .offset(x: door.minX, y: door.minY)
                    CassetteBay(onEmptyTap: onEmptyTap, bare: true)
                        .frame(width: well.width, height: well.height)
                        .offset(x: well.minX, y: well.minY)
                }
                .frame(width: s.width, height: s.height, alignment: .topLeading)
                .mask {
                    if let body = assets.silhouette {
                        Image(uiImage: body).resizable().frame(width: s.width, height: s.height)
                    } else {
                        Rectangle()
                    }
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
                // The door: its piece of the plate, turning on its hinge when the deck
                // ejects, in front of the tape (which stays where it is).
                ZStack(alignment: .topLeading) {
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
                .allowsHitTesting(false)
                .offset(x: door.minX, y: door.minY)
                // Keys that are part of the plate's own artwork: printed on the face, or
                // the bumps along an edge.
                if let spots = mech.spots {
                    let rects = spots.map { frac($0, in: s) }
                    ForEach(Array(zip(mech.fitted, rects).enumerated()), id: \.offset) { i, pair in
                        let f: KeyFunction = pair.0
                        let r = pair.1
                        Group {
                            if mech.spotSide == .front, let cap = assets.cap(f) {
                                PhotoKey(cap: cap, label: logic.label(f), latched: logic.latched(f),
                                         down: { logic.down(f) }, up: { logic.up(f) })
                            } else {
                                PlatePress(plate: assets.plate, plateSize: s, rect: r,
                                           push: mech.spotSide == .top ? .down : .left,
                                           slop: PlatePress.slop(for: i, in: rects),
                                           label: logic.label(f), latched: logic.latched(f),
                                           down: { logic.down(f) }, up: { logic.up(f) })
                            }
                        }
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                    }
                }
                if let e = mech.eject {
                    let r = frac(e, in: s)
                    PlatePress(plate: assets.plate, plateSize: s, rect: r, push: .inward,
                               slop: PlatePress.slop(for: 0, in: [r]),
                               label: KeyFunction.eject.label, latched: false,
                               down: { logic.down(.eject) }, up: {})
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                }
            }
            .frame(width: s.width, height: s.height, alignment: .topLeading)
        }
    }

    /// The cassette's place in the bay: the whole tape, centred on the window and turned
    /// the way the window shows it, at the size the window has always shown (so the shut
    /// deck looks as it did), made smaller only if the bay itself is smaller.
    static func well(window win: CGRect, door: CGRect) -> CGRect {
        let ratio = CassetteGeometry.width / CassetteGeometry.height
        let upright = win.height > win.width
        let winLong = upright ? win.height : win.width
        let winShort = upright ? win.width : win.height
        let seen = max(winLong, winShort * ratio) * 1.02
        let bayLong = upright ? door.height : door.width
        let bayShort = upright ? door.width : door.height
        let long = max(20, min(seen, bayLong * 0.98, bayShort * 0.98 * ratio, max(winLong, winShort * ratio) * 1.02))
        let w = upright ? long / ratio : long
        let h = upright ? long : long / ratio
        var x = win.midX - w / 2, y = win.midY - h / 2
        // Seated inside the bay, never hanging over its edge.
        if door.width >= w { x = min(max(x, door.minX), door.maxX - w) }
        if door.height >= h { y = min(max(y, door.minY), door.maxY - h) }
        return CGRect(x: x, y: y, width: w, height: h)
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
struct KeyLogic {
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
        // Pressed, the cap sinks into its well: smaller, darker, its shadow gone flat,
        // and it springs back up on release unless the mechanism latches it.
        Image(uiImage: cap)
            .resizable()
            .scaledToFit()
            .brightness(isDown ? -0.13 : 0)
            .scaleEffect(isDown ? 0.95 : 1)
            .offset(y: isDown ? 4 : 0)
            .shadow(color: .black.opacity(isDown ? 0.18 : 0.55), radius: isDown ? 0.5 : 3, y: isDown ? 0.5 : 3)
            .background {
                // The well the key goes down into, seen round its edges when it's in.
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.black.opacity(isDown ? 0.45 : 0))
                    .blur(radius: 1.5)
                    .padding(2)
                    .offset(y: 2)
            }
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

/// A key that is part of the plate's own picture (the bumps along a Hotline's edge, an
/// eject button on a deck's face). The picture can't move, so the key's own pixels are
/// lifted off it: pressed, they slide into the case, and the end left behind falls
/// into shadow, shaded only where the key is (never a grey box over the plate).
private struct PlatePress: View {
    enum Push { case left, down, inward }

    let plate: UIImage
    let plateSize: CGSize
    let rect: CGRect
    let push: Push
    /// How far past its own edges a touch still counts. Never as far as half the gap to
    /// the next key: overlapping hit areas sent a press meant for PLAY to FF.
    let slop: CGFloat
    let label: String
    let latched: Bool
    let down: () -> Void
    let up: () -> Void
    @State private var pressed = false

    /// The hit allowance for key `i`: up to 8 points, less than half the gap to its
    /// nearest neighbour.
    static func slop(for i: Int, in rects: [CGRect]) -> CGFloat {
        guard rects.indices.contains(i) else { return 0 }
        let r = rects[i]
        var nearest = CGFloat.infinity
        for (j, o) in rects.enumerated() where j != i {
            let dx = max(0, max(o.minX - r.maxX, r.minX - o.maxX))
            let dy = max(0, max(o.minY - r.maxY, r.minY - o.maxY))
            nearest = min(nearest, max(dx, dy))
        }
        return max(0, min(8, nearest / 2 - 1))
    }

    /// The key's own pixels: the plate, cropped to this key.
    private var crop: some View {
        Image(uiImage: plate)
            .resizable()
            .frame(width: plateSize.width, height: plateSize.height)
            .offset(x: -rect.minX, y: -rect.minY)
            .frame(width: rect.width, height: rect.height, alignment: .topLeading)
            .clipped()
    }

    var body: some View {
        let isDown = pressed || latched
        let travel: CGFloat = push == .left ? rect.width * 0.38 : (push == .down ? rect.height * 0.38 : 0)
        ZStack {
            // Where the key's end was: in shadow once it has gone in.
            Color.black.opacity(isDown ? 0.62 : 0)
                .mask(crop)
            // The key itself, pushed in.
            crop
                .brightness(isDown ? -0.05 : 0)
                .scaleEffect(push == .inward && isDown ? 0.94 : 1)
                .offset(x: push == .left && isDown ? -travel : 0, y: push == .down && isDown ? travel : 0)
                .opacity(isDown ? 1 : 0)
        }
        .frame(width: rect.width, height: rect.height)
        .clipped()
        .allowsHitTesting(false)
        .overlay {
            // The touch surface itself is a UIKit view, so its own frame is the hit area.
            Color.clear
                .frame(width: rect.width + slop * 2, height: rect.height + slop * 2)
                .onPress(down: { if !pressed { pressed = true; down() } },
                         up: { pressed = false; up() })
        }
        .animation(.spring(response: 0.12, dampingFraction: 0.62), value: isDown)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { down(); up() }
    }
}


