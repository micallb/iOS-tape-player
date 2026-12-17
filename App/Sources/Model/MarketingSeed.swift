#if DEBUG
import SwiftUI
import UIKit

/// TEMPORARY label-review screenshot mode (removed before integration review).
/// Screenshot mode, for App Store and marketing pictures. Only in Debug builds, and only
/// when launched with `-marketingSeed YES`: the collection is swapped for a shelf of
/// made-up mixtapes (no real artists, no real album art) that all play the demo songs.
///
/// Other launch arguments read in `RootView` (all optional):
///   -screenshotTape <n>         put tape n of the shelf in the deck (0 = first)
///   -screenshotPlay YES         and press PLAY
///   -screenshotScreen <name>    shelf | settings | players | editor | liner
///   -screenshotDetent medium    the shelf sheet at half height (player above it)
///   -screenshotLandscape YES    turn the window to landscape (iPad)
enum MarketingSeed {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "marketingSeed") }

    private struct Mix {
        let title: String
        let artist: String
        let shell: ShellStyle
        let label: LabelStyle
        let ink: InkStyle
        let art: Art?
        let minutes: Double
        /// How far through side A it was left, 0…1.
        let wound: Double
        let a: [(String, String, Int)]
        let b: [(String, String, Int)]
    }

    enum Art { case sunset, grid, rings, bands, dots, waves, bloom, checker }

    private static let A: [(String, String, Int)] = [("Opening", "Test Band", 212), ("Second Song", "Test Band", 198), ("Third Song", "Test Band", 231)]
    private static let B: [(String, String, Int)] = [("Fourth Song", "Test Band", 205), ("Fifth Song", "Test Band", 244)]

    /// Label review: the four curated designs with short, long and non-Latin titles, custom
    /// lettering on them, and three older labels that must look as they did.
    private static let mixes: [Mix] = [
        Mix(title: "After Dark", artist: "Label Test", shell: .cobalt, label: .hifi, ink: .precisionPrint, art: nil,
            minutes: 30, wound: 0.3, a: A, b: B),
        Mix(title: "Road Songs", artist: "Label Test", shell: .clear, label: .personal, ink: .ballpoint, art: nil,
            minutes: 30, wound: 0.3, a: A, b: B),
        Mix(title: "Night Shift", artist: "Label Test", shell: .amber, label: .analog, ink: .precisionPrint, art: nil,
            minutes: 30, wound: 0.3, a: A, b: B),
        Mix(title: "First Take", artist: "Label Test", shell: .frostedBlue, label: .studioTake, ink: .feltTip, art: nil,
            minutes: 30, wound: 0.3, a: A, b: B),
        Mix(title: "The Very Long Drive Home Through the Mountains in Winter", artist: "Label Test", shell: .cobalt, label: .hifi, ink: .precisionPrint, art: nil,
            minutes: 45, wound: 0.3, a: A, b: B),
        Mix(title: "The Very Long Drive Home Through the Mountains in Winter", artist: "Label Test", shell: .clear, label: .personal, ink: .ballpoint, art: nil,
            minutes: 45, wound: 0.3, a: A, b: B),
        Mix(title: "The Very Long Drive Home Through the Mountains in Winter", artist: "Label Test", shell: .amber, label: .analog, ink: .precisionPrint, art: nil,
            minutes: 60, wound: 0.3, a: A, b: B),
        Mix(title: "The Very Long Drive Home Through the Mountains in Winter", artist: "Label Test", shell: .frostedBlue, label: .studioTake, ink: .feltTip, art: nil,
            minutes: 50, wound: 0.3, a: A, b: B),
        Mix(title: "東京の夜 🌙", artist: "Label Test", shell: .cobalt, label: .hifi, ink: .precisionPrint, art: nil,
            minutes: 23, wound: 0.3, a: A, b: B),
        Mix(title: "Música para el café ☕️", artist: "Label Test", shell: .clear, label: .personal, ink: .ballpoint, art: nil,
            minutes: 23, wound: 0.3, a: A, b: B),
        Mix(title: "Ночная смена", artist: "Label Test", shell: .amber, label: .analog, ink: .precisionPrint, art: nil,
            minutes: 45, wound: 0.3, a: A, b: B),
        Mix(title: "🎸 Garage Demos 🎤", artist: "Label Test", shell: .frostedBlue, label: .studioTake, ink: .feltTip, art: nil,
            minutes: 30, wound: 0.3, a: A, b: B),
        Mix(title: "Typed On Purpose", artist: "Label Test", shell: .cobalt, label: .hifi, ink: .typewriter, art: nil,
            minutes: 30, wound: 0.3, a: A, b: B),
        Mix(title: "Label Maker Mix", artist: "Label Test", shell: .clear, label: .personal, ink: .labelMaker, art: nil,
            minutes: 30, wound: 0.3, a: A, b: B),
        Mix(title: "Felt Tip Analog", artist: "Label Test", shell: .amber, label: .analog, ink: .feltTip, art: nil,
            minutes: 30, wound: 0.3, a: A, b: B),
        Mix(title: "Printed Studio", artist: "Label Test", shell: .smoke, label: .studioTake, ink: .precisionPrint, art: nil,
            minutes: 30, wound: 0.3, a: A, b: B),
        Mix(title: "Old Classic Label", artist: "Label Test", shell: .smoke, label: .classic, ink: .typewriter, art: nil,
            minutes: 30, wound: 0.3, a: A, b: B),
        Mix(title: "Kraft Rub-On", artist: "Label Test", shell: .white, label: .kraft, ink: .rubOn, art: nil,
            minutes: 45, wound: 0.3, a: A, b: B),
        Mix(title: "Album Art Label", artist: "Label Test", shell: .black, label: .artwork, ink: .typewriter, art: .sunset,
            minutes: 30, wound: 0.3, a: A, b: B),
    ]

    /// Swap the collection for the made-up shelf, once per install.
    static func install(into library: TapeLibrary) {
        let d = UserDefaults.standard
        guard isOn, !d.bool(forKey: "marketingSeedDone") else { return }
        let files = library.looseTracks.compactMap(\.fileName)
        guard !files.isEmpty else { return }
        var n = 0
        func ref(_ t: (String, String, Int)) -> TrackRef {
            defer { n += 1 }
            return TrackRef(title: t.0, artist: t.1, duration: Double(t.2), fileName: files[n % files.count])
        }
        var tapes: [Tape] = []
        let now = Date()
        for (i, m) in mixes.enumerated() {
            var tape = Tape(title: m.title, artist: m.artist, source: .files,
                            sideA: m.a.map(ref), sideB: m.b.map(ref),
                            minutesPerSide: m.minutes, shell: m.shell, label: m.label, tapeType: .metal, ink: m.ink)
            if let art = m.art {
                tape.artworkFile = library.saveImage(render(art), name: "seed_\(i).jpg", maxSide: 800)
            }
            tape.created = now.addingTimeInterval(-Double(i) * 86_400 * 3)
            tape.wound = m.minutes * 60 * m.wound
            tape.originalChecked = true
            tapes.append(tape)
        }
        // The demo tape stays at the back of the shelf.
        for var t in library.tapes {
            t.originalChecked = true
            tapes.append(t)
        }
        library.replaceAll(tapes)
        d.set(true, forKey: "marketingSeedDone")
    }

    // MARK: made-up album art

    static func render(_ art: Art) -> UIImage {
        let side: CGFloat = 800
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            let c = ctx.cgContext
            let rect = CGRect(x: 0, y: 0, width: side, height: side)
            func fill(_ color: UIColor, _ r: CGRect) { color.setFill(); c.fill(r) }
            func gradient(_ colors: [UIColor], from: CGPoint, to: CGPoint) {
                let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: nil)!
                c.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            func hex(_ v: UInt32) -> UIColor {
                UIColor(red: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: 1)
            }
            switch art {
            case .grid:
                gradient([hex(0x120428), hex(0x3a0b5c), hex(0xff3f8e)], from: .zero, to: CGPoint(x: 0, y: side * 0.62))
                // Sun with slats.
                c.saveGState()
                c.addEllipse(in: CGRect(x: side * 0.25, y: side * 0.14, width: side * 0.5, height: side * 0.5))
                c.clip()
                gradient([hex(0xffe14d), hex(0xff6a3d), hex(0xff2d7a)], from: CGPoint(x: 0, y: side * 0.14), to: CGPoint(x: 0, y: side * 0.62))
                c.restoreGState()
                for k in 0..<6 {
                    let y = side * (0.42 + Double(k) * 0.035)
                    fill(hex(0x3a0b5c), CGRect(x: 0, y: y, width: side, height: 4 + CGFloat(k) * 2.4))
                }
                fill(hex(0x0b0220), CGRect(x: 0, y: side * 0.62, width: side, height: side * 0.38))
                c.setStrokeColor(hex(0x2ef2ff).cgColor)
                c.setLineWidth(3)
                for k in 0..<9 {
                    let t = Double(k) / 8
                    c.move(to: CGPoint(x: side * 0.5, y: side * 0.62))
                    c.addLine(to: CGPoint(x: side * (-0.8 + 2.6 * t), y: side))
                }
                for k in 0..<7 {
                    let y = side * 0.62 + side * 0.38 * pow(Double(k + 1) / 7, 1.8)
                    c.move(to: CGPoint(x: 0, y: y)); c.addLine(to: CGPoint(x: side, y: y))
                }
                c.strokePath()
            case .sunset:
                gradient([hex(0x1f1147), hex(0xc2416b), hex(0xf6a34a), hex(0xfde3a0)], from: .zero, to: CGPoint(x: 0, y: side))
                hex(0xfff4d6).withAlphaComponent(0.9).setFill()
                c.fillEllipse(in: CGRect(x: side * 0.32, y: side * 0.44, width: side * 0.36, height: side * 0.36))
                fill(hex(0x2a1640), CGRect(x: 0, y: side * 0.68, width: side, height: side * 0.32))
                for k in 0..<5 {
                    let y = side * (0.72 + Double(k) * 0.05)
                    fill(hex(0xf6a34a).withAlphaComponent(0.55 - Double(k) * 0.09),
                         CGRect(x: side * (0.3 + Double(k) * 0.03), y: y, width: side * (0.4 - Double(k) * 0.06), height: 6))
                }
            case .rings:
                fill(hex(0xf7d6e0), rect)
                let colors = [hex(0xe63973), hex(0xf28ab2), hex(0xfbe3a1), hex(0x7a2e8c), hex(0xf7d6e0)]
                for k in 0..<10 {
                    let r = side * (0.62 - Double(k) * 0.06)
                    colors[k % colors.count].setFill()
                    c.fillEllipse(in: CGRect(x: side / 2 - r, y: side / 2 - r, width: r * 2, height: r * 2))
                }
            case .bands:
                let colors = [hex(0x0b1d3a), hex(0x143d6b), hex(0x1f6f8b), hex(0x3fb6a8), hex(0x9be3c3), hex(0xf2f7d9)]
                for (k, col) in colors.enumerated() {
                    fill(col, CGRect(x: 0, y: side * Double(k) / 6, width: side, height: side / 6 + 1))
                }
                hex(0xf2f7d9).setFill()
                c.fillEllipse(in: CGRect(x: side * 0.62, y: side * 0.12, width: side * 0.16, height: side * 0.16))
            case .dots:
                fill(hex(0xfff3e2), rect)
                let colors = [hex(0xff5a5f), hex(0x00b3a6), hex(0xffb400), hex(0x6c5ce7), hex(0xff8ac6)]
                var seed: UInt64 = 7
                func rnd() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
                for k in 0..<38 {
                    let r = side * (0.03 + 0.09 * rnd())
                    colors[k % colors.count].setFill()
                    c.fillEllipse(in: CGRect(x: side * rnd() - r, y: side * rnd() - r, width: r * 2, height: r * 2))
                }
            case .waves:
                gradient([hex(0x8fe3f0), hex(0x1d8fb8), hex(0x0b3557)], from: .zero, to: CGPoint(x: 0, y: side))
                for k in 0..<7 {
                    let base: CGFloat = side * (0.3 + CGFloat(k) * 0.1)
                    let path = UIBezierPath()
                    path.move(to: CGPoint(x: 0, y: base))
                    var x: CGFloat = 0
                    while x <= side {
                        let angle: CGFloat = x / side * CGFloat.pi * 4 + CGFloat(k)
                        path.addLine(to: CGPoint(x: x, y: base + 22 * sin(angle)))
                        x += 8
                    }
                    path.addLine(to: CGPoint(x: side, y: side)); path.addLine(to: CGPoint(x: 0, y: side)); path.close()
                    UIColor.white.withAlphaComponent(0.08 + Double(k) * 0.02).setFill()
                    path.fill()
                }
            case .bloom:
                fill(hex(0x16302b), rect)
                let petals = [hex(0xf2a7c3), hex(0xf7cf6b), hex(0xb8e0c2), hex(0xf28c6b)]
                let centers = [CGPoint(x: 0.3, y: 0.35), CGPoint(x: 0.7, y: 0.3), CGPoint(x: 0.5, y: 0.68), CGPoint(x: 0.18, y: 0.78), CGPoint(x: 0.84, y: 0.74)]
                for (i, p) in centers.enumerated() {
                    let cx: CGFloat = side * p.x, cy: CGFloat = side * p.y, r: CGFloat = side * (i == 2 ? 0.17 : 0.11)
                    petals[i % petals.count].setFill()
                    for k in 0..<8 {
                        let a = CGFloat(k) / 8 * 2 * CGFloat.pi
                        let px: CGFloat = cx + cos(a) * r * 0.7 - r * 0.45
                        let py: CGFloat = cy + sin(a) * r * 0.7 - r * 0.45
                        c.fillEllipse(in: CGRect(x: px, y: py, width: r * 0.9, height: r * 0.9))
                    }
                    hex(0xfff2c2).setFill()
                    c.fillEllipse(in: CGRect(x: cx - r * 0.32, y: cy - r * 0.32, width: r * 0.64, height: r * 0.64))
                }
            case .checker:
                fill(hex(0x14101f), rect)
                let n = 10
                let cell = side / CGFloat(n)
                for y in 0..<n {
                    for x in 0..<n where (x + y) % 2 == 0 {
                        let t = Double(y) / Double(n)
                        UIColor(hue: 0.78 + 0.2 * t, saturation: 0.7, brightness: 0.35 + 0.5 * (1 - t), alpha: 1).setFill()
                        c.fill(CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell, height: cell))
                    }
                }
                c.saveGState()
                c.addEllipse(in: CGRect(x: side * 0.28, y: side * 0.22, width: side * 0.44, height: side * 0.44))
                c.clip()
                gradient([hex(0xffffff), hex(0xb7b7c9), hex(0x5c5c78)], from: CGPoint(x: side * 0.3, y: side * 0.22), to: CGPoint(x: side * 0.7, y: side * 0.66))
                c.setStrokeColor(UIColor.black.withAlphaComponent(0.25).cgColor)
                c.setLineWidth(2)
                for k in 0..<12 {
                    let v = side * (0.22 + Double(k) * 0.04)
                    c.move(to: CGPoint(x: 0, y: v)); c.addLine(to: CGPoint(x: side, y: v))
                    c.move(to: CGPoint(x: v + side * 0.06, y: 0)); c.addLine(to: CGPoint(x: v + side * 0.06, y: side))
                }
                c.strokePath()
                c.restoreGState()
            }
        }
    }
}
/// TEMPORARY label review: the seeded tapes four at a time, both sides in 2D, or (page 5)
/// the exact pictures the 3D shell is textured with. `-screenshotPage n`.
struct LabelGallery: View {
    @Environment(TapeLibrary.self) var library

