import SceneKit
import SwiftUI
import UIKit

// Real objects in 3D, built to the millimetre: the Compact Cassette (IEC 60094) and the
// clear Norelco case it lives in, with its J-card folded inside. The faces are the same
// printed shells, cards and labels the rest of Spindle draws, wrapped onto real geometry
// with moulded, slightly textured plastic, paper stock and clear polystyrene, lit like a
// desk under a window and casting soft shadows on the table.

private typealias G = CassetteGeometry

// MARK: - Stage

/// Where the cassette is: in its case, or taken out to look at.
enum ExploreMode: Equatable {
    case packed, out
}

/// A position and an orientation, animated separately so turns stay rigid.
struct Pose {
    var position: SCNVector3
    var orientation: SCNQuaternion

    init(position: SCNVector3, orientation: SCNQuaternion = SCNQuaternion(0, 0, 0, 1)) {
        self.position = position
        self.orientation = orientation
    }

    init(_ m: SCNMatrix4) {
        let n = SCNNode()
        n.transform = m
        position = n.position
        orientation = n.orientation
    }

    /// Standing at `eye`, looking at `target`.
    static func looking(from eye: SCNVector3, at target: SCNVector3) -> Pose {
        let n = SCNNode()
        n.position = eye
        n.look(at: target)
        return Pose(position: n.position, orientation: n.orientation)
    }

    func apply(to node: SCNNode) {
        node.position = position
        node.orientation = orientation
    }
}

/// A SceneKit view with soft light, a shadow on the table, a turntable camera and a
/// per-frame update that keeps the reels in step with the deck. Taps say what was
/// touched: "cassette", "jcard" or "case". Tapping the cassette once it's out turns it over.
struct ObjectStage: UIViewRepresentable {
    final class Model {
        let scene: SCNScene
        let camera: SCNNode
        let cassette: CassetteRig
        let box: CaseRig?
        init(scene: SCNScene, camera: SCNNode, cassette: CassetteRig, box: CaseRig?) {
            self.scene = scene
            self.camera = camera
            self.cassette = cassette
            self.box = box
        }
    }

