import SwiftUI
import UIKit

/// The four Spindle Studio packaging families: one look carried across the cassette label,
/// the spine and the J-card. Drawn natively in code from the design board in
/// design/studio-sources (never as a picture), so the title, artist, side and length are
/// always live, and the shell colour stays the listener's own.
enum StudioFamily: String, Codable, CaseIterable, Identifiable {
    case archive, index, meridian, vector
    var id: String { rawValue }

    var name: String {
        switch self {
        case .archive: "Archive"
        case .index: "Index"
        case .meridian: "Meridian"
        case .vector: "Vector"
        }
    }

    /// The card or paper it is printed on.
    var paper: Color {
        switch self {
        case .archive: Color(hex: 0xEEE5D0)
        case .index: Color(hex: 0xE3E0DA)
        case .meridian: Color(hex: 0x1E3A2B)
        case .vector: Color(hex: 0xE8EAEB)
        }
    }

    /// The main printed type.
    var ink: Color {
        switch self {
        case .archive: Color(hex: 0x33353A)
        case .index: Color(hex: 0x2A2B2D)
        case .meridian: Color(hex: 0xEDE3C8)
        case .vector: Color(hex: 0x26303F)
        }
    }

    /// The one accent: terracotta, vermilion, aged gold or muted cobalt.
    var accent: Color {
        switch self {
        case .archive: Color(hex: 0xB5573B)
        case .index: Color(hex: 0xE2502A)
        case .meridian: Color(hex: 0xC3A45B)
        case .vector: Color(hex: 0x3E5E99)
        }
    }

    /// The fine rules: graphite, ink, gold, cobalt.
    var rule: Color {
        switch self {
        case .archive: Color(hex: 0x4A4E55)
        case .index: Color(hex: 0x2A2B2D)
        case .meridian: Color(hex: 0xC3A45B)
        case .vector: Color(hex: 0x3E5E99)
        }
    }

    var isDark: Bool { self == .meridian }

    /// The title face (PostScript name) and the artist's.
    var titleFont: String { self == .meridian ? "Georgia" : LabelFont.printBold }
    var artistFont: String { self == .meridian ? "Georgia-Italic" : LabelFont.print }
    var titleUppercase: Bool { self == .archive || self == .index }

    /// The lettering a family starts with when it is chosen. Any other can still be picked.
    static let defaultInk: InkStyle = .precisionPrint

    // MARK: The cassette label, in cassette millimetres

    /// Where the live lettering goes on the label, as a curated design does it.
    var labelDesign: LabelDesign {
        let ink = UInt32Color.hex(self.ink), accent = UInt32Color.hex(self.accent), rule = UInt32Color.hex(self.rule)
        func line(_ r: CGRect, _ a: LabelDesign.Align, _ font: String, _ size: CGFloat, tracking: CGFloat = 0, upper: Bool = false) -> LabelDesign.Line {
            LabelDesign.Line(rect: r, align: a, font: font, size: size, tracking: tracking, uppercase: upper, color: self.ink)
        }
        switch self {
        case .archive:
            return LabelDesign(style: .archive, asset: "", shell: .smoke, ink: Self.defaultInk,
                               title: line(CGRect(x: 13, y: 5.6, width: 74.4, height: 6.0), .center, titleFont, 4.2, tracking: 0.25, upper: true),
                               side: .at(14.8, 27.6, .center, font: LabelFont.printBold, size: 4.6, color: accent),
                               length: .at(85.6, 27.6, .center, font: LabelFont.print, size: 2.6, color: rule),
                               lengthFormat: .minutes)
        case .index:
            return LabelDesign(style: .index, asset: "", shell: .smoke, ink: Self.defaultInk,
                               title: line(CGRect(x: 12.6, y: 5.6, width: 70, height: 5.6), .leading, titleFont, 3.8, tracking: 0.2, upper: true),
                               side: .at(14.8, 27.6, .center, font: LabelFont.printBold, size: 4.2, color: ink),
                               length: .at(89.0, 27.6, .center, font: LabelFont.print, size: 2.2, color: 0xFFFFFF),
                               lengthFormat: .minutes3)
        case .meridian:
            return LabelDesign(style: .meridian, asset: "", shell: .smoke, ink: Self.defaultInk,
                               title: line(CGRect(x: 12.6, y: 5.4, width: 46, height: 6.4), .leading, titleFont, 4.4),
                               side: .at(14.8, 27.6, .center, font: "Georgia", size: 4.2, color: accent),
                               length: .at(85.6, 27.6, .center, font: LabelFont.print, size: 2.2, color: accent),
                               lengthFormat: .minutes)
        case .vector:
            return LabelDesign(style: .vector, asset: "", shell: .smoke, ink: Self.defaultInk,
                               title: line(CGRect(x: 12.6, y: 6.0, width: 60, height: 5.6), .leading, titleFont, 3.9, tracking: 0.12),
                               side: .at(14.8, 27.6, .center, font: LabelFont.printBold, size: 4.4, color: accent),
                               length: .at(85.6, 27.6, .center, font: LabelFont.print, size: 2.4, color: ink),
                               lengthFormat: .minutes)
        }
    }

