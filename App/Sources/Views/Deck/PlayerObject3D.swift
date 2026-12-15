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
    /// The cassette door: a piece of the face on a hinge, carrying the window's glass
    /// and the tape in its holder. Nil on a machine with no photographed plate.
    private var doorNode: SCNNode?
    /// The door's opening (root space) and where its hinge is.
    private var doorRect: CGRect = .zero
    private var hingePoint: CGPoint = .zero
    private var isOpen = false
    /// The five transport keys as solid keys: stop/eject, rew, play, ff, pause.
    private var keyNodes: [SCNNode] = []
    private var keyDepth: CGFloat = 1.5
    private var latched: [Bool] = []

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

        var keys: [SCNNode] = []
        var keysDepth: CGFloat = 1.5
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
            let up = win.height > win.width
            upright = up
            let door = place(assets.door)
            doorRect = door
            // The compartment behind the door, and the transport in it.
            root.addChildNode(Self.plane(UIColor(white: 0.035, alpha: 1), rect: door, z: fz + 0.03, order: 1, name: "bay"))
            root.addChildNode(Self.plane(Self.bayImage(win.size), rect: win, z: fz + 0.05, order: 1, name: "bay"))
            let cut = Self.cutDoor(assets.plate, door: assets.door)
            // The door hangs from its bottom edge (an upright one from its side, like a
            // book), at the face.
            let hinge = SCNNode()
            hinge.name = "door"
            let hp = up ? CGPoint(x: door.maxX, y: door.midY) : CGPoint(x: door.midX, y: door.minY)
            hingePoint = hp
            hinge.position = SCNVector3(Float(hp.x), Float(hp.y), fz)
            root.addChildNode(hinge)
            doorNode = hinge
            func local(_ r: CGRect) -> CGRect { r.offsetBy(dx: -hp.x, dy: -hp.y) }
            // A slab of the face: the photograph's piece in front, the body's colour
            // round its edges (seen when it tips open).
            let thick: CGFloat = 0.7
            let slab = SCNBox(width: max(door.width, 0.01), height: max(door.height, 0.01), length: thick, chamferRadius: 0)
            let doorFace = SCNMaterial()
            doorFace.lightingModel = .physicallyBased
            doorFace.diffuse.contents = cut.door
            doorFace.roughness.contents = [.chrome, .gloss].contains(m.material) ? 0.3 : 0.52
            doorFace.metalness.contents = [.brushed, .chrome, .anodized].contains(m.material) ? 0.25 : 0.0
            doorFace.blendMode = .alpha
            Objects3D.smooth(doorFace)
            let edge = Objects3D.plastic(outline.edgeColour, roughness: 0.6)
            let inside = Objects3D.plastic(UIColor(white: 0.06, alpha: 1), roughness: 0.8)
            slab.materials = [doorFace, edge, inside, edge, edge, edge]
            let slabNode = SCNNode(geometry: slab)
            let dl = local(door)
            slabNode.position = SCNVector3(Float(dl.midX), Float(dl.midY), Float(0.2 - thick / 2))
            slabNode.renderingOrder = 4
            slabNode.castsShadow = false
            slabNode.name = "face"
            hinge.addChildNode(slabNode)
            // The keys in their slot, when the plate has one.
            if let k = assets.layout.keys {
                // Keys standing in their slot in the face, proud of it.
                let slot = place(k, grow: W * 0.004)
                let depth = max(1.2, min(slot.height * 0.3, 3))
                let row = Self.keyRow(image: assets.keys, layout: assets.keyLayout, size: slot.size, depth: depth)
                row.node.position = SCNVector3(Float(slot.midX), Float(slot.midY), fz + 0.1)
                root.addChildNode(row.node)
                keys = row.keys
                keysDepth = depth
            } else {
                // Keys of their own: along the top, piano-style, the way portables and
                // boomboxes carry them.
                // Only on the flat of the top: clear of anything standing up from it.
                let ka = assets.keyLayout?.aspect ?? 4.5
                let span = CGFloat(outline.topSpan.to - outline.topSpan.from) * unit
                let spanMid = (CGFloat(outline.topSpan.from + outline.topSpan.to) / 2 - CGFloat(outline.width) / 2) * unit
                let room = span > W * 0.3 ? span * 0.92 : W * 0.8
                let kw = min(room, W * 0.8, D * 0.85 * ka)
                let size = CGSize(width: kw, height: kw / ka)
                let depth = max(1.5, min(size.height * 0.35, 4))
                let top = (CGFloat(outline.height) / 2 - CGFloat(outline.topRow)) * unit
                let row = Self.keyRow(image: assets.keys, layout: assets.keyLayout, size: size, depth: depth)
                row.node.eulerAngles.x = -.pi / 2
                row.node.position = SCNVector3(Float(span > W * 0.3 ? spanMid : 0), Float(top) + 0.1, 0)
                root.addChildNode(row.node)
                keys = row.keys
                keysDepth = depth
            }
            // The clear pane in the window.
            let pane = SCNPlane(width: win.width, height: win.height)
            pane.materials = [Objects3D.clearPlastic(0.1, roughness: 0.06)]
            let paneNode = SCNNode(geometry: pane)
            let wl = local(win)
            paneNode.position = SCNVector3(Float(wl.midX), Float(wl.midY), 0.15)
            paneNode.renderingOrder = 3
            paneNode.castsShadow = false
            paneNode.name = "glass"
            hinge.addChildNode(paneNode)
            // The photograph: the face itself.
            let faceMat = SCNMaterial()
            faceMat.lightingModel = .physicallyBased
            faceMat.diffuse.contents = cut.face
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
        // Far enough back that the whole machine, keys and all, sits inside the view with
        // a margin, even seen from the corner it starts at.
        let dist = Float((max(W, H) / 2) / tan(.pi / 12) * 1.5 + D)
        home = Pose.looking(from: SCNVector3(-dist * 0.3, dist * 0.2, dist * 0.93), at: SCNVector3Zero)
        home.apply(to: camera)
        scene.rootNode.addChildNode(camera)

        if let tape { tapeNode = makeTape(tape, side: side) }
        keyNodes = keys
        keyDepth = keysDepth
        latched = Array(repeating: false, count: keys.count)
    }

    /// Which key a touch hit: the key itself, or the nearest one along the row.
    func keyIndex(for hit: SCNHitTestResult) -> Int? {
        var n: SCNNode? = hit.node
        while let node = n {
            if let name = node.name, name.hasPrefix("key"), let i = Int(name.dropFirst(3)) { return i }
            if node.name == "keys" {
                let x = hit.localCoordinates.x
                return keyNodes.indices.min { abs(keyNodes[$0].position.x - x) < abs(keyNodes[$1].position.x - x) }
            }
            n = node.parent
        }
        return nil
    }

    private func keyZ(_ down: Bool) -> Float { Float(keyDepth / 2 - (down ? keyDepth * 0.55 : 0)) }

    /// Keys the mechanism holds down (play, pause, a wind) stay down; the rest spring up.
    func setLatched(_ state: [Bool]) {
        guard state.count == keyNodes.count, state != latched else { return }
        latched = state
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.12
        for (i, key) in keyNodes.enumerated() { key.position.z = keyZ(state[i]) }
        SCNTransaction.commit()
    }

    /// A press under the finger: the key goes down, then sits wherever the mechanism leaves it.
    func press(_ i: Int) {
        guard keyNodes.indices.contains(i) else { return }
        let key = keyNodes[i]
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.06
        key.position.z = keyZ(true)
        SCNTransaction.completionBlock = { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                MainActor.assumeIsolated {
                    guard let self, self.keyNodes.indices.contains(i) else { return }
                    SCNTransaction.begin()
                    SCNTransaction.animationDuration = 0.1
                    key.position.z = self.keyZ(self.latched.indices.contains(i) && self.latched[i])
                    SCNTransaction.commit()
                }
            }
        }
        SCNTransaction.commit()
    }

    /// Which way a tape leaves the door, in the door's own space: up out of a door
    /// hinged at its bottom, out of the free side of one hinged at its side.
    private func outward(_ d: CGFloat) -> SCNVector3 {
        upright ? SCNVector3(Float(-d), 0, 0) : SCNVector3(0, Float(d), 0)
    }

    private func shifted(_ v: SCNVector3, _ by: SCNVector3) -> SCNVector3 {
        SCNVector3(v.x + by.x, v.y + by.y, v.z + by.z)
    }

    /// How far the eject spring pushes the tape up in its holder.
    private var pop: SCNVector3 {
        doorNode == nil ? SCNVector3(0, 0, 1.6) : outward((upright ? window.width : window.height) * 0.07)
    }

    /// EJECT: the door tips open on its hinge with the tape in it, pushed up a little in
    /// its holder; shut, it swings back and the tape drops onto the spindles.
    func setDoor(_ open: Bool) {
        isOpen = open
        SCNTransaction.begin()
        SCNTransaction.animationDuration = open ? 0.42 : 0.26
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: open ? .easeOut : .easeIn)
        if let hinge = doorNode {
            if upright {
                hinge.eulerAngles.y = open ? 0.5 : 0
            } else {
                hinge.eulerAngles.x = open ? 0.42 : 0
            }
        }
        if let node = tapeNode, let rest = tapeRest {
            node.position = open ? shifted(rest, pop) : rest
        }
        SCNTransaction.commit()
    }

    // MARK: sliding the tape out by hand

    private var slideBase: SCNVector3?

    /// One tape's length out of the door, the way a finger pulls it.
    private var slideVector: SCNVector3 {
        guard let node = tapeNode else { return outward(0) }
        let (lo, hi) = node.boundingBox
        return outward(CGFloat(upright ? hi.x - lo.x : hi.y - lo.y) * 1.05)
    }

    /// A finger has hold of the tape: where on screen pulling it all the way out goes.
    func beginSlide(in view: SCNView) -> CGVector? {
        guard let node = tapeNode, let parent = node.parent, slideBase == nil else { return nil }
        node.removeAllActions()
        slideBase = node.position
        let v = slideVector
        let a = view.projectPoint(parent.convertPosition(node.position, to: nil))
        let b = view.projectPoint(parent.convertPosition(shifted(node.position, v), to: nil))
        // Lifted a hair off the spindles, so it's clear it has come loose.
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.12
        node.position = shifted(node.position, SCNVector3(v.x * 0.03, v.y * 0.03, v.z * 0.03))
        SCNTransaction.commit()
        return CGVector(dx: CGFloat(b.x - a.x), dy: CGFloat(b.y - a.y))
    }

    /// `t` of the tape's length out of the door.
    func slide(_ t: CGFloat) {
        guard let node = tapeNode, let base = slideBase else { return }
        let v = slideVector, k = Float(max(0.03, t))
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0
        node.position = shifted(base, SCNVector3(v.x * k, v.y * k, v.z * k))
        SCNTransaction.commit()
    }

    /// Let go: out past the door the tape is gone; short of that it drops back in.
    func endSlide(out: Bool) {
        guard let node = tapeNode, let base = slideBase else { return }
        slideBase = nil
        let v = slideVector
        SCNTransaction.begin()
        if out {
            tapeNode = nil
            SCNTransaction.animationDuration = 0.28
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
            SCNTransaction.completionBlock = { node.removeFromParentNode() }
            node.position = shifted(base, SCNVector3(v.x * 1.7, v.y * 1.7, v.z * 1.7))
            node.opacity = 0
        } else {
            SCNTransaction.animationDuration = 0.22
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeIn)
            node.position = base
        }
        SCNTransaction.commit()
    }

    /// A tap on the tape: it gives a little in its holder, and nothing more.
    func nudgeTape() {
        guard let node = tapeNode, slideBase == nil else { return }
        let rest = node.position, v = slideVector
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.08
        SCNTransaction.completionBlock = {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.18
            node.position = rest
            SCNTransaction.commit()
        }
        node.position = shifted(rest, SCNVector3(v.x * 0.04, v.y * 0.04, v.z * 0.04))
        SCNTransaction.commit()
    }

    /// The cassette, sized to fill the window the way the 2D face does, standing in the
    /// door's holder (only as much of it as the door holds).
    func makeTape(_ tape: Tape, side: Side) -> SCNNode {
        let ratio = CassetteGeometry.width / CassetteGeometry.height
        let long = max(upright ? window.height : window.width, (upright ? window.width : window.height) * ratio) * 1.02
        let size = upright ? CGSize(width: long / ratio, height: long) : CGSize(width: long, height: long / ratio)
        var img = Self.cassetteImage(tape, side: side, library: library)
        if upright { img = Objects3D.rotatedClockwise(img, counter: true) }
        var rect = CGRect(x: window.midX - size.width / 2, y: window.midY - size.height / 2,
                          width: size.width, height: size.height)
        var z = frontZ + 0.1
        let parent = doorNode ?? root
        if doorNode != nil {
            let held = rect.intersection(doorRect)
            if !held.isNull, held.width > 0.5, held.height > 0.5 {
                if let whole = img, held.size != rect.size { img = Self.crop(whole, from: rect, to: held) }
                rect = held
            }
            rect = rect.offsetBy(dx: -hingePoint.x, dy: -hingePoint.y)
            z = 0.1
        }
        let node = Self.plane(img.map { $0 as Any } ?? UIColor(white: 0.15, alpha: 1), rect: rect, z: z, order: 2, name: "tape")
        parent.addChildNode(node)
        tapeRest = node.position
        return node
    }

    /// Take the old tape out of the open door and drop the new one in, timed to the
    /// deck's own sounds (it waits for the door, and for the old tape to come out).
    /// With the door staying shut (a tape put back on launch) it simply is there.
    func swapTape(to tape: Tape?, side: Side, opening: Bool) {
        guard opening || isOpen else {
            tapeNode?.removeFromParentNode()
            tapeNode = nil
            if let tape { tapeNode = makeTape(tape, side: side) }
            return
        }
        let away = outward((upright ? max(doorRect.width, window.width) : max(doorRect.height, window.height)) * 1.3)
        let wasOpen = isOpen
        let hadOld = tapeNode != nil
        if let old = tapeNode {
            tapeNode = nil
            let to = shifted(old.position, away)
            DispatchQueue.main.asyncAfter(deadline: .now() + (wasOpen ? 0 : 0.3)) {
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0.36
                SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeIn)
                SCNTransaction.completionBlock = { old.removeFromParentNode() }
                old.position = to
                old.opacity = 0
                SCNTransaction.commit()
            }
        }
        guard let tape else { return }
        let node = makeTape(tape, side: side)
        let rest = node.position
        let held = shifted(rest, pop)
        node.position = shifted(rest, away)
        node.opacity = 0
        tapeNode = node
        let at = (wasOpen ? 0.0 : 0.3) + (hadOld ? 0.4 : 0.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, at - 0.22)) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.tapeNode === node else { return }
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0.34
                SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
                node.position = self.isOpen ? held : rest
                node.opacity = 1
                SCNTransaction.commit()
            }
        }
    }

    /// The part of a picture covering `whole` (model space, y up) that lies in `part`.
    private static func crop(_ img: UIImage, from whole: CGRect, to part: CGRect) -> UIImage {
        let sx = img.size.width / max(whole.width, 0.01), sy = img.size.height / max(whole.height, 0.01)
        let r = CGRect(x: (part.minX - whole.minX) * sx, y: (whole.maxY - part.maxY) * sy,
                       width: part.width * sx, height: part.height * sy)
        let format = UIGraphicsImageRendererFormat()
        format.scale = img.scale
        return UIGraphicsImageRenderer(size: r.size, format: format).image { _ in
            img.draw(at: CGPoint(x: -r.minX, y: -r.minY))
        }
    }

    /// The face photograph with the door cut out of it, and the door's piece with a
    /// hairline seam round its edge.
    private static func cutDoor(_ plate: UIImage, door f: [Double]) -> (face: UIImage, door: UIImage) {
        guard f.count == 4 else { return (plate, plate) }
        let size = plate.size
        let r = CGRect(x: CGFloat(f[0]) * size.width, y: CGFloat(f[1]) * size.height,
                       width: max(1, CGFloat(f[2]) * size.width), height: max(1, CGFloat(f[3]) * size.height))
        let format = UIGraphicsImageRendererFormat()
        format.scale = plate.scale
        format.opaque = false
        let face = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            plate.draw(at: .zero)
            ctx.cgContext.clear(r)
        }
        let door = UIGraphicsImageRenderer(size: r.size, format: format).image { ctx in
            plate.draw(at: CGPoint(x: -r.minX, y: -r.minY))
            // The seam darkens only the plate itself, never the window or the air.
            ctx.cgContext.setBlendMode(.sourceAtop)
            let line = max(1.5, min(r.width, r.height) * 0.012)
            UIColor(white: 0, alpha: 0.45).setStroke()
            let edge = UIBezierPath(rect: CGRect(origin: .zero, size: r.size).insetBy(dx: line / 2, dy: line / 2))
            edge.lineWidth = line
            edge.stroke()
        }
        return (face, door)
    }

    // MARK: parts

    /// Five solid keys in a row on a dark well, each wearing its own part of the keys
    /// photograph. The row lies in x/y and the keys stand out along +z.
    private static func keyRow(image: UIImage?, layout: KeyStripLayout?, size: CGSize, depth: CGFloat) -> (node: SCNNode, keys: [SCNNode]) {
        let row = SCNNode()
        let well = SCNPlane(width: size.width, height: size.height)
        well.materials = [Objects3D.plastic(UIColor(white: 0.05, alpha: 1), roughness: 0.8)]
        let wellNode = SCNNode(geometry: well)
        wellNode.name = "keys"
        wellNode.castsShadow = false
        row.addChildNode(wellNode)
        var rects: [CGRect] = (layout?.keys ?? []).prefix(5).compactMap { r in
            r.count == 4 ? CGRect(x: r[0], y: r[1], width: r[2], height: r[3]) : nil
        }
        if rects.count < 5 {
            rects = (0..<5).map { i in CGRect(x: 0.02 + CGFloat(i) * 0.196, y: 0.1, width: 0.18, height: 0.8) }
        }
        let cg = image?.cgImage
        var keys: [SCNNode] = []
        for (i, r) in rects.enumerated() {
            let w = r.width * size.width, h = r.height * size.height
            let box = SCNBox(width: w * 0.97, height: h * 0.97, length: depth, chamferRadius: min(w, h) * 0.07)
            var face: UIImage?
            if let cg, let crop = cg.cropping(to: CGRect(x: r.minX * CGFloat(cg.width), y: r.minY * CGFloat(cg.height),
                                                       width: r.width * CGFloat(cg.width), height: r.height * CGFloat(cg.height)).integral) {
                face = UIImage(cgImage: crop)
            }
            let tone = face.map(averageColour) ?? UIColor(white: 0.7, alpha: 1)
            let front = Objects3D.plastic(UIColor(white: 0.7, alpha: 1), roughness: 0.45)
            front.diffuse.contents = face ?? tone
            Objects3D.smooth(front)
            let side = Objects3D.plastic(tone, roughness: 0.5)
            // SCNBox: front, right, back, left, top, bottom.
            box.materials = [front, side, side, side, side, side]
            let key = SCNNode(geometry: box)
            key.name = "key\(i)"
            key.position = SCNVector3(Float((r.midX - 0.5) * size.width), Float((0.5 - r.midY) * size.height), Float(depth / 2))
            row.addChildNode(key)
            keys.append(key)
        }
        return (row, keys)
    }

    private static func averageColour(_ img: UIImage) -> UIColor {
        guard let cg = img.cgImage else { return .gray }
        var px = [UInt8](repeating: 0, count: 4)
        let ok: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard ok, px[3] > 0 else { return .gray }
        let a = CGFloat(px[3]) / 255
        return UIColor(red: CGFloat(px[0]) / 255 / a, green: CGFloat(px[1]) / 255 / a, blue: CGFloat(px[2]) / 255 / a, alpha: 1)
    }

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
            let space = CGColorSpaceCreateDeviceRGB()
            for (hub, share) in [(CassetteGeometry.leftHub, 1 - wound), (CassetteGeometry.rightHub, wound)] {
                let c = CGPoint(x: hub.x * s, y: hub.y * s)
                // The wound pack: oxide brown, a sheen across it and the fine rings of the tape.
                let r = (11 + 12 * CGFloat(share)) * s
                let pack = [UIColor(red: 0.36, green: 0.22, blue: 0.13, alpha: 1).cgColor,
                            UIColor(red: 0.24, green: 0.14, blue: 0.08, alpha: 1).cgColor,
                            UIColor(red: 0.3, green: 0.18, blue: 0.1, alpha: 1).cgColor] as CFArray
                g.saveGState()
                g.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                g.clip()
                if let grad = CGGradient(colorsSpace: space, colors: pack, locations: [0, 0.6, 1]) {
                    g.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [])
                }
                g.setLineWidth(max(0.4, 0.25 * s))
                for ring in stride(from: 10.5 * s, to: r, by: 1.4 * s) {
                    g.setStrokeColor(UIColor(white: 0, alpha: 0.12).cgColor)
                    g.strokeEllipse(in: CGRect(x: c.x - ring, y: c.y - ring, width: ring * 2, height: ring * 2))
                }
                g.restoreGState()
                // The hub: white moulded ring, dark spindle hole with its six drive teeth.
                let hr = 10 * s
                UIColor(white: 0.9, alpha: 1).setFill()
                g.fillEllipse(in: CGRect(x: c.x - hr, y: c.y - hr, width: hr * 2, height: hr * 2))
                UIColor(white: 0.72, alpha: 1).setStroke()
                g.setLineWidth(0.5 * s)
                g.strokeEllipse(in: CGRect(x: c.x - hr, y: c.y - hr, width: hr * 2, height: hr * 2))
                let hole = 5 * s
                UIColor(white: 0.12, alpha: 1).setFill()
                g.fillEllipse(in: CGRect(x: c.x - hole, y: c.y - hole, width: hole * 2, height: hole * 2))
                UIColor(white: 0.9, alpha: 1).setFill()
                for k in 0..<6 {
                    let a = CGFloat(k) * .pi / 3
                    g.saveGState()
                    g.translateBy(x: c.x, y: c.y)
                    g.rotate(by: a)
                    g.fill(CGRect(x: hole - 1.8 * s, y: -0.9 * s, width: 1.8 * s, height: 1.8 * s))
                    g.restoreGState()
                }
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
    /// The columns where the top is flat at that height: a button or handle standing up
    /// from it (the Hotline's talk button) is left out, so keys aren't put through it.
    let topSpan: (from: Int, to: Int)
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
        // Each column's highest solid cell; the flat run of them around the middle.
        func colTop(_ x: Int) -> Int {
            for y in 0..<h where solid[y * w + x] { return y }
            return h
        }
        let tops = (0..<w).map(colTop)
        func flat(_ x: Int) -> Bool { abs(tops[x] - top) <= 1 }
        var a = w / 2, b = w / 2
        if flat(w / 2) {
            while a > 0 && flat(a - 1) { a -= 1 }
            while b < w - 1 && flat(b + 1) { b += 1 }
        }
        topSpan = (a, b + 1)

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
                PlayerStage(rig: rig, tapeID: deck.tape?.id, tape: deck.tape, side: deck.faceUp, resets: resets,
                            onWindow: { choosing = true },
                            onSlideOut: { deck.slideOut() },
                            doorOpen: deck.doorOpen,
                            onKey: { deck.pressKey($0) },
                            latched: deck.latchedKeys)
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
                     ? "Drag to spin it round · pinch to look closer · press its keys · tap the window to put a tape in"
                     : "Drag to spin it round · pinch to look closer · press its keys · hold the tape and slide it out to take it out")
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
    /// The tape slid out of the deck by hand.
    var onSlideOut: () -> Void = {}
    /// The tape tapped (it can only be taken out by sliding it).
    var onTapeTap: () -> Void = {}
    var doorOpen = false
    var onKey: ((Int) -> Void)? = nil
    /// Which keys the mechanism is holding down.
    var latched: [Bool] = []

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
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.held(_:)))
        hold.minimumPressDuration = 0.3
        hold.delegate = context.coordinator
        v.addGestureRecognizer(hold)
        context.coordinator.hold = hold
        context.coordinator.view = v
        context.coordinator.tapeID = tapeID
        context.coordinator.resets = resets
        context.coordinator.onWindow = onWindow
        context.coordinator.onSlideOut = onSlideOut
        context.coordinator.onTapeTap = onTapeTap
        context.coordinator.onKey = onKey
        context.coordinator.rig = rig
        context.coordinator.doorOpen = doorOpen
        if doorOpen { rig.setDoor(true) }
        rig.setLatched(latched)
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
        c.onSlideOut = onSlideOut
        c.onTapeTap = onTapeTap
        c.onKey = onKey
        if c.tapeID != tapeID {
            c.tapeID = tapeID
            rig.swapTape(to: tape, side: side, opening: doorOpen)
        }
        if c.doorOpen != doorOpen {
            c.doorOpen = doorOpen
            rig.setDoor(doorOpen)
        }
        rig.setLatched(latched)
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

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var view: SCNView?
        var tapeID: UUID?
        var resets = 0
        var onWindow: () -> Void = {}
        var onSlideOut: () -> Void = {}
        var onTapeTap: () -> Void = {}
        var onKey: ((Int) -> Void)?
        var rig: PlayerRig?
        var doorOpen = false
        weak var hold: UILongPressGestureRecognizer?
        /// While a finger is sliding the tape: where it started and where "all the way out" is.
        private var slideStart: CGPoint?
        private var slideTravel: CGVector = .zero
        private var slideT: CGFloat = 0

        /// Only a hold on the tape itself takes hold of it; held anywhere else, the
        /// finger goes on turning the player.
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard g === hold, let v = view, let rig else { return true }
            let hits = v.hitTest(g.location(in: v), options: [SCNHitTestOption.searchMode: SCNHitTestSearchMode.all.rawValue])
            let onTape = hits.contains(where: { ["bay", "tape"].contains($0.node.name ?? "") })
            return onTape && MainActor.assumeIsolated { rig.tapeNode != nil }
        }

        /// Hold the tape until it comes loose, then slide it out of the door to take it
        /// out; let go short of that and it drops back in.
        @objc func held(_ g: UILongPressGestureRecognizer) {
            guard let v = view, let rig else { return }
            let p = g.location(in: v)
            switch g.state {
            case .began:
                let hits = v.hitTest(p, options: [SCNHitTestOption.searchMode: SCNHitTestSearchMode.all.rawValue])
                guard hits.contains(where: { ["bay", "tape"].contains($0.node.name ?? "") }) else { return }
                let travel: CGVector? = MainActor.assumeIsolated { rig.beginSlide(in: v) }
                guard let travel, hypot(travel.dx, travel.dy) > 8 else { return }
                slideStart = p
                slideTravel = travel
                slideT = 0
                // The finger is holding the tape now, not turning the player.
                for r in v.gestureRecognizers ?? [] where r !== g { r.isEnabled = false }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            case .changed:
                guard let s = slideStart else { return }
                let d = CGVector(dx: p.x - s.x, dy: p.y - s.y)
                let len2 = slideTravel.dx * slideTravel.dx + slideTravel.dy * slideTravel.dy
                slideT = min(1.25, max(0, (d.dx * slideTravel.dx + d.dy * slideTravel.dy) / len2))
                let t = slideT
                MainActor.assumeIsolated { rig.slide(t) }
            case .ended, .cancelled, .failed:
                guard slideStart != nil else { return }
                slideStart = nil
                for r in v.gestureRecognizers ?? [] { r.isEnabled = true }
                let out = g.state == .ended && slideT > 0.5
                MainActor.assumeIsolated {
                    rig.endSlide(out: out)
                    if out { onSlideOut() }
                }
            default:
                break
            }
        }

        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard let v = view else { return }
            let hits = v.hitTest(g.location(in: v), options: [SCNHitTestOption.searchMode: SCNHitTestSearchMode.all.rawValue])
            if let onKey, let rig {
                let pressed: Int? = MainActor.assumeIsolated {
                    // The nearest thing under the finger that is a key (looking through glass).
                    for h in hits where h.node.name != "glass" && h.node.name != "face" {
                        if let i = rig.keyIndex(for: h) { return i }
                    }
                    return nil
                }
                if let i = pressed {
                    MainActor.assumeIsolated {
                        rig.press(i)
                        onKey(i)
                    }
                    return
                }
            }
            if hits.contains(where: { ["bay", "tape"].contains($0.node.name ?? "") }) {
                MainActor.assumeIsolated {
                    if rig?.tapeNode != nil {
                        // A tap can't take the tape out: it only gives in its holder.
                        rig?.nudgeTape()
                        onTapeTap()
                    } else {
                        onWindow()
                    }
                }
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
    /// A way back to the flat face, where there is one to offer.
    var onDone: (() -> Void)?
    @Environment(DeckController.self) private var deck
    @Environment(TapeLibrary.self) private var library
    @State private var rig: PlayerRig?
    @State private var resets = 0
    @State private var hint = false
    @State private var hints = 0

    private func flashHint() {
        hints += 1
        let mine = hints
        deck.haptics.tap()
        withAnimation(.easeOut(duration: 0.2)) { hint = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            guard hints == mine else { return }
            withAnimation(.easeIn(duration: 0.3)) { hint = false }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if let rig {
                PlayerStage(rig: rig, tapeID: deck.tape?.id, tape: deck.tape, side: deck.faceUp, resets: resets,
                            onWindow: { onEmptyWindow() },
                            onSlideOut: { deck.slideOut() },
                            onTapeTap: { flashHint() },
                            doorOpen: deck.doorOpen,
                            onKey: { deck.pressKey($0) },
                            latched: deck.latchedKeys)
            } else {
                ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: 8) {
                Text(hint ? "Hold the tape, then slide it out" : "Drag to turn · pinch to zoom · press its keys")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Button { resets += 1 } label: { Image(systemName: "scope") }
                    .accessibilityLabel("Face on")
                if let onDone {
                    Button { onDone() } label: { Label("Flat", systemImage: "rectangle") }
                        .accessibilityLabel("Back to the flat face")
                }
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
}

extension DeckController {
    /// STOP/EJECT, REW, PLAY, FF, PAUSE pressed on a solid machine: a tap, so the
    /// winding keys let go again by themselves.
    func pressKey(_ i: Int) {
        switch i {
        case 0: pressStop()
        case 1:
            pressRewind(down: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.pressRewind(down: false) }
        case 2: pressPlay()
        case 3:
            pressFastForward(down: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.pressFastForward(down: false) }
        default: togglePause()
        }
    }

    /// Which of the five keys the mechanism is holding down.
    var latchedKeys: [Bool] {
        [false, transport == .rewind || cue == -1, transport == .playing, transport == .fastForward || cue == 1, isPaused]
    }
}