    let model: Model
    let deck: DeckController
    var mode: ExploreMode = .packed
    var onTap: (String) -> Void = { _ in }
    @Environment(\.stageLook) private var env

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero)
        v.backgroundColor = .clear
        v.isOpaque = false
        v.antialiasingMode = .multisampling4X
        v.isJitteringEnabled = true
        v.preferredFramesPerSecond = 60
        v.rendersContinuously = false
        v.allowsCameraControl = true
        let c = v.defaultCameraController
        c.interactionMode = .orbitTurntable
        c.inertiaEnabled = true
        c.maximumVerticalAngle = 70
        c.minimumVerticalAngle = -8
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        v.addGestureRecognizer(tap)
        Objects3D.apply(env, to: model.scene)
        context.coordinator.attach(v, model: model, deck: deck, mode: mode, onTap: onTap)
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        Objects3D.apply(env, to: model.scene)
        context.coordinator.attach(v, model: model, deck: deck, mode: mode, onTap: onTap)
    }

    static func dismantleUIView(_ v: SCNView, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class Coordinator: NSObject {
        private weak var view: SCNView?
        private var model: Model?
        private weak var deck: DeckController?
        private var link: CADisplayLink?
        private var onTap: (String) -> Void = { _ in }
        private var mode: ExploreMode = .packed
        /// Bumped by every new move, so the steps of an older one stop.
        private var run = 0

        func attach(_ v: SCNView, model: Model, deck: DeckController, mode: ExploreMode,
                    onTap: @escaping (String) -> Void) {
            view = v
            self.deck = deck
            self.onTap = onTap
            if self.model !== model {
                self.model = model
                v.scene = model.scene
                v.pointOfView = model.camera
                v.defaultCameraController.target = SCNVector3Zero
                self.mode = mode
                place(mode, animated: false)
            } else if mode != self.mode {
                self.mode = mode
                place(mode, animated: true)
            }
            guard link == nil else { return }
            let proxy = StageLinkProxy { [weak self] in self?.frame() }
            let l = CADisplayLink(target: proxy, selector: #selector(StageLinkProxy.step))
            // The scene only follows the deck: 60 a second at most, never ProMotion's 120.
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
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

        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard let view, let model else { return }
            let hits = view.hitTest(g.location(in: view), options: [
                SCNHitTestOption.searchMode: SCNHitTestSearchMode.all.rawValue,
                SCNHitTestOption.ignoreHiddenNodes: true,
            ])
            guard let thing = Self.firstThing(in: hits) else { return }
            if thing == "cassette", mode == .out || model.box == nil {
                turnOver()
                return
            }
            onTap(thing)
        }

        /// The nearest named thing hit, looking straight through clear plastic.
        private static func firstThing(in hits: [SCNHitTestResult]) -> String? {
            for h in hits {
                var n: SCNNode? = h.node
                while let node = n {
                    if node.name == "glass" { break }
                    if let name = node.name, ["cassette", "jcard", "case"].contains(name) { return name }
                    n = node.parent
                }
            }
            return nil
        }

        private func turnOver() {
            guard let rig = model?.cassette.root, rig.action(forKey: "turn") == nil else { return }
            let turn = SCNAction.rotate(by: .pi, around: SCNVector3(0, 1, 0), duration: 0.7)
            turn.timingMode = .easeInEaseOut
            rig.runAction(turn, forKey: "turn")
        }

        /// Open the case and lift the tape out to look at, or put it back and close the lid.
        private func place(_ mode: ExploreMode, animated: Bool) {
            guard let model, let box = model.box else { return }
            run += 1
            let token = run
            let rig = model.cassette.root
            let cam = model.camera
            rig.removeAction(forKey: "turn")
            view?.defaultCameraController.target = SCNVector3Zero

            guard animated else {
                SCNTransaction.begin()
                SCNTransaction.disableActions = true
                switch mode {
                case .packed:
                    box.lid.eulerAngles.y = 0
                    box.holder.position = SCNVector3Zero
                    box.holder.opacity = 1
                    box.holder.isHidden = false
                    box.packed.apply(to: rig)
                    box.cameraPacked.apply(to: cam)
                case .out:
                    box.lid.eulerAngles.y = box.openAngle
                    box.holder.position = box.away
                    box.holder.opacity = 0
                    box.holder.isHidden = true
                    Pose(position: SCNVector3Zero).apply(to: rig)
                    box.cameraOut.apply(to: cam)
                }
                SCNTransaction.commit()
                return
            }

            box.holder.isHidden = false
            switch mode {
            case .out:
                // The lid swings open, the tape lifts out of the tray, then turns to face you
                // while the case is put aside.
                step(0.5, token, {
                    box.lid.eulerAngles.y = box.openAngle
                }, then: {
                    self.step(0.45, token, {
                        box.lifted.apply(to: rig)
                    }, then: {
                        self.step(0.85, token, {
                            Pose(position: SCNVector3Zero).apply(to: rig)
                            box.holder.position = box.away
                            box.holder.opacity = 0
                            box.cameraOut.apply(to: cam)
                        }, then: {
                            box.holder.isHidden = true
                        })
                    })
                })
            case .packed:
                step(0.75, token, {
                    box.holder.position = SCNVector3Zero
                    box.holder.opacity = 1
                    box.lid.eulerAngles.y = box.openAngle
                    box.lifted.apply(to: rig)
                    box.cameraPacked.apply(to: cam)
                }, then: {
                    self.step(0.4, token, {
                        box.packed.apply(to: rig)
                    }, then: {
                        self.step(0.45, token, {
                            box.lid.eulerAngles.y = 0
                        })
                    })
                })
            }
        }

        private func step(_ duration: Double, _ token: Int, _ changes: () -> Void, then next: (() -> Void)? = nil) {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = duration
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            SCNTransaction.completionBlock = { [weak self] in
                DispatchQueue.main.async {
                    guard let self, self.run == token else { return }
                    next?()
                }
            }
            changes()
            SCNTransaction.commit()
        }
    }
}

final class StageLinkProxy: NSObject {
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
        let opacity = CGFloat(tape.shell.opacity)
        let d = Self.depth

        // The two halves: side A towards +z, side B towards -z, each with its window clear.
        let a = Objects3D.shellImage(tape, side: .a, library: library)
        let b = Objects3D.shellImage(tape, side: .b, library: library)
        front = Objects3D.face(a, width: G.width, height: G.height)
        back = Objects3D.face(b, width: G.width, height: G.height)
        leftPack = SCNCylinder(radius: 12, height: Self.tapeWidth)
        rightPack = SCNCylinder(radius: 12, height: Self.tapeWidth)
        root.name = "cassette"

        // The moulded rim: the outline of the shell, hollow, as deep as the cassette, its
        // edges softened the way injection moulding leaves them.
        let outer = UIBezierPath(roundedRect: CGRect(x: -G.width / 2, y: -G.height / 2, width: G.width, height: G.height),
                                 cornerRadius: 3.2)
        let inner = UIBezierPath(roundedRect: CGRect(x: -G.width / 2 + 1.2, y: -G.height / 2 + 1.2,
                                                     width: G.width - 2.4, height: G.height - 2.4), cornerRadius: 2.2)
        outer.append(inner)
        outer.usesEvenOddFillRule = true
        let rimShape = SCNShape(path: outer, extrusionDepth: d - 0.1)
        rimShape.chamferRadius = 0.5
        rimShape.chamferMode = .both
        // The rim takes the shell's finish (Studio): its roughness, and a frosted or smoked tone.
        let finish = tape.shellFinish
        var rimColor = shellColor.withAlphaComponent(opacity < 0.95 ? max(0.4, opacity) : 1)
        if finish == .frosted { rimColor = UIColor(Color(uiColor: rimColor).mix(.white, 0.25)) }
        if finish == .smoked { rimColor = UIColor(Color(uiColor: rimColor).mix(.black, 0.3)) }
        let rimMat = Objects3D.moulded(rimColor, roughness: finish?.roughness ?? 0.55)
        if opacity < 0.95 {
            rimMat.blendMode = .alpha
            rimMat.transparencyMode = .dualLayer
            rimMat.writesToDepthBuffer = false
        }
        rimShape.materials = [rimMat, rimMat, rimMat, rimMat]
        let rimNode = SCNNode(geometry: rimShape)
        if opacity < 0.95 { rimNode.renderingOrder = 22 }
        root.addChildNode(rimNode)

        // The printed faces sit just inside the rim's softened edge.
        front.position = SCNVector3(0, 0, Float(d / 2 - 0.12))
        back.position = SCNVector3(0, 0, Float(-(d / 2 - 0.12)))
        back.eulerAngles.y = .pi
        root.addChildNode(front)
        root.addChildNode(back)

        // The inside of each half: plain moulded plastic, seen through the other window.
        for (img, z, turn) in [(a, d / 2 - 1.1, true), (b, -(d / 2 - 1.1), false)] {
            let plane = SCNPlane(width: G.width - 1.2, height: G.height - 1.2)
            let m = Objects3D.moulded(shellColor.withAlphaComponent(1), roughness: 0.7)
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

        // Window glass, set back a little from each face: nearly invisible, with a faint
        // milky sheen where the light catches it.
        for z in [d / 2 - 0.9, -(d / 2 - 0.9)] {
            let glass = SCNShape(path: Objects3D.windowPath(), extrusionDepth: 0.4)
            glass.materials = [Objects3D.clearPlastic(0.06, roughness: 0.18)]
            let n = SCNNode(geometry: glass)
            n.position = SCNVector3(0, 0, Float(z))
            n.renderingOrder = 30
            n.castsShadow = false
            root.addChildNode(n)
        }

        // Tape packs on their hubs: satin oxide edges.
        let tapeMat = Objects3D.moulded(tape.look?.ribbon?.uiColor ?? UIColor(red: 0.16, green: 0.1, blue: 0.07, alpha: 1), roughness: 0.48)
        for (pack, hub, c) in [(leftPack, leftHub, G.leftHub), (rightPack, rightHub, G.rightHub)] {
            pack.radialSegmentCount = 72
            pack.materials = [tapeMat]
            let packNode = SCNNode(geometry: pack)
            packNode.eulerAngles.x = .pi / 2
            packNode.position = Objects3D.point(c)
            root.addChildNode(packNode)
            hub.position = Objects3D.point(c)
            hub.addChildNode(Objects3D.hub(tape.hubs?.uiColor ?? UIColor(white: 0.93, alpha: 1)))
            root.addChildNode(hub)
        }

        // The tape path: down from each pack round the corner guides, and across the front.
        let roller = Objects3D.moulded(UIColor(white: 0.9, alpha: 1), roughness: 0.45)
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

        // Felt pressure pad on its little spring, behind the head opening.
        let pad = SCNBox(width: 5, height: 1.2, length: Self.tapeWidth, chamferRadius: 0.2)
        pad.materials = [Objects3D.moulded(UIColor(red: 0.83, green: 0.78, blue: 0.68, alpha: 1), roughness: 0.98)]
        let padNode = SCNNode(geometry: pad)
        padNode.position = Objects3D.point(CGPoint(x: G.width / 2, y: G.tapeRunY - 1.4))
        root.addChildNode(padNode)
        let spring = SCNBox(width: 6.5, height: 0.25, length: Self.tapeWidth - 0.6, chamferRadius: 0)
        spring.materials = [Objects3D.metal(UIColor(white: 0.7, alpha: 1))]
        let springNode = SCNNode(geometry: spring)
        springNode.position = Objects3D.point(CGPoint(x: G.width / 2, y: G.tapeRunY - 2.6))
        root.addChildNode(springNode)

        // Edge details: the openings along the bottom edge and the write-protect tabs on top.
        let dark = Objects3D.moulded(UIColor(white: 0.03, alpha: 1), roughness: 0.92)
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
        // Called every frame: change the scene only when the facing changes, so SceneKit
        // isn't asked to draw again while nothing moves.
        guard isFront != shownFront else { return }
        shownFront = isFront
        front.renderingOrder = isFront ? 21 : 20
        back.renderingOrder = isFront ? 20 : 21
    }
    private var shownFront: Bool?
    private var shownAngles: [Float] = []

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
        let angles: [Float] = faceUp == .a ? [Float(-leftAngle), Float(-rightAngle)] : [Float(rightAngle), Float(leftAngle)]
        guard angles != shownAngles else { return }
        shownAngles = angles
        leftHub.eulerAngles.z = angles[0]
        rightHub.eulerAngles.z = angles[1]
    }
}

