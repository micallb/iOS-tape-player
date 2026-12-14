import SceneKit
import SwiftUI
import UIKit

// Real objects in 3D, built to the millimetre: the Compact Cassette (IEC 60094) and the
// clear case it lives in, with its J-card folded inside. Drag to turn them over, pinch
// to look closer. The faces are the same printed shells and labels the rest of Spindle
// draws, wrapped onto real geometry; the reels, packs, tape path, edges and the case
// are modelled.

private typealias G = CassetteGeometry

// MARK: - Views

/// The cassette on its own, to turn over in your hands.
struct Cassette3DView: View {
    let tape: Tape
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @State private var stage: ObjectStage.Model?

    var body: some View {
        ZStack {
            if let stage {
                ObjectStage(model: stage, deck: deck)
            } else {
                ProgressView().tint(.white)
            }
        }
        .task(id: tape.id) { stage = await Objects3D.cassetteStage(tape, library: library) }
    }
}

/// The cassette in its case, the J-card folded round it.
struct CaseView3D: View {
    let tape: Tape
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @State private var stage: ObjectStage.Model?

    var body: some View {
        ZStack {
            if let stage {
                ObjectStage(model: stage, deck: deck)
            } else {
                ProgressView().tint(.white)
            }
        }
        .task(id: tape.id) { stage = await Objects3D.caseStage(tape, library: library) }
    }
}

// MARK: - Stage

/// A SceneKit view with a studio light, turntable camera and a per-frame update that
/// keeps the reels in step with the deck and the shell halves drawn in the right order.
struct ObjectStage: UIViewRepresentable {
    final class Model {
        let scene: SCNScene
        let camera: SCNNode
        let cassette: CassetteRig
        init(scene: SCNScene, camera: SCNNode, cassette: CassetteRig) {
            self.scene = scene
            self.camera = camera
            self.cassette = cassette
        }
    }

