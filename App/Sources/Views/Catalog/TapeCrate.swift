import SceneKit
import SwiftUI
import UIKit

/// Your cases standing in a wooden crate, flicked through like records in a shop, in 3D.
/// Drag down to tip the front case toward you onto the crate's front board and lift the
/// next one out; drag up to tip it back. Each case clicks past. Tap a case behind to jump
/// to it, tap the lifted one to put it in the deck, hold it for its menu (or drag it onto
/// the player).
///
/// On the opened Duo held upright the same cases stand side by side on a low shelf
/// instead (arrangement .shelf): swipe left or right to slide them along, tap one beside
/// to bring it to the middle, tap the middle one to put it in the deck.
struct TapeCrate: View {
    let tapes: [Tape]
    @Binding var focused: UUID?
    let actions: TapeActions
    /// A sideways swipe: to the next crate (+1) or the one before (-1).
    var onSideways: ((Int) -> Void)? = nil
    /// Deep crate, flicked front to back, or a wide shelf, slid side to side.
    var arrangement: CrateArrangement = .crate
    @Environment(DeckController.self) var deck
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(TapeLibrary.self) var library
    @Environment(MotionLight.self) var light
    /// How far the current drag has flicked, in cases (+ = toward the back of the crate).
    @State private var drag: CGFloat = 0
    @State private var dragging = false
    @State private var tick = 0
    /// How far the crate has been pushed sideways, toward the crate beside it.
    @State private var sideways: CGFloat = 0
    @State private var axis: Axis?
    @State private var stage: CrateStage?
    private let haptic = UISelectionFeedbackGenerator()

    /// Points of drag per case.
    private let step: CGFloat = 64

    private var onShelf: Bool { arrangement == .shelf }

    private var index: Int {
        tapes.firstIndex { $0.id == focused } ?? 0
    }

    var body: some View {
        GeometryReader { geo in
            // On the shelf the name and buttons share one row, so the cases get the height.
            let detailsH: CGFloat = onShelf ? 60 : 108
            // The shelf never takes more than its pane has, so it can't run into the details.
            let areaH = onShelf ? max(90, geo.size.height - detailsH) : max(200, geo.size.height - detailsH)
            let area = CGSize(width: geo.size.width, height: areaH)
            let i = index
            let store = Availability.shared
            let unavailable = Set(tapes.filter { store.isUnavailable($0) }.map(\.id))
            VStack(spacing: 4) {
                ZStack {
                    if let stage {
                        CrateView(stage: stage, tapes: tapes, position: Double(i) + Double(drag), dragging: dragging,
                                  unavailable: unavailable, inPlayer: deck.tape?.id, viewport: area, snaps: reduceMotion)
                            .grain(0.05)
                            .offset(x: sideways)
                            .opacity(1 - min(0.5, abs(sideways) / 600))
                    }
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(flick(count: tapes.count, index: i, step: onShelf ? ShelfFit.step(for: area) : step))
                        .simultaneousGesture(SpatialTapGesture().onEnded { v in tapped(at: v.location) })
                        .contextMenu {
                            if tapes.indices.contains(i) { TapeMenu(tape: tapes[i], actions: actions) }
                        } preview: {
                            if tapes.indices.contains(i) {
                                TapeCaseView(tape: tapes[i], loaded: deck.tape?.id == tapes[i].id,
                                             unavailable: unavailable.contains(tapes[i].id))
                                    .frame(width: 192, height: 300)
                                    .environment(library).environment(light)
                            }
                        }
                        .tapeDrag(tapes.indices.contains(i) ? tapes[i].id : nil) {
                            if tapes.indices.contains(i) {
                                CassetteView(tape: tapes[i], side: tapes[i].faceUp).frame(width: 200, height: 127)
                                    .environment(library).environment(deck).environment(light)
                            }
                        }
                }
                .frame(width: geo.size.width, height: areaH)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tapes.indices.contains(i)
                    ? "\(tapes[i].title), \(tapes[i].artist)\(unavailable.contains(tapes[i].id) ? ", needs a connection" : "")"
                        + (deck.tape?.id == tapes[i].id ? ", in the deck" : "")
                    : (onShelf ? "Shelf" : "Crate"))
                .accessibilityValue(onShelf && !tapes.isEmpty ? "\(i + 1) of \(tapes.count)" : "")
                .accessibilityHint(onShelf
                    ? "Swipe up or down to move along the shelf. Double-tap to put it in the deck."
                    : "Swipe up or down to flick through the cases. Double-tap to put it in the deck.")
                .accessibilityAction(named: onShelf ? "Next tape" : "Next crate") {
                    if onShelf { go(to: i + 1) } else { onSideways?(1) }
                }
                .accessibilityAction(named: onShelf ? "Previous tape" : "Previous crate") {
                    if onShelf { go(to: i - 1) } else { onSideways?(-1) }
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(onShelf ? "tapeShelf" : "tapeCrate")
                .accessibilityAction { if tapes.indices.contains(i) { actions.load(tapes[i], false) } }
                .accessibilityAdjustableAction { dir in
                    switch dir {
                    case .increment: go(to: i + 1)
                    case .decrement: go(to: i - 1)
                    @unknown default: break
                    }
                }
                if tapes.indices.contains(i) {
                    TapeDetails(tape: tapes[i], actions: actions, compact: onShelf)
                        .padding(.horizontal, 16)
                        .frame(height: detailsH - 4, alignment: .top)
                }
            }
        }
        .onAppear { if stage == nil { stage = CrateStage(arrangement: arrangement) } }
    }

