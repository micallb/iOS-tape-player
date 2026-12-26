import SwiftUI
import UIKit

// The working instruments of a photographed machine: its tape counter, LED level bars
// and moving-coil needles, drawn live over the photograph exactly where the real ones
// are (Skin/instruments_<id>.json, measured by scripts/plate_instruments.py). They show
// what the deck is doing: the counter in step with the one under the cassette, the
// meters with the music (measured from a file tape, modelled for Apple Music, which
// doesn't share its audio).

struct InstrumentSpec: Decodable {
    struct Counter: Decodable {
        /// The digits' area, and the window round them to clear first (fractions of the plate).
        let rect: [Double]
        let cover: [Double]?
        let digits: Int
        let ink: String
        let bg: String
        /// How far the digits lean, as a share of their height.
        let slant: Double?
    }

    struct LEDs: Decodable {
        /// Each channel's segments, first to light first.
        let segments: [[[Double]]]
        /// The level (dB against 0 VU) at which each segment lights.
        let db: [Double]
        let on: [String]
        let off: [String]
        /// Areas cleared first, so the photo's own lit segments never show.
        let cover: [[Double]]
        let bg: String?
    }

    struct Needles: Decodable {
        /// The window each needle is seen through.
        let faces: [[Double]]
        let pivots: [[Double]]
        /// Angles in degrees (y down): at rest, where the red zone starts and at the end
        /// of the scale.
        let rest: [Double]
        let zero: [Double]
        let end: [Double]
        /// The reading where the red zone starts: 0 VU (0.708) unless it says otherwise.
        let zeroPos: Double?
        /// The meter reading (VU voltage ratio, 1 = +3 VU) at the end of the scale.
        let endPos: Double
        /// Needle length and width, as fractions of the plate's width.
        let tip: [Double]
        let ink: String
        let width: Double
    }

    let counter: Counter?
    let leds: LEDs?
    let needles: Needles?

    /// Specs read so far, by player (nil: that player has none).
    private static let cache = LockedValue<[String: InstrumentSpec?]>([:])

    static func find(_ id: String) -> InstrumentSpec? {
        if let known = cache.withLock({ $0[id] }) { return known }
        let spec = Skin.decode(InstrumentSpec.self, "instruments_\(id)").flatMap { $0.isUsable ? $0 : nil }
        cache.withLock { $0[id] = .some(spec) }
        return spec
    }

    /// Every list the right length, so drawing never indexes past one.
    private var isUsable: Bool {
        if let c = counter, c.rect.count != 4 || c.digits < 1 || c.digits > 6 { return false }
        if let l = leds {
            let n = l.db.count
            guard n > 0, l.on.count == n, l.off.count == n,
                  l.segments.allSatisfy({ $0.count == n && $0.allSatisfy { $0.count == 4 } }),
                  l.cover.allSatisfy({ $0.count == 4 }) else { return false }
        }
        if let m = needles {
            let n = m.faces.count
            guard [m.pivots.count, m.rest.count, m.zero.count, m.end.count, m.tip.count].allSatisfy({ $0 == n }),
                  m.faces.allSatisfy({ $0.count == 4 }), m.pivots.allSatisfy({ $0.count == 2 }) else { return false }
        }
        return counter != nil || leds != nil || needles != nil
    }

    /// The parts of the plate the instruments draw on, each drawn (and, in 3D, textured)
    /// on its own.
    var regions: [InstrumentRegion] {
        var out: [InstrumentRegion] = []
        if let c = counter { out.append(.counter(Self.rect(c.cover ?? c.rect))) }
        if let l = leds {
            for (ch, segs) in l.segments.enumerated() {
                var r = l.cover.indices.contains(ch) ? Self.rect(l.cover[ch]) : .null
                for s in segs { r = r.union(Self.rect(s)) }
                out.append(.leds(ch, r.insetBy(dx: -0.002, dy: -0.004)))
            }
        }
        if let m = needles {
            for (i, f) in m.faces.enumerated() { out.append(.needle(i, Self.rect(f))) }
        }
        return out
    }

    static func rect(_ r: [Double]) -> CGRect {
        r.count == 4 ? CGRect(x: r[0], y: r[1], width: r[2], height: r[3]) : .zero
    }
}

/// One part of the plate that changes: where it is (fractions of the plate).
enum InstrumentRegion {
    case counter(CGRect)
    case leds(Int, CGRect)
    case needle(Int, CGRect)

    var rect: CGRect {
        switch self {
        case .counter(let r), .leds(_, let r), .needle(_, let r): r
        }
    }
}

/// What the instruments read at one moment.
struct InstrumentReading: Equatable {
    var left: Double = 0
    var right: Double = 0
    var counter: Int = 0

    init() {}

    init(_ deck: DeckController) {
        let l = deck.motion.needleL, r = deck.motion.needleR
        left = l.isFinite ? l : 0
        right = r.isFinite ? r : 0
        // The same count as the counter under the cassette, on as many digits as the
        // machine's own counter has.
        let raw = deck.motion.counter - deck.counterOffset
        let v = (raw.truncatingRemainder(dividingBy: 10000) + 10000).truncatingRemainder(dividingBy: 10000)
        counter = v.isFinite ? Int(v) : 0
    }

