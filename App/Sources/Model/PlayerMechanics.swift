import CoreGraphics

/// What a transport key does. The photographed key strips hold five caps in the order
/// STOP/EJECT, REW, PLAY, FF, PAUSE; a separate EJECT or RECORD wears the stop cap with
/// its own mark drawn over it.
enum KeyFunction: Int, CaseIterable {
    case stop = 0, rewind, play, fastForward, pause, eject, record

    var label: String {
        switch self {
        case .stop: "Stop / eject"
        case .rewind: "Rewind"
        case .play: "Play"
        case .fastForward: "Fast forward"
        case .pause: "Pause"
        case .eject: "Eject"
        case .record: "Record a tape"
        }
    }

    static let standard: [KeyFunction?] = [.stop, .rewind, .play, .fastForward, .pause]
    /// The keys down the control column: the same four in the same order (the Hotline's)
    /// whichever machine is out. PLAY there pauses too, and STOP ejects.
    static let column: [KeyFunction] = [.play, .fastForward, .rewind, .stop]
}

/// How a player's cassette door is built and moves, and where its keys are. The flat
/// face and the solid machine both follow this, so they always open the same way.
///
/// Rectangles are fractions of the face plate (x, y, width, height from the top left),
/// fitted to the panel seams in each plate's own artwork.
struct PlayerMechanics {
    enum Edge { case top, bottom, left, right }
    /// Where the cassette rides when the door opens: in the door's holder, or left
    /// on the spindles while only the lid lifts away.
    enum Carry { case door, transport }
    /// Which way keys drawn on the plate face: out of the front, or out of an edge.
    enum SpotSide { case front, top, right }

    /// The part of the face that opens. Nil keeps the old door: the window and a rim.
    var door: [Double]? = nil
    /// The edge the door hangs from. Nil keeps the old rule (a tall window swings
    /// sideways, a wide one tips forward).
    var hinge: Edge? = nil
    /// How far it opens on the real machine, in degrees.
    var angle: Double? = nil
    var carry: Carry = .door
    /// The keys in their physical order: left to right, or top to bottom down a side.
    /// A nil leaves its place empty.
    var keys: [KeyFunction?] = KeyFunction.standard
    /// Where the keys are drawn in the plate's artwork (one per key, in `keys` order):
    /// bumps on an edge, or keys printed on the face. Nil keeps the key slot, or the
    /// row along the top.
    var spots: [[Double]]? = nil
    var spotSide: SpotSide = .front
    /// A separate EJECT button in the plate's artwork.
    var eject: [Double]? = nil
    /// Depth as a share of the family's measure (portables: the shorter side,
    /// boomboxes: the height, home decks: the width). Nil keeps the family's.
    var depth: CGFloat? = nil
    /// A slow, oil-damped door, as on the better home decks.
    var damped = false
    /// The recessed bay's backing texture in Resources/Skin.
    var backing = "bay_portable"

    /// STOP opens the door when the tape is already stopped, unless the machine has
    /// an EJECT of its own.
    var stopEjects: Bool { eject == nil && !keys.contains(.eject) }
    /// With no PAUSE key, PLAY pressed while playing pauses (and resumes).
    var playPauses: Bool { !keys.contains(.pause) }
    /// The keys there are, in their order, without the empty places.
    var fitted: [KeyFunction] { keys.compactMap { $0 } }

    /// The places along a key slot (fractions of it), evenly spaced in the machine's own
    /// order, each filled by its key: no black gaps between them, and the whole place to
    /// press. The flat face and the solid machine both use these.
    var places: [(key: KeyFunction?, rect: CGRect)] {
        let n = CGFloat(max(1, keys.count)), gap: CGFloat = 0.01
        let w = (1 - gap * (n + 1)) / n
        return keys.enumerated().map { i, k in (k, CGRect(x: gap + CGFloat(i) * (w + gap), y: 0.02, width: w, height: 0.96)) }
    }

    static func find(_ id: String) -> PlayerMechanics { table[id] ?? PlayerMechanics() }

