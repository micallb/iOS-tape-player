import SwiftUI

/// A line of a home-made tape's lettering: typed with ribbon ink that bleeds a little
/// into the card, embossed into a strip of label-maker tape, or rubbed-on capitals.
struct Lettering: View {
    let text: String
    let style: InkStyle
    let size: CGFloat
    var opacity: Double = 1
    /// A tape's own lettering colour (Studio).
    @Environment(\.letteringColour) private var colour

    var body: some View {
        InkStyle.withLettering(colour) { lettered }
    }

    @ViewBuilder private var lettered: some View {
        let t = Text(style.text(text)).font(style.font(size)).tracking(style.tracking * size)
        switch style {
        case .typewriter:
            t.foregroundStyle(style.color.opacity(0.86 * opacity))
                .background(t.foregroundStyle(style.color.opacity(0.32 * opacity)).blur(radius: max(0.3, size * 0.035)))
        case .labelMaker, .labelMakerRed:
            // Embossing stretches the plastic pale; the raised edge catches light above and shadow below.
            t.foregroundStyle(style.letterColor)
                .shadow(color: .white.opacity(0.35), radius: 0, x: 0, y: -max(0.3, size * 0.03))
                .shadow(color: .black.opacity(0.55), radius: 0, x: 0, y: max(0.5, size * 0.05))
                .padding(.horizontal, size * 0.38)
                .padding(.vertical, size * 0.1)
                .background(LabelTapeStrip(color: style.color, corner: size * 0.1))
                .opacity(opacity)
        case .rubOn:
            t.foregroundStyle(style.color.opacity(0.94 * opacity))
        case .precisionPrint, .ballpoint, .listeningRoom:
            t.foregroundStyle(style.color.opacity(0.92 * opacity))
        case .feltTip:
            // A felt tip's ink spreads a touch into the paper.
            t.foregroundStyle(style.color.opacity(0.92 * opacity))
                .background(t.foregroundStyle(style.color.opacity(0.25 * opacity)).blur(radius: max(0.2, size * 0.02)))
        }
    }
}

/// A cut length of glossy label-maker tape.
struct LabelTapeStrip: View {
    let color: Color
    let corner: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        shape.fill(color)
            .overlay(
                LinearGradient(stops: [
                    .init(color: .white.opacity(0.3), location: 0),
                    .init(color: .white.opacity(0.07), location: 0.3),
                    .init(color: .clear, location: 0.6),
                    .init(color: .black.opacity(0.28), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                .clipShape(shape)
            )
            .grain(0.14)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.black.opacity(0.35), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.35), radius: 0.8, y: 0.6)
    }
}

/// Blank J-card stock: bright white board with the faint printed rules of a
/// shop-bought blank tape's insert.
struct BlankCardStock: View {
    /// Just the spine: a thin strip of plain board, no printed rules.
    var spine = false