// MARK: - Case

/// A clear Norelco case standing like a book, spine on the left. The lid (front, spine
/// wall and ends, holding the J-card) swings open on its hinge; the tray (back, the
/// lip on the open side and the two spindle posts) holds the tape and the J-card's flap.
final class CaseRig {
    let holder = SCNNode()
    let lid = SCNNode()
    /// Where the cassette sits in the tray, and lifted just out of it (scene space).
    var packed = Pose(position: SCNVector3Zero)
    var lifted = Pose(position: SCNVector3Zero)
    /// Close enough for the case to fill about nine tenths of the height it's given.
    let cameraPacked = Pose.looking(from: SCNVector3(0, 27, 240), at: SCNVector3Zero)
    let cameraOut = Pose.looking(from: SCNVector3(0, 26, 212), at: SCNVector3Zero)
    /// How far the lid opens, and where the case goes while the tape is out.
    let openAngle: Float = -1.95
    let away = SCNVector3(-40, -30, -320)

    static let width: CGFloat = 69.6, height: CGFloat = 110.5, depth: CGFloat = 17.2

    @MainActor
    init(tape: Tape, library: TapeLibrary, cassette rig: CassetteRig, scene: SCNScene) {
        let W = Self.width, H = Self.height, D = Self.depth
        let wall: CGFloat = 1.1
        let cardH: CGFloat = 101.6, frontW: CGFloat = 63.5, spineW: CGFloat = 12.5, flapW: CGFloat = 15
        let pal = library.palette(for: tape)
        let paper = UIColor(pal.background)
        holder.name = "case"

        // The hinge runs up the back of the spine edge; the lid hangs from it.
        let hinge = SCNVector3(Float(-W / 2 + 0.8), 0, Float(-D / 2 + 1.8))
        lid.position = hinge
        holder.addChildNode(lid)
        func inLid(_ n: SCNNode, _ p: SCNVector3) {
            n.position = SCNVector3(p.x - hinge.x, p.y - hinge.y, p.z - hinge.z)
            lid.addChildNode(n)
        }
        func inTray(_ n: SCNNode, _ p: SCNVector3) {
            n.position = p
            holder.addChildNode(n)
        }

        // Clear polystyrene: thin flat plates are nearly invisible; walls, seen edge-on,
        // read as a brighter, faintly green line.
        let plate = Objects3D.clearPlastic(0.05, roughness: 0.1)
        let edge = Objects3D.clearPlastic(0.2, roughness: 0.14, tint: UIColor(red: 0.88, green: 0.96, blue: 0.93, alpha: 1))
        func slab(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ m: SCNMaterial) -> SCNNode {
            let box = SCNBox(width: w, height: h, length: l, chamferRadius: 0.35)
            box.materials = [m]
            let n = SCNNode(geometry: box)
            n.name = "glass"
            n.renderingOrder = 40
            n.castsShadow = false
            return n
        }

        // Lid: front, spine wall, and the front part of each end. Clear as usual, or in the
        // case plastic chosen for the tape (Studio), apart from the tray below.
        let (lidPlate, lidEdge): (SCNMaterial, SCNMaterial) = {
            switch tape.look?.casePlastic ?? .clear {
            case .clear:
                return (plate, edge)
            case .smoke:
                let m = Objects3D.clearPlastic(0.38, roughness: 0.12, tint: UIColor(white: 0.16, alpha: 1))
                return (m, Objects3D.clearPlastic(0.5, roughness: 0.12, tint: UIColor(white: 0.16, alpha: 1)))
            case .tinted:
                let c = UIColor(Color(hexString: tape.look?.caseTint) ?? Color(red: 0.25, green: 0.45, blue: 0.8))
                return (Objects3D.clearPlastic(0.3, roughness: 0.12, tint: c), Objects3D.clearPlastic(0.45, roughness: 0.12, tint: c))
            case .frosted:
                let m = Objects3D.clearPlastic(0.42, roughness: 0.62, tint: UIColor(white: 0.96, alpha: 1))
                return (m, Objects3D.clearPlastic(0.5, roughness: 0.6, tint: UIColor(white: 0.96, alpha: 1)))
            }
        }()
        inLid(slab(W, H, wall, lidPlate), SCNVector3(0, 0, Float(D / 2 - wall / 2)))
        inLid(slab(wall, H, D - wall, lidEdge), SCNVector3(Float(-W / 2 + wall / 2), 0, Float(-wall / 2)))
        let lidEnd = D * 0.55
        for y in [H / 2 - wall / 2, -(H / 2 - wall / 2)] {
            inLid(slab(W - wall, wall, lidEnd, lidEdge), SCNVector3(Float(wall / 2), Float(y), Float(D / 2 - lidEnd / 2)))
        }
        // Hinge knuckles.
        for y in [H / 2 - 7, H / 2 - 21, -(H / 2 - 21), -(H / 2 - 7)] {
            let k = SCNCylinder(radius: 1.5, height: 7)
            k.materials = [lidEdge]
            let n = SCNNode(geometry: k)
            n.name = "glass"
            n.renderingOrder = 41
            n.castsShadow = false
            inLid(n, SCNVector3(hinge.x, Float(y), hinge.z))
        }

        // Tray: back, the lip on the open side, the back part of each end, and the posts.
        // Clear as usual, or moulded in smoke, black or a colour (Studio).
        let (trayPlate, trayEdge): (SCNMaterial, SCNMaterial) = {
            switch tape.look?.tray ?? .clear {
            case .clear:
                return (plate, edge)
            case .smoke:
                let smoke = Objects3D.clearPlastic(0.55, roughness: 0.12, tint: UIColor(white: 0.18, alpha: 1))
                return (smoke, smoke)
            case .black:
                let black = Objects3D.plastic(UIColor(white: 0.06, alpha: 1), roughness: 0.35)
                return (black, black)
            case .colour:
                let c = UIColor(Color(hexString: tape.look?.trayColor) ?? Color(red: 0.85, green: 0.25, blue: 0.2))
                let m = Objects3D.plastic(c, roughness: 0.35)
                return (m, m)
            }
        }()
        inTray(slab(W, H, wall, trayPlate), SCNVector3(0, 0, Float(-D / 2 + wall / 2)))
        let trayDepth = D - lidEnd
        inTray(slab(wall, H - 2 * wall, trayDepth, trayEdge),
               SCNVector3(Float(W / 2 - wall / 2), 0, Float(-D / 2 + trayDepth / 2)))
        for y in [H / 2 - wall / 2, -(H / 2 - wall / 2)] {
            inTray(slab(W - wall, wall, trayDepth, trayEdge), SCNVector3(Float(wall / 2), Float(y), Float(-D / 2 + trayDepth / 2)))
        }

        // The J-card: its front under the lid, the spine against the spine wall, the flap
        // behind the tape against the tray.
        let left = -W / 2 + wall
        let frontZ = D / 2 - wall - 0.25
        let frontCard = Objects3D.card(Objects3D.jcardFrontImage(tape, library: library), fill: paper,
                                       width: frontW, height: cardH)
        frontCard.name = "jcard"
        inLid(frontCard, SCNVector3(Float(left + 0.4 + frontW / 2), 0, Float(frontZ)))
        let spine = Objects3D.card(Objects3D.rotatedClockwise(Objects3D.spineImage(tape, library: library)), fill: paper,
                                   width: spineW, height: cardH)
        spine.name = "jcard"
        spine.eulerAngles.y = -.pi / 2
        inLid(spine, SCNVector3(Float(left + 0.25), 0, Float(frontZ - spineW / 2)))
        // The flap: the original's back panel where there is one, else the tape's own back
        // panel, printed with its songs and details.
        let flap = Objects3D.card(library.originalImage(for: tape, "Back") ?? Objects3D.backPanelImage(tape),
                                  fill: paper, width: flapW, height: cardH)
        flap.eulerAngles.y = .pi
        inTray(flap, SCNVector3(Float(left + 0.4 + flapW / 2), 0, Float(-D / 2 + wall + 0.3)))

        // The tape, standing on its end in the tray.
        let tapeZ = (frontZ - 0.3 + (-D / 2 + wall + 0.6)) / 2
        let tapeX = left + 1.2 + G.height / 2
        rig.root.eulerAngles = SCNVector3(0, 0, -Float.pi / 2)
        rig.root.position = SCNVector3(Float(tapeX), 0, Float(tapeZ))

        // Spindle posts reaching from the tray into the hubs.
        for c in [G.leftHub, G.rightHub] {
            let q = Objects3D.point(c)
            // A quarter turn clockwise: (x, y) → (y, -x).
            let p = SCNVector3(Float(tapeX) + q.y, -q.x, 0)
            let len = tapeZ - (-D / 2 + wall) + 1.5
            let post = SCNCylinder(radius: 3.4, height: len)
            post.materials = [edge]
            let n = SCNNode(geometry: post)
            n.name = "glass"
            n.renderingOrder = 41
            n.castsShadow = false
            n.eulerAngles.x = .pi / 2
            inTray(n, SCNVector3(p.x, p.y, Float(-D / 2 + wall + len / 2)))
        }

        // Stand it on the table, turned a little to show the spine, and note where the
        // tape sits in it (and just out of it) in scene space.
        holder.eulerAngles = SCNVector3(0.06, 0.45, 0)
        scene.rootNode.addChildNode(holder)
        packed = Pose(holder.convertTransform(rig.root.transform, to: nil))
        let rest = rig.root.position
        rig.root.position = SCNVector3(rest.x, rest.y, rest.z + 36)
        lifted = Pose(holder.convertTransform(rig.root.transform, to: nil))
        rig.root.position = rest
        scene.rootNode.addChildNode(rig.root)
        packed.apply(to: rig.root)
    }
}

