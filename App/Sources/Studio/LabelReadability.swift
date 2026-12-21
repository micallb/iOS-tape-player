import SwiftUI
import UIKit

/// Whether a side's lettering reads against what is really behind it: the label drawn
/// without its words (its paper, pattern and print, the tape's paper colour over them),
/// looked at where the title goes. Advice only: nothing here changes a tape.
struct LabelReadability: Equatable {
    /// Contrast between the lettering and the label behind it (1...21, as WCAG counts it).
    let contrast: Double
    /// How much the label changes behind the words (0 plain ... about 0.5 very busy).
    let busy: Double
    /// Lettering that would read better, if there is one: near-black or near-white.
    let suggestion: String?

    /// Large lettering wants at least 3:1; a busy pattern makes even that hard work.
    var readable: Bool { contrast >= 3 && busy < 0.16 }
    var lowContrast: Bool { contrast < 3 }

    static let dark = "#1E1F24"
    static let light = "#F6F3EC"

    /// Check `side` of `tape`. Nil where it doesn't apply: printed album labels, which
    /// take the album's colours, and label-maker tape, which carries its own strip.
    @MainActor
    static func check(_ tape: Tape, side: Side, library: TapeLibrary) -> LabelReadability? {
        let shown = tape.dressed(for: side)
        guard !shown.label.isPrinted, !shown.ink.isLabelTape else { return nil }

        // The label with no words on it.
        var bare = tape
        bare.title = ""
        bare.artist = ""
        if var l = bare.look {
            l.sideTitleA = nil
            l.sideTitleB = nil
            bare.look = l
        }
        let lr = CassettePaths.labelRect()
        let pxPerMM: CGFloat = 4
        let view = CassetteShell(tape: bare, side: side, artwork: library.artwork(for: tape), palette: library.palette(for: tape),
                                 labelOnly: true)
            .frame(width: CassetteGeometry.width * pxPerMM, height: CassetteGeometry.height * pxPerMM)
        let r = ImageRenderer(content: view)
        r.scale = 1
        r.isOpaque = false
        guard let cg = r.cgImage else { return nil }

        // Where the title is lettered on this kind of label.
        let box: CGRect
        if let design = shown.label.design {
            box = design.title.rect
        } else if let family = shown.label.studioFamily {
            box = family.labelDesign.title.rect
        } else {
            box = CGRect(x: 14, y: 9.4, width: 72, height: 6.4)
        }
        let area = box.intersection(lr)
        guard let background = sample(cg, area: area, pxPerMM: pxPerMM) else { return nil }

        let ink = letteringColour(shown)
        let contrast = ratio(luminance(ink), background.mean)
        let darkRatio = ratio(luminance(Color(hexString: dark) ?? .black), background.mean)
        let lightRatio = ratio(luminance(Color(hexString: light) ?? .white), background.mean)
        let best = darkRatio >= lightRatio ? dark : light
        let bestRatio = max(darkRatio, lightRatio)
        let current = tape.sideDesign(side).lettering?.uppercased()
        let suggestion = bestRatio > contrast + 0.5 && current != best ? best : nil
        return LabelReadability(contrast: contrast, busy: background.spread, suggestion: suggestion)
    }

    /// The colour the title is lettered in on this side.
    private static func letteringColour(_ t: Tape) -> Color {
        if let own = Color(hexString: t.look?.lettering) { return own }
        if let design = t.label.design, t.ink == design.ink { return design.title.color }
        if let family = t.label.studioFamily, t.ink == StudioFamily.defaultInk { return family.labelDesign.title.color }
        return InkStyle.withLettering(nil) { t.ink.color }
    }

    /// Mean relative luminance of the label in `area` (millimetres), and its spread, from
    /// pixels that are label (not the window or past the label's edge).
    private static func sample(_ image: CGImage, area: CGRect, pxPerMM: CGFloat) -> (mean: Double, spread: Double)? {
        let w = image.width, h = image.height
        guard w > 0, h > 0 else { return nil }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let scale = CGFloat(w) / CassetteGeometry.width
        let x0 = max(0, Int(area.minX * scale)), x1 = min(w, Int(area.maxX * scale))
        let y0 = max(0, Int(area.minY * scale)), y1 = min(h, Int(area.maxY * scale))
        guard x1 > x0, y1 > y0 else { return nil }
        var values: [Double] = []
        values.reserveCapacity((x1 - x0) * (y1 - y0) / 4)
        // Every other pixel each way is plenty.
        var y = y0
        while y < y1 {
            var x = x0
            while x < x1 {
                // CGContext rows run from the top here (it draws the image the right way up).
                let i = (y * w + x) * 4
                let a = Double(px[i + 3]) / 255
                if a > 0.9 {
                    let r = Double(px[i]) / 255 / a, g = Double(px[i + 1]) / 255 / a, b = Double(px[i + 2]) / 255 / a
                    values.append(relative(r, g, b))
                }
                x += 2
            }
            y += 2
        }
        guard values.count > 8 else { return nil }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
        return (mean, variance.squareRoot())
    }

    private static func luminance(_ c: Color) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        return relative(Double(r), Double(g), Double(b))
    }

    private static func relative(_ r: Double, _ g: Double, _ b: Double) -> Double {
        func lin(_ v: Double) -> Double {
            let c = min(1, max(0, v))
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    private static func ratio(_ a: Double, _ b: Double) -> Double {
        (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}
