import SwiftUI
import Observation
import AVFoundation

/// The user's tape collection plus the pool of imported audio files.
@Observable
final class TapeLibrary {
    private(set) var tapes: [Tape] = []
    /// Every audio file ever imported (mixtape building blocks).
    private(set) var looseTracks: [TrackRef] = []

    let musicDir: URL
    let artworkDir: URL
    /// The collection itself (the tapes and their order), as JSON.
    let dataURL: URL
    /// Decoded pictures, dropped by the system under memory pressure (and capped), so a
    /// big collection of scans can't run the app out of memory.
    private let artCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 160 << 20
        c.countLimit = 120
        return c
    }()

    private func cache(_ img: UIImage?, _ name: String) {
        guard let img else { return }
        let px = img.size.width * img.scale * img.size.height * img.scale
        artCache.setObject(img, forKey: name as NSString, cost: Int(min(px * 4, 1e9)))
    }

    private func cached(_ name: String) -> UIImage? { artCache.object(forKey: name as NSString) }

    private let saveQueue = DispatchQueue(label: "com.micallb.spindle.library-save", qos: .utility)

    private struct Stored: Codable {
        var tapes: [Tape]
        var looseTracks: [TrackRef]
    }

    init() {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        musicDir = docs.appendingPathComponent("Music", isDirectory: true)
        artworkDir = support.appendingPathComponent("Artwork", isDirectory: true)
        dataURL = support.appendingPathComponent("library.json")
        for dir in [musicDir, artworkDir, support] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        load()
        if !UserDefaults.standard.bool(forKey: "demoInstalled") {
            installDemoTape()
            UserDefaults.standard.set(true, forKey: "demoInstalled")
        }
    }

    // MARK: persistence

    /// Read the collection again from disk (after a restore).
    func reload() {
        waitForSaves()
        tapes = []
        looseTracks = []
        artCache.removeAllObjects()
        load()
    }

    /// Whether this is a Spindle collection this version can read.
    static func isLibrary(_ data: Data) -> Bool {
        (try? JSONDecoder().decode(Stored.self, from: data)) != nil
    }

    private func load() {
        guard let data = try? Data(contentsOf: dataURL),
              let stored = try? JSONDecoder().decode(Stored.self, from: data) else { return }
        tapes = stored.tapes
        looseTracks = stored.looseTracks
        // Every tape is Type IV metal.
        if tapes.contains(where: { $0.tapeType != .metal }) {
            for i in tapes.indices { tapes[i].tapeType = .metal }
            save()
        }
    }

    /// Encoded and written away from the main thread, one save after another in order, so
    /// keeping the collection (every few seconds while a tape plays) never holds up the
    /// reels or a scroll. `waitForSaves()` before anything reads or replaces the file.
    func save() {
        let stored = Stored(tapes: tapes, looseTracks: looseTracks)
        let url = dataURL
        saveQueue.async {
            if let data = try? JSONEncoder().encode(stored) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    /// Let the decoded pictures go (a memory warning): they're read again when next shown.
    func relieveMemory() {
        artCache.removeAllObjects()
    }

    /// Return once every save asked for so far is on disk.
    func waitForSaves() {
        saveQueue.sync {}
    }

    // MARK: tapes

    func tape(_ id: UUID) -> Tape? { tapes.first { $0.id == id } }

    func add(_ tape: Tape) {
        tapes.insert(tape, at: 0)
        save()
        // A tape means it plays with no signal: Apple Music songs go into the library,
        // where Automatic Downloads saves them onto the phone.
        if tape.allTracks.contains(where: { $0.storeID != nil }) {
            Task { await OfflineMusic.keep(tape) }
        }
    }

    func update(_ tape: Tape) {
        guard let i = tapes.firstIndex(where: { $0.id == tape.id }) else { return }
        tapes[i] = tape
        save()
    }

    func delete(_ id: UUID) {
        tapes.removeAll { $0.id == id }
        save()
    }

    func move(from: IndexSet, to: Int) {
        tapes.move(fromOffsets: from, toOffset: to)
        save()
    }

    /// The shelf order (MB: tapes dragged into place in the crate): put one tape where
    /// another is, moving the rest along.
    func move(_ id: UUID, to target: UUID) {
        guard id != target, let from = tapes.firstIndex(where: { $0.id == id }),
              let to = tapes.firstIndex(where: { $0.id == target }) else { return }
        tapes.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        save()
    }

    /// The shelf order of some tapes (one shelf's, say), the others keeping their places.
    func arrange(_ ordered: [UUID]) {
        let set = Set(ordered)
        let slots = tapes.indices.filter { set.contains(tapes[$0].id) }
        let byID = Dictionary(uniqueKeysWithValues: tapes.map { ($0.id, $0) })
        for (slot, id) in zip(slots, ordered) { if let t = byID[id] { tapes[slot] = t } }
        save()
    }

    func addLoose(_ tracks: [TrackRef]) {
        let known = Set(looseTracks.compactMap(\.fileName))
        looseTracks.append(contentsOf: tracks.filter { $0.fileName.map { !known.contains($0) } ?? false })
        save()
    }

    func removeLoose(_ id: UUID) {
        guard let t = looseTracks.first(where: { $0.id == id }) else { return }
        looseTracks.removeAll { $0.id == id }
        let stillUsed = tapes.contains { $0.allTracks.contains { $0.fileName == t.fileName } }
        if !stillUsed, let url = fileURL(for: t) { try? FileManager.default.removeItem(at: url) }
        save()
    }

    // MARK: files

    func fileURL(for track: TrackRef) -> URL? {
        guard let name = track.fileName else { return nil }
        return musicDir.appendingPathComponent(name)
    }

    func saveArtwork(_ image: UIImage) -> String? {
        let name = UUID().uuidString + ".jpg"
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        let side: CGFloat = 600
        let scale = side / max(image.size.width, image.size.height, 1)
        let size = CGSize(width: image.size.width * min(scale, 1), height: image.size.height * min(scale, 1))
        let resized = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let data = resized.jpegData(compressionQuality: 0.85) else { return nil }
        try? data.write(to: artworkDir.appendingPathComponent(name))
        cache(resized, name)
        return name
    }

    func artwork(for tape: Tape?) -> UIImage? {
        guard let name = tape?.artworkFile else { return nil }
        return image(named: name)
    }

    /// Any image stored in the artwork folder (album art, scans of original cassettes).
    func image(named name: String) -> UIImage? {
        if let img = cached(name) { return img }
        // Decode now rather than lazily during a scroll or an animation.
        let img = UIImage(contentsOfFile: artworkDir.appendingPathComponent(name).path)?.preparingForDisplay()
        cache(img, name)
        return img
    }

    func saveImage(_ image: UIImage, name: String, maxSide: CGFloat = 1600) -> String? {
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, maxSide / max(image.size.width, image.size.height, 1))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let data = resized.jpegData(compressionQuality: 0.86) else { return nil }
        do { try data.write(to: artworkDir.appendingPathComponent(name)) } catch { return nil }
        cache(resized, name)
        return name
    }

    func deleteImage(named name: String) {
        artCache.removeObject(forKey: name as NSString)
        try? FileManager.default.removeItem(at: artworkDir.appendingPathComponent(name))
    }

    /// First scan of the original cassette whose type matches, e.g. "Front" or "Medium".
    func originalImage(for tape: Tape?, _ types: String...) -> UIImage? {
        guard let imgs = tape?.original?.images else { return nil }
        for t in types {
            if let hit = imgs.first(where: { $0.types.contains(t) }) { return image(named: hit.file) }
        }
        return nil
    }

    /// A picture of the J-card's spine and nothing else: tagged only as a spine and shaped
    /// like one (a real spine is about 1:8). Scans of a whole card that merely include the
    /// spine don't count; the spine is printed from the tape's details instead.
    func spineImage(for tape: Tape?) -> UIImage? {
        guard let images = tape?.original?.images else { return nil }
        for hit in images where !hit.types.isEmpty && hit.types.allSatisfy({ $0 == "Spine" }) {
            guard let img = image(named: hit.file) else { continue }
            let w = img.size.width, h = img.size.height
            if min(w, h) > 0, max(w, h) / min(w, h) >= 4 { return img }
        }
        return nil
    }

    @ObservationIgnored private var paletteCache: [String: TapePalette] = [:]

    /// Colours taken from the tape's artwork, for printed labels and J-card spines.
    func palette(for tape: Tape?) -> TapePalette {
        let key = tape?.artworkFile ?? tape?.shell.rawValue ?? "none"
        if let p = paletteCache[key] { return p }
        let p: TapePalette
        if let art = artwork(for: tape) {
            p = TapePalette(image: art)
        } else {
            let base = tape?.shell.color ?? Color(white: 0.2)
            p = TapePalette(background: base, accent: Color(red: 0.91, green: 0.42, blue: 0.18))
        }
        paletteCache[key] = p
        return p
    }

    // MARK: demo

    private func installDemoTape() {
        let demo: [(String, String)] = [
            ("demo_a1_static_bloom", "Static Bloom"),
            ("demo_a2_window_seat", "Window Seat"),
            ("demo_b1_night_drive", "Night Drive"),
        ]
        var refs: [TrackRef] = []
        for (file, title) in demo {
            guard let src = Bundle.main.url(forResource: file, withExtension: "m4a") else { continue }
            let dest = musicDir.appendingPathComponent(file + ".m4a")
            if !FileManager.default.fileExists(atPath: dest.path) {
                try? FileManager.default.copyItem(at: src, to: dest)
            }
            var duration = 40.0
            if let f = try? AVAudioFile(forReading: dest) {
                duration = Double(f.length) / f.processingFormat.sampleRate
            }
            refs.append(TrackRef(title: title, artist: "Spindle", duration: duration, fileName: dest.lastPathComponent))
        }
        guard refs.count == 3 else { return }
        looseTracks = refs
        let longest = max(refs[0].duration + refs[1].duration, refs[2].duration)
        let tape = Tape(title: "Demo Tape", artist: "Spindle House Band", source: .files,
                        sideA: [refs[0], refs[1]], sideB: [refs[2]],
                        minutesPerSide: ceil((longest + 6) / 6) / 10, // a short "C2.6" so the reels visibly move
                        shell: .clear, label: .stripes, tapeType: .metal, ink: .typewriter)
        tapes = [tape]
        save()
    }
}