    // Every player keeps the cassette seated in its well while the door moves in front of
    // it (MB, 1.29.93: a tape carried in the door looked flat and left the well empty),
    // so every entry carries .transport.
    // Fitted to the plates in Resources/Skin. Hinges, angles and key orders follow
    // the research on the machines each design takes after; where the artwork shows
    // something (a latch, hinge knuckles, printed key labels) the artwork wins.
    static let table: [String: PlayerMechanics] = [
        // The whole blue lower panel is the lid; the tape stays on the transport. Four
        // push keys on the bump-outs down the right-hand edge.
        "hotline79": PlayerMechanics(door: [0.008, 0.226, 0.815, 0.758], hinge: .right, angle: 80, carry: .transport,
                                     keys: [.play, .fastForward, .rewind, .stop],
                                     spots: [[0.951, 0.058, 0.047, 0.078], [0.951, 0.169, 0.047, 0.097],
                                             [0.951, 0.290, 0.047, 0.075], [0.951, 0.392, 0.047, 0.096]],
                                     spotSide: .right, depth: 0.33),
        // The black screwed panel is the lid. Keys as labelled: REW FF PLAY STOP REC.
        // Its latch stands in the frame at the right, so it swings open from its left edge.
        "pocket81": PlayerMechanics(door: [0.074, 0.156, 0.844, 0.502], hinge: .left, angle: 65, carry: .transport,
                                    keys: [.rewind, .fastForward, .play, .stop, .record]),
        // Everything above the seam opens. Keys as labelled: STOP REW PLAY FF REC.
        "ten83": PlayerMechanics(door: [0.005, 0.012, 0.99, 0.693], hinge: .bottom, angle: 65, carry: .transport,
                                 keys: [.stop, .rewind, .play, .fastForward, .record], depth: 0.24),
        "gold83": PlayerMechanics(door: [0.055, 0.233, 0.897, 0.345], hinge: .bottom, angle: 65, carry: .transport,
                                  keys: [.stop, .rewind, .play, .fastForward], depth: 0.40),
        // The hinge knuckle is on the right edge of the body (MB, 1.29.91: it opened
        // from the wrong side), so the sealed lid swings open from the left.
        "sports84": PlayerMechanics(door: [0.024, 0.35, 0.885, 0.528], hinge: .right, angle: 65, carry: .transport,
                                    keys: [.stop, .rewind, .play, .fastForward]),
        // Lift-up lid from the top; the keys are the ones printed along the bottom edge
        // (REW PLAY FF STOP, and the red record key).
        "fieldpro84": PlayerMechanics(door: [0.087, 0.138, 0.711, 0.565], hinge: .top, angle: 80, carry: .transport,
                                      keys: [.rewind, .play, .fastForward, .stop, .record],
                                      spots: [[0.152, 0.919, 0.139, 0.074], [0.294, 0.919, 0.134, 0.074],
                                              [0.431, 0.919, 0.136, 0.074], [0.570, 0.919, 0.133, 0.074],
                                              [0.708, 0.919, 0.133, 0.074]],
                                      spotSide: .front, depth: 0.42, backing: "bay_field"),
        "mirror85": PlayerMechanics(door: [0.03, 0.335, 0.94, 0.565], hinge: .bottom, angle: 65, carry: .transport,
                                    keys: [.stop, .rewind, .play, .fastForward]),
        // The lid's two hinge knuckles are drawn along its top edge and its thumb catch at
        // the bottom, so it lifts up and forward, toward you.
        "reporter80": PlayerMechanics(door: [0.041, 0.163, 0.537, 0.66], hinge: .top, angle: 55, carry: .transport,
                                      keys: [.rewind, .fastForward, .play, .stop, .pause], depth: 0.29, backing: "bay_field"),
        // The whole panel above the seam is the cassette holder.
        "titanium89": PlayerMechanics(door: [0.005, 0.005, 0.99, 0.635], hinge: .bottom, angle: 65, carry: .transport,
                                      keys: [.rewind, .play, .fastForward, .stop], depth: 0.40),
        // The slim lid hangs from the long edge with the controls (shown standing up, the
        // left edge), as on the real slim players; it swung from the far edge before
        // (MB, 1.29.93). The tape stays in its well while the lid opens over it.
        "slim91": PlayerMechanics(door: [0.011, 0.084, 0.978, 0.887], hinge: .top, angle: 65, carry: .transport,
                                  keys: [.rewind, .play, .fastForward, .stop], depth: 0.19),
        // Spring hinge at the top centre, catch at the bottom; four keys on the top bumps.
        "clear98": PlayerMechanics(door: [0.02, 0.121, 0.963, 0.777], hinge: .top, angle: 60, carry: .transport,
                                   keys: [.stop, .rewind, .play, .fastForward],
                                   spots: [[0.289, 0.005, 0.089, 0.03], [0.406, 0.0, 0.107, 0.034],
                                           [0.53, 0.0, 0.107, 0.034], [0.663, 0.004, 0.09, 0.03]],
                                   spotSide: .top),
        // The whole blue holder, pull tab and all.
        "first87": PlayerMechanics(door: [0.228, 0.302, 0.544, 0.476], hinge: .bottom, angle: 40, carry: .transport,
                                   backing: "bay_boombox"),
        // Keys as labelled: STOP EJECT PLAY REWIND FORWARD RECORD.
        "playroom80": PlayerMechanics(door: [0.124, 0.476, 0.746, 0.372], hinge: .top, angle: 65, carry: .transport,
                                      keys: [.stop, .eject, .play, .rewind, .fastForward, .record], backing: "bay_boombox"),
        "chrome80": PlayerMechanics(door: [0.356, 0.525, 0.289, 0.303], hinge: .bottom, angle: 35, carry: .transport,
                                    backing: "bay_boombox"),
        // Tape I's door (the plate shows a second deck; only one is wired up).
        "giant83": PlayerMechanics(door: [0.347, 0.536, 0.149, 0.251], hinge: .bottom, angle: 35, carry: .transport,
                                   backing: "bay_boombox"),
        "street85": PlayerMechanics(door: [0.35, 0.495, 0.295, 0.184], hinge: .bottom, angle: 35, carry: .transport,
                                    backing: "bay_hifi"),
        "bass93": PlayerMechanics(door: [0.258, 0.468, 0.242, 0.294], hinge: .bottom, angle: 35, carry: .transport,
                                  backing: "bay_boombox"),
        "dragon82": PlayerMechanics(door: [0.111, 0.131, 0.317, 0.607], hinge: .bottom, angle: 33, carry: .transport,
                                    depth: 0.67, damped: true, backing: "bay_hifi"),
        // The eject button left of the holder opens it; STOP only stops.
        "silver79": PlayerMechanics(door: [0.08, 0.054, 0.318, 0.594], hinge: .bottom, angle: 38, carry: .transport,
                                    keys: [.rewind, .play, .fastForward, .pause, .stop],
                                    eject: [0.024, 0.4, 0.037, 0.067], backing: "bay_field"),
        "es88": PlayerMechanics(door: [0.102, 0.118, 0.32, 0.724], hinge: .bottom, angle: 35, carry: .transport,
                                keys: [.rewind, .play, .fastForward, .stop, .pause],
                                eject: [0.022, 0.54, 0.076, 0.084], depth: 0.75, damped: true, backing: "bay_hifi"),

        // Spindle Studio. Measured on the supplied plates (scripts/studio_assets.py), the
        // keys being the ones printed on each face, in their printed order.
        // S-85: the whole brushed upper panel is the holder, the tape standing upright in
        // it; hung from its left edge (the latch side is the right). Keys stay on the base.
        "s85": PlayerMechanics(door: [0.05509, 0.0027, 0.89605, 0.81431], hinge: .left, angle: 70, carry: .transport,
                               keys: [.play, .stop, .rewind, .fastForward],
                               spots: [[0.06653, 0.87914, 0.22037, 0.08643], [0.29834, 0.87914, 0.21414, 0.08643],
                                       [0.51871, 0.87914, 0.2183, 0.08643], [0.7422, 0.87914, 0.19751, 0.08643]],
                               spotSide: .front, depth: 0.27),
        // D-82: the hinge knuckles show along the holder's bottom edge; a damped
        // front-loading holder. Keys left to right as printed: REW PLAY FF STOP.
        "d82": PlayerMechanics(door: [0.12538, 0.0679, 0.43193, 0.59105], hinge: .bottom, angle: 33, carry: .transport,
                               keys: [.rewind, .play, .fastForward, .stop],
                               spots: [[0.14278, 0.71759, 0.09877, 0.15895], [0.24411, 0.71759, 0.09621, 0.15895],
                                       [0.34442, 0.71759, 0.09672, 0.15895], [0.44319, 0.71759, 0.09621, 0.15895]],
                               spotSide: .front, depth: 0.6, damped: true, backing: "bay_hifi"),
        // T-94: the clear inner lid tips forward from its bottom edge, opened by the latch
        // at the top centre; the tape stays in its well. PLAY STOP REW FF on the base.
        "t94": PlayerMechanics(door: [0.1355, 0.13355, 0.72839, 0.60375], hinge: .bottom, angle: 70, carry: .transport,
                               keys: [.play, .stop, .rewind, .fastForward],
                               spots: [[0.21398, 0.79801, 0.13121, 0.16004], [0.36726, 0.79801, 0.12324, 0.16004],
                                       [0.5138, 0.79801, 0.12262, 0.16004], [0.6591, 0.79801, 0.12998, 0.16004]],
                               spotSide: .front, eject: [0.44022, 0.0011, 0.11833, 0.04636], depth: 0.3),
    ]
}

extension PlayerModel {
    var mechanics: PlayerMechanics { PlayerMechanics.find(id) }
}
