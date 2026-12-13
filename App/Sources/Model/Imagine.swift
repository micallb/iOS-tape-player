import SwiftUI
import UIKit

/// "Imagine the original": when no real cassette edition can be found (or you'd rather
/// see one), the user's own ChatGPT writes up the most plausible original cassette release
/// of the album (label, catalogue number, year, side split, shell, period art direction,
/// and what the record became) and paints its J-card, inside spread and printed label.
/// Spindle writes the prompt and reads the results back in.
@MainActor
enum Imagine {
    /// Dress a tape with an imagined release: the details (JSON as described in the
    /// prompts) and pictures already saved in the library.
    static func assemble(_ tape: Tape, details d: [String: Any], images: [OriginalImage], library: TapeLibrary) -> Tape {
        func str(_ k: String) -> String? {
            let v = (d[k] as? String ?? (d[k] as? Int).map(String.init))?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (v?.isEmpty ?? true) ? nil : v
        }
        let sides = d["sides"] as? [String: Any]
        let sideA = sides?["A"] as? [String] ?? tape.sideA.map(\.title)
        let sideB = sides?["B"] as? [String] ?? tape.sideB.map(\.title)
        let cards: [ReleaseCard] = (d["cards"] as? [[String: Any]] ?? []).compactMap { c in
            guard let t = c["title"] as? String, let b = c["body"] as? String else { return nil }
            return ReleaseCard(title: t, body: b)
        }
        var t = tape
        // Remove old imagined files that are being replaced.
        if t.original?.imagined == true {
            let keep = Set(images.map(\.file))
            for img in t.original?.images ?? [] where !keep.contains(img.file) { library.deleteImage(named: img.file) }
        }
        t.original = OriginalRelease(mbid: "imagined-\(UUID().uuidString)",
                                     title: Originals.cleanTitle(tape.original?.title ?? tape.title),
                                     artist: tape.original?.artist ?? tape.artist,
                                     date: str("year"), country: str("country"), label: str("label"), catalog: str("catalog"),
                                     images: images, sideTitles: [sideA, sideB], imagined: true, cards: cards)
        t.originalChecked = true
        Originals.resplit(&t, sides: [sideA, sideB])
        t.label = .original
        if let shell = str("shell").flatMap({ ShellStyle(rawValue: $0.lowercased()) }) { t.shell = shell }
        return t
    }

    // MARK: prompts

    private static func dossierPrompt(_ tape: Tape, title: String, artist: String) -> String {
        let songs = tape.allTracks.enumerated().map { i, s in "\(i + 1). \(s.title) (\(s.duration.mmss))" }.joined(separator: "\n")
        let shells = ShellStyle.allCases.map(\.rawValue).joined(separator: ", ")
        return """
        You are a record-collecting historian and a cassette-packaging designer. Describe the ORIGINAL \
        cassette edition of this album as it was (or, if none was made, would most plausibly have been) \
        released when the album first came out: the right label and its house style, the country, the \
        catalogue-number format that label used, the shell and label printing of the time, and the scene it \
        came from. Let what the album later became (its reputation, its influence, how it's remembered) \
        inform the details a fan would love to find, but keep the object true to its year.

        Album: "\(title)"
        Artist: \(artist)
        Songs in order (title, length):
        \(songs)
        \(tape.original.map { o in "Known facts: " + [o.year, o.label, o.catalog, o.country].compactMap { $0 }.joined(separator: ", ") } ?? "")

        Reply with JSON only, with exactly these keys:
        {
          "year": "4-digit year of the original release",
          "country": "country of the original cassette",
          "label": "record label",
          "catalog": "catalogue number in that label's real format",
          "realEdition": true or false (whether a real cassette edition is known),
          "shell": one of [\(shells)], the shell colour of that cassette,
          "sides": {"A": [song titles], "B": [song titles]}  (use the titles exactly as listed above, \
        every song once, split the way the original LP/cassette sides were),
          "design": "2-3 sentences of art direction for the whole package",
          "typography": "the typefaces and lettering style",
          "palette": "colours, paper and print finish",
          "front": "what the J-card front panel shows and how it's laid out",
          "inside": "what the inside fold-out and back flap show (photos, credits, thanks, notes)",
          "label": "how the shell's paper label is designed",
          "insert": "an extra insert a fan might have found in the case",
          "cards": [ {"title": "short heading", "body": "60-110 words"} ]  (5 cards: the scene and \
        moment it came out of; this cassette edition and how it was made; the sessions and the people on it; \
        what it became and how it's remembered; one thing to look closely for in the artwork)
        }
        """
    }

    // MARK: ChatGPT (no API key: made in the user's own ChatGPT, imported here)

