import SwiftUI
import UIKit

/// The real cassette edition of an album: who released it, its catalogue number, how
/// the songs were split across the two sides, and scans of its J-card and shell.
struct OriginalRelease: Codable, Hashable {
    var mbid: String
    var title: String
    var artist: String
    var date: String?
    var country: String?
    var label: String?
    var catalog: String?
    var images: [OriginalImage]
    /// Song titles per side as printed on the original ("A1", "A2", … "B1").
    var sideTitles: [[String]]?
    /// Imagined (made in ChatGPT from a Spindle prompt), not a real edition.
    var imagined: Bool?
    /// Short notes to read alongside the J-card: the scene, this pressing, its legacy…
    var cards: [ReleaseCard]?
    /// How it was made (imagined releases): studio, dates, people, gear and the story.
    var recording: RecordingNotes?
    /// A short note per song, keyed by title.
    var songNotes: [String: String]?
    /// The credits as printed inside.
    var credits: String?

    /// The note for a song, matching titles loosely.
    func note(for title: String) -> String? {
        guard let notes = songNotes else { return nil }
        if let n = notes[title] { return n }
        func norm(_ s: String) -> String {
            s.lowercased().folding(options: [.diacriticInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }
        }
        let key = norm(title)
        return notes.first { norm($0.key) == key }?.value
    }

    var year: String? { date.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil } }
    var summary: String {
        [year, label, catalog, country].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
    var pageURL: URL? { imagined == true ? nil : URL(string: "https://musicbrainz.org/release/\(mbid)") }
}

struct RecordingNotes: Codable, Hashable {
    var studio: String?
    var dates: String?
    var producer: String?
    var engineer: String?
    var gear: String?
    var story: String?
}

struct ReleaseCard: Codable, Hashable {
    var title: String
    var body: String
}

struct OriginalImage: Codable, Hashable {
    var file: String
    var types: [String]
    var comment: String?
}

/// Colours lifted from album art.
struct TapePalette {
    var background: Color
    var accent: Color
    var isDark: Bool
    var ink: Color { isDark ? Color(white: 0.96) : Color(white: 0.08) }

    init(background: Color, accent: Color) {
        self.background = background
        self.accent = accent
        isDark = background.luminance < 0.5
    }

    init(image: UIImage) {
        let n = 12
        var px = [UInt8](repeating: 0, count: n * n * 4)
        var avg = (r: 0.0, g: 0.0, b: 0.0)
        var best = (r: 0.9, g: 0.42, b: 0.18, score: -1.0)
        if let cg = image.cgImage,
           let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
            for i in 0..<(n * n) {
                let r = Double(px[i * 4]) / 255, g = Double(px[i * 4 + 1]) / 255, b = Double(px[i * 4 + 2]) / 255
                avg.r += r; avg.g += g; avg.b += b
                let mx = max(r, g, b), mn = min(r, g, b)
                let sat = mx > 0 ? (mx - mn) / mx : 0
                let score = sat * (0.4 + mx)
                if score > best.score { best = (r, g, b, score) }
            }
            let k = Double(n * n)
            avg = (avg.r / k, avg.g / k, avg.b / k)
        } else {
            avg = (0.2, 0.2, 0.2)
        }
        self.init(background: Color(red: avg.r, green: avg.g, blue: avg.b),
                  accent: Color(red: best.r, green: best.g, blue: best.b))
    }
}

struct OriginalCandidate: Identifiable, Hashable {
    let id: String
    let title: String
    let artist: String
    let date: String?
    let country: String?
    let label: String?
    let catalog: String?
    let score: Int
    let trackCount: Int