    private func tapped(at point: CGPoint) {
        guard let id = stage?.tape(at: point), let k = tapes.firstIndex(where: { $0.id == id }) else { return }
        if k == index { actions.load(tapes[k], false) } else { go(to: k) }
    }

    private func flick(count: Int, index i: Int, step: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in
                if onShelf {
                    // Only a sideways drag slides the shelf; up and down are left alone.
                    if axis == nil { axis = abs(v.translation.width) >= abs(v.translation.height) ? .horizontal : .vertical }
                    if axis == .horizontal { track(-v.translation.width / step, count: count, index: i) }
                    return
                }
                if axis == nil {
                    axis = onSideways != nil && abs(v.translation.width) > abs(v.translation.height) * 1.3 ? .horizontal : .vertical
                }
                if axis == .horizontal {
                    sideways = v.translation.width * 0.6
                    return
                }
                track(v.translation.height / step, count: count, index: i)
            }
            .onEnded { v in
                defer { axis = nil }
                if onShelf {
                    guard axis == .horizontal else { return }
                    dragging = false
                    // Dragging left brings the cases on the right to the middle. Let go
                    // still, it lands on the case under your finger; flicked, it carries on
                    // a little way (never more than a few cases).
                    let moved = -v.translation.width / step
                    let fling = abs(v.velocity.width) > 350
                        ? max(-4, min(4, -(v.predictedEndTranslation.width - v.translation.width) / step * 0.6)) : 0
                    let target = min(max(i + Int((moved + fling).rounded()), 0), count - 1)
                    land(on: target)
                    return
                }
                if axis == .horizontal {
                    let w = v.predictedEndTranslation.width
                    if abs(w) > 120 {
                        onSideways?(w < 0 ? 1 : -1)
                    }
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { sideways = 0 }
                    return
                }
                dragging = false
                let predicted = v.predictedEndTranslation.height / step
                let target = min(max(i + Int(predicted.rounded()), 0), count - 1)
                land(on: target)
            }
    }

    /// Follow the finger, `cases` from the current one, with a click at each case passed.
    private func track(_ cases: CGFloat, count: Int, index i: Int) {
        dragging = true
        var p = cases
        // Rubber-band past either end of the crate.
        let lo = -CGFloat(i), hi = CGFloat(count - 1 - i)
        if p < lo { p = lo + (p - lo) * 0.25 }
        if p > hi { p = hi + (p - hi) * 0.25 }
        drag = p
        let t = Int(p.rounded())
        if t != tick {
            tick = t
            haptic.selectionChanged()
            deck.fx.play(.click)
        }
    }

    private func go(to k: Int) {
        let target = min(max(k, 0), tapes.count - 1)
        guard target != index else { return }
        haptic.selectionChanged()
        deck.fx.play(.click)
        land(on: target)
    }

    /// Make `target` the lifted case; the crate eases the cases into place by itself.
    private func land(on target: Int) {
        guard tapes.indices.contains(target) else { return }
        focused = tapes[target].id
        drag = 0
        tick = 0
    }
}

