#if SPINDLE_MARKETING_CAPTURE
import SwiftUI
import UIKit

/// Marketing capture mode. Compiled ONLY when the build sets SPINDLE_MARKETING_CAPTURE (the
/// capture workflow's simulator build of the StudioPhoneTest configuration); never in Debug,
/// Release, the App Store flavour or the sideload IPA. It draws nothing of its own: it fills
/// the collection with original, made-up mixtapes (generated cover art, fictional artists,
/// the app's own demo songs) and opens the real screens from launch arguments.
///
/// Launch arguments (all optional, read by RootView and the tape editor):
///   -marketingSeed YES            the demo collection
///   -captureTape <n>              tape n of the shelf goes in the deck
///   -captureScreen <name>         shelf | players | editor | settings
///   -captureLandscape YES         turn the window to landscape
///   -captureScript <name>         environments | editor (timed, real in-app changes)
///   -editor.openGroups <list>     tape editor groups open: presets,label,shell,packaging
///   -capturePart <part>           editor preview part: cassette label window cover inside back spine caseTray
///   -captureSide b                editor preview side
enum MarketingCapture {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "marketingSeed") }

    enum Art { case sunset, grid, rings, bands, dots, waves, bloom, checker, none }

    private struct Mix {
        let title: String
        let artist: String
        let shell: ShellStyle
        let label: LabelStyle
        let ink: InkStyle
        let art: Art
        let minutes: Double
        let wound: Double
        var paper: String? = nil
        var lettering: String? = nil
        var hubs: HubColor? = nil
        var look: TapeLook? = nil
        let a: [(String, Int)]
        let b: [(String, Int)]
    }

    private static let mixes: [Mix] = [
        Mix(title: "Sunday Morning", artist: "Marmalade & Linen", shell: .white, label: .kraft, ink: .typewriter, art: .none,
            minutes: 30, wound: 0.34, paper: "EFE4C8", lettering: "4B5230", hubs: .white,
            look: TapeLook(tray: .clear, sideTitleA: "Coffee", sideTitleB: "Slow Light", sideNoteA: "Made while the kettle boiled",
                           sideNoteB: "For the quiet half hour", recorded: "Sunday, April 14", releaseYear: "1996",
                           imprint: "Porch Light Records", catalogNumber: "PL-014"),
            a: [("Percolator", 192), ("Toast & Honey", 205), ("Open Window", 231), ("Cast Iron", 214), ("Second Cup", 188)],
            b: [("Flour on the Floor", 226), ("Saturday Paper", 199), ("Slow Simmer", 243), ("Dish Rack Waltz", 181)]),
        Mix(title: "After Hours", artist: "Velvet Static", shell: .charcoalMatte, label: .minimal, ink: .labelMaker, art: .none,
            minutes: 45, wound: 0.52, paper: "1B2742", lettering: "E8EDF6", hubs: .smoke,
            look: TapeLook(tray: .smoke, ribbon: .black, screws: .silver, finish: .matte, casePlastic: .smoke, recorded: "Late, in the city", releaseYear: "1998", imprint: "Midnight Hi-Fi", catalogNumber: "MH-221"),
            a: [("After Hours", 238), ("Polaroid", 214), ("Rewind Me", 247), ("Side B Feelings", 229), ("Hiss", 192)],
            b: [("Mixtape for You", 256), ("Pause Button", 201), ("Pencil & Reel", 233), ("Play It Again", 268)]),
        Mix(title: "Night Train", artist: "Neon Harbor", shell: .black, label: .artwork, ink: .typewriter, art: .grid,
            minutes: 30, wound: 0.38,
            a: [("Night Train", 252), ("Chrome Skyline", 228), ("Tail Lights", 241), ("Overpass", 199), ("Low Beam", 236)],
            b: [("Exit 21", 247), ("Mirrorball City", 274), ("Static on the Radio", 218), ("Coastline", 255)]),
        Mix(title: "Soft Focus", artist: "Fern & Fable", shell: .mint, label: .artwork, ink: .typewriter, art: .bloom,
            minutes: 23, wound: 0.3,
            a: [("Greenhouse", 223), ("Petals", 198), ("Garden Gate", 241), ("Morning Dew", 206)],
            b: [("Wildflower", 232), ("Seed Packet", 187), ("In Full Bloom", 259)]),
        Mix(title: "The Long Way Home", artist: "Side Quests", shell: .cobalt, label: .classic, ink: .rubOn, art: .none,
            minutes: 45, wound: 0.45,
            a: [("Open Road", 246), ("Gas Station Coffee", 199), ("Cruise Control", 233), ("Windows Down", 211), ("State Line", 257)],
            b: [("Roadside Diner", 207), ("Map Folding", 189), ("Desert Moon", 271), ("Home Stretch", 249)]),
        Mix(title: "Summer '96", artist: "for Jess, from Sam", shell: .clear, label: .stripes, ink: .labelMaker, art: .none,
            minutes: 45, wound: 0.22, hubs: .red,
            a: [("Pool Party", 201), ("Popsicle", 186), ("Boardwalk", 224), ("Cutoffs", 198), ("Heatwave Hotline", 215)],
            b: [("Fireflies", 232), ("Drive-In", 208), ("Bike Bells", 171), ("Last Day of August", 245)]),
        Mix(title: "Blue Hour", artist: "Polar Bands", shell: .frostedBlue, label: .artwork, ink: .typewriter, art: .bands,
            minutes: 30, wound: 0.33,
            a: [("Aurora", 266), ("Snowfield", 241), ("Northern", 252), ("Ice Road", 229)],
            b: [("Glacier", 273), ("Midnight Sun", 258), ("Tundra", 244)]),
        Mix(title: "Side Streets", artist: "The Mileposts", shell: .amber, label: .archive, ink: .typewriter, art: .none,
            minutes: 30, wound: 0.6,
            a: [("Crosswalk", 187), ("Corner Store", 201), ("Fire Escape", 224), ("Bus Stop", 176)],
            b: [("Laundromat", 213), ("Streetlight", 198), ("Last Train Home", 252)]),
        Mix(title: "Late Checkout", artist: "Quiet Hours", shell: .white, label: .index, ink: .typewriter, art: .none,
            minutes: 30, wound: 0.15,
            a: [("Window Fog", 264), ("Umbrella Stand", 238), ("Tea Steam", 251), ("Puddles", 219)],
            b: [("Wool Socks", 247), ("Library Book", 276), ("Drizzle", 233)]),
        Mix(title: "Quiet Motion", artist: "Blue Lagoon Society", shell: .tealTint, label: .artwork, ink: .typewriter, art: .waves,
            minutes: 30, wound: 0.4,
            a: [("Undertow", 238), ("Sea Glass", 224), ("Low Tide", 251), ("Kelp Forest", 209)],
            b: [("Riptide", 233), ("Lighthouse", 262), ("Shoreline", 247)]),
        Mix(title: "First Light", artist: "Paper Moons", shell: .pink, label: .artwork, ink: .typewriter, art: .rings,
            minutes: 30, wound: 0.5,
            a: [("Gymnasium Lights", 248), ("Corsage", 233), ("Two Step", 219), ("Last Song", 271)],
            b: [("Streamers", 227), ("Glitter Floor", 244), ("Hold Me Closer", 262)]),
        Mix(title: "Signals", artist: "Glitter Union", shell: .smoke, label: .vector, ink: .typewriter, art: .none,
            minutes: 30, wound: 0.55,
            a: [("Mirror Ball", 312), ("Platform Shoes", 287), ("Strobe", 296)],
            b: [("Funk Lane", 301), ("Satin Jacket", 274), ("Last Call", 318)]),
        Mix(title: "Velvet Static", artist: "Candy Shop", shell: .graphite, label: .meridian, ink: .typewriter, art: .none,
            minutes: 23, wound: 0.25,
            a: [("Fizz", 187), ("Bubble Gum", 172), ("Sugar Rush", 196), ("Jawbreaker", 181)],
            b: [("Sour Patch", 178), ("Lollipop Lane", 203), ("Sweet Tooth", 190)]),
        Mix(title: "Archive No. 07", artist: "Old Oak Trio", shell: .champagne, label: .artwork, ink: .typewriter, art: .checker,
            minutes: 30, wound: 0.7,
            a: [("Flat Cap", 197), ("Brass Rail", 214), ("Quarter Note", 188)],
            b: [("Dusk Set", 233), ("Encore", 204)]),
    ]

    /// Swap the collection for the made-up shelf, once per install.
    static func install(into library: TapeLibrary) {
        let d = UserDefaults.standard
        guard isOn, !d.bool(forKey: "marketingSeedDone") else { return }
        let files = library.looseTracks.compactMap(\.fileName)
        guard !files.isEmpty else { return }
        var n = 0
        // The demo songs' real lengths, so playback and the tape's position stay inside real audio.
        let real = library.looseTracks.filter { $0.fileName != nil }
        func ref(_ t: (String, Int), artist: String) -> TrackRef {
            defer { n += 1 }
            let r = real[n % real.count]
            return TrackRef(title: t.0, artist: artist, duration: r.duration, fileName: files[n % files.count])
        }
        var tapes: [Tape] = []
        let now = Date()
        for (i, m) in mixes.enumerated() {
            var tape = Tape(title: m.title, artist: m.artist, source: .files,
                            sideA: m.a.map { ref($0, artist: m.artist) }, sideB: m.b.map { ref($0, artist: m.artist) },
                            minutesPerSide: m.minutes, shell: m.shell, label: m.label, tapeType: .metal, ink: m.ink)
            if m.art != .none {
                tape.artworkFile = library.saveImage(render(m.art), name: "seed_\(i).jpg", maxSide: 800)
            }
            var look = m.look ?? TapeLook()
            if let p = m.paper { look.labelPaper = p }
            if let l = m.lettering { look.lettering = l }
            tape.look = look.isEmpty ? nil : look
            tape.hubs = m.hubs
            tape.created = now.addingTimeInterval(-Double(i) * 86_400 * 3)
            tape.wound = tape.musicLength(.a) * m.wound
            tape.originalChecked = true
            tapes.append(tape)
        }
        // Tape 14, "Two Sides": side B dressed apart from side A.
        var two = Tape(title: "Two Sides", artist: "Marmalade & Linen", source: .files,
                       sideA: [ref(("Daylight", 210), artist: "Marmalade & Linen"), ref(("Kettle Song", 190), artist: "Marmalade & Linen")],
                       sideB: [ref(("Lamplight", 225), artist: "Marmalade & Linen"), ref(("Nightcap", 205), artist: "Marmalade & Linen")],
                       minutesPerSide: 30, shell: .champagne, label: .archive, tapeType: .metal, ink: .typewriter)
        var tl = TapeLook()
        tl.sideB = SideDesign(label: .meridian, ink: .typewriter, labelPaper: nil, lettering: nil, textBacking: nil)
        tl.sideTitleA = "Day"; tl.sideTitleB = "Night"
        tl.sideNoteA = "Morning into afternoon"; tl.sideNoteB = "The lamps come on"
        tl.releaseYear = "1997"; tl.imprint = "Porch Light Records"; tl.catalogNumber = "PL-031"
        two.look = tl
        two.hubs = .gold
        two.originalChecked = true
        two.created = now.addingTimeInterval(-86_400)
        tapes.append(two)
        library.replaceAll(tapes)
        // A few saved looks for the presets picker.
        let presets = AppearancePresets.shared
        if presets.presets.isEmpty {
            _ = presets.add("Sunday paper", from: tapes[0])
            _ = presets.add("Midnight matte", from: tapes[1])
            _ = presets.add("Two-tone archive", from: two)
        }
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
            case .none: break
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