    var year: String? { date.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil } }
    var summary: String {
        [year, label, catalog, country, "\(trackCount) songs"].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Looks albums up on MusicBrainz (and scans on the Cover Art Archive) to find the
/// cassette edition. Free, open data; MusicBrainz asks for one request a second and
/// an honest User-Agent, both of which are kept here.
@MainActor
enum Originals {
    /// MusicBrainz wants the app, its version and a way to reach whoever makes it.
    static let userAgent = "Spindle/\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0") ( https://chariot.ventures )"
    private static var lastRequest = Date.distantPast
    private static var running = false

    // MARK: networking

    private static func fetch(_ url: URL, throttled: Bool = true) async throws -> Data {
        var attempt = 0
        while true {
            if throttled {
                // Book the next free slot before sleeping, so two lookups started together
                // (the background backfill and the picker) don't both fire at once and get a 503.
                let slot = max(Date(), lastRequest.addingTimeInterval(1.1))
                lastRequest = slot
                let wait = slot.timeIntervalSinceNow
                if wait > 0 { try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
            }
            var req = URLRequest(url: url)
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.timeoutInterval = 25
            let (data, resp) = try await URLSession.shared.data(for: req)
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(status) { return data }
            // MusicBrainz answers 503 when it is busy or we were too quick: wait and try again.
            if (status == 503 || status == 429) && attempt < 3 {
                attempt += 1
                let after = Double((resp as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 0
                try await Task.sleep(nanoseconds: UInt64(max(after, 1.5 * Double(attempt)) * 1_000_000_000))
                continue
            }
            throw URLError(.badServerResponse)
        }
    }

    private static func json(_ url: URL, throttled: Bool = true) async throws -> [String: Any] {
        let data = try await fetch(url, throttled: throttled)
        return (try JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    private static func encode(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    // MARK: matching helpers

    /// "Computer World (Remastered)" → "Computer World".
    static func cleanTitle(_ s: String) -> String {
        var t = s
        let patterns = [
            #"\s*[\(\[][^\)\]]*(remaster|deluxe|edition|version|anniversary|expanded|bonus|mono|stereo|mix|reissue|live)[^\)\]]*[\)\]]"#,
            #"\s+[-–]\s+[^-–]*(remaster|edition|version|mix|reissue)[^-–]*$"#,
        ]
        for p in patterns {
            t = t.replacingOccurrences(of: p, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return t.trimmingCharacters(in: .whitespaces)
    }

    static func norm(_ s: String) -> String {
        cleanTitle(s).lowercased()
            .folding(options: [.diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "&", with: "and")
            .filter { $0.isLetter || $0.isNumber }
    }

    private static func lucene(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    // MARK: search

    /// Cassette releases of an album, best guess first (earliest well-matched edition).
    static func search(title: String, artist: String) async throws -> [OriginalCandidate] {
        let t = cleanTitle(title)
        guard !t.isEmpty else { return [] }
        // Exact title and artist first.
        var q = "release:\"\(lucene(t))\" AND format:Cassette"
        if !artist.isEmpty { q += " AND artist:\"\(lucene(artist))\"" }
        var found = try await query(q, fallbackTitle: t, artist: artist)
        if found.isEmpty {
            // Then looser: the title's words in any order, any artist credit, keeping only
            // releases whose credit matches (catches "Can" vs "The Can", "&" vs "and", etc.).
            let words = t.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map { lucene(String($0).lowercased()) }
            if !words.isEmpty {
                let loose = "release:(\(words.joined(separator: " AND "))) AND format:Cassette"
                let a = norm(artist)
                found = try await query(loose, fallbackTitle: t, artist: artist).filter { c in
                    a.isEmpty || norm(c.artist).contains(a) || a.contains(norm(c.artist))
                }
            }
        }
        return found.sorted { a, b in
            if (a.score >= 90) != (b.score >= 90) { return a.score >= 90 }
            return (a.date ?? "9999") < (b.date ?? "9999")
        }
    }

    private static func query(_ q: String, fallbackTitle t: String, artist: String) async throws -> [OriginalCandidate] {
        guard let url = URL(string: "https://musicbrainz.org/ws/2/release/?query=\(encode(q))&fmt=json&limit=50") else { return [] }
        let root = try await json(url)
        let releases = root["releases"] as? [[String: Any]] ?? []
        let found: [OriginalCandidate] = releases.compactMap { r in
            guard let id = r["id"] as? String else { return nil }
            let media = r["media"] as? [[String: Any]] ?? []
            let formats = media.compactMap { $0["format"] as? String }
            guard formats.contains(where: { $0.lowercased().contains("cassette") }) else { return nil }
            let credit = (r["artist-credit"] as? [[String: Any]] ?? [])
                .map { ($0["name"] as? String ?? "") + ($0["joinphrase"] as? String ?? "") }.joined()
            let info = (r["label-info"] as? [[String: Any]])?.first
            let label = (info?["label"] as? [String: Any])?["name"] as? String
            let score = (r["score"] as? Int) ?? Int(r["score"] as? String ?? "") ?? 0
            let count = (r["track-count"] as? Int) ?? media.reduce(0) { $0 + (($1["track-count"] as? Int) ?? 0) }
            return OriginalCandidate(id: id, title: r["title"] as? String ?? t, artist: credit.isEmpty ? artist : credit,
                                     date: r["date"] as? String, country: r["country"] as? String,
                                     label: label, catalog: info?["catalog-number"] as? String,
                                     score: score, trackCount: count)
        }
        return found.filter { $0.score >= 60 }
    }

    // MARK: details

    private struct Details {
        var sideTitles: [[String]]?
        var artCount: Int
    }

    private static func details(_ id: String) async throws -> Details {
        guard let url = URL(string: "https://musicbrainz.org/ws/2/release/\(id)?inc=recordings&fmt=json") else {
            return Details(sideTitles: nil, artCount: 0)
        }
        let r = try await json(url)
        let caa = r["cover-art-archive"] as? [String: Any]
        let count = (caa?["count"] as? Int) ?? 0
        var a: [String] = [], b: [String] = []
        var sided = false
        for medium in r["media"] as? [[String: Any]] ?? [] {
            for track in medium["tracks"] as? [[String: Any]] ?? [] {
                let number = (track["number"] as? String ?? "").uppercased()
                let title = track["title"] as? String ?? ""
                if number.hasPrefix("A") || number.hasPrefix("1-") { a.append(title); sided = true }
                else if number.hasPrefix("B") || number.hasPrefix("2-") { b.append(title); sided = true }
                else { a.append(title) }
            }
        }
        return Details(sideTitles: sided && !b.isEmpty ? [a, b] : nil, artCount: count)
    }

    private static func coverArt(_ id: String) async throws -> [(url: URL, types: [String], comment: String?)] {
        guard let url = URL(string: "https://coverartarchive.org/release/\(id)") else { return [] }
        let root = try await json(url, throttled: false)
        let images = root["images"] as? [[String: Any]] ?? []
        return images.compactMap { img in
            let thumbs = img["thumbnails"] as? [String: Any] ?? [:]
            let link = (thumbs["1200"] as? String) ?? (thumbs["large"] as? String) ?? (img["image"] as? String)
            guard let link, let u = URL(string: link.replacingOccurrences(of: "http://", with: "https://")) else { return nil }
            return (u, img["types"] as? [String] ?? [], img["comment"] as? String)
        }
    }

    // MARK: apply

    /// Fetch everything about a cassette edition and dress the tape as that cassette.
    static func apply(_ candidate: OriginalCandidate, to tape: Tape, library: TapeLibrary) async throws -> Tape {
        let info = try await details(candidate.id)
        var stored: [OriginalImage] = []
        if info.artCount > 0 {
            let art = (try? await coverArt(candidate.id)) ?? []
            let order = ["Front", "Back", "Spine", "Tray", "Liner", "Booklet", "Medium"]
            let sorted = art.sorted { x, y in
                let ix = x.types.compactMap { order.firstIndex(of: $0) }.min() ?? order.count
                let iy = y.types.compactMap { order.firstIndex(of: $0) }.min() ?? order.count
                return ix < iy
            }
            for (i, item) in sorted.prefix(10).enumerated() {
                guard let data = try? await fetch(item.url, throttled: false), let img = UIImage(data: data) else { continue }
                let name = "orig_\(candidate.id)_\(i).jpg"
                if let file = library.saveImage(img, name: name) {
                    stored.append(OriginalImage(file: file, types: item.types, comment: item.comment))
                }
            }
        }
        var t = tape
        t.original = OriginalRelease(mbid: candidate.id, title: candidate.title, artist: candidate.artist,
                                     date: candidate.date, country: candidate.country, label: candidate.label,
                                     catalog: candidate.catalog, images: stored, sideTitles: info.sideTitles)
        t.originalChecked = true
        if let sides = info.sideTitles { resplit(&t, sides: sides) }
        t.label = .original
        if let photo = library.originalImage(for: t, "Medium"), photoFits(photo) {
            t.label = .photo
            if let shell = estimateShell(photo) { t.shell = shell }
        }
        return t
    }

    /// Put the songs on the sides the original cassette had them on, in its order.
    static func resplit(_ t: inout Tape, sides: [[String]]) {
        var pool = t.allTracks
        var newSides: [[TrackRef]] = [[], []]
        var matched = 0
        for (s, titles) in sides.prefix(2).enumerated() {
            for title in titles {
                let key = norm(title)
                if let i = pool.firstIndex(where: { norm($0.title) == key })
                    ?? pool.firstIndex(where: { let n = norm($0.title); return !key.isEmpty && (n.hasPrefix(key) || key.hasPrefix(n)) }) {
                    newSides[s].append(pool.remove(at: i))
                    matched += 1
                }
            }
        }
        // Too different (another tracklist entirely): leave the user's split alone.
        guard matched >= max(2, t.allTracks.count * 6 / 10), !newSides[0].isEmpty else { return }
        newSides[1].append(contentsOf: pool) // bonus tracks of later editions go at the end of side B
        t.sideA = newSides[0]
        t.sideB = newSides[1]
        let longest = max(t.musicLength(.a), t.musicLength(.b))
        t.minutesPerSide = Tape.standardMinutes(fitting: longest)
        t.wound = 0
        t.faceUp = .a
        t.reversed = false
    }

    /// A photo usable as the shell texture is a tight, straight-on crop of one cassette.
    static func photoFits(_ img: UIImage) -> Bool {
        let r = img.size.width / max(1, img.size.height)
        let target = CassetteGeometry.width / CassetteGeometry.height
        return abs(r - target) / target < 0.045
    }

    /// Guess the shell colour from the plastic below the label of a cassette photo.
    static func estimateShell(_ img: UIImage) -> ShellStyle? {
        guard let cg = img.cgImage else { return nil }
        let w = 64, h = 40
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var sum = (0.0, 0.0, 0.0), n = 0.0
        // CGContext rows start at the bottom: rows 1...3 are the bottom edge of the shell.
        for y in 1...3 {
            for x in Array(12...21) + Array(42...51) {
                let i = ((h - 1 - y) * w + x) * 4
                sum.0 += Double(px[i]); sum.1 += Double(px[i + 1]); sum.2 += Double(px[i + 2]); n += 1
            }
        }
        let c = (sum.0 / n / 255, sum.1 / n / 255, sum.2 / n / 255)
        func dist(_ s: ShellStyle) -> Double {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(s.color).getRed(&r, green: &g, blue: &b, alpha: &a)
            return pow(Double(r) - c.0, 2) + pow(Double(g) - c.1, 2) + pow(Double(b) - c.2, 2)
        }
        return ShellStyle.allCases.min { dist($0) < dist($1) }
    }

    // MARK: automatic

    /// Look up the original cassette for a newly recorded album tape.
    static func autoMatch(_ id: UUID, library: TapeLibrary, deck: DeckController) async -> Bool {
        guard var tape = library.tape(id), tape.original == nil else { return false }
        tape.originalChecked = true
        library.update(tape)
        guard !tape.artist.isEmpty, tape.artist != "Spindle",
              let best = try? await search(title: tape.title, artist: tape.artist).first,
              let current = library.tape(id),
              let dressed = try? await apply(best, to: current, library: library) else { return false }
        if deck.tape?.id == id, deck.transport != .stopped {
            let gentle = keepingSides(dressed, from: current)
            library.update(gentle)
            deck.tapeEdited(gentle)
        } else {
            library.update(dressed)
            if deck.tape?.id == id { deck.tapeEdited(dressed) }
        }
        return true
    }

    /// Don't reshuffle the sides under a tape that is playing; the rest still applies.
    static func keepingSides(_ t: Tape, from old: Tape) -> Tape {
        var t = t
        t.sideA = old.sideA; t.sideB = old.sideB; t.minutesPerSide = old.minutesPerSide
        t.wound = old.wound; t.faceUp = old.faceUp; t.reversed = old.reversed
        return t
    }

    /// One pass over tapes recorded before this feature existed.
    static func backfill(library: TapeLibrary, deck: DeckController, onFound: @escaping (Tape) -> Void) {
        guard !Originals.running else { return }
        Originals.running = true
        Task { @MainActor in
            defer { Originals.running = false }
            for tape in library.tapes where tape.originalChecked == nil && tape.original == nil {
                if await Originals.autoMatch(tape.id, library: library, deck: deck), let t = library.tape(tape.id) { onFound(t) }
            }
        }
    }
}