// MARK: - The crate in 3D

/// How the cases in the 3D crate stand.
enum CrateArrangement {
    /// One behind another in a deep crate, flicked front to back.
    case crate
    /// Side by side on a low display shelf, the chosen one in the middle facing you.
    case shelf
}

/// How the shelf fits the pane it is given: how many cases stand either side of the middle
/// one, and how far a drag moves it. The same numbers drive the gesture and the scene.
enum ShelfFit {
    static let caseW: Double = 69.6, caseH: Double = 110.5, caseD: Double = 17.2
    /// The lens: a little longer than the crate's, so the cases aren't distorted at the sides.
    static let fieldOfView: Double = 26
    /// Half the height the camera keeps in view around the cases (shelf and a margin).
    static let halfHeight: Double = 72

    /// Cases either side of the middle one: two in a wide pane (five in all), else one.
    static func reach(for area: CGSize) -> Int {
        guard area.width > 0, area.height > 0 else { return 1 }
        let aspect = Double(area.width / area.height)
        // Five fit when they need the cases no more than a fifth smaller than the height allows.
        let needed = halfWidth(reach: 2) / (heightDistance * tanHalf * 1.2)
        return aspect >= needed ? 2 : 1
    }

    /// Where a case `p` places from the middle stands across the shelf.
    static func x(_ p: Double) -> Double {
        let m = abs(p), near = min(m, 1), far = max(0, m - 1)
        return (p < 0 ? -1 : 1) * (caseW * 1.06 * near + caseW * 0.8 * far)
    }

    /// Half the shelf's width for `reach` cases either side, to the outside of its ends.
    static func halfWidth(reach: Int) -> Double { x(Double(reach)) + caseW / 2 + 16 }

    static var tanHalf: Double { tan(fieldOfView / 2 * .pi / 180) }
    /// How far back the camera stands for the cases to fill the pane's height.
    static var heightDistance: Double { halfHeight / tanHalf }

    /// Points of drag that slide the shelf by one case: about one case's width on screen.
    static func step(for area: CGSize) -> CGFloat {
        let r = reach(for: area)
        return max(64, area.width / CGFloat(2 * r + 1))
    }
}

private struct CrateView: UIViewRepresentable {
    let stage: CrateStage
    let tapes: [Tape]
    let position: Double
    let dragging: Bool
    let unavailable: Set<UUID>
    /// The tape in the deck: its place here is left empty.
    var inPlayer: UUID? = nil
    var viewport: CGSize = .zero
    var snaps = false
    @Environment(TapeLibrary.self) var library
    @Environment(\.stageLook) var env

    func makeCoordinator() -> CrateStage { stage }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero)
        v.backgroundColor = .clear
        v.isOpaque = false
        v.antialiasingMode = .multisampling4X
        v.isJitteringEnabled = true
        v.preferredFramesPerSecond = 60
        v.rendersContinuously = false
        stage.setRoom(env)
        stage.attach(v)
        stage.update(tapes: tapes, position: position, dragging: dragging, unavailable: unavailable, inPlayer: inPlayer, library: library,
                     viewport: viewport, snaps: snaps)
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        stage.setRoom(env)
        stage.update(tapes: tapes, position: position, dragging: dragging, unavailable: unavailable, inPlayer: inPlayer, library: library,
                     viewport: viewport, snaps: snaps)
    }

    static func dismantleUIView(_ v: SCNView, coordinator: CrateStage) {
        coordinator.stop()
    }
}

