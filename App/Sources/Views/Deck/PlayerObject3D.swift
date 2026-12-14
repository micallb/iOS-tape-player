import SwiftUI
import SceneKit

// The chosen player as a thing on the table, to turn round and look at closely. Its
// body is the photographed plate's own outline extruded to the machine's depth (handle
// openings and all), the photograph is its face, the loaded tape sits behind the real
// window under a pane of clear plastic, and the back carries a battery door and a rating
// label. Tap the window to take the tape out, or to choose one to put in.

/// Builds the model of one player.
@MainActor
final class PlayerRig {
    let scene: SCNScene
    let camera: SCNNode
    let root: SCNNode
    /// Where the tape goes, in the root's space (x right, y up, centred on the face).
    let window: CGRect
    let frontZ: Float
    let home: Pose
    private let upright: Bool
    private let library: TapeLibrary
    private(set) var tapeNode: SCNNode?
    private var tapeRest: SCNVector3?
    /// The five transport keys, as fractions of the keys picture: stop, rew, play, ff, pause.
    private(set) var keyRects: [CGRect] = []

    /// The longest side of every machine, so each fills the view the same.
    static let size: CGFloat = 160

    init(model m: PlayerModel, tape: Tape?, side: Side, library: TapeLibrary) {
        self.library = library
        let assets = PlateAssets.find(m)
        let aspect: CGFloat = assets.map { $0.layout.aspect } ?? 1.6
        let W = aspect >= 1 ? Self.size : Self.size * aspect
        let H = aspect >= 1 ? Self.size / aspect : Self.size
        // How deep the real things are, for their face.
        let D: CGFloat
        switch m.family {
        case .portable: D = min(W, H) * 0.3
        case .boombox: D = H * 0.42
        case .homeDeck: D = W * 0.62
        }
        let fz = Float(D / 2)
        frontZ = fz
        let root = SCNNode()
        self.root = root
        let scene = Objects3D.baseScene(floorY: -Float(H / 2) - 0.2)
        scene.rootNode.addChildNode(root)
        self.scene = scene

        // Fraction-of-plate rectangle (top-down) to the root's space.
        func place(_ r: [Double], grow: CGFloat = 0) -> CGRect {
            guard r.count == 4 else { return .zero }
            let x = CGFloat(r[0]) * W - W / 2, w = CGFloat(r[2]) * W
            let top = H / 2 - CGFloat(r[1]) * H, h = CGFloat(r[3]) * H
            return CGRect(x: x, y: top - h, width: w, height: h).insetBy(dx: -grow, dy: -grow)
        }

        if let assets, let outline = PlateOutline(assets: assets) {
            let unit = W / CGFloat(outline.width)
            let shape = SCNShape(path: outline.path, extrusionDepth: D / unit)
            shape.chamferRadius = 1.4
            shape.chamferMode = .both
            let body = Self.bodyMaterial(m.material, colour: outline.edgeColour)
            let front = Objects3D.plastic(outline.edgeColour, roughness: 0.6)
            // SCNShape: front, back, sides, front chamfer, back chamfer.
            shape.materials = [front, body, body, body, body]
            let bodyNode = SCNNode(geometry: shape)
            bodyNode.scale = SCNVector3(Float(unit), Float(unit), Float(unit))
            bodyNode.name = "body"
            root.addChildNode(bodyNode)

            let win = place(assets.layout.window, grow: W * 0.004)
            window = win
            upright = win.height > win.width
            // The transport behind the window.
            root.addChildNode(Self.plane(Self.bayImage(win.size), rect: win, z: fz + 0.05, order: 1, name: "bay"))
            // The keys in their slot, when the plate has one.
            if let k = assets.layout.keys {
                let slot = place(k, grow: W * 0.004)
                root.addChildNode(Self.plane(assets.keys.map { $0 as Any } ?? UIColor(white: 0.08, alpha: 1), rect: slot, z: fz + 0.1, order: 2, name: "keys"))
            } else if let keys = assets.keys, let kl = assets.keyLayout {
                // Keys of their own: along the top, piano-style, the way portables and
                // boomboxes carry them.
                let ka = kl.aspect
                let kw = min(W * 0.8, D * 0.85 * ka)
                let top = (CGFloat(outline.height) / 2 - CGFloat(outline.topRow)) * unit
                let strip = Self.plane(keys, rect: CGRect(x: -kw / 2, y: -kw / ka / 2, width: kw, height: kw / ka),
                                       z: 0, order: 2, name: "keys")
                strip.eulerAngles.x = -.pi / 2
                strip.position = SCNVector3(0, Float(top) + 0.15, 0)
                root.addChildNode(strip)
            }
            // The clear pane in the window.
            let pane = SCNPlane(width: win.width, height: win.height)
            pane.materials = [Objects3D.clearPlastic(0.1, roughness: 0.06)]
            let paneNode = SCNNode(geometry: pane)
            paneNode.position = SCNVector3(Float(win.midX), Float(win.midY), fz + 0.15)
            paneNode.renderingOrder = 3
            paneNode.castsShadow = false
            paneNode.name = "glass"
            root.addChildNode(paneNode)
            // The photograph: the face itself.
            let faceMat = SCNMaterial()
            faceMat.lightingModel = .physicallyBased
            faceMat.diffuse.contents = assets.plate
            faceMat.roughness.contents = [.chrome, .gloss].contains(m.material) ? 0.3 : 0.52
            faceMat.metalness.contents = [.brushed, .chrome, .anodized].contains(m.material) ? 0.25 : 0.0
            faceMat.blendMode = .alpha
            Objects3D.smooth(faceMat)
            let face = SCNPlane(width: W, height: H)
            face.materials = [faceMat]
            let faceNode = SCNNode(geometry: face)
            faceNode.position = SCNVector3(0, 0, fz + 0.2)
            faceNode.renderingOrder = 4
            faceNode.castsShadow = false
            faceNode.name = "face"
            root.addChildNode(faceNode)
            // The back: battery door, screws and the rating label.
            let back = Self.plane(Self.backImage(m, colour: outline.edgeColour, size: CGSize(width: W * 0.7, height: H * 0.5)),
                                  rect: CGRect(x: -W * 0.35, y: -H * 0.33, width: W * 0.7, height: H * 0.5),
                                  z: -fz - 0.1, order: 1, name: "back")
            back.eulerAngles.y = .pi
            root.addChildNode(back)
        } else {
            // No photograph: a box wearing the drawn face.
            let box = SCNBox(width: W, height: H, length: D, chamferRadius: 3)
            let r = ImageRenderer(content: PlayerSwatch(model: m).frame(width: W * 4, height: H * 4))
            r.scale = 2
            let faceMat = Objects3D.plastic(UIColor(white: 0.2, alpha: 1), roughness: 0.5)
            faceMat.diffuse.contents = r.uiImage.map { $0 as Any } ?? UIColor(m.body)
            let body = Self.bodyMaterial(m.material, colour: UIColor(m.body))
            box.materials = [faceMat, body, body, body, body, body]
            root.addChildNode(SCNNode(geometry: box))
            let win = CGRect(x: -W * 0.3, y: -H * 0.1, width: W * 0.6, height: H * 0.4)
            window = win
            upright = false
        }

        camera = Objects3D.camera(fieldOfView: 30, occlusion: false)
        let dist = Float((max(W, H) / 2) / tan(.pi / 12) * 1.3 + D / 2)
        home = Pose.looking(from: SCNVector3(-dist * 0.3, dist * 0.2, dist * 0.93), at: SCNVector3Zero)
        home.apply(to: camera)
        scene.rootNode.addChildNode(camera)

        if let tape { tapeNode = makeTape(tape, side: side) }
        if let kl = assets?.keyLayout {
            keyRects = kl.keys.prefix(5).compactMap { r in
                r.count == 4 ? CGRect(x: r[0], y: r[1], width: r[2], height: r[3]) : nil
            }
        }
    }

