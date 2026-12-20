import SwiftUI
import UIKit
import CoreMotion
import Observation
import ImageIO

/// Optional photographic artwork. Any PNG placed in App/Resources/Skin replaces the
/// procedurally drawn version of that part (see ASSETS.md for the list and prompts).
enum Skin {
    /// Decoded photographs, dropped under memory pressure rather than held forever.
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 140 << 20
        return c
    }()
    private static let thumbs = NSCache<NSString, UIImage>()
    private static var missing: Set<String> = []

    private static func url(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Skin")
            ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "Skin")
            ?? Bundle.main.url(forResource: name, withExtension: "webp", subdirectory: "Skin")
    }

    static func image(_ name: String) -> UIImage? {
        if let img = cache.object(forKey: name as NSString) { return img }
        if missing.contains(name) { return nil }
        guard let url = url(name), let raw = UIImage(contentsOfFile: url.path) else {
            missing.insert(name)
            return nil
        }
        let img = raw.preparingForDisplay() ?? raw
        let px = img.size.width * img.scale * img.size.height * img.scale
        cache.setObject(img, forKey: name as NSString, cost: Int(min(px * 4, 1e9)))
        return img
    }

    /// A small copy for lists and pickers, so a page of swatches doesn't decode every
    /// full-size photograph.
    static func thumbnail(_ name: String, maxPixels: CGFloat = 480) -> UIImage? {
        if let img = thumbs.object(forKey: name as NSString) { return img }
        if missing.contains(name) { return nil }
        guard let url = url(name), let raw = UIImage(contentsOfFile: url.path) else {
            missing.insert(name)
            return nil
        }
        let w = raw.size.width * raw.scale, h = raw.size.height * raw.scale
        let k = min(1, maxPixels / max(w, h, 1))
        let img = raw.preparingThumbnail(of: CGSize(width: max(1, w * k), height: max(1, h * k))) ?? raw
        thumbs.setObject(img, forKey: name as NSString)
        return img
    }

    static func has(_ name: String) -> Bool { image(name) != nil }

    /// Large photographs (the rooms) decoded at the size they are drawn, never the whole
    /// file: only the plate on screen and the one folding or unfolding needs next are kept.
    private static let plates: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 3
        return c
    }()

    /// The photograph `name`, its longer side `maxPixels` at most (decoded off the main thread).
    static func plate(_ name: String, maxPixels: Int) async -> UIImage? {
        let key = "\(name)@\(maxPixels)" as NSString
        if let hit = plates.object(forKey: key) { return hit }
        guard let url = url(name) else { return nil }
        let img = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
            return UIImage(cgImage: cg)
        }.value
        if let img { plates.setObject(img, forKey: key) }
        return img
    }

    /// A picture of the listener's own (a personal room), decoded the same way: at the size
    /// it's drawn, upright whatever its EXIF orientation, off the main thread.
    static func plate(at url: URL, maxPixels: Int) async -> UIImage? {
        let key = "\(url.lastPathComponent)@\(maxPixels)" as NSString
        if let hit = plates.object(forKey: key) { return hit }
        let img = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
            return UIImage(cgImage: cg)
        }.value
        if let img { plates.setObject(img, forKey: key) }
        return img
    }

    /// The layout file written next to a faceplate or key strip by scripts/import_skin.py.
    static func decode<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Skin"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

/// Generated textures used when no photographic skin is supplied.
enum Texture {
    private static var cache: [String: UIImage] = [:]

    /// Fine grain noise (tiles). Gives paper, plastic and paint a physical surface.
    static func noise(size: Int = 192, alpha: CGFloat = 1) -> UIImage {
        let key = "noise\(size)\(alpha)"
        if let img = cache[key] { return img }
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        var seed: UInt32 = 0x9E37_79B9
        for i in 0..<(size * size) {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let v = UInt8(truncatingIfNeeded: seed >> 24)
            bytes[i * 4] = v
            bytes[i * 4 + 1] = v
            bytes[i * 4 + 2] = v
            bytes[i * 4 + 3] = UInt8(255 * alpha)
        }
        let img = makeImage(bytes, size, size)
        cache[key] = img
        return img
    }

    /// Brushed aluminium: thousands of fine horizontal scratches.
    static func brushedMetal() -> UIImage {
        if let img = Skin.image("brushed_metal") { return img }
        if let img = cache["brushed"] { return img }
        let w = 900, h = 900
        let img = UIGraphicsImageRenderer(size: CGSize(width: w, height: h)).image { ctx in
            let c = ctx.cgContext
            c.setFillColor(UIColor(white: 0.78, alpha: 1).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            var seed: UInt64 = 42
            func rnd() -> CGFloat {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
            }
            for _ in 0..<9000 {
                let y = rnd() * CGFloat(h)
                let x = rnd() * CGFloat(w) - 200
                let len = 120 + rnd() * 700
                let light = rnd() > 0.5
                c.setStrokeColor(UIColor(white: light ? 1 : 0, alpha: 0.025 + rnd() * 0.07).cgColor)
                c.setLineWidth(0.4 + rnd() * 0.9)
                c.move(to: CGPoint(x: x, y: y))
                c.addLine(to: CGPoint(x: x + len, y: y + (rnd() - 0.5) * 0.6))
                c.strokePath()
            }
        }
        cache["brushed"] = img
        return img
    }

    private static func makeImage(_ bytes: [UInt8], _ w: Int, _ h: Int) -> UIImage {
        let data = Data(bytes) as CFData
        let provider = CGDataProvider(data: data)!
        let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                         space: CGColorSpaceCreateDeviceRGB(),
                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                         provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        return UIImage(cgImage: cg)
    }
}

/// Tilt of the phone, used to move specular highlights so plastic, glass and metal
/// catch the light the way real surfaces do.
@Observable
final class MotionLight {
    /// -1...1 each axis; (0, 0) is the phone held normally.
    private(set) var tilt: CGPoint = .zero
    private let manager = CMMotionManager()
    @ObservationIgnored private var rest: CGPoint?

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let g = m?.gravity else { return }
            let raw = CGPoint(x: g.x, y: g.y)
            // Measure relative to however the user naturally holds the phone.
            if self.rest == nil { self.rest = raw }
            guard var rest = self.rest else { return }
            rest.x += (raw.x - rest.x) * 0.004
            rest.y += (raw.y - rest.y) * 0.004
            self.rest = rest
            let target = CGPoint(x: max(-1, min(1, (raw.x - rest.x) * 2.6)), y: max(-1, min(1, (raw.y - rest.y) * 2.6)))
            let next = CGPoint(x: self.tilt.x + (target.x - self.tilt.x) * 0.25,
                               y: self.tilt.y + (target.y - self.tilt.y) * 0.25)
            // Skip imperceptible changes: every update redraws everything that catches light.
            if abs(next.x - self.tilt.x) + abs(next.y - self.tilt.y) > 0.006 { self.tilt = next }
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        tilt = .zero
    }
}

extension View {
    /// Grain overlay that makes flat fills read as real material.
    func grain(_ opacity: Double, blend: BlendMode = .overlay) -> some View {
        overlay(
            Image(uiImage: Texture.noise())
                .resizable(resizingMode: .tile)
                .opacity(opacity)
                .blendMode(blend)
                .allowsHitTesting(false)
        )
    }
}