/// The crate scene: wooden boards, and the cases near the one you're looking at, each
/// eased toward where the flick puts it.
@MainActor
final class CrateStage {
    let arrangement: CrateArrangement
    private let scene: SCNScene
    private let camera: SCNNode
    private let shelf = SCNNode()
    private weak var view: SCNView?
    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval = 0
    private var nodes: [UUID: SCNNode] = [:]
    /// Where each drawn case is, in cases from the lifted one.
    private var places: [UUID: Double] = [:]
    private var printed: [UUID: NSString] = [:]
    private var pending: [UUID] = []
    private var tapes: [Tape] = []
    private weak var library: TapeLibrary?
    private var x: Double = 0
    private var velocity: Double = 0
    private var target: Double = 0
    private var dragging = false
    private var dirty = true
    private var started = false
    /// Cases dimmed for want of a connection, and how each drawn case is shown now.
    private var unavailable: Set<UUID> = []
    private var veiled: [UUID: Bool] = [:]
    /// The tape in the deck, whose case stands under the player and not in here.
    private var inPlayer: UUID?
    /// The shelf: its boards (rebuilt when the pane wants more or fewer cases beside the
    /// middle one), the pane it is framed for, and whether to move without springing.
    private let furniture = SCNNode()
    private var reach = 0
    private var viewport: CGSize = .zero
    private var snaps = false
    private var room: StageLook?

    private static let caseW: CGFloat = 69.6, caseH: CGFloat = 110.5, caseD: CGFloat = 17.2
    /// Distance between cases standing in the crate.
    private static let spacing: Float = 19
    private static let innerW: CGFloat = 78, board: CGFloat = 8
    private static let frontZ: CGFloat = 70, backZ: CGFloat = -205

    init(arrangement: CrateArrangement = .crate) {
        self.arrangement = arrangement
        scene = Objects3D.baseScene(floorY: -6.5)
        // No screen-space occlusion here: it crawls in bands over cases on the move.
        camera = Objects3D.camera(fieldOfView: arrangement == .shelf ? ShelfFit.fieldOfView : 30, occlusion: false)
        scene.rootNode.addChildNode(camera)
        scene.rootNode.addChildNode(shelf)
        switch arrangement {
        case .crate:
            Pose.looking(from: SCNVector3(0, 320, 232), at: SCNVector3(0, 62, -30)).apply(to: camera)
            buildCrate()
        case .shelf:
            scene.rootNode.addChildNode(furniture)
            frameShelf(for: CGSize(width: 3, height: 1))
        }
    }

    /// The room's light and the crate's material (only does anything when they changed).
    func setRoom(_ look: StageLook) {
        room = look
        Objects3D.apply(look, to: scene)
    }

