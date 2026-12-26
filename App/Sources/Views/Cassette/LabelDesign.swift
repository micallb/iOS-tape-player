import SwiftUI

/// The bundled lettering (SIL Open Font License, see App/Resources/Fonts). PostScript names.
enum LabelFont {
    static let print = "BarlowCondensed-Regular"
    static let printBold = "BarlowCondensed-Bold"
    static let hand = "Caveat-Regular"
    static let handBold = "Caveat-Bold"
}

extension Color {
    /// An sRGB colour from 0xRRGGBB.
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}

/// One of the curated label designs: finished artwork registered to the label area, and
/// where its live lettering goes. Everything in cassette millimetres (label-layout.json).
struct LabelDesign {
    enum Align { case leading, center, trailing }

    /// A line of type: its box (for the title) or its anchor point, face, size and colour.
    struct Line {
        var rect: CGRect
        var align: Align
        var font: String
        var size: CGFloat
        var tracking: CGFloat = 0
        var uppercase = false
        var color: Color

        /// A single line placed on a point: centred on it, or ending at it.
        static func at(_ x: CGFloat, _ y: CGFloat, _ align: Align, font: String, size: CGFloat, color: UInt32) -> Line {
            let w: CGFloat = 30
            let r: CGRect
            switch align {
            case .center: r = CGRect(x: x - w / 2, y: y - size, width: w, height: size * 2)
            case .trailing: r = CGRect(x: x - w, y: y - size, width: w, height: size * 2)
            case .leading: r = CGRect(x: x, y: y - size, width: w, height: size * 2)
            }
            return Line(rect: r, align: align, font: font, size: size, color: Color(hex: color))
        }
    }

    enum LengthFormat {
        /// Total minutes, "60".
        case minutes
        /// Total minutes, at least three digits, "060".
        case minutes3
        /// This side and the total, "A · 60".
        case sideAndMinutes
    }

    let style: LabelStyle
    /// The artwork in Skin, 1154 x 580, registered to CassettePaths.labelRect().
    let asset: String
    let shell: ShellStyle
    let ink: InkStyle
    let title: Line
    let side: Line?
    let length: Line?
    let lengthFormat: LengthFormat

    func lengthText(_ tape: Tape?, side s: Side) -> String {
        let total = Int(((tape?.minutesPerSide ?? 30) * 2).rounded())
        switch lengthFormat {
        case .minutes: return "\(total)"
        case .minutes3: return String(format: "%03d", total)
        case .sideAndMinutes: return "\(s.letter) · \(total)"
        }
    }

    static func forStyle(_ style: LabelStyle) -> LabelDesign? {
        switch style {
        case .hifi: return hifi
        case .personal: return personal
        case .analog: return analog
        case .studioTake: return studioTake
        case .original, .photo, .classic, .stripes, .kraft, .artwork, .minimal: return nil
        // Studio families are drawn in code (StudioFamily.labelDesign), not curated artwork.
        case .archive, .index, .meridian, .vector: return nil
        }
    }

    // A — cobalt, white waveform, a warm paper title tab.
    static let hifi = LabelDesign(
        style: .hifi, asset: "label_hifi", shell: .cobalt, ink: .precisionPrint,
        title: Line(rect: CGRect(x: 66.8, y: 14.1, width: 22.2, height: 3.5), align: .center, font: LabelFont.printBold,
                    size: 1.9, tracking: 0.32, uppercase: true, color: Color(hex: 0x24272F)),
        side: .at(13.9, 8, .center, font: LabelFont.print, size: 2.6, color: 0xF5F5E9),
        length: .at(86.5, 8, .center, font: LabelFont.print, size: 2.7, color: 0xF5F5E9),
        lengthFormat: .minutes)

    // C — ivory paper, fine red rules, a blue handwritten title.
    static let personal = LabelDesign(
        style: .personal, asset: "label_personal", shell: .clear, ink: .ballpoint,
        title: Line(rect: CGRect(x: 21.5, y: 5.3, width: 56, height: 6.1), align: .leading, font: LabelFont.hand,
                    size: 5.2, color: Color(hex: 0x263B67)),
        side: .at(13.4, 8.7, .center, font: LabelFont.printBold, size: 2.6, color: 0x303135),
        length: .at(86, 8.7, .center, font: LabelFont.print, size: 2.4, color: 0x303135),
        lengthFormat: .minutes3)