// MARK: - Building blocks

enum Objects3D {
    // MARK: stages

    /// The tape in its case, ready to be opened.
    @MainActor
    static func caseStage(_ tape: Tape, library: TapeLibrary) -> ObjectStage.Model {
        let scene = baseScene(floorY: -Float(CaseRig.height / 2) - 4)
        let rig = CassetteRig(tape: tape, library: library)
        let box = CaseRig(tape: tape, library: library, cassette: rig, scene: scene)
        let cam = camera()
        box.cameraPacked.apply(to: cam)
        scene.rootNode.addChildNode(cam)
        return ObjectStage.Model(scene: scene, camera: cam, cassette: rig, box: box)
    }

    // MARK: scene

    /// A desk by a window: a soft, low-contrast room for reflections, a warm key light
    /// with a soft shadow, a cool fill, and an invisible table that only takes shadows.
    /// Its lights are named so a room (SpindleEnvironment) can set them: Objects3D.apply.
    static func baseScene(floorY: Float) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = roomEnvironment()
        scene.lightingEnvironment.intensity = 0.95

        let key = SCNLight()
        key.type = .directional
        key.intensity = 820
        key.color = UIColor(red: 1, green: 0.96, blue: 0.9, alpha: 1)
        key.castsShadow = true
        key.shadowMode = .deferred
        key.shadowColor = UIColor(white: 0, alpha: 0.42)
        key.shadowRadius = 14
        key.shadowSampleCount = 24
        key.shadowMapSize = CGSize(width: 2048, height: 2048)
        // Enough bias that moving surfaces don't streak with shadow acne.
        key.shadowBias = 5
        key.automaticallyAdjustsShadowProjection = false
        key.orthographicScale = 300
        key.zNear = 1
        key.zFar = 1600
        let keyNode = SCNNode()
        keyNode.name = "spindle.key"
        keyNode.light = key
        keyNode.position = SCNVector3(-180, 420, 260)
        keyNode.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(keyNode)

