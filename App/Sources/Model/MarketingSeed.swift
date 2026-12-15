#if DEBUG
import SwiftUI
import UIKit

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

    private static let mixes: [Mix] = [
        Mix(title: "Night Drive", artist: "Neon Harbor", shell: .black, label: .artwork, ink: .typewriter, art: .grid,
            minutes: 30, wound: 0.38,
            a: [("Night Drive", "Neon Harbor", 252), ("Chrome Skyline", "Neon Harbor", 228), ("Tail Lights", "Neon Harbor", 241),
                ("After Hours", "Neon Harbor", 263), ("Overpass", "Neon Harbor", 199), ("Low Beam", "Neon Harbor", 236)],
            b: [("Exit 21", "Neon Harbor", 247), ("Mirrorball City", "Neon Harbor", 274), ("Static on the Radio", "Neon Harbor", 218),
                ("Coastline", "Neon Harbor", 255), ("Last Toll", "Neon Harbor", 231), ("Sunrise Mile", "Neon Harbor", 289)]),
        Mix(title: "Summer '86", artist: "for Jess, from Sam", shell: .clear, label: .stripes, ink: .labelMaker, art: nil,
            minutes: 45, wound: 0.22,
            a: [("Pool Party", "The Lifeguards", 201), ("Popsicle", "Daisy Chain", 186), ("Boardwalk", "Sandy & the Shells", 224),
                ("Cutoffs", "June Bugs", 198), ("Sprinkler Kids", "The Lawn Chairs", 177), ("Heatwave Hotline", "Lemon Tree", 215)],
            b: [("Fireflies", "Porch Lights", 232), ("Drive-In", "The Matinees", 208), ("Bike Bells", "Spoke Cards", 171),
                ("Last Day of August", "Daisy Chain", 245), ("Sunburn Slow Dance", "The Lifeguards", 263)]),
        Mix(title: "Kitchen Radio", artist: "Sunday Mornings", shell: .amber, label: .kraft, ink: .typewriter, art: nil,
            minutes: 30, wound: 0.6,
            a: [("Percolator", "The Breakfast Club Band", 192), ("Toast & Honey", "Marmalade", 205), ("Open Window", "Linen", 231),
                ("Cast Iron", "Old Oak Trio", 214), ("Second Cup", "Marmalade", 188)],
            b: [("Flour on the Floor", "Linen", 226), ("Saturday Paper", "The Crosswords", 199), ("Slow Simmer", "Old Oak Trio", 243),
                ("Dish Rack Waltz", "Linen", 181)]),
        Mix(title: "Analog Hearts", artist: "Velvet Static", shell: .smoke, label: .artwork, ink: .typewriter, art: .sunset,
            minutes: 30, wound: 0.1,
            a: [("Analog Hearts", "Velvet Static", 238), ("Polaroid", "Velvet Static", 214), ("Rewind Me", "Velvet Static", 247),
                ("Side B Feelings", "Velvet Static", 229), ("Hiss", "Velvet Static", 192)],
            b: [("Mixtape for You", "Velvet Static", 256), ("Pause Button", "Velvet Static", 201), ("Pencil & Reel", "Velvet Static", 233),
                ("Play It Again", "Velvet Static", 268)]),
        Mix(title: "Road Trip", artist: "Side Quests", shell: .cobalt, label: .classic, ink: .rubOn, art: nil,
            minutes: 45, wound: 0.45,
            a: [("Open Road", "Highway Choir", 246), ("Gas Station Coffee", "The Mileposts", 199), ("Cruise Control", "Big Sky", 233),
                ("Windows Down", "Wild Oats", 211), ("Motel Pool", "The Vacancies", 224), ("State Line", "Highway Choir", 257)],
            b: [("Roadside Diner", "Big Sky", 207), ("Map Folding", "The Mileposts", 189), ("Desert Moon", "Coyote Hours", 271),
                ("Are We There Yet", "Wild Oats", 176), ("Home Stretch", "Highway Choir", 249)]),
        Mix(title: "Late Bloomers", artist: "Fern & Fable", shell: .mint, label: .artwork, ink: .typewriter, art: .bloom,
            minutes: 23, wound: 0.3,
            a: [("Greenhouse", "Fern & Fable", 223), ("Petals", "Fern & Fable", 198), ("Garden Gate", "Fern & Fable", 241),
                ("Morning Dew", "Fern & Fable", 206)],
            b: [("Wildflower", "Fern & Fable", 232), ("Seed Packet", "Fern & Fable", 187), ("In Full Bloom", "Fern & Fable", 259)]),
        Mix(title: "Garage Sessions", artist: "The Loud Neighbors", shell: .red, label: .minimal, ink: .labelMakerRed, art: nil,
            minutes: 30, wound: 0.7,
            a: [("Amp Hum", "The Loud Neighbors", 167), ("Three Chords", "The Loud Neighbors", 142), ("Feedback Loop", "The Loud Neighbors", 188),
                ("Drumstick", "The Loud Neighbors", 151)],
            b: [("Noise Complaint", "The Loud Neighbors", 173), ("Cable Mess", "The Loud Neighbors", 160), ("Encore", "The Loud Neighbors", 204)]),
        Mix(title: "Slow Dance Club", artist: "Mixed by Rosa", shell: .pink, label: .artwork, ink: .typewriter, art: .rings,
            minutes: 30, wound: 0.5,
            a: [("Gymnasium Lights", "Paper Moons", 248), ("Corsage", "The Promenades", 233), ("Two Step", "Lovesick Radio", 219),
                ("Punch Bowl", "Paper Moons", 206), ("Last Song", "The Promenades", 271)],
            b: [("Streamers", "Lovesick Radio", 227), ("Glitter Floor", "Satin Sky", 244), ("Hold Me Closer", "Paper Moons", 262),
                ("Lights Up", "The Promenades", 198)]),
        Mix(title: "Rainy Sunday", artist: "Quiet Hours", shell: .white, label: .minimal, ink: .typewriter, art: nil,
            minutes: 30, wound: 0.15,
            a: [("Window Fog", "Quiet Hours", 264), ("Umbrella Stand", "Quiet Hours", 238), ("Tea Steam", "Quiet Hours", 251),
                ("Puddles", "Quiet Hours", 219)],
            b: [("Wool Socks", "Quiet Hours", 247), ("Library Book", "Quiet Hours", 276), ("Drizzle", "Quiet Hours", 233)]),
        Mix(title: "Tidal", artist: "Blue Lagoon Society", shell: .clear, label: .artwork, ink: .typewriter, art: .waves,
            minutes: 30, wound: 0.4,
            a: [("Undertow", "Blue Lagoon Society", 238), ("Sea Glass", "Blue Lagoon Society", 224), ("Low Tide", "Blue Lagoon Society", 251),
                ("Kelp Forest", "Blue Lagoon Society", 209)],
            b: [("Riptide", "Blue Lagoon Society", 233), ("Lighthouse", "Blue Lagoon Society", 262), ("Shoreline", "Blue Lagoon Society", 247)]),
        Mix(title: "Study Hall", artist: "Lo-fi for Finals", shell: .smoke, label: .kraft, ink: .labelMaker, art: nil,
            minutes: 45, wound: 0.8,
            a: [("Highlighter", "Pencil Case", 156), ("Index Cards", "Margin Notes", 171), ("Carrel", "Pencil Case", 149),
                ("Due Tomorrow", "Night Owl", 183), ("Footnotes", "Margin Notes", 162)],
            b: [("Coffee Ring", "Night Owl", 175), ("Bookmark", "Pencil Case", 158), ("All-Nighter", "Night Owl", 191),
                ("Pencils Down", "Margin Notes", 167)]),
        Mix(title: "Pop Rocks", artist: "Candy Shop", shell: .white, label: .artwork, ink: .typewriter, art: .dots,
            minutes: 23, wound: 0.25,
            a: [("Fizz", "Candy Shop", 187), ("Bubble Gum", "Candy Shop", 172), ("Sugar Rush", "Candy Shop", 196), ("Jawbreaker", "Candy Shop", 181)],
            b: [("Sour Patch", "Candy Shop", 178), ("Lollipop Lane", "Candy Shop", 203), ("Sweet Tooth", "Candy Shop", 190)]),
        Mix(title: "Disco Basement", artist: "Glitter Union", shell: .smoke, label: .artwork, ink: .typewriter, art: .checker,
            minutes: 30, wound: 0.55,
            a: [("Mirror Ball", "Glitter Union", 312), ("Platform Shoes", "Glitter Union", 287), ("Strobe", "Glitter Union", 296)],
            b: [("Funk Lane", "Glitter Union", 301), ("Satin Jacket", "Glitter Union", 274), ("Last Call", "Glitter Union", 318)]),
        Mix(title: "Horizon", artist: "Polar Bands", shell: .cobalt, label: .artwork, ink: .typewriter, art: .bands,
            minutes: 30, wound: 0.33,
            a: [("Aurora", "Polar Bands", 266), ("Snowfield", "Polar Bands", 241), ("Northern", "Polar Bands", 252), ("Ice Road", "Polar Bands", 229)],
            b: [("Glacier", "Polar Bands", 273), ("Midnight Sun", "Polar Bands", 258), ("Tundra", "Polar Bands", 244)]),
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
#endif