    /// The artist's line on the label, under the title.
    var artistLine: LabelDesign.Line {
        let r: CGRect
        let align: LabelDesign.Align
        switch self {
        case .archive: r = CGRect(x: 13, y: 11.7, width: 74.4, height: 3.4); align = .center
        case .index: r = CGRect(x: 12.6, y: 11.2, width: 70, height: 3.2); align = .leading
        case .meridian: r = CGRect(x: 12.6, y: 11.8, width: 44, height: 3.4); align = .leading
        case .vector: r = CGRect(x: 12.6, y: 11.6, width: 60, height: 3.2); align = .leading
        }
        return LabelDesign.Line(rect: r, align: align, font: artistFont, size: self == .meridian ? 2.7 : 2.5,
                                tracking: titleUppercase ? 0.3 : 0.05, uppercase: titleUppercase,
                                color: self == .meridian ? accent : ink.opacity(0.8))
    }
}

/// The J-card a tape is dressed in, when it is one of the Studio families.
typealias JCardStyle = StudioFamily

/// sRGB components back out of a family colour, for LabelDesign.Line.at, which takes hex.
private enum UInt32Color {
    static func hex(_ c: Color) -> UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> UInt32 { UInt32(max(0, min(255, (v * 255).rounded()))) }
        return byte(r) << 16 | byte(g) << 8 | byte(b)
    }
}

extension LabelStyle {
    /// The Studio family this label belongs to, if it is one.
    var studioFamily: StudioFamily? {
        switch self {
        case .archive: .archive
        case .index: .index
        case .meridian: .meridian
        case .vector: .vector
        default: nil
        }
    }
}

// MARK: - Drawing the label