    func attach(_ v: SCNView) {
        view = v
        v.scene = scene
        v.pointOfView = camera
        guard link == nil else { return }
        let proxy = StageLinkProxy { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.frame()
            }
        }
        let l = CADisplayLink(target: proxy, selector: #selector(StageLinkProxy.step))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        l.add(to: .main, forMode: .common)
        link = l
        lastTime = CACurrentMediaTime()
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    func update(tapes: [Tape], position: Double, dragging: Bool, unavailable: Set<UUID>, inPlayer: UUID?, library: TapeLibrary,
                viewport: CGSize = .zero, snaps: Bool = false) {
        self.library = library
        self.snaps = snaps
        if arrangement == .shelf, viewport.width > 0, viewport.height > 0, viewport != self.viewport {
            self.viewport = viewport
            frameShelf(for: viewport)
            dirty = true
        }
        if tapes.map(\.id) != self.tapes.map(\.id) { dirty = true }
        if inPlayer != self.inPlayer {
            self.inPlayer = inPlayer
            dirty = true
        }
        if unavailable != self.unavailable {
            self.unavailable = unavailable
            dirty = true
        }
        self.tapes = tapes
        let wanted = position.isFinite ? position : 0
        if !started {
            started = true
            x = wanted
            dirty = true
        }
        target = wanted
        self.dragging = dragging
        // A case whose printing changed (edited, dressed by ChatGPT) is printed again.
        for (id, key) in printed where !pending.contains(id) {
            if let t = tapes.first(where: { $0.id == id }), Objects3D.printKey(t, "case") != key { pending.append(id) }
        }
    }

    /// The tape whose case is under a point of the view (not one already tipped forward).
    func tape(at point: CGPoint) -> UUID? {
        guard let view else { return nil }
        let hits = view.hitTest(point, options: [SCNHitTestOption.searchMode: SCNHitTestSearchMode.all.rawValue])
        for h in hits {
            var n: SCNNode? = h.node
            while let node = n {
                if let s = node.name, let id = UUID(uuidString: s) {
                    switch arrangement {
                    // On the shelf any case you can see can be tapped.
                    case .shelf: if !(nodes[id]?.isHidden ?? true), (nodes[id]?.opacity ?? 0) > 0.3 { return id }
                    case .crate: if (places[id] ?? 0) > -0.5 { return id }
                    }
                    break
                }
                n = node.parent
            }
        }
        return nil
    }

    // MARK: per frame

    private func frame() {
        let now = CACurrentMediaTime()
        let dt = min(1.0 / 20, max(1.0 / 240, now - lastTime))
        lastTime = now
        var moved = false
        if dragging || snaps {
            // Following the finger, or Reduce Motion: straight there, no spring.
            if x != target { x = target; velocity = 0; moved = true }
        } else if abs(target - x) > 0.0008 || abs(velocity) > 0.0008 {
            // A gently damped spring, so a flick lands with a little give.
            let k = 170.0, c = 2 * k.squareRoot() * 0.8
            velocity += (k * (target - x) - c * velocity) * dt
            x += velocity * dt
            if !x.isFinite { x = target; velocity = 0 }
            moved = true
        } else if x != target {
            x = target
            velocity = 0
            moved = true
        }
        if moved || dirty {
            dirty = false
            layout()
        }
        printNext()
    }

    /// Put the cases near `x` in their places: tipped forward onto the front board in
    /// front of it, lifted out at it, standing (leaning back a touch) behind it.
    private func layout() {
        let count = tapes.count
        var keep = Set<UUID>()
        if count > 0 {
            // The crate shows a couple tipped forward and the cases standing behind; the
            // shelf, those either side of the middle and one more coming in at each end.
            let before = arrangement == .shelf ? reach + 1 : 2, after = arrangement == .shelf ? reach + 1 : 9
            let lo = max(0, Int(x.rounded(.down)) - before), hi = min(count - 1, Int(x.rounded(.up)) + after)
            if lo <= hi {
                for k in lo...hi {
                    let t = tapes[k]
                    keep.insert(t.id)
                    let node: SCNNode
                    if let n = nodes[t.id] {
                        node = n
                    } else {
                        node = makeCase(t)
                        shelf.addChildNode(node)
                        nodes[t.id] = node
                        pending.append(t.id)
                    }
                    let p = Double(k) - x
                    places[t.id] = p
                    place(node, p)
                    // In the player: an empty slot where it stands.
                    if t.id == inPlayer { node.isHidden = true }
                    let off = unavailable.contains(t.id)
                    if veiled[t.id] != off { veil(node, off) }
                }
            }
        }
        for (id, n) in nodes where !keep.contains(id) {
            n.removeFromParentNode()
            nodes[id] = nil
            places[id] = nil
            printed[id] = nil
            veiled[id] = nil
        }
        let drawn = nodes
        pending.removeAll { drawn[$0] == nil }
    }

    private func place(_ node: SCNNode, _ p: Double) {
        if arrangement == .shelf { return placeOnShelf(node, p) }
        let behind = max(0, p), ahead = max(0, -p)
        let lift = 26 * max(0, 1 - abs(p))
        let z = -Float(behind) * Self.spacing + Float(min(ahead, 1)) * 6 + Float(max(0, ahead - 1)) * 2.5
        // Tipped forward about its bottom front edge until it rests on the front board.
        let tip = 1.0 * min(ahead, 1) + 0.05 * max(0, ahead - 1)
        let lean = -0.05 * min(behind, 1)
        node.position = SCNVector3(0, Float(lift), z)
        node.eulerAngles = SCNVector3(Float(tip + lean), 0, 0)
        var opacity = 1.0
        if behind > 8 { opacity = 1 - (behind - 8) }
        if ahead > 1.3 { opacity = 1 - (ahead - 1.3) / 0.6 }
        node.opacity = CGFloat(max(0, min(1, opacity)))
        node.isHidden = opacity <= 0.01
    }

    /// On the shelf: the case at `p` = 0 upright in the middle, a little forward, facing
    /// you; those beside it turned in toward you and set back, the further ones tucked
    /// a little behind their neighbours, the way a small shop display stands them.
    private func placeOnShelf(_ node: SCNNode, _ p: Double) {
        let m = abs(p), near = min(m, 1), far = max(0, m - 1)
        let side: Double = p < 0 ? -1 : 1
        let z = 8 * (1 - near) - 14 * near - 8 * far
        let yaw = -side * (0.40 * near + 0.10 * far)
        node.position = SCNVector3(Float(ShelfFit.x(p)), 0, Float(z))
        // Leaning back a touch against the back board.
        node.eulerAngles = SCNVector3(-0.05, Float(yaw), 0)
        // Cases slide in and out of view past the ends of the shelf.
        let edge = Double(reach)
        let opacity = 1 - max(0, m - edge - 0.3) / 0.6
        node.opacity = CGFloat(max(0, min(1, opacity)))
        node.isHidden = opacity <= 0.01
    }

    /// One case's printing a frame, so a fast flick never stalls on pictures.
    private func printNext() {
        guard !pending.isEmpty, let library else { return }
        let id = pending.removeFirst()
        guard let tape = tapes.first(where: { $0.id == id }), let node = nodes[id],
              let box = node.childNodes.first?.geometry as? SCNBox else { return }
        box.materials = Self.materials(for: tape, library: library)
        printed[id] = Objects3D.printKey(tape, "case")
        // New materials: shade them again if the case is dimmed.
        veil(node, unavailable.contains(id))
    }

    /// Dim a case that can't play offline: it stays solid (nothing behind shows through
    /// it), darkened and drained of some colour as it's drawn, so the printing itself is
    /// untouched, with the cloud-off mark on its front.
    private func veil(_ node: SCNNode, _ on: Bool) {
        guard let id = node.name.flatMap(UUID.init(uuidString:)), let body = node.childNodes.first else { return }
        veiled[id] = on
        body.opacity = 1
        for m in body.geometry?.materials ?? [] {
            m.shaderModifiers = on ? [.fragment: Self.dimmed] : nil
        }
        let mark = node.childNode(withName: "offline", recursively: false)
        if on, mark == nil {
            node.addChildNode(Self.offlineMark())
        } else if !on {
            mark?.removeFromParentNode()
        }
    }

    /// Two-thirds of the colour, at about 60% of the light.
    private static let dimmed = """
    float grey = dot(_output.color.rgb, float3(0.299, 0.587, 0.114));
    _output.color.rgb = mix(float3(grey), _output.color.rgb, 0.65) * 0.6;
    """

    /// The cloud-off mark, standing just proud of the case's front in its top corner.
    private static func offlineMark() -> SCNNode {
        let size: CGFloat = 15
        let plane = SCNPlane(width: size, height: size)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = OfflineMark.image
        m.isDoubleSided = false
        m.writesToDepthBuffer = false
        plane.materials = [m]
        let n = SCNNode(geometry: plane)
        n.name = "offline"
        n.position = SCNVector3(Float(caseW / 2 - size / 2 - 5), Float(caseH - size / 2 - 5), 0.4)
        // Drawn after the case it sits on, so its front never hides it.
        n.renderingOrder = 10
        return n
    }

    // MARK: building

    /// A closed case standing in the crate; its origin is the bottom front edge.
    private func makeCase(_ tape: Tape) -> SCNNode {
        let n = SCNNode()
        n.name = tape.id.uuidString
        let box = SCNBox(width: Self.caseW, height: Self.caseH, length: Self.caseD, chamferRadius: 0.9)
        box.materials = [Self.sleeved(UIColor(white: 0.85, alpha: 1))]
        let body = SCNNode(geometry: box)
        body.position = SCNVector3(0, Float(Self.caseH / 2), Float(-Self.caseD / 2))
        n.addChildNode(body)
        return n
    }

    /// A printed card under clear plastic: matte paper with a glossy coat over it.
    private static func sleeved(_ contents: Any) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = contents
        m.roughness.contents = 0.75
        m.metalness.contents = 0.0
        m.clearCoat.contents = 1.0
        m.clearCoatRoughness.contents = 0.07
        Objects3D.smooth(m)
        return m
    }