    /// Which key a touch on the keys picture landed on (u, v from its top-left corner).
    func keyIndex(at uv: CGPoint) -> Int? {
        if let i = keyRects.firstIndex(where: { $0.contains(uv) }) { return i }
        // Between keys: the nearest one along the row.
        guard !keyRects.isEmpty else { return nil }
        return keyRects.indices.min { abs(keyRects[$0].midX - uv.x) < abs(keyRects[$1].midX - uv.x) }
    }

    /// EJECT: the tape lifts out of the window toward you; shut, it drops back.
    func setDoor(_ open: Bool) {
        guard let node = tapeNode, let rest = tapeRest else { return }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = open ? 0.35 : 0.25
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: open ? .easeOut : .easeIn)
        let rise = Float(upright ? 0 : window.height * 0.08), side = Float(upright ? -window.width * 0.08 : 0)
        node.position = open ? SCNVector3(rest.x + side, rest.y + rise, rest.z + 1.6) : rest
        SCNTransaction.commit()
    }

    /// The cassette, sized to fill the window the way the 2D face does.
    func makeTape(_ tape: Tape, side: Side) -> SCNNode {
        let ratio = CassetteGeometry.width / CassetteGeometry.height
        let long = max(upright ? window.height : window.width, (upright ? window.width : window.height) * ratio) * 1.02
        let size = upright ? CGSize(width: long / ratio, height: long) : CGSize(width: long, height: long / ratio)
        var img = Self.cassetteImage(tape, side: side, library: library)
        if upright { img = Objects3D.rotatedClockwise(img, counter: true) }
        let node = Self.plane(img.map { $0 as Any } ?? UIColor(white: 0.15, alpha: 1),
                              rect: CGRect(x: window.midX - size.width / 2, y: window.midY - size.height / 2,
                                           width: size.width, height: size.height),
                              z: frontZ + 0.1, order: 2, name: "tape")
        root.addChildNode(node)
        tapeRest = node.position
        return node
    }

    /// Slide the tape out of the window and away, or a new one in.
    func swapTape(to tape: Tape?, side: Side) {
        let lift = Float(window.height * 1.4)
        if let old = tapeNode {
            tapeNode = nil
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.45
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeIn)
            SCNTransaction.completionBlock = { old.removeFromParentNode() }
            old.position.y += upright ? 0 : lift
            old.position.x -= upright ? lift : 0
            old.opacity = 0
            SCNTransaction.commit()
        }
        guard let tape else { return }
        let node = makeTape(tape, side: side)
        let rest = node.position
        node.position.y += upright ? 0 : lift
        node.position.x -= upright ? lift : 0
        node.opacity = 0
        tapeNode = node
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.5
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
            node.position = rest
            node.opacity = 1
            SCNTransaction.commit()
        }
    }

    // MARK: parts

    private static func plane(_ contents: Any, rect: CGRect, z: Float, order: Int, name: String) -> SCNNode {
        let p = SCNPlane(width: max(rect.width, 0.01), height: max(rect.height, 0.01))
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = contents
        m.roughness.contents = 0.5
        m.metalness.contents = 0.0
        m.blendMode = .alpha
        Objects3D.smooth(m)
        p.materials = [m]
        let n = SCNNode(geometry: p)
        n.position = SCNVector3(Float(rect.midX), Float(rect.midY), z)
        n.renderingOrder = order
        n.castsShadow = false
        n.name = name
        return n
    }

    private static func bodyMaterial(_ kind: BodyMaterial, colour: UIColor) -> SCNMaterial {
        switch kind {
        case .brushed, .anodized, .chrome:
            let m = Objects3D.metal(colour)
            m.roughness.contents = kind == .chrome ? 0.14 : (kind == .brushed ? 0.38 : 0.46)
            m.metalness.contents = kind == .anodized ? 0.75 : 0.95
            return m
        case .gloss: return Objects3D.moulded(colour, roughness: 0.22)
        case .rubber: return Objects3D.moulded(colour, roughness: 0.85)
        case .translucent: return Objects3D.moulded(colour.withAlphaComponent(1), roughness: 0.3)
        case .plastic: return Objects3D.moulded(colour, roughness: 0.5)
        }
    }

    /// Behind the window: the dark well with the two drive spindles and the head.
    private static func bayImage(_ size: CGSize) -> UIImage {
        let px = CGSize(width: 400, height: max(40, 400 * size.height / max(size.width, 1)))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: px, format: format).image { ctx in
            let g = ctx.cgContext
            let cols = [UIColor(white: 0.1, alpha: 1).cgColor, UIColor(white: 0.03, alpha: 1).cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 1]) {
                g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: px.height), options: [])
            }
            let tall = px.height > px.width
            let s = min(tall ? px.height : px.width, (tall ? px.width : px.height) * CassetteGeometry.width / CassetteGeometry.height) / CassetteGeometry.width
            for dx in [-CassetteGeometry.hubSpacing / 2, CassetteGeometry.hubSpacing / 2] {
                let c = tall ? CGPoint(x: px.width / 2, y: px.height / 2 + dx * s) : CGPoint(x: px.width / 2 + dx * s, y: px.height / 2)
                let r = 3.4 * s
                UIColor(white: 0.13, alpha: 1).setFill()
                g.fillEllipse(in: CGRect(x: c.x - r * 2.2, y: c.y - r * 2.2, width: r * 4.4, height: r * 4.4))
                UIColor(white: 0.62, alpha: 1).setFill()
                g.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            }
        }
    }

    /// The cassette as seen through the window: the shell's face over the tape packs.
    private static func cassetteImage(_ tape: Tape, side: Side, library: TapeLibrary) -> UIImage? {
        guard let shell = Objects3D.shellImage(tape, side: side, library: library) else { return nil }
        let size = shell.size
        let s = size.width / CassetteGeometry.width
        let format = UIGraphicsImageRendererFormat()
        format.scale = shell.scale
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let g = ctx.cgContext
            let wound = max(0, min(1, tape.wound))
            for (hub, share) in [(CassetteGeometry.leftHub, 1 - wound), (CassetteGeometry.rightHub, wound)] {
                let c = CGPoint(x: hub.x * s, y: hub.y * s)
                let r = (11 + 12 * CGFloat(share)) * s
                UIColor(red: 0.2, green: 0.13, blue: 0.09, alpha: 1).setFill()
                g.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                let hr = 5.5 * s
                UIColor(white: 0.93, alpha: 1).setFill()
                g.fillEllipse(in: CGRect(x: c.x - hr, y: c.y - hr, width: hr * 2, height: hr * 2))
            }
            shell.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// The underside of the machine: battery door, four screws and the rating label.
    private static func backImage(_ m: PlayerModel, colour: UIColor, size: CGSize) -> UIImage {
        let px = CGSize(width: 900, height: 900 * size.height / max(size.width, 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: px, format: format).image { ctx in
            let g = ctx.cgContext
            var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            colour.getHue(&h, saturation: &sat, brightness: &b, alpha: &a)
            let line = UIColor(white: b > 0.5 ? 0 : 1, alpha: 0.28)
            // Battery door with its grip ribs.
            let door = CGRect(x: px.width * 0.06, y: px.height * 0.18, width: px.width * 0.4, height: px.height * 0.64)
            line.setStroke()
            let doorPath = UIBezierPath(roundedRect: door, cornerRadius: 18)
            doorPath.lineWidth = 4
            doorPath.stroke()
            for i in 0..<6 {
                let y = door.minY + door.height * (0.3 + CGFloat(i) * 0.07)
                g.setLineWidth(3)
                g.move(to: CGPoint(x: door.midX - door.width * 0.18, y: y))
                g.addLine(to: CGPoint(x: door.midX + door.width * 0.18, y: y))
                g.strokePath()
            }
            let arrow = NSAttributedString(string: "▼ OPEN", attributes: [
                .font: UIFont.systemFont(ofSize: 26, weight: .heavy),
                .foregroundColor: line,
                .kern: 3,
            ])
            arrow.draw(at: CGPoint(x: door.midX - arrow.size().width / 2, y: door.maxY - 56))
            // Rating label: a printed silver sticker.
            let label = CGRect(x: px.width * 0.52, y: px.height * 0.24, width: px.width * 0.42, height: px.height * 0.52)
            UIColor(white: 0.82, alpha: 1).setFill()
            UIBezierPath(roundedRect: label, cornerRadius: 8).fill()
            let text = NSMutableAttributedString()
            func add(_ s: String, _ size: CGFloat, _ weight: UIFont.Weight) {
                text.append(NSAttributedString(string: s, attributes: [
                    .font: UIFont.systemFont(ofSize: size, weight: weight),
                    .foregroundColor: UIColor(white: 0.12, alpha: 1),
                ]))
            }
            add("SPINDLE\n", 34, .black)
            add("STEREO CASSETTE PLAYER\n", 17, .semibold)
            add("MODEL \(m.code)\n", 24, .bold)
            add("\(m.name.uppercased())\n\n", 17, .medium)
            add(m.family == .homeDeck ? "AC 120V ~ 60Hz 14W\n" : (m.family == .boombox ? "DC 9V ⎓ (1.5V × 6)\n" : "DC 3V ⎓ (1.5V × 2)\n"), 17, .regular)
            add("SERIAL NO. \(String(m.year % 100))\(String(format: "%05d", m.id.unicodeScalars.reduce(7) { ($0 * 31 + Int($1.value)) % 100000 }))\n", 15, .regular)
            add("SPINDLE AUDIO CO.", 15, .semibold)
            text.draw(in: label.insetBy(dx: 22, dy: 18))
            // Screws.
            for p in [CGPoint(x: 26, y: 26), CGPoint(x: px.width - 26, y: 26),
                      CGPoint(x: 26, y: px.height - 26), CGPoint(x: px.width - 26, y: px.height - 26)] {
                UIColor(white: 0.55, alpha: 1).setFill()
                g.fillEllipse(in: CGRect(x: p.x - 14, y: p.y - 14, width: 28, height: 28))
                UIColor(white: 0.2, alpha: 1).setStroke()
                g.setLineWidth(4)
                g.move(to: CGPoint(x: p.x - 9, y: p.y)); g.addLine(to: CGPoint(x: p.x + 9, y: p.y))
                g.move(to: CGPoint(x: p.x, y: p.y - 9)); g.addLine(to: CGPoint(x: p.x, y: p.y + 9))
                g.strokePath()
            }
        }
    }
}

/// The outline of a photographed plate: its silhouette traced from the picture's
/// transparency (window and key slot counted as solid), with any enclosed openings
/// (a boombox's handle) cut through.
struct PlateOutline {
    let path: UIBezierPath
    /// Size of the traced grid; the path is in its cells, centred.
    let width: Int
    let height: Int
    /// The highest row of the body across its middle (for things that sit on top).
    let topRow: Int
    /// The body's colour, from just inside its edge.
    let edgeColour: UIColor

    init?(assets: PlateAssets) {
        guard let cg = assets.plate.cgImage else { return nil }
        let n = 256
        let k = Double(n) / Double(max(cg.width, cg.height))
        let w = max(8, Int((Double(cg.width) * k).rounded())), h = max(8, Int((Double(cg.height) * k).rounded()))
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        // Row 0 is the top of the picture.
        var solid = [Bool](repeating: false, count: w * h)
        for i in 0..<(w * h) { solid[i] = px[i * 4 + 3] > 110 }
        for r in [assets.layout.window] + (assets.layout.keys.map { [$0] } ?? []) where r.count == 4 {
            let x0 = max(0, Int(r[0] * Double(w))), x1 = min(w - 1, Int((r[0] + r[2]) * Double(w)))
            let y0 = max(0, Int(r[1] * Double(h))), y1 = min(h - 1, Int((r[1] + r[3]) * Double(h)))
            if x0 <= x1 && y0 <= y1 {
                for y in y0...y1 { for x in x0...x1 { solid[y * w + x] = true } }
            }
        }
        // Clear cells reachable from the border are outside; the rest are openings.
        var outside = [Bool](repeating: false, count: w * h)
        var queue: [Int] = []
        func seed(_ i: Int) { if !solid[i] && !outside[i] { outside[i] = true; queue.append(i) } }
        for x in 0..<w { seed(x); seed((h - 1) * w + x) }
        for y in 0..<h { seed(y * w); seed(y * w + w - 1) }
        var head = 0
        while head < queue.count {
            let i = queue[head]; head += 1
            let x = i % w, y = i / w
            if x > 0 { seed(i - 1) }
            if x < w - 1 { seed(i + 1) }
            if y > 0 { seed(i - w) }
            if y < h - 1 { seed(i + w) }
        }

        // One closed outline from each row's leftmost and rightmost cell.
        func outline(_ inside: (Int, Int) -> Bool, clockwise: Bool) -> [CGPoint]? {
            var rows: [(y: Int, l: Double, r: Double)] = []
            for y in 0..<h {
                var l = -1, r = -1
                for x in 0..<w where inside(x, y) { if l < 0 { l = x }; r = x }
                if l >= 0 { rows.append((y, Double(l), Double(r + 1))) }
            }
            guard rows.count >= 3 else { return nil }
            // Soften the stair steps.
            var ls = rows.map { $0.l }, rs = rows.map { $0.r }
            for i in 1..<(rows.count - 1) {
                ls[i] = (rows[i - 1].l + rows[i].l * 2 + rows[i + 1].l) / 4
                rs[i] = (rows[i - 1].r + rows[i].r * 2 + rows[i + 1].r) / 4
            }
            let cx = Double(w) / 2, cy = Double(h) / 2
            func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x - cx, y: cy - y) }
            var left: [CGPoint] = [p(ls[0], Double(rows[0].y))]
            var right: [CGPoint] = [p(rs[0], Double(rows[0].y))]
            for i in rows.indices {
                left.append(p(ls[i], Double(rows[i].y) + 0.5))
                right.append(p(rs[i], Double(rows[i].y) + 0.5))
            }
            left.append(p(ls[ls.count - 1], Double(rows[rows.count - 1].y + 1)))
            right.append(p(rs[rs.count - 1], Double(rows[rows.count - 1].y + 1)))
            return clockwise ? left + right.reversed() : right + left.reversed()
        }

        let path = UIBezierPath()
        func add(_ pts: [CGPoint]) {
            path.move(to: pts[0])
            for q in pts.dropFirst() { path.addLine(to: q) }
            path.close()
        }
        guard let outer = outline({ x, y in solid[y * w + x] }, clockwise: true) else { return nil }
        add(outer)
        // Openings big enough to matter, each its own outline wound the other way.
        var seen = outside
        for i in 0..<(w * h) where !solid[i] && !seen[i] {
            var cells: [Int] = [i]
            seen[i] = true
            var j = 0
            while j < cells.count {
                let c = cells[j]; j += 1
                let x = c % w, y = c / w
                for nb in [x > 0 ? c - 1 : -1, x < w - 1 ? c + 1 : -1, y > 0 ? c - w : -1, y < h - 1 ? c + w : -1]
                    where nb >= 0 && !solid[nb] && !seen[nb] {
                    seen[nb] = true
                    cells.append(nb)
                }
            }
            guard cells.count > w * h / 250 else { continue }
            let set = Set(cells)
            if let hole = outline({ x, y in set.contains(y * w + x) }, clockwise: false) { add(hole) }
        }
        path.usesEvenOddFillRule = true
        self.path = path
        width = w
        var top = 0
        search: for y in 0..<h {
            for x in (w * 3 / 8)..<(w * 5 / 8) where solid[y * w + x] { top = y; break search }
        }
        topRow = top
        height = h

        // Colour of the body just inside its edge.
        var sum = (r: 0.0, g: 0.0, b: 0.0), count = 0.0
        for y in stride(from: 0, to: h, by: 2) {
            var l = -1, r = -1
            for x in 0..<w where px[(y * w + x) * 4 + 3] > 240 { if l < 0 { l = x }; r = x }
            guard l >= 0, r - l > 12 else { continue }
            for x in [l + 2, l + 3, l + 4, r - 4, r - 3, r - 2] {
                let o = (y * w + x) * 4
                guard px[o + 3] > 240 else { continue }
                sum.r += Double(px[o]); sum.g += Double(px[o + 1]); sum.b += Double(px[o + 2])
                count += 1
            }
        }
        edgeColour = count > 0
            ? UIColor(red: sum.r / count / 255, green: sum.g / count / 255, blue: sum.b / count / 255, alpha: 1)
            : UIColor(white: 0.3, alpha: 1)
    }
}

