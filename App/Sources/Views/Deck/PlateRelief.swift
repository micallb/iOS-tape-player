import SceneKit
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

    /// How far the deepest part sinks, as a share of the face's longest side.
    static let sinkShare: CGFloat = 0.022

    struct Surface {
        let geometry: SCNGeometry
        private let z: [Float]
        private let cols: Int
        private let rows: Int

        fileprivate init(geometry: SCNGeometry, z: [Float], cols: Int, rows: Int) {
            self.geometry = geometry
            self.z = z
            self.cols = cols
            self.rows = rows
        }

        /// How far the surface stands off (or sinks into) the face at a point given as
        /// fractions of the plate.
        func depth(at p: CGPoint) -> CGFloat {
            let i = min(cols, max(0, Int((p.x * CGFloat(cols)).rounded())))
            let j = min(rows, max(0, Int((p.y * CGFloat(rows)).rounded())))
            return CGFloat(z[j * (cols + 1) + i])
        }
    }

    /// The face as a real surface: a mesh pushed out and in by the plate's height map, so
    /// knobs, bezels, buttons and handles stand off it and windows, wells and grilles sink
    /// into it, seen against the light and from the side. `size` is the face in model
    /// units; `flat` lists parts (fractions of the plate) kept level with the face, such as
    /// the cassette door, which is a part of its own. Nil without a height map.
    static func surface(for id: String, plate: UIImage, size: CGSize, flat: [CGRect]) -> Surface? {
        guard let measured = Skin.image("height_\(id)")?.cgImage, let plateCG = plate.cgImage else { return nil }
        // Speaker grilles averaged out first: their holes are finer than the mesh.
        let map = grilleSmoothed(id, measured) ?? measured
        // About 90,000 points over the face: a few pixels of the photo apart.
        let px = CGFloat(plateCG.width) * CGFloat(plateCG.height)
        let step = max(3, (px / 90_000).squareRoot())
        let cols = max(16, Int(CGFloat(plateCG.width) / step)), rows = max(16, Int(CGFloat(plateCG.height) / step))
        let gw = cols + 1, gh = rows + 1
        guard var h = luminance(map, width: gw, height: gh), let alpha = alphaGrid(plateCG, width: gw, height: gh) else { return nil }
        // Soft edges: a wall a cell or two wide reads as a bevel, not a cliff.
        h = blur(h, gw, gh, radius: 1)
        let longest = Float(max(size.width, size.height))
        let rise = longest * 0.032, sink = longest * Float(sinkShare)
        var z = [Float](repeating: 0, count: gw * gh)
        for j in 0..<gh {
            for i in 0..<gw {
                let k = j * gw + i
                // Clear parts of the photo (outside the machine, its cut-outs) stay level, so
                // nothing see-through is bent.
                guard alpha[k] > 0.5 else { continue }
                let p = CGPoint(x: CGFloat(i) / CGFloat(cols), y: CGFloat(j) / CGFloat(rows))
                if flat.contains(where: { $0.contains(p) }) { continue }
                let d = h[k] - 0.502
                z[k] = d >= 0 ? d / 0.498 * rise : d / 0.502 * sink
            }
        }
        // Vertices, texture coordinates and normals.
        let W = Float(size.width), H = Float(size.height)
        let dx = W / Float(cols), dy = H / Float(rows)
        var verts = [SCNVector3](), norms = [SCNVector3](), uvs = [CGPoint](), tans = [Float]()
        verts.reserveCapacity(gw * gh); norms.reserveCapacity(gw * gh); uvs.reserveCapacity(gw * gh)
        for j in 0..<gh {
            for i in 0..<gw {
                let k = j * gw + i
                verts.append(SCNVector3(-W / 2 + Float(i) * dx, H / 2 - Float(j) * dy, z[k]))
                uvs.append(CGPoint(x: CGFloat(i) / CGFloat(cols), y: CGFloat(j) / CGFloat(rows)))
                let zl = z[j * gw + max(0, i - 1)], zr = z[j * gw + min(cols, i + 1)]
                let zu = z[max(0, j - 1) * gw + i], zd = z[min(rows, j + 1) * gw + i]
                // Rows run down the face, so "up" is the row before.
                var n = SIMD3<Float>(-(zr - zl) / (2 * dx), -(zu - zd) / (2 * dy), 1)
                n /= (n * n).sum().squareRoot()
                norms.append(SCNVector3(n.x, n.y, n.z))
                tans.append(contentsOf: [1, 0, 0])
            }
        }
        var idx = [UInt32]()
        idx.reserveCapacity(cols * rows * 6)
        for j in 0..<rows {
            for i in 0..<cols {
                let a = UInt32(j * gw + i), b = a + 1, c = a + UInt32(gw), d = c + 1
                idx.append(contentsOf: [a, c, b, b, c, d])
            }
        }
        // Tangents along the face, for the fine detail of the normal map.
        let tangents = SCNGeometrySource(data: tans.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .tangent,
                                         vectorCount: gw * gh, usesFloatComponents: true, componentsPerVector: 3,
                                         bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
                                         dataStride: MemoryLayout<Float>.size * 3)
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: verts), SCNGeometrySource(normals: norms),
                                             SCNGeometrySource(textureCoordinates: uvs), tangents],
                                   elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
        return Surface(geometry: geometry, z: z, cols: cols, rows: rows)
    }

    /// Does the grille work for a player's height map away from the main thread, before
    /// its machine is built (which then finds it done), so turning to 3D doesn't stall.
    @MainActor static func prepare(_ id: String) async {
        guard let cg = Skin.image("height_\(id)")?.cgImage else { return }
        await Task.detached(priority: .userInitiated) {
            _ = grilleSmoothed(id, cg)
        }.value
    }

    private static let smoothed = NSCache<NSString, CGImage>()
    private static let noGrille = NSCache<NSString, NSNumber>()

    /// The height map with its perforated grilles (fields of small holes or studs, a few
    /// pixels apart) evened out to their average level, and everything else untouched.
    /// The mesh samples the map every few pixels, finer than those holes, so a grille
    /// would otherwise come out as random lumps. Knobs, buttons, bezels, screws and
    /// machining are lone shapes, not dense fields of dots, so they stay as they were.
    /// Nil when the map has no grille. The bundled height map itself is never changed.
    private static func grilleSmoothed(_ id: String, _ cg: CGImage) -> CGImage? {
        let key = id as NSString
        if noGrille.object(forKey: key) != nil { return nil }
        if let done = smoothed.object(forKey: key) { return done }
        let w = cg.width, h = cg.height
        guard w > 8, h > 8, let v = luminance(cg, width: w, height: h) else { return nil }
        // Holes and studs: lower (or higher) than every point two pixels round them.
        let ring = 2, margin: Float = 0.03
        var offsets: [Int] = []
        for dy in -ring...ring {
            for dx in -ring...ring where max(abs(dx), abs(dy)) == ring { offsets.append(dy * w + dx) }
        }
        var dots = [Float](repeating: 0, count: w * h)
        for y in ring..<(h - ring) {
            for x in ring..<(w - ring) {
                let i = y * w + x, c = v[i]
                var lo = Float.greatestFiniteMagnitude, hi = -Float.greatestFiniteMagnitude
                for o in offsets {
                    let n = v[i + o]
                    if n < lo { lo = n }
                    if n > hi { hi = n }
                }
                if c < lo - margin || c > hi + margin { dots[i] = 1 }
            }
        }
        // A grille is where they crowd together: several in a patch 21 pixels across.
        let r = 10, area = Float((2 * r + 1) * (2 * r + 1))
        var mask = blur(dots, w, h, radius: r)
        var any = false
        for i in mask.indices {
            let m = max(0, min(1, (mask[i] * area - 2) / 3))
            mask[i] = m
            if m > 0 { any = true }
        }
        guard any else {
            noGrille.setObject(1, forKey: key)
            return nil
        }
        // Close the gaps between holes, without swallowing a plain dome or cap inside the
        // grille, then soften the border.
        mask = blur(mask, w, h, radius: 7)
        for i in mask.indices { mask[i] = max(0, min(1, (mask[i] - 0.25) / 0.35)) }
        mask = blur(mask, w, h, radius: 4)
        let even = blur(blur(v, w, h, radius: 6), w, h, radius: 6)
        var px = [UInt8](repeating: 0, count: w * h)
        for i in px.indices {
            let m = mask[i]
            let out = v[i] * (1 - m) + even[i] * m
            px[i] = UInt8(max(0, min(255, (out * 255).rounded())))
        }
        let img: CGImage? = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
            return ctx.makeImage()
        }
        if let img { smoothed.setObject(img, forKey: key) }
        return img
    }

    /// How opaque the photo is at each grid point, 0...1.
    private static func alphaGrid(_ cg: CGImage, width w: Int, height h: Int) -> [Float]? {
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
        return (0..<(w * h)).map { Float(px[$0 * 4 + 3]) / 255 }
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