    private static func materials(for tape: Tape, library: TapeLibrary) -> [SCNMaterial] {
        let pal = library.palette(for: tape)
        let paper = UIColor(pal.background)
        let shell = UIColor(tape.shell.color)
        let front = sleeved(Objects3D.jcardFrontImage(tape, library: library) ?? paper)
        let spine = sleeved(Objects3D.rotatedClockwise(Objects3D.spineImage(tape, library: library)) ?? paper)
        let back = sleeved(library.originalImage(for: tape, "Back") ?? paper)
        // The open side and the top show the cassette's edge through the plastic.
        let edge = sleeved(shell.withAlphaComponent(1))
        // SCNBox: front, right, back, left, top, bottom.
        return [front, edge, back, spine, edge, sleeved(UIColor(white: 0.12, alpha: 1))]
    }

    /// Frame the shelf for a pane: as many cases beside the middle one as its width allows,
    /// the camera far enough back that the middle case (and the shelf under it) is whole.
    private func frameShelf(for area: CGSize) {
        let r = ShelfFit.reach(for: area)
        if r != reach {
            reach = r
            buildShelf(reach: r)
        }
        let aspect = Double(area.width / max(area.height, 1))
        let tanHalf = ShelfFit.tanHalf
        // Too narrow for even one case either side whole: keep the middle one whole and
        // let its neighbours run off the edges.
        let halfW = aspect < 1.3 ? ShelfFit.caseW * 1.25 : ShelfFit.halfWidth(reach: r)
        let distance = max(ShelfFit.heightDistance, halfW / (tanHalf * aspect)) + 24
        let target = SCNVector3(0, 52, -8)
        let tilt = 0.17
        let eye = SCNVector3(0, Float(52 + distance * sin(tilt)), Float(-8 + distance * cos(tilt)))
        Pose.looking(from: eye, at: target).apply(to: camera)
    }

