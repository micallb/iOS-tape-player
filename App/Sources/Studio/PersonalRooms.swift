import SwiftUI
import UIKit
import ImageIO
import UniformTypeIdentifiers
import Observation

/// A room made from the listener's own photograph (Spindle Studio). The picture is copied
/// into Spindle's own Artwork folder (so it never depends on where it came from, and a
/// backup carries it); everything else is a small record in UserDefaults.
struct PersonalRoom: Codable, Identifiable, Equatable {
    enum Tone: String, Codable, CaseIterable, Identifiable {
        /// A dark table: light words.
        case dark
        /// A light table: dark words.
        case light
        var id: String { rawValue }
        var name: String { self == .dark ? "Dark table, light words" : "Light table, dark words" }
    }

    var id = UUID()
    var name: String
    /// The picture's file name in the Artwork folder.
    var imageFile: String
    var pixelWidth: Double
    var pixelHeight: Double
    /// How it's framed in each screen shape (missing: centred, filling).
    var framing: [String: PlateFraming] = [:]
    var tone: Tone = .dark
    /// Whose light and default crate wood it borrows (one of the curated rooms).
    var lightFromRaw: String = SpindleEnvironment.listeningRoom.rawValue
    /// The average colour under the table, shown while the picture loads.
    var baseRed: Double = 0.2
    var baseGreen: Double = 0.16
    var baseBlue: Double = 0.13

    var lightFrom: SpindleEnvironment {
        let e = SpindleEnvironment(rawValue: lightFromRaw) ?? .analogStudio
        return e == .personal ? .analogStudio : e
    }

    func framing(_ shape: RoomPlates.Shape) -> PlateFraming { framing[shape.rawValue] ?? .standard }

    var plates: RoomPlates {
        let size = CGSize(width: pixelWidth, height: pixelHeight)
        var sizes: [RoomPlates.Shape: CGSize] = [:]
        var frames: [RoomPlates.Shape: PlateFraming] = [:]
        for s in RoomPlates.Shape.allCases {
            sizes[s] = size
            frames[s] = framing(s)
        }
        return RoomPlates(name: "personal-\(id.uuidString)", sizes: sizes,
                          file: PersonalRooms.folder.appendingPathComponent(imageFile), framing: frames)
    }

    var surface: TableSurface {
        let base = Color(red: baseRed, green: baseGreen, blue: baseBlue)
        switch tone {
        case .dark:
            return TableSurface(texture: nil, base: base, ink: Color(hex: 0xF6EFE3), isLight: false,
                                chip: Color.black.opacity(0.34), chipEdge: Color.white.opacity(0.18),
                                row: Color.black.opacity(0.34), accent: Color(red: 0.9, green: 0.62, blue: 0.33),
                                shadow: 0.5, inkFloor: 0.16, inkScale: 0.86,
                                plates: plates, topWash: .black, washStrength: 0.55, washEnd: 0.32)
        case .light:
            return TableSurface(texture: nil, base: base, ink: Color(hex: 0x262321), isLight: true,
                                chip: Color(hex: 0x262321).opacity(0.08), chipEdge: Color(hex: 0x49403B).opacity(0.22),
                                row: Color.black.opacity(0.72), accent: Color(red: 0.7, green: 0.27, blue: 0.18),
                                shadow: 0.42, inkFloor: 0.32, inkScale: 0.72,
                                plates: plates, topWash: Color(hex: 0xF6EEE2), washStrength: 0.6, washEnd: 0.32)
        }
    }
}

/// The listener's rooms, and which one Settings › Look has chosen.
@Observable
final class PersonalRooms {
    static let shared = PersonalRooms()

    private(set) var rooms: [PersonalRoom] = []
    private(set) var activeID: UUID?
    /// Bumped on every change, so 3D stages relight for the chosen room.
    private(set) var revision = 0

    private let d = UserDefaults.standard
    private static let roomsKey = "studio.personalRooms"
    private static let activeKey = "studio.personalRoom.active"

