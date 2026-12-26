import UIKit
import SwiftUI

/// Studio cover designs: eight made-up covers drawn on the phone, for a tape that has no
/// album art of its own. The demo tapes use these same designs (scripts/make_demo_backup.py
/// draws them the same way), so every cover in the demo can be made in the app.
enum CoverDesign: String, CaseIterable, Identifiable {
    case grid, sunset, rings, bands, dots, waves, bloom, checker
    var id: String { rawValue }

    var name: String {
        switch self {
        case .grid: "Neon grid"
        case .sunset: "Sunset"
        case .rings: "Rings"
        case .bands: "Polar bands"
        case .dots: "Candy dots"
        case .waves: "Waves"
        case .bloom: "Bloom"
        case .checker: "Disco checker"
        }
    }

    /// The cover, square, `side` pixels across.
    func render(side: CGFloat = 800) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { r in
            draw(r.cgContext, side)
        }
    }

    // MARK: drawing

    private func draw(_ c: CGContext, _ S: CGFloat) {
        switch self {
        case .grid:
            Self.vgrad(c, [0x120428, 0x3a0b5c, 0xff3f8e], S, 0, S * 0.62)
            c.saveGState()
            c.addEllipse(in: CGRect(x: S * 0.25, y: S * 0.14, width: S * 0.5, height: S * 0.5))
            c.clip()
            Self.vgrad(c, [0xffe14d, 0xff6a3d, 0xff2d7a], S, S * 0.14, S * 0.62)
            c.restoreGState()
            Self.fill(c, 0x3a0b5c)
            for k in 0..<6 {
                let y = S * (0.42 + CGFloat(k) * 0.035)
                c.fill(CGRect(x: 0, y: y, width: S, height: 4 + CGFloat(k) * 2.4))
            }
            Self.fill(c, 0x0b0220)
            c.fill(CGRect(x: 0, y: S * 0.62, width: S, height: S * 0.38))
            Self.stroke(c, 0x2ef2ff, width: 3)
            for k in 0..<9 {
                let t = CGFloat(k) / 8
                c.move(to: CGPoint(x: S * 0.5, y: S * 0.62))
                c.addLine(to: CGPoint(x: S * (-0.8 + 2.6 * t), y: S))
            }
            for k in 0..<7 {
                let y = S * 0.62 + S * 0.38 * pow(CGFloat(k + 1) / 7, 1.8)
                c.move(to: CGPoint(x: 0, y: y))
                c.addLine(to: CGPoint(x: S, y: y))
            }
            c.strokePath()

        case .sunset:
            Self.vgrad(c, [0x1f1147, 0xc2416b, 0xf6a34a, 0xfde3a0], S, 0, S)
            Self.fill(c, 0xfff4d6)
            c.fillEllipse(in: CGRect(x: S * 0.32, y: S * 0.44, width: S * 0.36, height: S * 0.36))
            Self.fill(c, 0x2a1640)
            c.fill(CGRect(x: 0, y: S * 0.68, width: S, height: S * 0.32))
            Self.fill(c, 0xf6a34a)
            for k in 0..<5 {
                let kk = CGFloat(k)
                c.fill(CGRect(x: S * (0.3 + kk * 0.03), y: S * (0.72 + kk * 0.05), width: S * (0.4 - kk * 0.06), height: 6))
            }

        case .rings:
            Self.fill(c, 0xf7d6e0)
            c.fill(CGRect(x: 0, y: 0, width: S, height: S))
            let cols: [UInt32] = [0xe63973, 0xf28ab2, 0xfbe3a1, 0x7a2e8c, 0xf7d6e0]
            for k in 0..<10 {
                let r = S * (0.62 - CGFloat(k) * 0.06)
                Self.fill(c, cols[k % 5])
                c.fillEllipse(in: CGRect(x: S / 2 - r, y: S / 2 - r, width: r * 2, height: r * 2))
            }

        case .bands:
            let cols: [UInt32] = [0x0b1d3a, 0x143d6b, 0x1f6f8b, 0x3fb6a8, 0x9be3c3, 0xf2f7d9]
            for (k, col) in cols.enumerated() {
                Self.fill(c, col)
                c.fill(CGRect(x: 0, y: S * CGFloat(k) / 6, width: S, height: S / 6 + 1))
            }
            Self.fill(c, 0xf2f7d9)
            c.fillEllipse(in: CGRect(x: S * 0.62, y: S * 0.12, width: S * 0.16, height: S * 0.16))

        case .dots:
            Self.fill(c, 0xfff3e2)
            c.fill(CGRect(x: 0, y: 0, width: S, height: S))
            let cols: [UInt32] = [0xff5a5f, 0x00b3a6, 0xffb400, 0x6c5ce7, 0xff8ac6]
            var rng = SeededRandom(seed: 7)
            for k in 0..<38 {
                let r = S * (0.03 + 0.09 * rng.next())
                let x = S * rng.next(), y = S * rng.next()
                Self.fill(c, cols[k % 5])
                c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }

        case .waves:
            Self.vgrad(c, [0x8fe3f0, 0x1d8fb8, 0x0b3557], S, 0, S)
            for k in 0..<7 {
                let base = S * (0.3 + CGFloat(k) * 0.1)
                c.move(to: CGPoint(x: 0, y: base + 22 * sin(CGFloat(k))))
                var x: CGFloat = 0
                while x <= S + 8 {
                    c.addLine(to: CGPoint(x: x, y: base + 22 * sin(x / S * .pi * 4 + CGFloat(k))))
                    x += 8
                }
                c.addLine(to: CGPoint(x: S, y: S))
                c.addLine(to: CGPoint(x: 0, y: S))
                c.closePath()
                c.setFillColor(UIColor(white: 1, alpha: 0.08 + CGFloat(k) * 0.02).cgColor)
                c.fillPath()
            }

        case .bloom:
            Self.fill(c, 0x16302b)
            c.fill(CGRect(x: 0, y: 0, width: S, height: S))
            let petals: [UInt32] = [0xf2a7c3, 0xf7cf6b, 0xb8e0c2, 0xf28c6b]
            let spots: [(CGFloat, CGFloat)] = [(0.3, 0.35), (0.7, 0.3), (0.5, 0.68), (0.18, 0.78), (0.84, 0.74)]
            for (i, (px, py)) in spots.enumerated() {
                let cx = S * px, cy = S * py, r = S * (i == 2 ? 0.17 : 0.11)
                Self.fill(c, petals[i % 4])
                for k in 0..<8 {
                    let a = CGFloat(k) / 8 * 2 * .pi
                    let x = cx + cos(a) * r * 0.7 - r * 0.45, y = cy + sin(a) * r * 0.7 - r * 0.45
                    c.fillEllipse(in: CGRect(x: x, y: y, width: r * 0.9, height: r * 0.9))
                }
                Self.fill(c, 0xfff2c2)
                c.fillEllipse(in: CGRect(x: cx - r * 0.32, y: cy - r * 0.32, width: r * 0.64, height: r * 0.64))
            }

        case .checker:
            Self.fill(c, 0x14101f)
            c.fill(CGRect(x: 0, y: 0, width: S, height: S))
            let n = 10
            let cell = S / CGFloat(n)
            for y in 0..<n {
                for x in 0..<n where (x + y) % 2 == 0 {
                    let t = CGFloat(y) / CGFloat(n)
                    let hue = (0.78 + 0.2 * t).truncatingRemainder(dividingBy: 1)
                    c.setFillColor(UIColor(hue: hue, saturation: 0.7, brightness: 0.35 + 0.5 * (1 - t), alpha: 1).cgColor)
                    c.fill(CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell, height: cell))
                }
            }
            // The mirror ball.
            c.saveGState()
            c.addEllipse(in: CGRect(x: S * 0.28, y: S * 0.22, width: S * 0.44, height: S * 0.44))
            c.clip()
            Self.vgrad(c, [0xffffff, 0xb7b7c9, 0x5c5c78], S, S * 0.22, S * 0.66)
            c.setStrokeColor(UIColor(red: 70 / 255, green: 70 / 255, blue: 90 / 255, alpha: 1).cgColor)
            c.setLineWidth(2)
            for k in 0..<12 {
                let v = S * (0.22 + CGFloat(k) * 0.04)
                c.move(to: CGPoint(x: 0, y: v)); c.addLine(to: CGPoint(x: S, y: v))
                c.move(to: CGPoint(x: v + S * 0.06, y: 0)); c.addLine(to: CGPoint(x: v + S * 0.06, y: S))
            }
            c.strokePath()
            c.restoreGState()
        }
    }

    private static func color(_ hex: UInt32) -> CGColor {
        UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1).cgColor
    }

    private static func fill(_ c: CGContext, _ hex: UInt32) { c.setFillColor(color(hex)) }

    private static func stroke(_ c: CGContext, _ hex: UInt32, width: CGFloat) {
        c.setStrokeColor(color(hex))
        c.setLineWidth(width)
    }

    /// Even colour stops from `y0` to `y1`, across the whole width.
    private static func vgrad(_ c: CGContext, _ hexes: [UInt32], _ S: CGFloat, _ y0: CGFloat, _ y1: CGFloat) {
        let colors = hexes.map(color) as CFArray
        let stops = (0..<hexes.count).map { CGFloat($0) / CGFloat(max(1, hexes.count - 1)) }
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: stops) else { return }
        c.saveGState()
        c.clip(to: CGRect(x: 0, y: y0, width: S, height: y1 - y0))
        c.drawLinearGradient(g, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: [])
        c.restoreGState()
    }
}

/// The same dots every time.
private struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 | 1 }
    mutating func next() -> CGFloat {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return CGFloat(state >> 11) / CGFloat(1 << 53)
    }
}

/// A small thumbnail of a design, drawn once.
enum CoverDesignThumbnail {
    @MainActor private static var cache: [CoverDesign: UIImage] = [:]

    @MainActor static func image(_ d: CoverDesign) -> UIImage {
        if let hit = cache[d] { return hit }
        let img = d.render(side: 120)
        cache[d] = img
        return img
    }
}
