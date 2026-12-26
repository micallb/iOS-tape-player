import UIKit

/// A still picture of the chosen player with the tape in its window: what the car's Now
/// Playing screen shows. Drawn with Core Graphics alone, since it's often made with the
/// phone locked, when an app may not use the GPU.
@MainActor
enum PlayerPicture {
    private static var last: (key: String, image: UIImage)?

    /// Square, as Now Playing's artwork is. Nil for a player with no photograph.
    static func image(player: PlayerModel, tape: Tape, side: Side, library: TapeLibrary) -> UIImage? {
        let key = "\(player.id)|\(Objects3D.printKey(tape, side.rawValue))"
        if let last, last.key == key { return last.image }
        guard let assets = PlateAssets.find(player), assets.plate.size.height > 0 else { return nil }
        let canvas = CGSize(width: 1000, height: 1000)
        let ratio = assets.plate.size.width / assets.plate.size.height
        let long: CGFloat = 900
        let size = ratio > 1 ? CGSize(width: long, height: long / ratio) : CGSize(width: long * ratio, height: long)
        let body = CGRect(x: (canvas.width - size.width) / 2, y: (canvas.height - size.height) / 2,
                          width: size.width, height: size.height)
        let window = place(assets.layout.window, in: body)
        let well = PhotoPlate.well(window: window, door: place(assets.door, in: body))
        var tapeImage = cassette(tape, side: side, library: library)
        if window.height > window.width { tapeImage = Objects3D.rotatedClockwise(tapeImage, counter: true) }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let img = UIGraphicsImageRenderer(size: canvas, format: format).image { ctx in
            UIColor(white: 0.09, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))
            // Behind the window: the dark well and the tape in it.
            UIColor(white: 0.03, alpha: 1).setFill()
            ctx.fill(window.insetBy(dx: -2, dy: -2))
            ctx.cgContext.saveGState()
            ctx.cgContext.clip(to: window.insetBy(dx: -2, dy: -2))
            tapeImage?.draw(in: well)
            ctx.cgContext.restoreGState()
            // Behind the key slot: the keys.
            if let k = assets.layout.keys, k.count == 4 {
                let slot = place(k, in: body)
                UIColor.black.setFill()
                ctx.fill(slot.insetBy(dx: -2, dy: -2))
                for p in assets.mechanics.places {
                    guard let f = p.key, let cap = assets.cap(f) else { continue }
                    let r = CGRect(x: slot.minX + p.rect.minX * slot.width, y: slot.minY + p.rect.minY * slot.height,
                                   width: p.rect.width * slot.width, height: p.rect.height * slot.height)
                    KeyCaps.fitted(cap, to: r.size).draw(in: r)
                }
            }
            assets.plate.draw(in: body)
        }
        last = (key, img)
        return img
    }

    /// The cassette, this side up, with its reels where the tape was last left.
    static func cassette(_ tape: Tape, side: Side, library: TapeLibrary) -> UIImage? {
        guard let shell = Objects3D.shellImage(tape, side: side, library: library) else { return nil }
        typealias G = CassetteGeometry
        let k: CGFloat = 8
        let size = CGSize(width: G.width * k, height: G.height * k)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let length = max(1, tape.sideLength)
        let right = min(1, max(0, (side == .a ? tape.wound : length - tape.wound) / length))
        let hub = Skin.image("hub")
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let g = ctx.cgContext
            UIColor(white: 0.1, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 3.2 * k).fill()
            for (centre, wound) in [(G.leftHub, 1 - right), (G.rightHub, right)] {
                g.saveGState()
                // Each reel keeps to its own half, so two full ones can't cover each other.
                g.clip(to: CGRect(x: centre.x < G.width / 2 ? 0 : size.width / 2, y: 0, width: size.width / 2, height: size.height))
                UIColor(tape.tapeType.oxide).setFill()
                g.fillEllipse(in: circle(centre, G.packRadius(fraction: wound, minutesPerSide: tape.minutesPerSide), k))
                let r = circle(centre, G.hubRadius, k)
                if let hub {
                    hub.draw(in: r)
                } else {
                    UIColor(white: 0.93, alpha: 1).setFill()
                    g.fillEllipse(in: r)
                    UIColor(white: 0.05, alpha: 1).setFill()
                    g.fillEllipse(in: circle(centre, G.spindleHoleRadius, k))
                }
                g.restoreGState()
            }
            shell.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func circle(_ c: CGPoint, _ r: CGFloat, _ k: CGFloat) -> CGRect {
        CGRect(x: (c.x - r) * k, y: (c.y - r) * k, width: r * 2 * k, height: r * 2 * k)
    }

    private static func place(_ r: [Double], in body: CGRect) -> CGRect {
        guard r.count == 4 else { return .zero }
        return CGRect(x: body.minX + CGFloat(r[0]) * body.width, y: body.minY + CGFloat(r[1]) * body.height,
                      width: CGFloat(r[2]) * body.width, height: CGFloat(r[3]) * body.height)
    }
}