    /// Spindle's Artwork folder (the same one the tapes' pictures use, so backups carry it).
    static var folder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Artwork", isDirectory: true)
    }

    init() { reload() }

    var active: PersonalRoom? {
        guard let activeID else { return nil }
        return rooms.first { $0.id == activeID }
    }

    func reload() {
        if let data = d.data(forKey: Self.roomsKey), let r = try? JSONDecoder().decode([PersonalRoom].self, from: data) {
            // A room whose picture went missing (a partial restore) is left out rather than shown empty.
            rooms = r.filter { FileManager.default.fileExists(atPath: Self.folder.appendingPathComponent($0.imageFile).path) }
        } else {
            rooms = []
        }
        activeID = d.string(forKey: Self.activeKey).flatMap(UUID.init(uuidString:))
        if let id = activeID, !rooms.contains(where: { $0.id == id }) { activeID = rooms.first?.id }
        revision += 1
    }

    private func save() {
        if let data = try? JSONEncoder().encode(rooms) { d.set(data, forKey: Self.roomsKey) }
        d.set(activeID?.uuidString, forKey: Self.activeKey)
        revision += 1
    }

    func choose(_ id: UUID) {
        activeID = id
        save()
    }

    func update(_ room: PersonalRoom) {
        guard let i = rooms.firstIndex(where: { $0.id == room.id }) else { return }
        rooms[i] = room
        save()
    }

    func add(_ room: PersonalRoom) {
        rooms.append(room)
        if activeID == nil { activeID = room.id }
        save()
    }

    /// A copy with its own picture file, framed the same.
    func duplicate(_ room: PersonalRoom) -> PersonalRoom? {
        let fm = FileManager.default
        let ext = (room.imageFile as NSString).pathExtension
        let name = "room-\(UUID().uuidString).\(ext.isEmpty ? "jpg" : ext)"
        do {
            try fm.copyItem(at: Self.folder.appendingPathComponent(room.imageFile), to: Self.folder.appendingPathComponent(name))
        } catch {
            return nil
        }
        var copy = room
        copy.id = UUID()
        copy.name = room.name + " copy"
        copy.imageFile = name
        add(copy)
        return copy
    }

    /// Delete a room and its copy of the picture (the original in Photos or Files is untouched).
    func delete(_ id: UUID) {
        guard let room = rooms.first(where: { $0.id == id }) else { return }
        rooms.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(room.imageFile))
        if activeID == id { activeID = rooms.first?.id }
        save()
    }

    // MARK: bringing a picture in

    enum ImportError: LocalizedError {
        case tooLarge, notAPicture, cantSave
        var errorDescription: String? {
            switch self {
            case .tooLarge: "That picture is too large. Try one under 80 MB and 120 megapixels."
            case .notAPicture: "That file isn't a picture Spindle can read."
            case .cantSave: "The picture couldn't be saved. Check there's free space on this iPhone."
            }
        }
    }

    /// The longest side kept: plenty for the opened Duo at full zoom, small enough to load fast.
    static let maxSide = 3200

    /// Decode a picture safely (size-checked, downsampled while decoding, turned upright,
    /// transparency kept where it has any), save Spindle's own copy and make a room of it.
    func makeRoom(from data: Data, name: String) async throws -> PersonalRoom {
        guard data.count <= 80 << 20 else { throw ImportError.tooLarge }
        let folder = Self.folder
        let made = try await Task.detached(priority: .userInitiated) { () throws -> (String, CGSize, (Double, Double, Double)) in
            guard let src = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
                  CGImageSourceGetCount(src) > 0,
                  let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
                throw ImportError.notAPicture
            }
            let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? 0
            let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? 0
            guard w >= 16, h >= 16 else { throw ImportError.notAPicture }
            guard w * h <= 120_000_000 else { throw ImportError.tooLarge }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: PersonalRooms.maxSide,
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { throw ImportError.notAPicture }
            let alpha = cg.alphaInfo
            let hasAlpha = !(alpha == .none || alpha == .noneSkipFirst || alpha == .noneSkipLast)
            let img = UIImage(cgImage: cg)
            let ext = hasAlpha ? "png" : "jpg"
            guard let out = hasAlpha ? img.pngData() : img.jpegData(compressionQuality: 0.9) else { throw ImportError.cantSave }
            let file = "room-\(UUID().uuidString).\(ext)"
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try out.write(to: folder.appendingPathComponent(file), options: .atomic)
            } catch {
                throw ImportError.cantSave
            }
            return (file, CGSize(width: cg.width, height: cg.height), PersonalRooms.averageColour(cg))
        }.value
        var room = PersonalRoom(name: name, imageFile: made.0, pixelWidth: made.1.width, pixelHeight: made.1.height)
        room.baseRed = made.2.0
        room.baseGreen = made.2.1
        room.baseBlue = made.2.2
        // A light picture reads best with dark words.
        let lum = 0.2126 * made.2.0 + 0.7152 * made.2.1 + 0.0722 * made.2.2
        room.tone = lum > 0.55 ? .light : .dark
        let finished = room
        await MainActor.run { self.add(finished) }
        return finished
    }

    /// The picture's average colour, from a tiny copy of its lower half (the table).
    static func averageColour(_ cg: CGImage) -> (Double, Double, Double) {
        let w = 16, h = 16
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return (0.2, 0.16, 0.13) }
        var r = 0, g = 0, b = 0, n = 0
        // The buffer's first row is the picture's top: the lower half is the second half.
        for y in (h / 2)..<h {
            for x in 0..<w {
                let i = (y * w + x) * 4
                r += Int(px[i]); g += Int(px[i + 1]); b += Int(px[i + 2]); n += 1
            }
        }
        guard n > 0 else { return (0.2, 0.16, 0.13) }
        return (Double(r) / Double(n * 255), Double(g) / Double(n * 255), Double(b) / Double(n * 255))
    }
}