extension GraphicsContext {
    /// A Studio family's printed label: paper and its pattern, the window cut out. `s` is
    /// points per millimetre; the context is unscaled. Lettering is drawn after, by the
    /// cassette, through the family's LabelDesign.
    func drawStudioLabelArt(_ family: StudioFamily, s: CGFloat) {
        let lr = CassettePaths.labelRect()
        let clip = Path(roundedRect: lr, cornerRadius: 1.6).subtracting(CassettePaths.window())
        var c = self
        c.scaleBy(x: s, y: s)
        c.clip(to: clip)
        c.fill(Path(lr), with: .color(family.paper))
        func hline(_ y: CGFloat, _ x0: CGFloat, _ x1: CGFloat, _ color: Color, _ w: CGFloat) {
            c.stroke(Path { p in p.move(to: CGPoint(x: x0, y: y)); p.addLine(to: CGPoint(x: x1, y: y)) },
                     with: .color(color), lineWidth: w)
        }
        switch family {
        case .archive:
            // Double border, a fine rule under the title, a terracotta block over graphite rules.
            c.stroke(Path(lr.insetBy(dx: 1.0, dy: 1.0)), with: .color(family.rule), lineWidth: 0.35)
            c.stroke(Path(lr.insetBy(dx: 1.7, dy: 1.7)), with: .color(family.rule.opacity(0.8)), lineWidth: 0.16)
            hline(15.6, 13, lr.maxX - 4, family.rule.opacity(0.6), 0.14)
            c.fill(Path(CGRect(x: lr.minX + 1.9, y: 37.0, width: lr.width - 3.8, height: 3.0)), with: .color(family.accent))
            for y in [41.2, 42.2, 43.2] as [CGFloat] {
                hline(y, lr.minX + 1.9, lr.maxX - 1.9, family.rule, 0.26)
            }
        case .index:
            // A vermilion stripe down the right edge, a construction arc and rule, index
            // ticks and a halftone dot field.
            c.fill(Path(CGRect(x: lr.maxX - 4.8, y: lr.minY, width: 4.8, height: lr.height)), with: .color(family.accent))
            hline(16.0, lr.minX + 1.4, lr.maxX - 6.2, family.rule.opacity(0.7), 0.14)
            var arc = Path()
            arc.addArc(center: CGPoint(x: lr.minX + 1.4, y: lr.maxY), radius: 33,
                       startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
            c.stroke(arc, with: .color(family.rule.opacity(0.55)), lineWidth: 0.14)
            for i in 0..<5 {
                hline(37.8 + CGFloat(i) * 1.5, lr.minX + 1.6, lr.minX + 4.6, family.rule, 0.3)
            }
            // Dots that grow toward the stripe.
            for row in 0..<6 {
                for col in 0..<16 {
                    let x = 58 + CGFloat(col) * 1.4, y = 37.6 + CGFloat(row) * 1.35
                    let t = CGFloat(col) / 15 * 0.7 + CGFloat(row) / 5 * 0.3
                    let r = 0.08 + 0.32 * t
                    c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(family.rule.opacity(0.75)))
                }
            }
        case .meridian:
            // A thin gold frame, a hanging arc, a gold quarter-disc in the corner and a grid.
            c.stroke(Path(lr.insetBy(dx: 1.4, dy: 1.4)), with: .color(family.accent.opacity(0.9)), lineWidth: 0.2)
            c.fill(Path { p in
                p.move(to: CGPoint(x: lr.maxX, y: lr.minY))
                p.addArc(center: CGPoint(x: lr.maxX, y: lr.minY), radius: 7.5,
                         startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
                p.closeSubpath()
            }, with: .color(family.accent))
            var arc = Path()
            arc.addArc(center: CGPoint(x: 70, y: lr.minY + 1.4), radius: 13,
                       startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            c.stroke(arc, with: .color(family.accent), lineWidth: 0.2)
            let grid = CGRect(x: 78.6, y: 37.2, width: 10.0, height: 6.6)
            for i in 0...5 {
                let x = grid.minX + CGFloat(i) * 2
                c.stroke(Path { p in p.move(to: CGPoint(x: x, y: grid.minY)); p.addLine(to: CGPoint(x: x, y: grid.maxY)) },
                         with: .color(family.accent), lineWidth: 0.15)
            }
            for j in 0...3 {
                hline(grid.minY + CGFloat(j) * 2.2, grid.minX, grid.maxX, family.accent, 0.15)
            }
            hline(36.6, lr.minX + 1.4, grid.minX - 1.2, family.accent.opacity(0.7), 0.15)
        case .vector:
            // A cobalt triangle in the corner with three stripes running parallel to it, and
            // a slanted block at the top.
            let a = CGPoint(x: 60, y: lr.maxY), b = CGPoint(x: lr.maxX, y: 30)
            c.fill(Path { p in
                p.move(to: a); p.addLine(to: CGPoint(x: lr.maxX, y: lr.maxY)); p.addLine(to: b); p.closeSubpath()
            }, with: .color(family.accent))
            let slope = (b.y - a.y) / (b.x - a.x)
            for d in [2.0, 3.4, 4.8] as [CGFloat] {
                let start = CGPoint(x: a.x - d, y: lr.maxY)
                let end = CGPoint(x: lr.maxX, y: lr.maxY + slope * (lr.maxX - start.x))
                c.stroke(Path { p in p.move(to: start); p.addLine(to: end) }, with: .color(family.accent), lineWidth: 0.55)
            }
            c.fill(Path { p in
                p.move(to: CGPoint(x: 78, y: 5.6)); p.addLine(to: CGPoint(x: 87.6, y: 5.6))
                p.addLine(to: CGPoint(x: 85.2, y: 8.6)); p.addLine(to: CGPoint(x: 75.6, y: 8.6)); p.closeSubpath()
            }, with: .color(family.accent))
        }
        // Printed frame around the window, and a whisper of fibre.
        c.stroke(CassettePaths.window(), with: .color(family.isDark ? family.accent.opacity(0.5) : .black.opacity(0.3)), lineWidth: 0.28)
        var g = c
        g.opacity = family.isDark ? 0.12 : 0.07
        g.blendMode = family.isDark ? .overlay : .multiply
        g.draw(Image(uiImage: Texture.noise()), in: lr)
    }

    /// The artist's line on a family label, in the family's type, or in the chosen
    /// lettering's when another was picked on purpose.
    func drawStudioArtist(_ family: StudioFamily, artist: String, ink: InkStyle, s: CGFloat) {
        guard !artist.isEmpty else { return }
        var line = family.artistLine
        if ink != StudioFamily.defaultInk {
            let hand = ink == .ballpoint || ink == .feltTip
            line.font = hand ? (ink == .feltTip ? LabelFont.handBold : LabelFont.hand) : LabelFont.printBold
            line.size = hand ? min(line.rect.height * 0.9, 3.6) : line.size
            line.tracking = hand ? 0 : line.tracking
            line.uppercase = !hand
            line.color = ink.isLabelTape ? Color(white: 0.15) : ink.color.opacity(0.85)
        } else if let o = InkStyle.drawingOverride {
            // The tape's own lettering colour (Studio) over the family's.
            line.color = o.opacity(0.85)
        }
        designedLine(artist, line, s: s)
    }
}

// MARK: - A small picture for the label menu

enum StudioLabelThumbnail {
    private static var cache: [StudioFamily: UIImage] = [:]

    static func image(_ family: StudioFamily) -> UIImage {
        if let hit = cache[family] { return hit }
        let size = CGSize(width: 40, height: 25)
        let img = UIGraphicsImageRenderer(size: size).image { r in
            let cg = r.cgContext
            UIColor(white: 0.24, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 3).fill()
            let k = size.width / CassetteGeometry.width
            let lr = CassettePaths.labelRect()
            let label = CGRect(x: lr.minX * k, y: lr.minY * k, width: lr.width * k, height: lr.height * k)
            UIColor(family.paper).setFill()
            UIBezierPath(roundedRect: label, cornerRadius: 1).fill()
            UIColor(family.accent).setFill()
            switch family {
            case .archive:
                cg.fill(CGRect(x: label.minX + 1, y: label.maxY - 5, width: label.width - 2, height: 1.4))
            case .index:
                cg.fill(CGRect(x: label.maxX - 2.2, y: label.minY, width: 2.2, height: label.height))
            case .meridian:
                let p = UIBezierPath()
                p.move(to: CGPoint(x: label.maxX, y: label.minY))
                p.addArc(withCenter: CGPoint(x: label.maxX, y: label.minY), radius: 4,
                         startAngle: .pi / 2, endAngle: .pi, clockwise: true)
                p.close()
                p.fill()
            case .vector:
                let p = UIBezierPath()
                p.move(to: CGPoint(x: label.midX, y: label.maxY))
                p.addLine(to: CGPoint(x: label.maxX, y: label.maxY))
                p.addLine(to: CGPoint(x: label.maxX, y: label.midY))
                p.close()
                p.fill()
            }
            // The window, as a dark slot.
            UIColor(white: 0.12, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(x: 25 * k, y: 20.6 * k, width: 50.4 * k, height: 14 * k), cornerRadius: 2).fill()
        }.withRenderingMode(.alwaysOriginal)
        cache[family] = img
        return img
    }
}

// MARK: - Lettering in a family's type

/// A family's title or artist, as printed in its type, or in the tape's own lettering when
/// another was chosen on purpose.
struct StudioFamilyText: View {
    let text: String
    let family: StudioFamily
    let ink: InkStyle
    let size: CGFloat
    var artist = false

    var body: some View {
        if ink == StudioFamily.defaultInk {
            let upper = family.titleUppercase
            Text(upper ? text.uppercased() : text)
                .font(.custom(artist ? family.artistFont : family.titleFont, size: size))
                .tracking(upper ? size * 0.08 : 0)
                .foregroundStyle(artist && family.isDark ? family.accent : family.ink.opacity(artist ? 0.8 : 1))
        } else {
            Lettering(text: text, style: ink, size: size, opacity: artist ? 0.8 : 1)
        }
    }
}

// MARK: - The spine

/// A family's J-card spine, seen edge-on in the rack: its accent block, the lettering and
/// the length.
struct StudioSpine: View {
    let tape: Tape
    let family: StudioFamily
    let height: CGFloat

    var body: some View {
        let h = height
        HStack(spacing: h * 0.28) {
            mark.frame(width: h * 0.9, height: h).clipped()
            StudioFamilyText(text: tape.title, family: family, ink: tape.ink, size: h * 0.34)
                .lineLimit(1)
                .layoutPriority(1)
            if !tape.artist.isEmpty {
                StudioFamilyText(text: tape.artist, family: family, ink: tape.ink, size: h * 0.24, artist: true)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            tail
            Text(tape.lengthName)
                .font(.custom(LabelFont.print, size: h * 0.22))
                .foregroundStyle(family.isDark ? family.accent : family.ink.opacity(0.65))
                .lineLimit(1)
                .fixedSize()
                .padding(.trailing, h * 0.3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(family.paper)
        .grain(family.isDark ? 0.14 : 0.1, blend: family.isDark ? .overlay : .multiply)
        .clipped()
    }

    /// The block at the start of the spine.
    @ViewBuilder private var mark: some View {
        switch family {
        case .archive:
            family.accent
        case .index:
            ZStack(alignment: .bottom) {
                family.accent
                VStack(spacing: height * 0.06) {
                    ForEach(0..<4, id: \.self) { _ in Rectangle().fill(family.paper.opacity(0.85)).frame(height: max(0.5, height * 0.025)) }
                }
                .padding(height * 0.14)
            }
        case .meridian:
            ZStack {
                family.accent
                GridLines(columns: 3, rows: 3).stroke(family.paper.opacity(0.6), lineWidth: max(0.5, height * 0.012))
                    .padding(height * 0.16)
            }
        case .vector:
            ZStack {
                family.paper
                DiagonalStripes(count: 3).fill(family.accent)
            }
        }
    }

    /// The pattern near the end: graphite rules, a tick ladder, a gold rule, cobalt stripes.
    @ViewBuilder private var tail: some View {
        switch family {
        case .archive:
            VStack(spacing: height * 0.07) {
                ForEach(0..<3, id: \.self) { _ in Rectangle().fill(family.rule).frame(height: max(0.6, height * 0.03)) }
            }
            .frame(width: height * 0.9)
        case .index:
            HStack(spacing: height * 0.06) {
                ForEach(0..<5, id: \.self) { _ in Rectangle().stroke(family.rule, lineWidth: max(0.5, height * 0.012)).frame(width: height * 0.12, height: height * 0.12) }
            }
        case .meridian:
            Rectangle().fill(family.accent).frame(width: max(0.6, height * 0.012), height: height * 0.62)
        case .vector:
            DiagonalStripes(count: 2).fill(family.accent).frame(width: height * 0.7, height: height).clipped()
        }
    }
}

/// Evenly spaced cells, as on the Meridian grid.
struct GridLines: Shape {
    var columns: Int
    var rows: Int
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.addRect(rect)
        for i in 1..<max(1, columns) {
            let x = rect.minX + rect.width * CGFloat(i) / CGFloat(columns)
            p.move(to: CGPoint(x: x, y: rect.minY)); p.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        for j in 1..<max(1, rows) {
            let y = rect.minY + rect.height * CGFloat(j) / CGFloat(rows)
            p.move(to: CGPoint(x: rect.minX, y: y)); p.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return p
    }
}

/// Parallel bands rising to the right, as on Vector.
struct DiagonalStripes: Shape {
    var count: Int
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let band = rect.width / CGFloat(count * 2 + 1)
        for i in 0..<count {
            let x0 = rect.minX + band * CGFloat(i * 2 + 1)
            p.move(to: CGPoint(x: x0, y: rect.maxY))
            p.addLine(to: CGPoint(x: x0 + band, y: rect.maxY))
            p.addLine(to: CGPoint(x: x0 + band + rect.height * 0.45, y: rect.minY))
            p.addLine(to: CGPoint(x: x0 + rect.height * 0.45, y: rect.minY))
            p.closeSubpath()
        }
        return p
    }
}

// MARK: - The J-card front

/// The front of a family J-card as it shows through the case: the family's cover panel
/// (the album art set into it, when there is some) and the title panel under it.
struct StudioJCardFront: View {
    let tape: Tape
    let family: StudioFamily
    var artwork: UIImage? = nil

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                family.paper
                cover(w: w)
                    .frame(width: w, height: w)
                titlePanel(w: w)
                    .frame(width: w, height: max(0, h - w))
                    .offset(y: w)
            }
            .frame(width: w, height: h)
            .grain(family.isDark ? 0.14 : 0.1, blend: family.isDark ? .overlay : .multiply)
            .clipped()
        }
    }

    @ViewBuilder private func cover(w: CGFloat) -> some View {
        let line = max(0.6, w * 0.004)
        ZStack(alignment: .topLeading) {
            switch family {
            case .archive:
                Rectangle().stroke(family.rule, lineWidth: line * 2.2).padding(w * 0.04)
                Rectangle().stroke(family.rule.opacity(0.8), lineWidth: line).padding(w * 0.065)
                VStack(spacing: w * 0.022) {
                    Spacer()
                    family.accent.frame(height: w * 0.12)
                    ForEach(0..<3, id: \.self) { _ in family.rule.frame(height: line * 2.4) }
                    Spacer().frame(height: w * 0.05)
                }
                .padding(.horizontal, w * 0.075)
            case .index:
                HStack(spacing: 0) {
                    Spacer()
                    family.accent.frame(width: w * 0.08)
                }
                .padding(.vertical, w * 0.04)
                .padding(.trailing, w * 0.06)
                Path { p in
                    p.addArc(center: CGPoint(x: w * 0.06, y: w * 0.04), radius: w * 0.74,
                             startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
                    p.move(to: CGPoint(x: w * 0.06, y: w * 0.55)); p.addLine(to: CGPoint(x: w * 0.86, y: w * 0.55))
                }
                .stroke(family.rule.opacity(0.7), lineWidth: line)
                VStack(alignment: .leading, spacing: w * 0.02) {
                    Spacer()
                    ForEach(0..<5, id: \.self) { _ in family.rule.frame(width: w * 0.07, height: line * 2) }
                    Spacer().frame(height: w * 0.06)
                }
                .padding(.leading, w * 0.09)
            case .meridian:
                // A half-disc against the right edge, a gold quarter-disc in the corner, a grid.
                Rectangle().stroke(family.accent, lineWidth: line).padding(w * 0.05)
                Path { p in
                    p.addArc(center: CGPoint(x: w * 0.95, y: w * 0.42), radius: w * 0.36,
                             startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
                }
                .fill(Color.black.opacity(0.12))
                Path { p in
                    p.addArc(center: CGPoint(x: w * 0.95, y: w * 0.42), radius: w * 0.36,
                             startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
                }
                .stroke(family.accent, lineWidth: line)
                Path { p in
                    p.move(to: CGPoint(x: w * 0.95, y: w * 0.05))
                    p.addArc(center: CGPoint(x: w * 0.95, y: w * 0.05), radius: w * 0.14,
                             startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
                    p.closeSubpath()
                }
                .fill(family.accent)
                GridLines(columns: 4, rows: 3)
                    .stroke(family.accent, lineWidth: line)
                    .frame(width: w * 0.3, height: w * 0.22)
                    .offset(x: w * 0.6, y: w * 0.68)
            case .vector:
                Path { p in
                    p.move(to: CGPoint(x: w * 0.1, y: w * 0.95))
                    p.addLine(to: CGPoint(x: w * 0.95, y: w * 0.95))
                    p.addLine(to: CGPoint(x: w * 0.95, y: w * 0.5))
                    p.closeSubpath()
                }
                .fill(family.accent)
                ForEach(1...3, id: \.self) { i in
                    let d = CGFloat(i) * w * 0.045
                    Path { p in
                        p.move(to: CGPoint(x: w * 0.1 - d, y: w * 0.95))
                        p.addLine(to: CGPoint(x: w * 0.95, y: w * 0.5 - d * (0.45 / 0.85)))
                    }
                    .stroke(family.accent, lineWidth: line * 3)
                }
                Path { p in
                    p.move(to: CGPoint(x: w * 0.12, y: w * 0.1)); p.addLine(to: CGPoint(x: w * 0.26, y: w * 0.1))
                    p.addLine(to: CGPoint(x: w * 0.2, y: w * 0.16)); p.addLine(to: CGPoint(x: w * 0.06, y: w * 0.16)); p.closeSubpath()
                }
                .fill(family.accent)
            }
            if let artwork {
                // The album art, set into the panel like a tipped-on print.
                Image(uiImage: artwork).resizable().scaledToFill()
                    .frame(width: w * 0.46, height: w * 0.46)
                    .clipped()
                    .overlay(Rectangle().stroke(family.isDark ? family.accent : family.rule, lineWidth: line))
                    .shadow(color: .black.opacity(0.25), radius: w * 0.006, y: w * 0.003)
                    .offset(x: w * 0.14, y: w * 0.14)
            }
        }
        .clipped()
    }

    private func titlePanel(w: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: w * 0.012) {
            StudioFamilyText(text: tape.title, family: family, ink: tape.ink, size: w * 0.08)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            if !tape.artist.isEmpty {
                StudioFamilyText(text: tape.artist, family: family, ink: tape.ink, size: w * 0.056, artist: true)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            HStack {
                Text("\(tape.lengthName) · \(tape.typeLabel)")
                Spacer()
                Text(family.name.uppercased())
            }
            .font(.custom(LabelFont.printBold, size: max(7, w * 0.035)))
            .tracking(w * 0.004)
            .foregroundStyle(family.isDark ? family.accent : family.ink.opacity(0.6))
        }
        .padding(w * 0.065)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .top) {
            Rectangle().fill(family.isDark ? family.accent : family.rule).frame(height: max(0.6, w * 0.004))
                .padding(.horizontal, w * 0.065)
        }
    }
}
