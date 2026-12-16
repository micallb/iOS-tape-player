import UIKit

// The relief of a photographed plate for the 3D machine, so its grilles, knobs, screws
// and bezels catch the light as you turn it instead of reading as a flat print. From
// Skin/height_<id> (a greyscale height map aligned with face_<id>: white raised, black
// sunk) when the skin has one; otherwise worked out from the photograph itself, its
// fine detail taken as shape (dark holes and seams sunk, bright edges and caps raised).

enum PlateRelief {
    private static let cache = NSCache<NSString, UIImage>()

    /// A tangent-space normal map the size of the plate's picture (scaled down to at most
    /// `maxSide`), +Y up as SceneKit reads it.
    static func normalMap(for id: String, plate: UIImage, maxSide: CGFloat = 1024) -> UIImage? {
        let key = id as NSString
        if let img = cache.object(forKey: key) { return img }
        let measured = Skin.image("height_\(id)")
        guard let source = (measured ?? plate).cgImage else { return nil }
        let k = min(1, maxSide / CGFloat(max(source.width, source.height)))
        let w = max(8, Int(CGFloat(source.width) * k)), h = max(8, Int(CGFloat(source.height) * k))
        guard var height = luminance(source, width: w, height: h) else { return nil }
        if measured == nil {
            // From a photo: keep the shapes (a few pixels across), not the light falling
            // across the whole machine, and soften the grain of the picture.
            let broad = blur(height, w, h, radius: max(4, w / 120))
            for i in height.indices { height[i] -= broad[i] }
        }
        // Soften the steps (and, from a photo, its grain) so edges shade as bevels.
        height = blur(height, w, h, radius: 1)
        let strength: Float = measured == nil ? 2.2 : 6
        var px = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h {
            let up = max(0, y - 1) * w, down = min(h - 1, y + 1) * w, row = y * w
            for x in 0..<w {
                let l = height[row + max(0, x - 1)], r = height[row + min(w - 1, x + 1)]
                let u = height[up + x], d = height[down + x]
                var nx = -(r - l) * strength, ny = (d - u) * strength, nz: Float = 1
                let len = (nx * nx + ny * ny + nz * nz).squareRoot()
                nx /= len; ny /= len; nz /= len
                let o = (row + x) * 4
                px[o] = UInt8(max(0, min(255, (nx * 0.5 + 0.5) * 255)))
                px[o + 1] = UInt8(max(0, min(255, (ny * 0.5 + 0.5) * 255)))
                px[o + 2] = UInt8(max(0, min(255, (nz * 0.5 + 0.5) * 255)))
            }
        }
        let img: UIImage? = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
                  let cg = ctx.makeImage() else { return nil }
            return UIImage(cgImage: cg)
        }
        if let img { cache.setObject(img, forKey: key) }
        return img
    }

    /// Brightness 0...1 of each pixel, drawn at the given size. Clear parts count as sunk.
    private static func luminance(_ cg: CGImage, width w: Int, height h: Int) -> [Float]? {
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok = px.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        var out = [Float](repeating: 0, count: w * h)
        for i in 0..<(w * h) {
            let o = i * 4
            out[i] = (0.299 * Float(px[o]) + 0.587 * Float(px[o + 1]) + 0.114 * Float(px[o + 2])) / 255
        }
        return out
    }

    /// A box blur, across then down.
    private static func blur(_ v: [Float], _ w: Int, _ h: Int, radius r: Int) -> [Float] {
        guard r > 0 else { return v }
        var tmp = v, out = v
        let n = Float(2 * r + 1)
        for y in 0..<h {
            let row = y * w
            var sum: Float = 0
            for x in -r...r { sum += v[row + min(w - 1, max(0, x))] }
            for x in 0..<w {
                tmp[row + x] = sum / n
                sum += v[row + min(w - 1, x + r + 1)] - v[row + max(0, x - r)]
            }
        }
        for x in 0..<w {
            var sum: Float = 0
            for y in -r...r { sum += tmp[min(h - 1, max(0, y)) * w + x] }
            for y in 0..<h {
                out[y * w + x] = sum / n
                sum += tmp[min(h - 1, y + r + 1) * w + x] - tmp[max(0, y - r) * w + x]
            }
        }
        return out
    }
}