    func level(_ channel: Int) -> Double { channel == 0 ? left : right }

    /// A meter reading (VU voltage ratio) as dB against 0 VU.
    static func db(_ pos: Double) -> Double {
        pos > 1e-4 ? 20 * log10(pos * 1.4125) : -100
    }
}

/// Draws the instruments with Core Graphics, in a context whose space is the whole
/// plate at `plate` size (so the same drawing serves the flat face and the 3D model).
enum InstrumentPainter {
    static func draw(_ spec: InstrumentSpec, _ reading: InstrumentReading, region: InstrumentRegion,
                     in g: CGContext, plate: CGSize) {
        switch region {
        case .counter:
            if let c = spec.counter { counter(c, value: reading.counter, in: g, plate: plate) }
        case .leds(let ch, _):
            if let l = spec.leds { leds(l, channel: ch, level: reading.level(ch), in: g, plate: plate) }
        case .needle(let i, _):
            if let m = spec.needles { needle(m, index: i, level: reading.level(i), in: g, plate: plate) }
        }
    }

    private static func px(_ r: [Double], _ plate: CGSize) -> CGRect {
        guard r.count == 4 else { return .zero }
        return CGRect(x: r[0] * plate.width, y: r[1] * plate.height, width: r[2] * plate.width, height: r[3] * plate.height)
    }