        let rim = SCNLight()
        rim.type = .directional
        rim.intensity = 260
        rim.color = UIColor(red: 0.85, green: 0.9, blue: 1, alpha: 1)
        let rimNode = SCNNode()
        rimNode.name = "spindle.rim"
        rimNode.light = rim
        rimNode.position = SCNVector3(220, 160, -260)
        rimNode.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(rimNode)

        let fill = SCNLight()
        fill.type = .ambient
        fill.intensity = 110
        fill.color = UIColor(red: 0.92, green: 0.94, blue: 1, alpha: 1)
        let fillNode = SCNNode()
        fillNode.name = "spindle.fill"
        fillNode.light = fill
        scene.rootNode.addChildNode(fillNode)

        let table = SCNPlane(width: 1400, height: 1400)
        let shadowOnly = SCNMaterial()
        shadowOnly.lightingModel = .shadowOnly
        table.materials = [shadowOnly]
        let tableNode = SCNNode(geometry: table)
        tableNode.eulerAngles.x = -.pi / 2
        tableNode.position = SCNVector3(0, floorY, 0)
        tableNode.castsShadow = false
        scene.rootNode.addChildNode(tableNode)
        return scene
    }

    /// A camera with a normal lens's perspective and soft contact shadows in the corners.
    static func camera(fieldOfView: CGFloat = 30, occlusion: Bool = true) -> SCNNode {
        let cam = SCNCamera()
        cam.fieldOfView = fieldOfView
        cam.zNear = 1
        cam.zFar = 3000
        cam.wantsHDR = false
        cam.screenSpaceAmbientOcclusionIntensity = occlusion ? 0.8 : 0
        cam.screenSpaceAmbientOcclusionRadius = 5
        cam.screenSpaceAmbientOcclusionBias = 0.03
        let n = SCNNode()
        n.camera = cam
        return n
    }

    /// The room the light comes from (an equirectangular map): dim warm walls, a large
    /// soft window up to the left, a smaller one to the right, a darker floor.
    private static let roomImage: UIImage = {
        let size = CGSize(width: 1024, height: 512)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let g = ctx.cgContext
            let space = CGColorSpaceCreateDeviceRGB()
            let walls = [UIColor(red: 0.42, green: 0.4, blue: 0.38, alpha: 1).cgColor,
                         UIColor(red: 0.3, green: 0.28, blue: 0.26, alpha: 1).cgColor,
                         UIColor(red: 0.1, green: 0.09, blue: 0.085, alpha: 1).cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: space, colors: walls, locations: [0, 0.48, 1]) {
                g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            func glow(_ c: CGPoint, _ r: CGFloat, _ color: UIColor) {
                let cols = [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray
                if let grad = CGGradient(colorsSpace: space, colors: cols, locations: [0, 1]) {
                    g.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [])
                }
            }
            glow(CGPoint(x: 300, y: 150), 190, UIColor(white: 1, alpha: 0.95))
            glow(CGPoint(x: 760, y: 175), 120, UIColor(red: 0.9, green: 0.94, blue: 1, alpha: 0.5))
            glow(CGPoint(x: 512, y: 40), 260, UIColor(red: 1, green: 0.93, blue: 0.82, alpha: 0.25))
        }
    }()

    private static func roomEnvironment() -> UIImage { roomImage }

    // MARK: materials

    /// Mipmapped, anisotropic sampling, so printing and texture seen small or at an
    /// angle stay steady instead of shimmering into lines as things move.
    static func smooth(_ m: SCNMaterial) {
        for p in [m.diffuse, m.normal, m.roughness] {
            p.mipFilter = .linear
            p.minificationFilter = .linear
            p.magnificationFilter = .linear
            p.maxAnisotropy = 8
        }
    }

    static func plastic(_ color: UIColor, roughness: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = roughness
        m.metalness.contents = 0.0
        return m
    }

    /// Injection-moulded plastic: satin, with the faint stipple of the mould on it, so
    /// highlights break up softly instead of sliding across like on a render.
    static func moulded(_ color: Any, roughness: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.metalness.contents = 0.0
        m.roughness.contents = roughnessMap(roughness)
        m.roughness.wrapS = .repeat
        m.roughness.wrapT = .repeat
        m.roughness.contentsTransform = SCNMatrix4MakeScale(6, 4, 1)
        m.normal.contents = stipple
        m.normal.intensity = 0.35
        m.normal.wrapS = .repeat
        m.normal.wrapT = .repeat
        m.normal.contentsTransform = SCNMatrix4MakeScale(14, 9, 1)
        smooth(m)
        return m
    }

    /// Planed pine for the crate: long wavy grain over a warm brown.
    static let woodImage: UIImage = {
        let size = CGSize(width: 512, height: 512)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let g = ctx.cgContext
            let space = CGColorSpaceCreateDeviceRGB()
            let tones = [UIColor(red: 0.52, green: 0.35, blue: 0.2, alpha: 1).cgColor,
                         UIColor(red: 0.44, green: 0.28, blue: 0.15, alpha: 1).cgColor,
                         UIColor(red: 0.5, green: 0.33, blue: 0.19, alpha: 1).cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: space, colors: tones, locations: [0, 0.55, 1]) {
                g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            var seed: UInt32 = 0x1B87_3593
            func rnd() -> CGFloat {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                return CGFloat(seed >> 8) / CGFloat(1 << 24)
            }
            for n in 0..<150 {
                let y = CGFloat(n) * size.height / 150 + rnd() * 2
                let path = UIBezierPath()
                path.move(to: CGPoint(x: 0, y: y))
                let phase = rnd() * 6, amp = 0.6 + rnd() * 2.2
                var x: CGFloat = 0
                while x < size.width {
                    x += 16
                    path.addLine(to: CGPoint(x: x, y: y + sin(x / 60 + phase) * amp))
                }
                UIColor(red: 0.22, green: 0.12, blue: 0.05, alpha: 0.06 + rnd() * 0.16).setStroke()
                path.lineWidth = 0.6 + rnd() * 1.4
                path.stroke()
            }
        }
    }()

    static func wood() -> SCNMaterial {
        let m = moulded(woodImage, roughness: 0.74)
        m.normal.intensity = 0.25
        // The room's wood replaces the drawn pine (Objects3D.apply).
        m.name = woodMaterialName
        return m
    }

    static func metal(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = 0.35
        m.metalness.contents = 1.0
        return m
    }

    /// Clear polystyrene.
    static func clearPlastic(_ alpha: CGFloat, roughness: CGFloat,
                             tint: UIColor = UIColor(red: 0.95, green: 0.98, blue: 0.98, alpha: 1)) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = tint.withAlphaComponent(alpha)
        m.roughness.contents = roughness
        m.metalness.contents = 0.0
        m.blendMode = .alpha
        m.transparencyMode = .dualLayer
        m.writesToDepthBuffer = false
        m.normal.contents = stipple
        m.normal.intensity = 0.08
        m.normal.wrapS = .repeat
        m.normal.wrapT = .repeat
        m.normal.contentsTransform = SCNMatrix4MakeScale(3, 3, 1)
        // The room keeps clear plastic from glaring on a light table (Objects3D.apply).
        m.name = clearMaterialName
        m.multiply.contents = UIColor(white: clearPlasticLevel, alpha: 1)
        smooth(m)
        return m
    }

    /// Kept for anything still asking for plain glass.
    static func glass(_ alpha: CGFloat) -> SCNMaterial { clearPlastic(alpha, roughness: 0.1) }

    /// A fine bumpy normal map, like the frosting a mould leaves (and the tooth of paper).
    static let stipple: UIImage = {
        let n = 256
        var seed: UInt32 = 0x2545_F491
        var h = [Float](repeating: 0, count: n * n)
        for i in 0..<(n * n) {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            h[i] = Float(seed >> 8) / Float(1 << 24)
        }
        // Soften the noise twice so the bumps are a few pixels across.
        for _ in 0..<2 {
            var o = h
            for y in 0..<n {
                for x in 0..<n {
                    var s: Float = 0
                    for dy in -1...1 { for dx in -1...1 { s += h[((y + dy + n) % n) * n + (x + dx + n) % n] } }
                    o[y * n + x] = s / 9
                }
            }
            h = o
        }
        var px = [UInt8](repeating: 255, count: n * n * 4)
        let strength: Float = 6
        for y in 0..<n {
            for x in 0..<n {
                let dx = h[y * n + (x + 1) % n] - h[y * n + (x - 1 + n) % n]
                let dy = h[((y + 1) % n) * n + x] - h[((y - 1 + n) % n) * n + x]
                var nx = -dx * strength, ny = -dy * strength
                var nz: Float = 1
                let len = (nx * nx + ny * ny + nz * nz).squareRoot()
                nx /= len; ny /= len; nz /= len
                let i = (y * n + x) * 4
                px[i] = UInt8(max(0, min(255, (nx * 0.5 + 0.5) * 255)))
                px[i + 1] = UInt8(max(0, min(255, (ny * 0.5 + 0.5) * 255)))
                px[i + 2] = UInt8(max(0, min(255, (nz * 0.5 + 0.5) * 255)))
            }
        }
        return Objects3D.image(px, n) ?? UIImage()
    }()

    /// Roughness that varies a little across the surface, around `base`.
    private static var roughnessMaps: [Int: UIImage] = [:]
    static func roughnessMap(_ base: CGFloat) -> UIImage {
        let key = Int((base * 100).rounded())
        if let img = roughnessMaps[key] { return img }
        let n = 128
        var seed: UInt32 = 0x6C07_8965 &+ UInt32(key)
        var px = [UInt8](repeating: 255, count: n * n * 4)
        for i in 0..<(n * n) {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let jitter = (CGFloat(seed >> 24) / 255 - 0.5) * 0.12
            let v = UInt8(max(0, min(255, (base + jitter) * 255)))
            px[i * 4] = v
            px[i * 4 + 1] = v
            px[i * 4 + 2] = v
        }
        let img = image(px, n) ?? UIImage()
        roughnessMaps[key] = img
        return img
    }

    private static func image(_ px: [UInt8], _ n: Int) -> UIImage? {
        var bytes = px
        guard let ctx = CGContext(data: &bytes, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let cg = ctx.makeImage() else { return nil }
        return UIImage(cgImage: cg)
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

    /// A printed face of the shell: a plane wearing the shell drawing, window cut out,
    /// in satin moulded plastic.
    static func face(_ image: UIImage?, width: CGFloat, height: CGFloat) -> SCNNode {
        let plane = SCNPlane(width: width, height: height)
        let m = moulded(image ?? UIColor.darkGray, roughness: 0.52)
        m.blendMode = .alpha
        m.writesToDepthBuffer = false
        plane.materials = [m]
        return SCNNode(geometry: plane)
    }

    /// Printed card stock: a thin matte board with the picture on its face.
    static func card(_ image: UIImage?, fill: UIColor, width: CGFloat, height: CGFloat) -> SCNNode {
        let box = SCNBox(width: width, height: height, length: 0.3, chamferRadius: 0)
        let face = SCNMaterial()
        face.lightingModel = .physicallyBased
        face.diffuse.contents = image ?? fill
        face.roughness.contents = 0.82
        face.metalness.contents = 0.0
        face.normal.contents = stipple
        face.normal.intensity = 0.15
        face.normal.wrapS = .repeat
        face.normal.wrapT = .repeat
        face.normal.contentsTransform = SCNMatrix4MakeScale(8, 12, 1)
        smooth(face)
        let edge = plastic(UIColor(white: 0.9, alpha: 1), roughness: 0.95)
        let backing = plastic(fill.withAlphaComponent(1), roughness: 0.9)
        // SCNBox: front, right, back, left, top, bottom.
        box.materials = [face, edge, backing, edge, edge, edge]
        return SCNNode(geometry: box)
    }

    /// A white hub with the six drive teeth in its hole.
    static func hub(_ color: UIColor = UIColor(white: 0.93, alpha: 1)) -> SCNNode {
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
        let moulding = moulded(color, roughness: 0.5)
        shape.materials = [moulding, moulding, moulding, moulding]
        // Clips that hold the tape's leader, two small dark slots in the hub's rim.
        let node = SCNNode(geometry: shape)
        for a in [CGFloat.pi * 0.25, CGFloat.pi * 1.25] {
            let slot = SCNBox(width: 2.2, height: 0.9, length: CassetteRig.tapeWidth + 1.7, chamferRadius: 0.1)
            slot.materials = [plastic(UIColor(white: 0.5, alpha: 1), roughness: 0.7)]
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
        strip.materials = [plastic(UIColor(red: 0.2, green: 0.13, blue: 0.09, alpha: 1), roughness: 0.4)]
        let n = SCNNode(geometry: strip)
        n.position = SCNVector3((pa.x + pb.x) / 2, (pa.y + pb.y) / 2, 0)
        n.eulerAngles.z = atan2(dy, dx)
        return n
    }

    // MARK: textures

    /// Printed pictures already made, by tape and what's printed on it.
    /// Capped by count and by bytes: a colour dragged in the editor makes a new print at
    /// every step, and only the latest few are worth keeping. Emptied on a memory warning.
    private static let prints: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 60
        c.totalCostLimit = 96 << 20
        return c
    }()

    private static func keep(_ img: UIImage, _ key: NSString) {
        let cost = Int(img.size.width * img.scale * img.size.height * img.scale * 4)
        prints.setObject(img, forKey: key, cost: cost)
    }

    /// Let every print go (memory warning); they're drawn again when next needed.
    static func purgePrints() { prints.removeAllObjects() }

    static func printKey(_ tape: Tape, _ what: String) -> NSString {
        "\(what)|\(tape.id)|\(tape.lookKey)|\(tape.original?.mbid ?? "")" as NSString
    }

    /// The J-card's front as printed (scan, or art over the title strip), 10 px a millimetre.
    @MainActor
    static func jcardFrontImage(_ tape: Tape, library: TapeLibrary) -> UIImage? {
        let key = printKey(tape, "front")
        if let img = prints.object(forKey: key) { return img }
        let view = JCardFrontPrint(tape: tape)
            .frame(width: 635, height: 1016)
            .environment(library)
        let r = ImageRenderer(content: view)
        r.scale = 1
        r.isOpaque = true
        let img = r.uiImage
        if let img { keep(img, key) }
        return img
    }

    /// The J-card's back panel (the flap behind the tape), drawn for this tape.
    @MainActor
    static func backPanelImage(_ tape: Tape) -> UIImage? {
        let key = printKey(tape, "back|\(tape.sideA.count)|\(tape.sideB.count)|\(tape.allTracks.map(\.title).joined())")
        if let img = prints.object(forKey: key) { return img }
        let r = ImageRenderer(content: JCardFlapPrint(tape: tape).frame(width: 150, height: 1016))
        r.scale = 1
        r.isOpaque = true
        let img = r.uiImage
        if let img { keep(img, key) }
        return img
    }

    /// One face of the shell exactly as the 2D cassette draws it (window left clear).
    @MainActor
    static func shellImage(_ tape: Tape, side: Side, library: TapeLibrary) -> UIImage? {
        // Kept, so folding the Duo (which builds the 3D views afresh) doesn't draw the
        // same shell again.
        let key = printKey(tape, "shell\(side.rawValue)")
        if let img = prints.object(forKey: key) { return img }
        let shown = tape.dressed(for: side).label
        let view = CassetteShell(tape: tape, side: side, artwork: library.artwork(for: tape),
                                 photo: shown == .photo ? library.originalImage(for: tape, "Medium") : nil,
                                 labelArt: shown == .original ? library.originalImage(for: tape, "Label") : nil,
                                 palette: library.palette(for: tape))
            .frame(width: G.width * 10, height: G.height * 10)
        let r = ImageRenderer(content: view)
        r.scale = 2
        r.isOpaque = false
        let img = r.uiImage
        if let img { keep(img, key) }
        return img
    }

    @MainActor
    static func spineImage(_ tape: Tape, library: TapeLibrary) -> UIImage? {
        let key = printKey(tape, "spine")
        if let img = prints.object(forKey: key) { return img }
        var img: UIImage?
        if let scan = library.spineImage(for: tape) {
            img = scan.size.height > scan.size.width ? rotatedClockwise(scan, counter: true) : scan
        } else {
            let view = SpineCard(tape: tape, width: 1016, height: 125)
                .frame(width: 1016, height: 125)
                .environment(library)
            let r = ImageRenderer(content: view)
            r.scale = 2
            img = r.uiImage
        }
        if let img { keep(img, key) }
        return img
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