    /// One message to paste into ChatGPT: it asks for the details as JSON, then the
    /// pictures one by one, in the sizes ChatGPT makes and the app knows how to read.
    static func chatGPTPrompt(_ tape: Tape, insert: Bool) -> String {
        let title = Originals.cleanTitle(tape.original?.title ?? tape.title)
        let artist = tape.original?.artist ?? tape.artist
        return """
        \(dossierPrompt(tape, title: title, artist: artist))

        Step 1: reply with that JSON in a single code block, nothing else in that message.

        Step 2: then make these pictures, one per message, of this cassette's printed parts. Each must look \
        like a genuine printed item from its year, scanned flat at high resolution: offset-print texture, slight \
        ink misregistration, real paper fibre, crisp trimmed edges, faint age. Straight-on, no perspective, no \
        mock-up, no hands, no table. Spell every word exactly. If I've attached the album artwork, reproduce it \
        faithfully wherever the cover art appears.
        1. J-CARD FRONT: portrait 1024×1536. The front panel of the J-card, filling the whole frame.
        2. J-CARD UNFOLDED: landscape 1536×1024. The back flap, spine and inside fold-out side by side with fold \
        lines: the full tracklist split into Side A and Side B as in your JSON, credits, label logo, catalogue \
        number, ℗/© lines, noise-reduction and tape-type marks. Fills the whole frame.
        3. SHELL LABEL: square 1024×1024. The paper label stuck on the cassette shell, laid flat and centred, \
        about twice as wide as it is tall, filling the full width, on a flat pure magenta #FF00FF background \
        above and below. Keep a plain dark rounded band across its middle (about the middle 60% of the width and \
        35% of the height) where the cassette's window is punched; artist, title and label logo above it, small \
        print below. No side letter, no shell, no screws, no reels.
        \(insert ? "4. INSERT: portrait 1024×1536. An extra paper insert from the case (lyric sheet, fold-out poster or label catalogue slip of the era), filling the frame." : "")

        Make all \(insert ? 4 : 3) in a row without asking me questions.
        """
    }

    /// The JSON details out of whatever was pasted (with or without ``` fences or chat around it).
    static func parseDetails(_ text: String) -> [String: Any]? {
        guard let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close else { return nil }
        let json = String(text[open...close])
        return (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
    }

    /// Save pictures made elsewhere (ChatGPT) as an imagined release's images.
    static func saveImported(_ tape: Tape, front: UIImage?, inside: UIImage?, label: UIImage?, insert: UIImage?,
                             library: TapeLibrary) -> [OriginalImage] {
        var out: [OriginalImage] = []
        let stamp = Int(Date().timeIntervalSince1970)
        func keep(_ img: UIImage?, _ types: [String], _ comment: String) {
            guard let img else { return }
            if let file = library.saveImage(img, name: "imag_\(tape.id.uuidString.prefix(8))_\(stamp)_\(out.count).jpg") {
                out.append(OriginalImage(file: file, types: types, comment: comment))
            }
        }
        keep(front, ["Front"], "Imagined J-card front")
        keep(inside, ["Liner", "Spine", "Back"], "Imagined J-card, unfolded")
        keep(label.flatMap { cropToLabel(trimMagenta($0) ?? $0) }, ["Label"], "Imagined cassette label")
        keep(insert, ["Booklet"], "Imagined insert")
        return out
    }

    /// Crop away a flat magenta surround (ChatGPT's label sheet).
    private static func trimMagenta(_ img: UIImage) -> UIImage? {
        guard let cg = img.cgImage else { return nil }
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        func magenta(_ x: Int, _ y: Int) -> Bool {
            let i = (y * w + x) * 4
            let r = Int(px[i]), g = Int(px[i + 1]), b = Int(px[i + 2])
            return r > 170 && b > 170 && g < 110 && abs(r - b) < 80
        }
        // A row/column belongs to the label when most of it isn't magenta.
        func rowSolid(_ y: Int) -> Bool { (0..<w).lazy.filter { !magenta($0, y) }.count > w / 3 }
        func colSolid(_ x: Int, _ y0: Int, _ y1: Int) -> Bool {
            (y0...y1).lazy.filter { !magenta(x, $0) }.count > (y1 - y0) / 2
        }
        guard let top = (0..<h).first(where: rowSolid), let bottom = (0..<h).last(where: rowSolid), top < bottom,
              let left = (0..<w).first(where: { colSolid($0, top, bottom) }),
              let right = (0..<w).last(where: { colSolid($0, top, bottom) }), left < right else { return nil }
        // Rows are counted from the top in the bitmap we drew.
        let rect = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1).insetBy(dx: 2, dy: 2)
        return cg.cropping(to: rect).map { UIImage(cgImage: $0) }
    }

    // MARK: images

    /// Crop a 16:9 label image to the label's real proportions (about 2:1), keeping the middle.
    private static func cropToLabel(_ img: UIImage) -> UIImage? {
        guard let cg = img.cgImage else { return nil }
        let lr = CassettePaths.labelRect()
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let targetH = min(h, w * lr.height / lr.width)
        let targetW = min(w, targetH * lr.width / lr.height)
        let rect = CGRect(x: (w - targetW) / 2, y: (h - targetH) / 2, width: targetW, height: targetH).integral
        return cg.cropping(to: rect).map { UIImage(cgImage: $0) }
    }
}