    static func colour(_ hex: String?) -> UIColor {
        guard let hex, hex.count == 6, let v = UInt32(hex, radix: 16) else { return .black }
        return UIColor(red: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255,
                       blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    // MARK: counter

    /// Seven-segment digits, the unlit segments faintly there as on the real display.
    private static func counter(_ c: InstrumentSpec.Counter, value: Int, in g: CGContext, plate: CGSize) {
        let rect = px(c.rect, plate)
        g.setFillColor(colour(c.bg).cgColor)
        g.fill(px(c.cover ?? c.rect, plate))
        let ink = colour(c.ink)
        let n = c.digits
        let cell = rect.width / CGFloat(n)
        let h = rect.height
        let w = min(cell * 0.72, h * 0.62)
        let t = max(1, h * 0.11)
        let slant = CGFloat(c.slant ?? 0)
        var v = max(0, value)
        var digits: [Int] = []
        for _ in 0..<n { digits.insert(v % 10, at: 0); v /= 10 }
        for (i, d) in digits.enumerated() {
            let origin = CGPoint(x: rect.minX + cell * CGFloat(i) + (cell - w) / 2, y: rect.minY)
            let lit = Self.segments[d]
            for s in 0..<7 {
                let path = segment(s, origin: origin, w: w, h: h, t: t, slant: slant)
                g.saveGState()
                if lit[s] {
                    g.setShadow(offset: .zero, blur: t * 2.2, color: ink.withAlphaComponent(0.85).cgColor)
                    g.setFillColor(ink.cgColor)
                } else {
                    g.setFillColor(ink.withAlphaComponent(0.07).cgColor)
                }
                g.addPath(path)
                g.fillPath()
                g.restoreGState()
            }
        }
    }

    /// Which of a, b, c, d, e, f, g each digit lights.
    private static let segments: [[Bool]] = [
        [true, true, true, true, true, true, false], [false, true, true, false, false, false, false],
        [true, true, false, true, true, false, true], [true, true, true, true, false, false, true],
        [false, true, true, false, false, true, true], [true, false, true, true, false, true, true],
        [true, false, true, true, true, true, true], [true, true, true, false, false, false, false],
        [true, true, true, true, true, true, true], [true, true, true, true, false, true, true],
    ]

    /// One bevelled segment: a (top), b (top right), c (bottom right), d (bottom),
    /// e (bottom left), f (top left), g (middle).
    private static func segment(_ s: Int, origin o: CGPoint, w: CGFloat, h: CGFloat, t: CGFloat, slant: CGFloat) -> CGPath {
        let mid = h / 2, gap = t * 0.18
        func horizontal(_ y: CGFloat) -> [CGPoint] {
            [CGPoint(x: t / 2 + gap, y: y), CGPoint(x: t + gap, y: y - t / 2), CGPoint(x: w - t - gap, y: y - t / 2),
             CGPoint(x: w - t / 2 - gap, y: y), CGPoint(x: w - t - gap, y: y + t / 2), CGPoint(x: t + gap, y: y + t / 2)]
        }
        func vertical(_ x: CGFloat, _ y0: CGFloat, _ y1: CGFloat) -> [CGPoint] {
            [CGPoint(x: x, y: y0 + gap), CGPoint(x: x + t / 2, y: y0 + t / 2 + gap), CGPoint(x: x + t / 2, y: y1 - t / 2 - gap),
             CGPoint(x: x, y: y1 - gap), CGPoint(x: x - t / 2, y: y1 - t / 2 - gap), CGPoint(x: x - t / 2, y: y0 + t / 2 + gap)]
        }
        let pts: [CGPoint]
        switch s {
        case 0: pts = horizontal(t / 2)
        case 1: pts = vertical(w - t / 2, t / 2, mid)
        case 2: pts = vertical(w - t / 2, mid, h - t / 2)
        case 3: pts = horizontal(h - t / 2)
        case 4: pts = vertical(t / 2, mid, h - t / 2)
        case 5: pts = vertical(t / 2, t / 2, mid)
        default: pts = horizontal(mid)
        }
        let p = CGMutablePath()
        // Leaning digits: the top moves right of the bottom.
        p.addLines(between: pts.map { CGPoint(x: o.x + $0.x + (h - $0.y) * slant, y: o.y + $0.y) })
        p.closeSubpath()
        return p
    }

    // MARK: LED bars

    private static func leds(_ l: InstrumentSpec.LEDs, channel: Int, level: Double, in g: CGContext, plate: CGSize) {
        guard l.segments.indices.contains(channel) else { return }
        if let bg = l.bg, l.cover.indices.contains(channel) {
            g.setFillColor(colour(bg).cgColor)
            g.fill(px(l.cover[channel], plate))
        }
        let db = InstrumentReading.db(level)
        for (i, r) in l.segments[channel].enumerated() {
            let rect = px(r, plate)
            let lit = db >= l.db[i]
            let shape = CGPath(roundedRect: rect, cornerWidth: min(rect.width, rect.height) * 0.12,
                               cornerHeight: min(rect.width, rect.height) * 0.12, transform: nil)
            g.saveGState()
            if lit {
                let c = colour(l.on[i])
                g.setShadow(offset: .zero, blur: min(rect.width, rect.height) * 0.9, color: c.withAlphaComponent(0.9).cgColor)
                g.setFillColor(c.cgColor)
                g.addPath(shape)
                g.fillPath()
                // The hot centre of the lens.
                g.setShadow(offset: .zero, blur: 0, color: nil)
                g.setFillColor(UIColor.white.withAlphaComponent(0.22).cgColor)
                g.fill(rect.insetBy(dx: rect.width * 0.22, dy: rect.height * 0.3))
            } else {
                g.setFillColor(colour(l.off[i]).cgColor)
                g.addPath(shape)
                g.fillPath()
            }
            g.restoreGState()
        }
    }

    // MARK: needles

    /// The needle's angle (radians, y down) for a meter reading, along the printed scale.
    static func angle(_ m: InstrumentSpec.Needles, index i: Int, level: Double) -> CGFloat {
        let pos = min(max(0, level), m.endPos * 1.03)
        let z = m.zeroPos ?? 0.708
        let deg: Double
        if pos <= z {
            deg = m.rest[i] + (m.zero[i] - m.rest[i]) * pos / max(0.01, z)
        } else {
            deg = m.zero[i] + (m.end[i] - m.zero[i]) * (pos - z) / max(0.01, m.endPos - z)
        }
        return CGFloat(deg * .pi / 180)
    }

    private static func needle(_ m: InstrumentSpec.Needles, index i: Int, level: Double, in g: CGContext, plate: CGSize) {
        guard m.faces.indices.contains(i) else { return }
        let face = px(m.faces[i], plate)
        let pivot = CGPoint(x: m.pivots[i][0] * plate.width, y: m.pivots[i][1] * plate.height)
        let a = angle(m, index: i, level: level)
        let len = CGFloat(m.tip[i]) * plate.width
        let tip = CGPoint(x: pivot.x + cos(a) * len, y: pivot.y + sin(a) * len)
        let ink = colour(m.ink)
        let width = max(1.1, CGFloat(m.width) * plate.width)
        g.saveGState()
        g.clip(to: face)
        g.setLineCap(.round)
        // Its shadow on a light face, a little below and to the right.
        var r: CGFloat = 0, gr: CGFloat = 0, b: CGFloat = 0
        ink.getRed(&r, green: &gr, blue: &b, alpha: nil)
        if 0.3 * r + 0.59 * gr + 0.11 * b < 0.3 {
            g.setStrokeColor(UIColor.black.withAlphaComponent(0.16).cgColor)
            g.setLineWidth(width * 1.6)
            g.move(to: CGPoint(x: pivot.x + width * 1.4, y: pivot.y + width * 2))
            g.addLine(to: CGPoint(x: tip.x + width * 1.4, y: tip.y + width * 2))
            g.strokePath()
        }
        g.setStrokeColor(ink.cgColor)
        g.setLineWidth(width)
        g.move(to: pivot)
        g.addLine(to: tip)
        g.strokePath()
        g.restoreGState()
    }
}

/// The instruments over a photographed plate on the flat face, live.
struct PlateInstrumentsView: View {
    let spec: InstrumentSpec
    @Environment(DeckController.self) private var deck

    var body: some View {
        let reading = InstrumentReading(deck)
        let regions = spec.regions
        Canvas { ctx, size in
            ctx.withCGContext { g in
                for r in regions { InstrumentPainter.draw(spec, reading, region: r, in: g, plate: size) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
