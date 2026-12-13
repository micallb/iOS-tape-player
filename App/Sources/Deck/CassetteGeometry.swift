import CoreGraphics
import Foundation

/// Real Compact Cassette dimensions, in millimetres (IEC 60094). Everything that is
/// drawn or simulated about a tape uses these numbers.
enum CassetteGeometry {
    static let width: CGFloat = 100.4
    static let height: CGFloat = 63.8
    static let hubY: CGFloat = 27.6
    static let hubSpacing: CGFloat = 42.5
    static var leftHub: CGPoint { CGPoint(x: width / 2 - hubSpacing / 2, y: hubY) }
    static var rightHub: CGPoint { CGPoint(x: width / 2 + hubSpacing / 2, y: hubY) }
    /// Outer radius of the plastic hub the tape is wound on.
    static let hubRadius: CGFloat = 10.9
    /// Radius of the spindle hole in the hub.
    static let spindleHoleRadius: CGFloat = 4.1
    /// Tape speed: 4.76 cm/s = 47.6 mm per second of tape.
    static let tapeSpeed: Double = 47.6

    /// Radius of a completely full reel for a given side length.
    static func fullRadius(minutesPerSide m: Double) -> CGFloat {
        // Longer tapes use thinner tape, so a C90 isn't three times fatter than a C30.
        let r = 15.6 + 2.2 * log2(max(0.5, m) / 15)
        return CGFloat(min(20.6, max(16.8, r)))
    }

    /// Radius of a pack holding `fraction` (0...1) of the tape. Area is conserved,
    /// so the pack grows quickly at first and slowly near full, just like the real thing.
    static func packRadius(fraction: Double, minutesPerSide m: Double) -> CGFloat {
        let rh = Double(hubRadius), rf = Double(fullRadius(minutesPerSide: m))
        let f = min(1, max(0, fraction))
        return CGFloat((rh * rh + (rf * rf - rh * rh) * f).squareRoot())
    }

    /// Corner guide rollers that the tape wraps around at the bottom.
    static let leftGuide = CGPoint(x: 8.2, y: 54.0)
    static let rightGuide = CGPoint(x: width - 8.2, y: 54.0)
    static let guideRadius: CGFloat = 1.9
    static let tapeRunY: CGFloat = 56.0

    /// Point where a line from `p` touches the circle (centre `c`, radius `r`) on the
    /// outer side (the side away from the cassette's centre line).
    static func tangentPoint(from p: CGPoint, center c: CGPoint, radius r: CGFloat, outerLeft: Bool) -> CGPoint {
        let dx = p.x - c.x, dy = p.y - c.y
        let d = max(r + 0.01, (dx * dx + dy * dy).squareRoot())
        let base = atan2(dy, dx)
        let off = acos(r / d)
        let a1 = base + off, a2 = base - off
        let p1 = CGPoint(x: c.x + r * cos(a1), y: c.y + r * sin(a1))
        let p2 = CGPoint(x: c.x + r * cos(a2), y: c.y + r * sin(a2))
        return outerLeft ? (p1.x < p2.x ? p1 : p2) : (p1.x > p2.x ? p1 : p2)
    }
}