/// The player to pick up and turn round: drag to spin it, pinch to come closer.
struct PlayerObjectViewer: View {
    let model: PlayerModel
    @Environment(\.dismiss) private var dismiss
    @Environment(DeckController.self) private var deck
    @Environment(TapeLibrary.self) private var library
    @State private var rig: PlayerRig?
    @State private var resets = 0
    @State private var choosing = false

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(white: 0.2), Color(white: 0.04)], center: .center, startRadius: 40, endRadius: 600)
                .ignoresSafeArea()
            if let rig {
                PlayerStage(rig: rig, tapeID: deck.tape?.id, tape: deck.tape, side: deck.faceUp, resets: resets) {
                    if deck.tape != nil { deck.unload() } else { choosing = true }
                }
                .ignoresSafeArea()
            } else {
                ProgressView().tint(.white)
            }
            VStack(spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.name).font(.headline).foregroundStyle(.white)
                        Text("\(String(model.year)) · modelled on the \(model.inspiredBy)")
                            .font(.caption).foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.title)
                            .symbolRenderingMode(.hierarchical).foregroundStyle(.white)
                    }
                    .accessibilityLabel("Close")
                }
                Spacer()
                Text(deck.tape == nil
                     ? "Drag to spin it round · pinch to look closer · tap the window to put a tape in"
                     : "Drag to spin it round · pinch to look closer · tap the window to take the tape out")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                HStack(spacing: 8) {
                    Button { resets += 1 } label: { Label("Face on", systemImage: "arrow.counterclockwise") }
                    if deck.tape != nil {
                        Button { deck.unload() } label: { Label("Take the tape out", systemImage: "eject") }
                    } else {
                        Button { choosing = true } label: { Label("Put a tape in", systemImage: "square.and.arrow.down") }
                            .disabled(library.tapes.isEmpty)
                    }
                }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.bordered)
                .tint(.white)
            }
            .padding()
        }
        .preferredColorScheme(.dark)
        .task(id: model.id) {
            rig = await PlayerRig(model: model, tape: deck.tape, side: deck.faceUp, library: library)
        }
        .sheet(isPresented: $choosing) {
            TapeChooser { tape in
                choosing = false
                deck.insert(tape, autoplay: false)
            }
            .presentationDetents([.medium, .large])
        }
    }
}