    /// A shallow display shelf in the room's wood: a base board, a low rail along the front,
    /// a back board lower than the cases, and sloping ends.
    private func buildShelf(reach: Int) {
        furniture.childNodes.forEach { $0.removeFromParentNode() }
        let halfW = CGFloat(ShelfFit.halfWidth(reach: reach))
        let front: CGFloat = 24, back: CGFloat = -66, b: CGFloat = 6
        func wood(_ w: CGFloat, _ h: CGFloat) -> SCNMaterial {
            let m = Objects3D.wood()
            // The grain at the board's proportions rather than squeezed along it.
            if w > h { m.diffuse.contentsTransform = SCNMatrix4MakeScale(1, Float(h / w), 1) }
            return m
        }
        func board(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ p: SCNVector3, face: (CGFloat, CGFloat)) {
            let box = SCNBox(width: w, height: h, length: l, chamferRadius: 1.2)
            box.materials = [wood(face.0, face.1)]
            let n = SCNNode(geometry: box)
            n.position = p
            furniture.addChildNode(n)
        }
        let depth = front - back
        board(2 * halfW, b, depth, SCNVector3(0, Float(-b / 2), Float((front + back) / 2)), face: (2 * halfW, depth))
        board(2 * halfW, 60, b, SCNVector3(0, 30, Float(back - b / 2)), face: (2 * halfW, 60))
        board(2 * halfW, 11, 5, SCNVector3(0, 5.5 - Float(b), Float(front + 2.5)), face: (2 * halfW, 11))
        // The ends: low at the front, up to the back board's height at the back.
        let profile = UIBezierPath()
        profile.move(to: CGPoint(x: -front - 5, y: -b))
        profile.addLine(to: CGPoint(x: -front - 5, y: 12))
        profile.addLine(to: CGPoint(x: -back + b, y: 60))
        profile.addLine(to: CGPoint(x: -back + b, y: -b))
        profile.close()
        for s: Float in [-1, 1] {
            let shape = SCNShape(path: profile, extrusionDepth: b)
            shape.chamferRadius = 1
            let m = wood(depth, 60)
            shape.materials = [m, m, m]
            let n = SCNNode(geometry: shape)
            // The profile is drawn across (x = back to front) and turned to run front to back.
            n.eulerAngles.y = .pi / 2
            n.position = SCNVector3(s * Float(halfW - b / 2), 0, 0)
            furniture.addChildNode(n)
        }
        // New boards take the room's wood.
        if let room {
            scene.rootNode.name = nil
            Objects3D.apply(room, to: scene)
        }
    }