    var body: some View {
        if spine {
            ZStack(alignment: .top) {
                Color(red: 0.965, green: 0.96, blue: 0.945)
                LinearGradient(colors: [.white.opacity(0.25), .clear, .black.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .grain(0.1, blend: .multiply)
        } else if let photo = Skin.image("jcard_blank") {
            // Pinned to the top so the printed red rule along the card's edge always shows.
            Color.clear.overlay(alignment: .top) { Image(uiImage: photo).resizable().scaledToFill().allowsHitTesting(false) }.clipped()
        } else {
            drawn
        }
    }

    private var drawn: some View {
        ZStack {
            Color(red: 0.965, green: 0.96, blue: 0.945)
            Canvas { ctx, size in
                let rule = Color(red: 0.45, green: 0.5, blue: 0.58).opacity(0.22)
                var y: CGFloat = size.height * 0.2
                let step = max(14, size.height * 0.12)
                while y < size.height - 4 {
                    ctx.fill(Path(CGRect(x: 8, y: y, width: size.width - 16, height: 0.6)), with: .color(rule))
                    y += step
                }
                ctx.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: 2.2)), with: .color(Color(red: 0.62, green: 0.1, blue: 0.1).opacity(0.75)))
            }
            // Board has a faint sheen under the case's plastic.
            LinearGradient(colors: [.white.opacity(0.25), .clear, .black.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .grain(0.1, blend: .multiply)
    }
}

extension GraphicsContext {
    /// The title cut short with an ellipsis if, even shrunk to `minScale`, it would not fit
    /// `maxWidth` in this lettering: so a long title stays readable rather than tiny.
    func fittedTitle(_ s: String, _ style: InkStyle, size: CGFloat, maxWidth: CGFloat, minScale: CGFloat = 0.72) -> String {
        let pad = style.isLabelTape ? size * 0.76 : 0
        func width(_ str: String) -> CGFloat {
            let t = Text(style.text(str)).font(style.font(size)).tracking(style.tracking * size)
            return resolve(t).measure(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: size * 3)).width + pad
        }
        let limit = maxWidth / minScale
        guard width(s) > limit else { return s }
        let chars = Array(s)
        var lo = 0, hi = chars.count
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if width(String(chars[0..<mid]).trimmingCharacters(in: .whitespaces) + "…") <= limit { lo = mid } else { hi = mid - 1 }
        }
        return lo == 0 ? "…" : String(chars[0..<lo]).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// Letters one line centred on (0, 0), shrinking it to fit `maxWidth` if it must.
    func letter(_ s: String, _ style: InkStyle, size: CGFloat, maxWidth: CGFloat, opacity: Double = 1) {
        let base = Text(style.text(s)).font(style.font(size)).tracking(style.tracking * size)
        let padX = style.isLabelTape ? size * 0.38 : 0, padY = style.isLabelTape ? size * 0.1 : 0
        let main = resolve(base.foregroundColor(style.isLabelTape ? style.letterColor : style.color.opacity(0.88 * opacity)))
        let natural = main.measure(in: CGSize(width: .greatestFiniteMagnitude, height: size * 3))
        var c = self
        let fit = min(1, maxWidth / max(1, natural.width + padX * 2))
        c.scaleBy(x: fit, y: fit)
        let textRect = CGRect(x: -natural.width / 2, y: -natural.height / 2, width: natural.width, height: natural.height)
        switch style {
        case .typewriter:
            var bleed = c
            bleed.addFilter(.blur(radius: max(0.3, size * 0.035)))
            bleed.draw(base.foregroundColor(style.color.opacity(0.32 * opacity)), in: textRect)
            c.draw(main, in: textRect)
        case .labelMaker, .labelMakerRed:
            let strip = textRect.insetBy(dx: -padX, dy: -padY)
            let path = Path(roundedRect: strip, cornerRadius: size * 0.1, style: .continuous)
            var shadow = c
            shadow.addFilter(.shadow(color: .black.opacity(0.4), radius: size * 0.06, x: 0, y: size * 0.04))
            shadow.fill(path, with: .color(style.color))
            c.fill(path, with: .linearGradient(Gradient(stops: [
                .init(color: .white.opacity(0.3), location: 0),
                .init(color: .white.opacity(0.07), location: 0.3),
                .init(color: .clear, location: 0.6),
                .init(color: .black.opacity(0.28), location: 1),
            ]), startPoint: CGPoint(x: 0, y: strip.minY), endPoint: CGPoint(x: 0, y: strip.maxY)))
            var lit = c
            lit.translateBy(x: 0, y: -max(0.3, size * 0.03))
            lit.draw(base.foregroundColor(.white.opacity(0.35)), in: textRect)
            var dark = c
            dark.translateBy(x: 0, y: max(0.5, size * 0.05))
            dark.draw(base.foregroundColor(.black.opacity(0.55)), in: textRect)
            c.draw(main, in: textRect)
        case .rubOn, .precisionPrint, .ballpoint, .listeningRoom:
            c.draw(main, in: textRect)
        case .feltTip:
            var bleed = c
            bleed.addFilter(.blur(radius: max(0.2, size * 0.02)))
            bleed.draw(base.foregroundColor(style.color.opacity(0.25 * opacity)), in: textRect)
            c.draw(main, in: textRect)
        }
    }
}