/// A short list of your tapes, most recently played first, to put one in.
struct TapeChooser: View {
    let pick: (Tape) -> Void
    @Environment(TapeLibrary.self) private var library

    var body: some View {
        NavigationStack {
            List(TapeSort.played.sorted(library.tapes, reversed: false)) { tape in
                Button { pick(tape) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tape.title).foregroundStyle(.primary)
                        Text(tape.artist).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Put a tape in")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// The SceneKit view of a player, with the camera free to orbit and zoom.
struct PlayerStage: UIViewRepresentable {
    let rig: PlayerRig
    let tapeID: UUID?
    let tape: Tape?
    let side: Side
    let resets: Int
    var onWindow: () -> Void
    var doorOpen = false
    var onKey: ((Int) -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let v = FittingSCNView(frame: .zero)
        v.backgroundColor = .clear
        v.isOpaque = false
        v.antialiasingMode = .multisampling4X
        v.isJitteringEnabled = true
        v.preferredFramesPerSecond = 60
        v.allowsCameraControl = true
        v.scene = rig.scene
        v.pointOfView = rig.camera
        let c = v.defaultCameraController
        c.interactionMode = .orbitTurntable
        c.inertiaEnabled = true
        c.maximumVerticalAngle = 80
        c.minimumVerticalAngle = -20
        c.target = SCNVector3Zero
        v.cameraControlConfiguration.allowsTranslation = false
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        v.addGestureRecognizer(tap)
        context.coordinator.view = v
        context.coordinator.tapeID = tapeID
        context.coordinator.resets = resets
        context.coordinator.onWindow = onWindow
        context.coordinator.onKey = onKey
        context.coordinator.rig = rig
        context.coordinator.doorOpen = doorOpen
        if doorOpen { rig.setDoor(true) }
        // Turn into view.
        rig.root.eulerAngles.y = -0.9
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 1.3
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
        rig.root.eulerAngles.y = 0
        SCNTransaction.commit()
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        let c = context.coordinator
        c.onWindow = onWindow
        c.onKey = onKey
        if c.tapeID != tapeID {
            c.tapeID = tapeID
            rig.swapTape(to: tape, side: side)
        }
        if c.doorOpen != doorOpen {
            c.doorOpen = doorOpen
            rig.setDoor(doorOpen)
        }
        if c.resets != resets {
            c.resets = resets
            v.defaultCameraController.target = SCNVector3Zero
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.6
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            if let pov = v.pointOfView { rig.home.apply(to: pov) }
            SCNTransaction.commit()
        }
    }

    final class Coordinator: NSObject {
        weak var view: SCNView?
        var tapeID: UUID?
        var resets = 0
        var onWindow: () -> Void = {}
        var onKey: ((Int) -> Void)?
        var rig: PlayerRig?
        var doorOpen = false

        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard let v = view else { return }
            let hits = v.hitTest(g.location(in: v), options: [SCNHitTestOption.searchMode: SCNHitTestSearchMode.all.rawValue])
            if let k = hits.first(where: { $0.node.name == "keys" }), let onKey {
                let uv = k.textureCoordinates(withMappingChannel: 0)
                MainActor.assumeIsolated {
                    if let i = rig?.keyIndex(at: uv) { onKey(i) }
                }
                return
            }
            if hits.contains(where: { ["bay", "tape"].contains($0.node.name ?? "") }) {
                MainActor.assumeIsolated { onWindow() }
            }
        }
    }
}

/// Frames the camera on the narrower side of the view, so a wide machine still fits
/// a tall space and a tall one a wide space.
final class FittingSCNView: SCNView {
    override func layoutSubviews() {
        super.layoutSubviews()
        pointOfView?.camera?.projectionDirection = bounds.width < bounds.height ? .horizontal : .vertical
    }
}

/// The player itself turned into the solid machine, right where it stands on the face:
/// drag to turn it round, pinch to look closer, press its keys, tap its window to take
/// the tape out (or, empty, to choose one).
struct PlayerSpace: View {
    let model: PlayerModel
    var onEmptyWindow: () -> Void = {}
    var onDone: () -> Void = {}
    @Environment(DeckController.self) private var deck
    @Environment(TapeLibrary.self) private var library
    @State private var rig: PlayerRig?
    @State private var resets = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            if let rig {
                PlayerStage(rig: rig, tapeID: deck.tape?.id, tape: deck.tape, side: deck.faceUp, resets: resets,
                            onWindow: {
                                if deck.tape != nil { deck.unload() } else { onEmptyWindow() }
                            },
                            doorOpen: deck.doorOpen,
                            onKey: { press($0) })
            } else {
                ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: 8) {
                Text("Drag to turn · pinch to zoom · press its keys")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Button { resets += 1 } label: { Image(systemName: "scope") }
                    .accessibilityLabel("Face on")
                Button { onDone() } label: { Label("Flat", systemImage: "rectangle") }
                    .accessibilityLabel("Back to the flat face")
            }
            .font(.footnote.weight(.semibold))
            .buttonStyle(.bordered)
            .tint(.white)
            .padding(.horizontal, 6)
        }
        .task(id: model.id) {
            rig = await PlayerRig(model: model, tape: deck.tape, side: deck.faceUp, library: library)
        }
    }

    /// STOP/EJECT, REW, PLAY, FF, PAUSE, as on the photographed keys.
    private func press(_ i: Int) {
        switch i {
        case 0: deck.pressStop()
        case 1:
            deck.pressRewind(down: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { deck.pressRewind(down: false) }
        case 2: deck.pressPlay()
        case 3:
            deck.pressFastForward(down: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { deck.pressFastForward(down: false) }
        default: deck.togglePause()
        }
    }
}
