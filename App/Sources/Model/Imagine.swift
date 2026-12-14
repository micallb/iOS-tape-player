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
        if let r = d["recording"] as? [String: Any] {
            func f(_ k: String) -> String? { (r[k] as? String).flatMap { $0.isEmpty ? nil : $0 } }
            t.original?.recording = RecordingNotes(studio: f("studio"), dates: f("dates"), producer: f("producer"),
                                                   engineer: f("engineer"), gear: f("gear"), story: f("story"))
        }
        var notes: [String: String] = [:]
        for s in d["songs"] as? [[String: Any]] ?? [] {
            if let title = s["title"] as? String, let note = s["note"] as? String, !note.isEmpty { notes[title] = note }
        }
        if !notes.isEmpty { t.original?.songNotes = notes }
        t.original?.credits = str("credits")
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
          "credits": "the credits as printed inside, one per line: musicians and instruments, producer, \
        engineer, studio, mastering, design, photography",
          "recording": {"studio": "where", "dates": "when", "producer": "who", "engineer": "who", \
        "gear": "desk, tape machines, instruments and techniques that shaped the sound", \
        "story": "150-220 words on how the album was written and recorded"},
          "songs": [ {"title": "exact title as listed above", "note": "40-80 words: how this song came \
        together in the studio and what it's about"} ]  (every song),
          "cards": [ {"title": "short heading", "body": "60-110 words"} ]  (6 cards: the scene and \
        moment it came out of; this cassette edition and how it was made; the people on it; the sound and \
        how it was got; what it became and how it's remembered; a story from around its release)
        }

        Everything you write is the printed text of the real package and its liner notes, read by a fan \
        holding the cassette: never mention ChatGPT, AI, Spindle, this request, "imagined" or "would have", \
        never describe the pictures or tell the reader to look at something, and no disclaimers or captions. \
        Real people and events: use only well-documented facts. Where the record is thin, write what was \
        typical of the time rather than inventing specifics. Never invent quotes. Do not reproduce any song \
        lyrics anywhere, in the text or in the pictures.
        """
    }

    // MARK: ChatGPT (no API key: made in the user's own ChatGPT, imported here)

    /// One message to paste into ChatGPT (with the album art): it writes the details,
    /// paints the pictures and hands everything back as one zip for Spindle to open.
    static func chatGPTPrompt(_ tape: Tape, insert: Bool) -> String {
        let title = Originals.cleanTitle(tape.original?.title ?? tape.title)
        let artist = tape.original?.artist ?? tape.artist
        let zip = packageName(tape)
        let pictures = "front.png, inside.png, spine.png, label.png, photo.png, studio.png" + (insert ? " and insert.png" : "")
        return """
        \(dossierPrompt(tape, title: title, artist: artist))

        The picture attached to this message (if any) is the album's artwork.

        Do all of this in one go, without asking me anything:

        STEP 1, the details: write that JSON, and add one more key to it: "spindle_tape": "\(tape.id.uuidString)".

        STEP 2, the pictures: make these images of this cassette's printed parts. Each must look like a genuine \
        printed item from its year, scanned flat at high resolution: offset-print texture, slight ink \
        misregistration, real paper fibre, crisp trimmed edges, faint age. Straight-on, no perspective, no \
        mock-up, no hands, no table. Spell every word exactly. Reproduce the attached artwork faithfully wherever \
        the cover art appears.
        front.png: J-CARD FRONT, portrait 1024×1536. The front panel of the J-card, filling the whole frame.
        inside.png: J-CARD UNFOLDED, landscape 1536×1024. The back flap, spine and inside fold-out side by side \
        with fold lines: the full tracklist split into Side A and Side B as in your JSON, credits, label logo, \
        catalogue number, ℗/© lines, noise-reduction and tape-type marks. Fills the whole frame.
        spine.png: J-CARD SPINE, landscape 1536×1024. Only the spine strip of the J-card, laid flat horizontally \
        and centred: one long thin strip about eight times as long as it is tall, spanning the full width, its \
        text reading left to right as printed on the spine (artist, title, catalogue number, label logo), on a \
        flat pure magenta #FF00FF background above and below.
        label.png: SHELL LABEL, square 1024×1024. The paper label stuck on the cassette shell, laid flat and \
        centred, about twice as wide as it is tall, filling the full width, on a flat pure magenta #FF00FF \
        background above and below. Keep a plain dark rounded band across its middle (about the middle 60% of \
        the width and 35% of the height) where the cassette's window is punched; artist, title and label logo \
        above it, small print below. No side letter, no shell, no screws, no reels.
        photo.png: BAND PHOTO, landscape 1536×1024. A photograph as printed on the original's insert, in the \
        photographic style of its year (film stock, grain, light, fashion, setting): the band together in their \
        era. If you can't depict the real members, photograph their world instead: their instruments and amps \
        set up on a small stage or in a rehearsal room, no people.
        studio.png: IN THE STUDIO, landscape 1536×1024. A candid period snapshot from the sessions as described \
        in your "recording": the control room or live room, the desk, the tape machine, the instruments, \
        cables, coffee cups, handwritten track sheets taped up. No identifiable faces.
        \(insert ? "insert.png: INSERT, portrait 1024×1536. An extra paper insert from the case (fold-out poster, fan-club slip or label catalogue of the era; no lyrics), filling the frame." : "")

        STEP 3, the package: with Python, put details.json (the JSON from step 1) and \(pictures) (the \
        pictures from step 2, full resolution, exactly those file names) into ONE zip file named \(zip), and \
        give me its download link. That zip is all I need. If Python can't reach the pictures, still give me \
        the zip with details.json, then show the pictures so I can save them.
        """
    }

    /// The zip ChatGPT is asked to make for this tape.
    static func packageName(_ tape: Tape) -> String { "spindle-\(tape.id.uuidString.prefix(8).lowercased()).zip" }

    // MARK: waiting for ChatGPT

    /// The tape a prompt was last sent to ChatGPT for, so its zip finds it again even
    /// if Spindle was closed or the screens were reset meanwhile.
    static var pendingTape: UUID? {
        get { UserDefaults.standard.string(forKey: "imaginePendingTape").flatMap(UUID.init(uuidString:)) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: "imaginePendingTape") }
    }
    /// Set when the tape was still being recorded: the new-tape screen reopens its editor.
    static var reopenDraft: UUID? {
        get { UserDefaults.standard.string(forKey: "imagineReopenDraft").flatMap(UUID.init(uuidString:)) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: "imagineReopenDraft") }
    }

    /// Before leaving for ChatGPT: keep the tape safe (a tape still being recorded is
    /// saved to the shelf) and remember who the zip is for.
    static func willSend(_ tape: Tape, library: TapeLibrary) {
        if library.tape(tape.id) == nil {
            library.add(tape)
            reopenDraft = tape.id
        }
        pendingTape = tape.id
    }

    // MARK: reading ChatGPT's files

    /// Every file picked or opened, zips unpacked, by name.
    static func files(from urls: [URL]) -> [String: Data] {
        var out: [String: Data] = [:]
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { continue }
            if url.pathExtension.lowercased() == "zip" || data.starts(with: [0x50, 0x4B, 0x03, 0x04]) {
                for (name, d) in ZipArchive.read(data) ?? [:] { out[name] = d }
            } else {
                out[url.lastPathComponent] = data
            }
        }
        return out
    }

    /// The tape a package belongs to: the one it names, else the one waiting, else `fallback`.
    static func owner(of files: [String: Data], library: TapeLibrary, fallback: Tape?) -> Tape? {
        if let d = details(in: files), let s = d["spindle_tape"] as? String, let id = UUID(uuidString: s),
           let t = library.tape(id) ?? (fallback?.id == id ? fallback : nil) {
            return t
        }
        if let fallback { return fallback }
        return pendingTape.flatMap { library.tape($0) }
    }

    /// Put an imagined original on a tape in the library (keeping the sides as they are
    /// if it's playing, so the music doesn't jump) and tell any open editor.
    static func commit(_ t: Tape, library: TapeLibrary, deck: DeckController) {
        let current = library.tape(t.id) ?? t
        if deck.tape?.id == t.id, deck.transport != .stopped {
            let gentle = Originals.keepingSides(t, from: current)
            library.update(gentle)
            deck.tapeEdited(gentle)
        } else {
            library.update(t)
            if deck.tape?.id == t.id { deck.tapeEdited(t) }
        }
        NotificationCenter.default.post(name: .imaginedOriginalArrived, object: library.tape(t.id) ?? t)
    }

    /// A zip opened with Spindle (from ChatGPT's download, Files or the share sheet).
    static func openPackage(_ url: URL, library: TapeLibrary, deck: DeckController) -> Tape? {
        let found = files(from: [url])
        if url.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: url) }
        guard let tape = owner(of: found, library: library, fallback: nil),
              let t = apply(found, to: tape, library: library) else { return nil }
        commit(t, library: library, deck: deck)
        return t
    }

    static func details(in files: [String: Data]) -> [String: Any]? {
        for (name, data) in files.sorted(by: { $0.key < $1.key }) {
            let n = name.lowercased()
            guard !n.contains("__macosx"), n.hasSuffix(".json") || n.hasSuffix(".txt") else { continue }
            if let d = parseDetails(String(decoding: data, as: UTF8.self)) { return d }
        }
        return nil
    }

    /// Dress `tape` from ChatGPT's files: pictures sorted by name (front, inside, label,
    /// insert), any unnamed ones by shape. Nil when there's nothing usable.
    static func apply(_ files: [String: Data], to tape: Tape, library: TapeLibrary) -> Tape? {
        var front: UIImage?, inside: UIImage?, spine: UIImage?, label: UIImage?, insert: UIImage?, photo: UIImage?, studio: UIImage?
        var loose: [UIImage] = []
        for (name, data) in files.sorted(by: { $0.key < $1.key }) {
            let n = (name as NSString).lastPathComponent.lowercased()
            guard !name.lowercased().contains("__macosx"), !n.hasPrefix("."), let img = UIImage(data: data) else { continue }
            if n.contains("spine") { spine = img }
            else if n.contains("front") || n.contains("cover") { front = img }
            else if n.contains("inside") || n.contains("unfold") || n.contains("liner") || n.contains("spread") { inside = img }
            else if n.contains("label") || n.contains("shell") { label = img }
            else if n.contains("studio") || n.contains("session") { studio = img }
            else if n.contains("photo") || n.contains("band") { photo = img }
            else if n.contains("insert") || n.contains("lyric") || n.contains("poster") || n.contains("booklet") { insert = img }
            else { loose.append(img) }
        }
        for img in loose {
            let aspect = img.size.width / max(img.size.height, 1)
            if aspect < 0.85 { if front == nil { front = img } else if insert == nil { insert = img } }
            else if aspect > 1.2 {
                if inside == nil { inside = img } else if photo == nil { photo = img } else if studio == nil { studio = img }
            }
            else if label == nil { label = img }
        }
        let d = details(in: files)
        guard d != nil || front != nil || inside != nil || label != nil else { return nil }
        let images = saveImported(tape, front: front, inside: inside, label: label, insert: insert,
                                  photo: photo, studio: studio, spine: spine, library: library)
        if pendingTape == tape.id { pendingTape = nil }
        return assemble(tape, details: d ?? [:], images: images, library: library)
    }

    /// The JSON details out of whatever was pasted (with or without ``` fences or chat around it).
    static func parseDetails(_ text: String) -> [String: Any]? {
        guard let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close else { return nil }
        let json = String(text[open...close])
        return (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
    }

    /// Save pictures made elsewhere (ChatGPT) as an imagined release's images.
    static func saveImported(_ tape: Tape, front: UIImage?, inside: UIImage?, label: UIImage?, insert: UIImage?,
                             photo: UIImage? = nil, studio: UIImage? = nil, spine: UIImage? = nil,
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
        keep(inside, ["Liner", "Back"], "Imagined J-card, unfolded")
        // The spine strip, cut from its magenta sheet; kept only if it came out spine-shaped.
        let strip = spine.map { trimMagenta($0) ?? $0 }.flatMap { s -> UIImage? in
            let w = s.size.width, h = s.size.height
            return min(w, h) > 0 && max(w, h) / min(w, h) >= 4 ? s : nil
        }
        keep(strip, ["Spine"], "Imagined J-card spine")
        keep(label.flatMap { cropToLabel(trimMagenta($0) ?? $0) }, ["Label"], "Imagined cassette label")
        keep(insert, ["Booklet"], "Imagined insert")
        keep(photo, ["Photo"], "The band, as on the insert")
        keep(studio, ["Studio"], "At the sessions")
        return out
    }

    /// Cut the label out of the sheet it was drawn on: whatever plain colour fills the
    /// corners (the magenta we ask for, or white, grey, transparent…) plus its shadow.
    private static func trimMagenta(_ img: UIImage) -> UIImage? {
        guard let cg = img.cgImage else { return nil }
        let w = cg.width, h = cg.height
        guard w > 16, h > 16, w * h <= 40_000_000 else { return nil }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        func rgba(_ x: Int, _ y: Int) -> (Int, Int, Int, Int) {
            let i = (y * w + x) * 4
            return (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]), Int(px[i + 3]))
        }
        // The sheet's colour: the four corners, if they agree.
        let k = max(2, min(w, h) / 64)
        var corners: [(Int, Int, Int)] = []
        for (cx, cy) in [(0, 0), (w - k, 0), (0, h - k), (w - k, h - k)] {
            var r = 0, g = 0, b = 0
            for y in cy..<(cy + k) { for x in cx..<(cx + k) { let p = rgba(x, y); r += p.0; g += p.1; b += p.2 } }
            let n = k * k
            corners.append((r / n, g / n, b / n))
        }
        let bg = corners[0]
        let agree = corners.allSatisfy { abs($0.0 - bg.0) + abs($0.1 - bg.1) + abs($0.2 - bg.2) < 90 }
        let magentaSheet = bg.0 - bg.1 > 70 && bg.2 - bg.1 > 70
        func background(_ x: Int, _ y: Int) -> Bool {
            let (r, g, b, a) = rgba(x, y)
            if a < 24 { return true }
            // Magenta and its shadow share the hue, whatever their brightness.
            if r - g > 50 && b - g > 50 && abs(r - b) < 90 { return true }
            guard agree, !magentaSheet else { return false }
            return abs(r - bg.0) + abs(g - bg.1) + abs(b - bg.2) < 60
        }
        // A row/column belongs to the label when most of it isn't the sheet.
        func rowSolid(_ y: Int) -> Bool { (0..<w).lazy.filter { !background($0, y) }.count > w / 3 }
        func colSolid(_ x: Int, _ y0: Int, _ y1: Int) -> Bool {
            (y0...y1).lazy.filter { !background(x, $0) }.count > (y1 - y0) / 2
        }
        guard let top = (0..<h).first(where: rowSolid), let bottom = (0..<h).last(where: rowSolid), top < bottom,
              let left = (0..<w).first(where: { colSolid($0, top, bottom) }),
              let right = (0..<w).last(where: { colSolid($0, top, bottom) }), left < right else { return nil }
        // Nothing to cut away: the picture is the label already.
        if top < 3, left < 3, bottom > h - 4, right > w - 4 { return nil }
        // Rows are counted from the top in the bitmap we drew.
        let rect = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1).insetBy(dx: 2, dy: 2)
        return cg.cropping(to: rect).map { UIImage(cgImage: $0) }
    }

    // MARK: images

    /// Fit the label to the shell's label area (about 2:1). It is drawn stretched to that
    /// area, so only a shape far from it loses its edges, and then only the excess beyond
    /// a slight stretch — never the title along the top.
    private static func cropToLabel(_ img: UIImage) -> UIImage? {
        guard let cg = img.cgImage else { return nil }
        let lr = CassettePaths.labelRect()
        let target = lr.width / lr.height
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        guard w > 0, h > 0 else { return nil }
        let aspect = w / h
        let slack: CGFloat = 1.15
        var rect = CGRect(x: 0, y: 0, width: w, height: h)
        if aspect > target * slack {
            let cw = h * target * slack
            rect = CGRect(x: (w - cw) / 2, y: 0, width: cw, height: h)
        } else if aspect < target / slack {
            // Too tall: keep the top (where the title is printed) and lose the bottom.
            let ch = w / (target / slack)
            rect = CGRect(x: 0, y: 0, width: w, height: ch)
        } else {
            return img
        }
        return cg.cropping(to: rect.integral).map { UIImage(cgImage: $0) }
    }
}

extension Notification.Name {
    /// An imagined original arrived from outside (a zip opened with Spindle); object is the dressed Tape.
    static let imaginedOriginalArrived = Notification.Name("imaginedOriginalArrived")
}