    // D — a sweeping cream shape and fine orange and rust bands, precise lettering.
    static let analog = LabelDesign(
        style: .analog, asset: "label_analog", shell: .amber, ink: .precisionPrint,
        title: Line(rect: CGRect(x: 57, y: 7.6, width: 32, height: 4.4), align: .trailing, font: LabelFont.printBold,
                    size: 2.0, tracking: 0.36, uppercase: true, color: Color(hex: 0x513C33)),
        side: nil,
        length: .at(88.7, 12.6, .trailing, font: LabelFont.print, size: 1.55, color: 0x513C33),
        lengthFormat: .sideAndMinutes)

    // H — striped metallic label, an ochre band and a black felt-tip title.
    static let studioTake = LabelDesign(
        style: .studioTake, asset: "label_studio_take", shell: .frostedBlue, ink: .feltTip,
        title: Line(rect: CGRect(x: 17, y: 5.7, width: 36.5, height: 8.2), align: .leading, font: LabelFont.handBold,
                    size: 6.0, color: Color(hex: 0x272821)),
        side: .at(12.5, 10.1, .center, font: LabelFont.print, size: 2.1, color: 0x383830),
        length: .at(88.5, 6.25, .trailing, font: LabelFont.print, size: 1.7, color: 0xFFF3DE),
        lengthFormat: .minutes)
}

extension GraphicsContext {
    /// One line of a designed label in its box: measured with its real glyphs and tracking,
    /// shrunk a little if it must, then cut short with an ellipsis. Never wraps.
    /// `s` is points per millimetre; the context is unscaled.
    func designedLine(_ string: String, _ line: LabelDesign.Line, s: CGFloat, minScale: CGFloat = 0.72) {
        let text = line.uppercase ? string.uppercased() : string
        guard !text.isEmpty else { return }
        let maxW = line.rect.width * s
        // Letter spacing grows and shrinks with the type.
        func spacing(_ size: CGFloat) -> CGFloat { line.tracking * size / line.size }
        func make(_ str: String, _ size: CGFloat) -> Text {
            Text(str).font(.custom(line.font, fixedSize: size)).tracking(spacing(size))
        }
        func width(_ str: String, _ size: CGFloat) -> CGFloat {
            // Tracking is added after every glyph, the last one included: take it off again.
            resolve(make(str, size)).measure(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)).width
                - spacing(size)
        }
        var size = line.size * s
        var shown = text
        let natural = width(text, size)
        if natural > maxW {
            size = max(size * minScale, size * maxW / natural)
            if width(text, size) > maxW {
                // Keep as many whole characters as fit, then an ellipsis.
                let chars = Array(text)
                var lo = 0, hi = chars.count
                while lo < hi {
                    let mid = (lo + hi + 1) / 2
                    let candidate = String(chars[0..<mid]).trimmingCharacters(in: .whitespaces) + "…"
                    if width(candidate, size) <= maxW { lo = mid } else { hi = mid - 1 }
                }
                shown = lo == 0 ? "…" : String(chars[0..<lo]).trimmingCharacters(in: .whitespaces) + "…"
            }
        }
        let resolved = resolve(make(shown, size).foregroundColor(line.color))
        let y = line.rect.midY * s
        // Tracking trails the last glyph; shift right-aligned and centred text to make up for it.
        let trail = spacing(size)
        switch line.align {
        case .leading: draw(resolved, at: CGPoint(x: line.rect.minX * s, y: y), anchor: .leading)
        case .center: draw(resolved, at: CGPoint(x: line.rect.midX * s + trail / 2, y: y), anchor: .center)
        case .trailing: draw(resolved, at: CGPoint(x: line.rect.maxX * s + trail, y: y), anchor: .trailing)
        }
    }
}