    var body: some View {
        let page = UserDefaults.standard.integer(forKey: "screenshotPage")
        let seeded = library.tapes.filter { $0.artist == "Label Test" }
        let tapes = page >= 5 ? Array(seeded.prefix(4)) : Array(seeded.dropFirst(page * 4).prefix(4))
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(fontStatus).font(.system(size: 11, design: .monospaced)).foregroundStyle(.white)
                Text(page >= 5 ? "3D shell textures (Objects3D.shellImage), side A | side B" : "2D CassetteView, side A | side B · page \(page)")
                    .font(.caption.bold()).foregroundStyle(.white)
                ForEach(tapes) { tape in
                    Text("\(tape.label.name) · \(tape.shell.name) · \(tape.ink.name) · C\(Int(tape.minutesPerSide * 2))")
                        .font(.system(size: 10)).foregroundStyle(.white.opacity(0.8))
                    HStack(spacing: 6) {
                        ForEach([Side.a, .b], id: \.self) { side in
                            if page >= 5 {
                                if let img = Objects3D.shellImage(tape, side: side, library: library) {
                                    Image(uiImage: img).resizable().aspectRatio(contentMode: .fit)
                                }
                            } else {
                                CassetteView(tape: tape, side: side)
                            }
                        }
                    }
                }
            }
            .padding(8)
            .padding(.top, 40)
        }
        .background(Color(white: 0.28))
        .ignoresSafeArea()
    }

    private var fontStatus: String {
        [LabelFont.print, LabelFont.printBold, LabelFont.hand, LabelFont.handBold]
            .map { "\($0): \(UIFont(name: $0, size: 12) == nil ? "MISSING" : "loaded")" }
            .joined(separator: "\n")
    }
}
#endif
