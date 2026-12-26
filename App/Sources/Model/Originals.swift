import SwiftUI
import UIKit

/// The original cassette edition of an album: who released it, its catalogue number, how
/// the songs were split across the two sides, and pictures of its J-card and shell.
/// Written up and painted by the user's own ChatGPT (see Imagine); tapes dressed by an
/// earlier version may carry a real edition with scans, which still shows.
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

/// Helpers for dressing a tape as its original cassette edition.
enum Originals {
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

    /// Don't reshuffle the sides under a tape that is playing; the rest still applies.
    static func keepingSides(_ t: Tape, from old: Tape) -> Tape {
        var t = t
        t.sideA = old.sideA; t.sideB = old.sideB; t.minutesPerSide = old.minutesPerSide
        t.wound = old.wound; t.faceUp = old.faceUp; t.reversed = old.reversed
        return t
    }
}