    let model: Model
    let deck: DeckController

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero)
        v.backgroundColor = .clear
        v.isOpaque = false
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 60
        v.rendersContinuously = false
        v.scene = model.scene
        v.pointOfView = model.camera
        v.allowsCameraControl = true
        v.defaultCameraController.interactionMode = .orbitTurntable
        v.defaultCameraController.inertiaEnabled = true
        v.defaultCameraController.maximumVerticalAngle = 85
        v.defaultCameraController.minimumVerticalAngle = -85
        context.coordinator.attach(v, model: model, deck: deck)
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        if v.scene !== model.scene {
            v.scene = model.scene
            v.pointOfView = model.camera
        }
        context.coordinator.attach(v, model: model, deck: deck)
    }

    static func dismantleUIView(_ v: SCNView, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class Coordinator: NSObject {
        private weak var view: SCNView?
        private var model: Model?
        private weak var deck: DeckController?
        private var link: CADisplayLink?

        func attach(_ v: SCNView, model: Model, deck: DeckController) {
            view = v
            self.model = model
            self.deck = deck
            guard link == nil else { return }
            let proxy = StageLinkProxy { [weak self] in self?.frame() }
            let l = CADisplayLink(target: proxy, selector: #selector(StageLinkProxy.step))
            l.add(to: .main, forMode: .common)
            link = l
        }

        func stop() {
            link?.invalidate()
            link = nil
        }

        private func frame() {
            guard let view, let model, let pov = view.pointOfView else { return }
            // Which half of the shell faces the camera decides which is drawn last.
            let p = pov.convertPosition(SCNVector3Zero, to: model.cassette.root)
            model.cassette.facing(front: p.z >= 0)
            if let deck, let t = deck.tape, t.id == model.cassette.tapeID {
                model.cassette.wind(x: deck.motion.x, faceUp: deck.faceUp,
                                    leftAngle: deck.motion.leftAngle, rightAngle: deck.motion.rightAngle)
            }
        }
    }
}

private final class StageLinkProxy: NSObject {
    let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    @objc func step() { handler() }
}

// MARK: - Cassette

/// The modelled cassette and the parts that move.
final class CassetteRig {
    let root = SCNNode()
    let tapeID: UUID
    private let front: SCNNode
    private let back: SCNNode
    private let leftHub = SCNNode()
    private let rightHub = SCNNode()
    private let leftPack: SCNCylinder
    private let rightPack: SCNCylinder
    private let leftRun = SCNNode()
    private let rightRun = SCNNode()
    private let sideLength: Double
    private let minutes: Double
    private var lastX = -1.0

    /// Thickness of the shell, and of the tape (its width) inside it.
    static let depth: CGFloat = 12
    static let tapeWidth: CGFloat = 3.81

    @MainActor
    init(tape: Tape, library: TapeLibrary) {
        tapeID = tape.id
        sideLength = max(1, tape.sideLength)
        minutes = tape.minutesPerSide
        let shellColor = UIColor(tape.shell.color)
        let d = Self.depth

        // The two halves: side A towards +z, side B towards -z, each with its window clear.
        let a = Objects3D.shellImage(tape, side: .a, library: library)
        let b = Objects3D.shellImage(tape, side: .b, library: library)
        front = Objects3D.face(a, width: G.width, height: G.height)
        back = Objects3D.face(b, width: G.width, height: G.height)
        leftPack = SCNCylinder(radius: 12, height: Self.tapeWidth)
        rightPack = SCNCylinder(radius: 12, height: Self.tapeWidth)

        // The moulded rim: the outline of the shell, hollow, as deep as the cassette.
        let outer = UIBezierPath(roundedRect: CGRect(x: -G.width / 2, y: -G.height / 2, width: G.width, height: G.height),
                                 cornerRadius: 3.2)
        let inner = UIBezierPath(roundedRect: CGRect(x: -G.width / 2 + 1.2, y: -G.height / 2 + 1.2,
                                                     width: G.width - 2.4, height: G.height - 2.4), cornerRadius: 2.2)
        outer.append(inner)
        outer.usesEvenOddFillRule = true
        let rimShape = SCNShape(path: outer, extrusionDepth: d - 0.2)
        let rimMat = Objects3D.plastic(shellColor.withAlphaComponent(1), roughness: 0.42)
        rimShape.materials = [rimMat, rimMat, rimMat]
        root.addChildNode(SCNNode(geometry: rimShape))

        front.position = SCNVector3(0, 0, Float(d / 2))
        back.position = SCNVector3(0, 0, Float(-d / 2))
        back.eulerAngles.y = .pi
        root.addChildNode(front)
        root.addChildNode(back)

        // The inside of each half: plain moulded plastic, seen through the other window.
        let innerColor = shellColor.withAlphaComponent(1)
        for (img, z, turn) in [(a, d / 2 - 0.05, true), (b, -(d / 2 - 0.05), false)] {
            let plane = SCNPlane(width: G.width, height: G.height)
            let m = Objects3D.plastic(innerColor, roughness: 0.6)
            m.transparent.contents = img
            m.transparencyMode = .aOne
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            plane.materials = [m]
            let n = SCNNode(geometry: plane)
            n.position = SCNVector3(0, 0, Float(z))
            if turn { n.eulerAngles.y = .pi }
            n.renderingOrder = 15
            root.addChildNode(n)
        }

        // Window glass, set back a little from each face.
        for z in [d / 2 - 0.9, -(d / 2 - 0.9)] {
            let glass = SCNShape(path: Objects3D.windowPath(), extrusionDepth: 0.4)
            glass.materials = [Objects3D.glass(0.08)]
            let n = SCNNode(geometry: glass)
            n.position = SCNVector3(0, 0, Float(z))
            n.renderingOrder = 30
            root.addChildNode(n)
        }

        // Tape packs on their hubs.
        let tapeMat = Objects3D.plastic(UIColor(red: 0.2, green: 0.12, blue: 0.08, alpha: 1), roughness: 0.3)
        for (pack, hub, c) in [(leftPack, leftHub, G.leftHub), (rightPack, rightHub, G.rightHub)] {
            pack.radialSegmentCount = 72
            pack.materials = [tapeMat]
            let packNode = SCNNode(geometry: pack)
            packNode.eulerAngles.x = .pi / 2
            packNode.position = Objects3D.point(c)
            root.addChildNode(packNode)
            hub.position = Objects3D.point(c)
            hub.addChildNode(Objects3D.hub())
            root.addChildNode(hub)
        }

        // The tape path: down from each pack round the corner guides, and across the front.
        let roller = Objects3D.plastic(UIColor(white: 0.92, alpha: 1), roughness: 0.3)
        for g in [G.leftGuide, G.rightGuide] {
            let cyl = SCNCylinder(radius: G.guideRadius, height: Self.tapeWidth + 1.2)
            cyl.materials = [roller]
            let n = SCNNode(geometry: cyl)
            n.eulerAngles.x = .pi / 2
            n.position = Objects3D.point(g)
            root.addChildNode(n)
        }
        let across = Objects3D.tapeStrip(from: CGPoint(x: G.leftGuide.x, y: G.tapeRunY),
                                         to: CGPoint(x: G.rightGuide.x, y: G.tapeRunY))
        root.addChildNode(across)
        for run in [leftRun, rightRun] { root.addChildNode(run) }

        // Felt pressure pad behind the head opening.
        let pad = SCNBox(width: 5, height: 1.2, length: Self.tapeWidth, chamferRadius: 0.2)
        pad.materials = [Objects3D.plastic(UIColor(red: 0.85, green: 0.8, blue: 0.7, alpha: 1), roughness: 0.95)]
        let padNode = SCNNode(geometry: pad)
        padNode.position = Objects3D.point(CGPoint(x: G.width / 2, y: G.tapeRunY - 1.4))
        root.addChildNode(padNode)

        // Edge details: the openings along the bottom edge and the write-protect tabs on top.
        let dark = Objects3D.plastic(UIColor(white: 0.04, alpha: 1), roughness: 0.9)
        let bottomY = Float(-G.height / 2)
        let holes: [(CGFloat, CGFloat)] = [(G.width / 2, 10), (40.6, 4.6), (59.8, 4.6), (31, 3.4), (69.4, 3.4)]
        for (x, w) in holes {
            let hole = SCNBox(width: w, height: 0.3, length: 6.5, chamferRadius: 0.1)
            hole.materials = [dark]
            let n = SCNNode(geometry: hole)
            n.position = SCNVector3(Float(x - G.width / 2), bottomY + 0.05, 0)
            root.addChildNode(n)
        }
        let topY = Float(G.height / 2)
        let tabs: [(CGFloat, Float)] = [(11.4, Float(-d / 2 + 2.6)), (G.width - 11.4, Float(d / 2 - 2.6))]
        for (x, z) in tabs {
            let tab = SCNBox(width: 4, height: 0.3, length: 3.2, chamferRadius: 0.1)
            tab.materials = [dark]
            let n = SCNNode(geometry: tab)
            n.position = SCNVector3(Float(x - G.width / 2), topY - 0.05, z)
            root.addChildNode(n)
        }

        let x = min(sideLength, max(0, tape.wound))
        wind(x: x, faceUp: tape.faceUp, leftAngle: 0, rightAngle: 0)
        facing(front: true)
    }

    /// Draw the half facing away first, so the near one (and its window) lies over it.
    func facing(front isFront: Bool) {
        front.renderingOrder = isFront ? 21 : 20
        back.renderingOrder = isFront ? 20 : 21
    }

    /// Size the packs for how far the tape is wound, and turn the hubs.
    func wind(x: Double, faceUp: Side, leftAngle: Double, rightAngle: Double) {
        // Looking at side A: on side A up, the right reel holds `x`; on side B up the left does.
        let leftAmount = faceUp == .a ? sideLength - x : x
        let rightAmount = sideLength - leftAmount
        if abs(x - lastX) > 0.5 || lastX < 0 {
            lastX = x
            leftPack.radius = CGFloat(G.packRadius(fraction: leftAmount / sideLength, minutesPerSide: minutes))
            rightPack.radius = CGFloat(G.packRadius(fraction: rightAmount / sideLength, minutesPerSide: minutes))
            leftRun.childNodes.forEach { $0.removeFromParentNode() }
            rightRun.childNodes.forEach { $0.removeFromParentNode() }
            let lt = G.tangentPoint(from: G.leftGuide, center: G.leftHub, radius: leftPack.radius, outerLeft: true)
            let rt = G.tangentPoint(from: G.rightGuide, center: G.rightHub, radius: rightPack.radius, outerLeft: false)
            leftRun.addChildNode(Objects3D.tapeStrip(from: lt, to: CGPoint(x: G.leftGuide.x - G.guideRadius, y: G.leftGuide.y)))
            rightRun.addChildNode(Objects3D.tapeStrip(from: rt, to: CGPoint(x: G.rightGuide.x + G.guideRadius, y: G.rightGuide.y)))
        }
        guard leftAngle.isFinite, rightAngle.isFinite else { return }
        // Angles are as seen on the face-up side; SceneKit turns anticlockwise for positive z.
        if faceUp == .a {
            leftHub.eulerAngles.z = Float(-leftAngle)
            rightHub.eulerAngles.z = Float(-rightAngle)
        } else {
            leftHub.eulerAngles.z = Float(rightAngle)
            rightHub.eulerAngles.z = Float(leftAngle)
        }
    }
}

// MARK: - Building blocks

enum Objects3D {
    // MARK: stages

    @MainActor
    static func cassetteStage(_ tape: Tape, library: TapeLibrary) -> ObjectStage.Model {
        let scene = baseScene()
        let rig = CassetteRig(tape: tape, library: library)
        rig.root.eulerAngles = SCNVector3(0.18, -0.42, 0)
        scene.rootNode.addChildNode(rig.root)
        let cam = camera(distance: 190)
        scene.rootNode.addChildNode(cam)
        return ObjectStage.Model(scene: scene, camera: cam, cassette: rig)
    }

    /// A Norelco-style case standing like a book, spine on the left: the J-card's front
    /// under the lid, its spine along the hinge side, the flap tucked behind the tape.
    @MainActor
    static func caseStage(_ tape: Tape, library: TapeLibrary) -> ObjectStage.Model {
        let scene = baseScene()
        let holder = SCNNode()
        let caseW: CGFloat = 69.6, caseH: CGFloat = 110.5, caseD: CGFloat = 17.2
        let wall: CGFloat = 1.3
        let cardH: CGFloat = 101.6, frontW: CGFloat = 63.5, spineW: CGFloat = 12.5, flapW: CGFloat = 15
        let left = -caseW / 2 + wall
        let frontZ = caseD / 2 - wall - 0.2
        let pal = library.palette(for: tape)

        // The J-card.
        let frontImg = library.originalImage(for: tape, "Front") ?? library.artwork(for: tape)
        let front = card(frontImg, fill: UIColor(pal.background), width: frontW, height: cardH)
        front.position = SCNVector3(Float(left + frontW / 2), 0, Float(frontZ))
        holder.addChildNode(front)

        let spineImg = rotatedClockwise(spineImage(tape, library: library))
        let spine = card(spineImg, fill: UIColor(pal.background), width: spineW, height: cardH)
        spine.eulerAngles.y = -.pi / 2
        spine.position = SCNVector3(Float(left), 0, Float(frontZ - spineW / 2))
        holder.addChildNode(spine)

        let flapImg = library.originalImage(for: tape, "Back")
        let flap = card(flapImg, fill: UIColor(pal.background), width: flapW, height: cardH)
        flap.eulerAngles.y = .pi
        flap.position = SCNVector3(Float(left + flapW / 2), 0, Float(frontZ - spineW))
        holder.addChildNode(flap)

        // The tape inside, standing on its end.
        let rig = CassetteRig(tape: tape, library: library)
        rig.root.eulerAngles.z = -.pi / 2
        rig.root.position = SCNVector3(Float(left + 0.6 + G.height / 2), 0, Float(frontZ - spineW / 2))
        holder.addChildNode(rig.root)

        // Hinge pins and the clear case around it all.
        let pinMat = glass(0.35)
        for y in [caseH / 2 - 6, -caseH / 2 + 6] {
            let pin = SCNCylinder(radius: 1.6, height: 4)
            pin.materials = [pinMat]
            let n = SCNNode(geometry: pin)
            n.position = SCNVector3(Float(-caseW / 2 + 0.8), Float(y), Float(caseD / 2 - 2))
            n.renderingOrder = 40
            holder.addChildNode(n)
        }
        let box = SCNBox(width: caseW, height: caseH, length: caseD, chamferRadius: 1.4)
        box.materials = [glass(0.1)]
        let shell = SCNNode(geometry: box)
        shell.renderingOrder = 40
        holder.addChildNode(shell)

        holder.eulerAngles = SCNVector3(0.12, 0.5, 0)
        scene.rootNode.addChildNode(holder)
        let cam = camera(distance: 270)
        scene.rootNode.addChildNode(cam)
        return ObjectStage.Model(scene: scene, camera: cam, cassette: rig)
    }

    // MARK: scene

    private static func baseScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = studioEnvironment()
        scene.lightingEnvironment.intensity = 1.25

        let key = SCNLight()
        key.type = .directional
        key.intensity = 900
        key.color = UIColor(white: 1, alpha: 1)
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.eulerAngles = SCNVector3(-0.7, -0.5, 0)
        scene.rootNode.addChildNode(keyNode)

        let fill = SCNLight()
        fill.type = .ambient
        fill.intensity = 220
        let fillNode = SCNNode()
        fillNode.light = fill
        scene.rootNode.addChildNode(fillNode)
        return scene
    }

    private static func camera(distance: Float) -> SCNNode {
        let cam = SCNCamera()
        cam.fieldOfView = 32
        cam.zNear = 1
        cam.zFar = 2000
        cam.wantsHDR = false
        let n = SCNNode()
        n.camera = cam
        n.position = SCNVector3(0, 0, distance)
        return n
    }

    /// A dark studio with two soft boxes, for reflections in plastic and glass.
    private static func studioEnvironment() -> UIImage {
        let size = CGSize(width: 512, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let g = ctx.cgContext
            let colors = [UIColor(white: 0.32, alpha: 1).cgColor, UIColor(white: 0.08, alpha: 1).cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            UIColor(white: 1, alpha: 0.95).setFill()
            UIBezierPath(roundedRect: CGRect(x: 60, y: 30, width: 120, height: 60), cornerRadius: 14).fill()
            UIColor(white: 1, alpha: 0.6).setFill()
            UIBezierPath(roundedRect: CGRect(x: 330, y: 50, width: 90, height: 40), cornerRadius: 12).fill()
        }
    }

    // MARK: materials

    static func plastic(_ color: UIColor, roughness: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = roughness
        m.metalness.contents = 0.0
        return m
    }

    static func glass(_ alpha: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(white: 1, alpha: alpha)
        m.roughness.contents = 0.06
        m.metalness.contents = 0.0
        m.blendMode = .alpha
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        return m
    }

    // MARK: geometry

    /// Cassette millimetres (origin top-left, y down) to scene space (centred, y up).
    static func point(_ p: CGPoint) -> SCNVector3 {
        SCNVector3(Float(p.x - G.width / 2), Float(G.height / 2 - p.y), 0)
    }

    static func windowPath() -> UIBezierPath {
        let p = UIBezierPath(roundedRect: CGRect(x: 25 - G.width / 2, y: G.height / 2 - 20.6 - 14, width: 50.4, height: 14),
                             cornerRadius: 7)
        for c in [G.leftHub, G.rightHub] {
            let q = point(c)
            p.append(UIBezierPath(ovalIn: CGRect(x: CGFloat(q.x) - 8.4, y: CGFloat(q.y) - 8.4, width: 16.8, height: 16.8)))
        }
        p.usesEvenOddFillRule = false
        return p
    }

    /// A printed face of the shell: a plane wearing the shell drawing, window cut out.
    static func face(_ image: UIImage?, width: CGFloat, height: CGFloat) -> SCNNode {
        let plane = SCNPlane(width: width, height: height)
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = image ?? UIColor.darkGray
        m.roughness.contents = 0.38
        m.metalness.contents = 0.0
        m.blendMode = .alpha
        m.writesToDepthBuffer = false
        plane.materials = [m]
        return SCNNode(geometry: plane)
    }

    /// Printed card stock: a thin board with the picture on its face.
    static func card(_ image: UIImage?, fill: UIColor, width: CGFloat, height: CGFloat) -> SCNNode {
        let box = SCNBox(width: width, height: height, length: 0.3, chamferRadius: 0)
        let face = SCNMaterial()
        face.lightingModel = .physicallyBased
        face.diffuse.contents = image ?? fill
        face.roughness.contents = 0.7
        let edge = plastic(UIColor(white: 0.93, alpha: 1), roughness: 0.9)
        // SCNBox: front, right, back, left, top, bottom.
        box.materials = [face, edge, edge, edge, edge, edge]
        return SCNNode(geometry: box)
    }

    /// A white hub with the six drive teeth in its hole.
    static func hub() -> SCNNode {
        let outer = UIBezierPath(ovalIn: CGRect(x: -G.hubRadius, y: -G.hubRadius, width: G.hubRadius * 2, height: G.hubRadius * 2))
        let hole = UIBezierPath()
        let r = G.spindleHoleRadius, tooth: CGFloat = 1.25, depth: CGFloat = 1.1
        let steps = 72
        for i in 0...steps {
            let a = CGFloat(i) / CGFloat(steps) * 2 * .pi
            // Six teeth: where the angle is near a multiple of 60°, the edge steps inwards.
            let nearest = (a / (.pi / 3)).rounded() * (.pi / 3)
            let rr = abs(a - nearest) * r < tooth / 2 ? r - depth : r
            let p = CGPoint(x: rr * cos(a), y: rr * sin(a))
            if i == 0 { hole.move(to: p) } else { hole.addLine(to: p) }
        }
        hole.close()
        outer.append(hole)
        outer.usesEvenOddFillRule = true
        let shape = SCNShape(path: outer, extrusionDepth: CassetteRig.tapeWidth + 1.6)
        shape.chamferRadius = 0.25
        let white = plastic(UIColor(white: 0.95, alpha: 1), roughness: 0.35)
        shape.materials = [white, white, white, white]
        // Clips that hold the tape's leader, two small dark slots in the hub's rim.
        let node = SCNNode(geometry: shape)
        for a in [CGFloat.pi * 0.25, CGFloat.pi * 1.25] {
            let slot = SCNBox(width: 2.2, height: 0.9, length: CassetteRig.tapeWidth + 1.7, chamferRadius: 0.1)
            slot.materials = [plastic(UIColor(white: 0.55, alpha: 1), roughness: 0.6)]
            let s = SCNNode(geometry: slot)
            s.position = SCNVector3(Float((G.hubRadius - 1.6) * cos(a)), Float((G.hubRadius - 1.6) * sin(a)), 0)
            s.eulerAngles.z = Float(a + .pi / 2)
            node.addChildNode(s)
        }
        return node
    }

    /// A length of tape between two points (cassette millimetres), on edge.
    static func tapeStrip(from a: CGPoint, to b: CGPoint) -> SCNNode {
        let pa = point(a), pb = point(b)
        let dx = pb.x - pa.x, dy = pb.y - pa.y
        let len = max(0.01, sqrt(dx * dx + dy * dy))
        let strip = SCNBox(width: CGFloat(len), height: 0.06, length: CassetteRig.tapeWidth, chamferRadius: 0)
        strip.materials = [plastic(UIColor(red: 0.24, green: 0.15, blue: 0.1, alpha: 1), roughness: 0.25)]
        let n = SCNNode(geometry: strip)
        n.position = SCNVector3((pa.x + pb.x) / 2, (pa.y + pb.y) / 2, 0)
        n.eulerAngles.z = atan2(dy, dx)
        return n
    }

    // MARK: textures

    /// One face of the shell exactly as the 2D cassette draws it (window left clear).
    @MainActor
    static func shellImage(_ tape: Tape, side: Side, library: TapeLibrary) -> UIImage? {
        let view = CassetteShell(tape: tape, side: side, artwork: library.artwork(for: tape),
                                 photo: tape.label == .photo ? library.originalImage(for: tape, "Medium") : nil,
                                 labelArt: tape.label == .original ? library.originalImage(for: tape, "Label") : nil,
                                 palette: library.palette(for: tape))
            .frame(width: G.width * 10, height: G.height * 10)
        let r = ImageRenderer(content: view)
        r.scale = 2
        r.isOpaque = false
        return r.uiImage
    }

    @MainActor
    static func spineImage(_ tape: Tape, library: TapeLibrary) -> UIImage? {
        if let scan = library.spineImage(for: tape) {
            return scan.size.height > scan.size.width ? rotatedClockwise(scan, counter: true) : scan
        }
        let view = SpineCard(tape: tape, width: 1016, height: 125)
            .frame(width: 1016, height: 125)
            .environment(library)
        let r = ImageRenderer(content: view)
        r.scale = 2
        return r.uiImage
    }

    /// Turn a picture a quarter turn (clockwise, or anticlockwise).
    static func rotatedClockwise(_ img: UIImage?, counter: Bool = false) -> UIImage? {
        guard let img else { return nil }
        let size = CGSize(width: img.size.height, height: img.size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = img.scale
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let g = ctx.cgContext
            g.translateBy(x: size.width / 2, y: size.height / 2)
            g.rotate(by: counter ? -.pi / 2 : .pi / 2)
            img.draw(in: CGRect(x: -img.size.width / 2, y: -img.size.height / 2, width: img.size.width, height: img.size.height))
        }
    }
}