    private func buildCrate() {
        let wood = Objects3D.wood()
        let w = Self.innerW, b = Self.board
        let length = Self.frontZ - Self.backZ
        let midZ = Float((Self.frontZ + Self.backZ) / 2)
        let root = scene.rootNode
        func plank(_ width: CGFloat, _ height: CGFloat, _ len: CGFloat, _ p: SCNVector3) {
            let box = SCNBox(width: width, height: height, length: len, chamferRadius: 1.2)
            box.materials = [wood]
            let n = SCNNode(geometry: box)
            n.position = p
            root.addChildNode(n)
        }
        plank(w + 2 * b, 6, length + 2 * b, SCNVector3(0, -3, midZ))
        for s: Float in [-1, 1] {
            plank(b, 64, length + 2 * b, SCNVector3(s * Float(w / 2 + b / 2), 26, midZ))
        }
        plank(w + 2 * b, 76, b, SCNVector3(0, 32, Float(Self.backZ - b / 2)))

        // The low front board, with its hand hole.
        let fw = w + 2 * b, fh: CGFloat = 44
        let outline = UIBezierPath(roundedRect: CGRect(x: -fw / 2, y: -6, width: fw, height: fh), cornerRadius: 2)
        outline.append(UIBezierPath(roundedRect: CGRect(x: -14, y: fh - 6 - 19, width: 28, height: 11), cornerRadius: 5.5))
        outline.usesEvenOddFillRule = true
        let shape = SCNShape(path: outline, extrusionDepth: b)
        shape.chamferRadius = 1.2
        let face: SCNMaterial
        if Skin.has(SpindleEnvironment.standard.crateWood) {
            // The room's wood (given by Objects3D.apply), at the board's proportions rather
            // than squeezed: the board is about twice as wide as it is tall.
            face = Objects3D.wood()
            face.diffuse.contentsTransform = SCNMatrix4MakeScale(1, Float(fh / fw), 1)
        } else if let photo = Skin.image("crate_front") {
            face = Objects3D.wood()
            face.name = nil
            face.diffuse.contents = photo
        } else {
            face = wood
        }
        shape.materials = [face, wood, wood, wood]
        let front = SCNNode(geometry: shape)
        front.position = SCNVector3(0, 0, Float(Self.frontZ + b / 2))
        root.addChildNode(front)
    }
}
