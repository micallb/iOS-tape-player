import SwiftUI
import UIKit

/// "Imagine the original": the user's own ChatGPT looks up the album's original cassette
/// release (or, where none is documented, the most plausible one) and writes it up (label,
/// catalogue number, year, side split, shell, period art direction, and what the record
/// became), then paints its J-card, inside spread and printed label.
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
        // Only a free shell: a Studio one is chosen by the listener, never by an import.
        if let shell = str("shell").flatMap({ ShellStyle(rawValue: $0.lowercased()) }), !shell.isStudio { t.shell = shell }
        applyLook(d["look"] as? [String: Any], to: &t, studio: Studio.shared.allows(.tapeDetails))
        return t
    }

    // MARK: the cassette's own settings, from ChatGPT

    /// The cassette's own design settings that ChatGPT chose ("look" in its details), each
    /// checked against what Spindle allows: a value it doesn't know is left as it was, a
    /// Studio setting is taken only while Studio is unlocked, a Studio shell never (the
    /// listener chooses those), and words are trimmed to what fits where they're printed.
    static func applyLook(_ look: [String: Any]?, to t: inout Tape, studio: Bool) {
        guard let look else { return }
        func word(_ k: String) -> String? {
            (look[k] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        func pick<E: RawRepresentable & CaseIterable>(_ k: String, _ type: E.Type) -> E? where E.RawValue == String {
            guard let w = word(k), !w.isEmpty else { return nil }
            // Raw values are camelCase or snake_case; ChatGPT may answer in either, or with spaces.
            let squashed = w.filter { $0.isLetter || $0.isNumber }
            return E.allCases.first { e in
                let r = e.rawValue.lowercased()
                return r == w || r.filter { $0.isLetter || $0.isNumber } == squashed
            }
        }
        func hex(_ k: String) -> String? {
            guard let raw = look[k] as? String, Color(hexString: raw) != nil else { return nil }
            var h = raw.trimmingCharacters(in: .whitespaces).uppercased()
            if !h.hasPrefix("#") { h = "#" + h }
            return h
        }
        func text(_ k: String, max: Int) -> String? {
            guard let raw = look[k] as? String else { return nil }
            let line = raw.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { return nil }
            return line.count <= max ? line : String(line.prefix(max)).trimmingCharacters(in: .whitespaces)
        }

        if let shell = pick("shell", ShellStyle.self), !shell.isStudio { t.shell = shell }
        if let type = pick("tapeType", TapeType.self) { t.tapeType = type }
        guard studio else { return }
        if let hubs = pick("hubs", HubColor.self) { t.hubs = hubs == .white ? nil : hubs }
        var l = t.studioLook
        if let v = pick("finish", ShellFinish.self), ShellFinish.options(for: t.shell).contains(v) { l.finish = v }
        if let v = pick("screws", ScrewFinish.self) { l.screws = v }
        if let v = pick("ribbon", RibbonColor.self) { l.ribbon = v }
        if let v = pick("casePlastic", CasePlastic.self) { l.casePlastic = v }
        if let v = pick("tray", CaseTray.self) { l.tray = v }
        if let v = pick("sounds", SoundCharacter.self) { l.sounds = v }
        if let v = hex("windowFrame") { l.windowFrame = v }
        if let v = hex("caseTint") { l.caseTint = v }
        if let v = hex("trayColor") { l.trayColor = v }
        if let v = text("typeName", max: 18) { l.typeName = v }
        if let v = text("sideTitleA", max: 32) { l.sideTitleA = v }
        if let v = text("sideTitleB", max: 32) { l.sideTitleB = v }
        if let v = text("sideNoteA", max: 80) { l.sideNoteA = v }
        if let v = text("sideNoteB", max: 80) { l.sideNoteB = v }
        // A tint only means something on a tinted case, a tray colour on a coloured tray.
        if l.caseTint != nil, l.casePlastic == nil { l.casePlastic = .tinted }
        if l.trayColor != nil, l.tray == nil { l.tray = .colour }
        t.studioLook = l
    }

    // MARK: prompts

    /// What's already known about the original release, for the prompt: a real edition
    /// the tape was dressed with by an earlier version, if it has one. Nothing is looked
    /// up; ChatGPT does the research itself.
    static func knownFacts(for tape: Tape) -> String? {
        guard let o = tape.original, o.imagined != true else { return nil }
        let f = [o.year, o.label, o.catalog, o.country].compactMap { $0 }.filter { !$0.isEmpty }
        return f.isEmpty ? nil : f.joined(separator: ", ")
    }

    private static func dossierPrompt(_ tape: Tape, title: String, artist: String, facts: String?) -> String {
        let songs = tape.allTracks.enumerated().map { i, s in "\(i + 1). \(s.title) (\(s.duration.mmss))" }.joined(separator: "\n")
        let shells = ShellStyle.free.map(\.rawValue).joined(separator: ", ")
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
        \(facts.map { "Known facts about the original cassette: \($0)" } ?? "")

        First, research the album's real original cassette edition. If you can search the web, look it \
        up in public discography databases and collectors' listings: the earliest cassette release in \
        the album's home country, its label, catalogue number, year, country, shell colour and how the \
        songs were split across side A and side B. Use what you find wherever it's documented, and set \
        "realEdition" to true only if you found that edition listed. If you can't search or nothing is \
        listed, use what you reliably know, and where you don't know, what was most typical of that \
        label, country and year.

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
          "design": "1-2 plain sentences: the original J-card design you'll make, in the spirit of how \
        cassettes of that label, year and genre were laid out (where the cover art sits, the title strip, \
        the catalogue number)",
          "typography": "the one or two ordinary typefaces that label's printer used (e.g. Helvetica, Futura, \
        Univers, Times, a typewriter face), no display lettering unless it's on the album cover itself",
          "palette": "the one or two flat ink colours of the cassette's own printing, and the card stock",
          "front": "the album cover reduced to fit the J-card, and what the label's template added",
          "inside": "what's typeset on the reverse of the card: tracklist, credits, small print",
          "shellLabel": "the shell label as that label printed them: inks, paper colour, what text sits where",
          "insert": "a plain paper insert from the case: a label catalogue, fan-club slip or mail-order form",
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

        Everything you write is the printed text of the package and its liner notes, read by a fan \
        holding the cassette: never mention ChatGPT, AI, Spindle, this request, "imagined" or "would have", \
        never describe the pictures or tell the reader to look at something, and no disclaimers or captions. \
        Real people and events: use only well-documented facts. Where the record is thin, write what was \
        typical of the time rather than inventing specifics. Never invent quotes. Do not reproduce any song \
        lyrics anywhere, in the text or in the pictures.
        """
    }

    /// Whether the tape's cover goes to ChatGPT with the prompt. Apple lets Apple Music's
    /// artwork be used only for playback and playlists, so a tape with Apple Music or library
    /// songs, or a podcast's picture, goes without it, and the prompt has ChatGPT look the cover up instead (MB).
    static func sendsArtwork(_ tape: Tape) -> Bool {
        tape.source == .files && tape.podcast == nil && !tape.allTracks.contains(where: \.isLibraryItem)
    }

    /// What the prompt says about the album's artwork: attached, or to be looked up.
    private static func artworkNote(_ tape: Tape, title: String, artist: String) -> String {
        guard !sendsArtwork(tape) else {
            return "The picture attached to this message (if any) is the album's artwork."
        }
        return """
        THE ALBUM'S ARTWORK is not attached, so find it yourself before designing. If this tape is one \
        album, search the web for the official front cover of "\(title)" by \(artist): the original \
        release's cover, checked against the artist, title and year, in the best quality you can find. That \
        picture is what "the album's artwork" means below. If this is a mix rather than one album, or you can't find the \
        right cover or can't use it, don't stop, ask or guess at it: make the cover without it.
        """
    }

    // MARK: ChatGPT (no API key: made in the user's own ChatGPT, imported here)

    /// One message to paste into ChatGPT (with the cover, where `sendsArtwork`): it writes the details,
    /// paints the pictures, chooses the cassette's own settings and hands everything back
    /// as one zip for Spindle to open. `style` picks a design made for this tape's music
    /// (the default) or the album's original release, as before.
    static func chatGPTPrompt(_ tape: Tape, insert: Bool, facts: String? = nil,
                              style: ImagineStyle = .current, studio: Bool? = nil) -> String {
        let studio = studio ?? Studio.shared.allows(.tapeDetails)
        switch style {
        case .designed: return designedPrompt(tape, insert: insert, facts: facts, studio: studio)
        case .original: return originalPrompt(tape, insert: insert, facts: facts)
        }
    }

    /// The cassette's own settings ChatGPT may choose, as the JSON it should write: only
    /// what this listener can use (the Studio ones while Studio is unlocked), each with the
    /// values Spindle knows. `applyLook` checks every value again on the way in.
    static func lookSchema(studio: Bool) -> String {
        func list<E: RawRepresentable & CaseIterable>(_ t: E.Type, _ keep: (E) -> Bool = { _ in true }) -> String
            where E.RawValue == String {
            E.allCases.filter(keep).map(\.rawValue).joined(separator: ", ")
        }
        let freeShells = list(ShellStyle.self) { !$0.isStudio }
        var lines = [
            "\"shell\": one of [\(freeShells)], the plastic the cassette is moulded in",
            "\"tapeType\": one of [\(list(TapeType.self))], the tape formulation (its colour shows in the window)",
        ]
        if studio {
            lines += [
                "\"hubs\": one of [\(list(HubColor.self))]",
                "\"finish\": one of [\(list(ShellFinish.self))], the shell's surface",
                "\"screws\": one of [\(list(ScrewFinish.self))]",
                "\"ribbon\": one of [\(list(RibbonColor.self))], the tape seen through the window",
                "\"windowFrame\": \"#RRGGBB\", the frame round the window",
                "\"casePlastic\": one of [\(list(CasePlastic.self))], the case's lid",
                "\"caseTint\": \"#RRGGBB\", only for a tinted case",
                "\"tray\": one of [\(list(CaseTray.self))], the tray inside the case",
                "\"trayColor\": \"#RRGGBB\", only for a coloured tray",
                "\"sounds\": one of [\(list(SoundCharacter.self))], how the machine sounds playing it",
                "\"typeName\": \"the formulation's printed name, up to 18 characters, in place of TYPE IV\"",
                "\"sideTitleA\": \"a name for side A, up to 32 characters\"",
                "\"sideTitleB\": \"a name for side B, up to 32 characters\"",
                "\"sideNoteA\": \"one line about side A for the J-card, up to 80 characters\"",
                "\"sideNoteB\": \"one line about side B, up to 80 characters\"",
            ]
        }
        return "{\n    " + lines.joined(separator: ",\n    ") + "\n  }"
    }

    /// A design made for this tape: Spindle's own base (proportions, margins, type, paper),
    /// with every flourish (palette, typefaces, layout, decoration) taken from the music,
    /// chosen from three directions, and the cassette's own settings to match.
    private static func designedPrompt(_ tape: Tape, insert: Bool, facts: String?, studio: Bool) -> String {
        let title = Originals.cleanTitle(tape.original?.title ?? tape.title)
        let artist = tape.original?.artist ?? tape.artist
        let zip = packageName(tape)
        let pictures = "front.png, inside.png, spine.png, label.png" + (insert ? " and insert.png" : "")
        let songs = tape.allTracks.enumerated().map { i, s in
            let by = s.artist.isEmpty || s.artist == artist ? "" : " · \(s.artist)"
            return "\(i + 1). \(s.title)\(by) (\(s.duration.mmss))"
        }.joined(separator: "\n")
        return """
        You are a cassette designer and a music writer. Design the packaging for this cassette so it could \
        only belong to the music on it: Spindle's house style as the base, every flourish taken from the songs.

        Tape: "\(title)"
        By: \(artist)
        Songs in order (title, artist where it differs, length):
        \(songs)
        \(facts.map { "Known facts about the album's original cassette: \($0)" } ?? "")

        READ THE MUSIC FIRST. Work out the genres, the era or eras, the scene, the mood and tempo, the \
        instruments and production, and what the song titles have in common: the images, places, colours, \
        words and feelings they suggest. If this is one album, look up its history and its original release \
        for context. If it's a mix, find what ties these songs together. This is what the design is made from.

        THREE DIRECTIONS, ONE CHOSEN. Before designing, sketch three distinct directions in a line each, each \
        from a different angle (for example the printing of the music's era and scene, the imagery in the song \
        titles, the sound and mood). Keep the one most specific to this track list: the one that would look \
        wrong on any other tape. Don't fall back on a generic template such as "the album art with a plain title \
        strip" unless the chosen direction truly calls for it. Tapes of different music must look different.

        SPINDLE'S BASE, kept on every tape:
        - Printed matter on real card stock: matte paper with a fine grain, inks sitting on the paper, scanned \
        flat and square-on in even light, sharp and true in colour.
        - Generous margins: about 6% of each panel's width clear at every edge, nothing important inside it.
        - A clear hierarchy: one strong title, the artist in small spaced capitals, the details (sides, times, \
        catalogue number) small and quiet, numbers in tidy tabular figures.
        - One grid for the set: front, inside, spine and shell label share columns, baselines and colours, so the \
        four read as one designed object.
        - At most three typefaces across the whole set.
        - Crafted and calm: it looks made by a careful designer and printed well.

        FLOURISHES, chosen from the music (be expressive where the music is):
        - Palette: the colours the music suggests (its era's inks, its mood, colours named or implied in the \
        titles). Duotones, split-fountain ink gradients, metallic or fluorescent inks are welcome where the genre \
        and scene used them.
        - Type: display faces that belong to the genre and era, or hand lettering where it suits (folk, punk, \
        lo-fi, hip-hop, DIY), always spelled exactly.
        - Layout: asymmetric, full-bleed, stacked, rotated or oversized type, big numerals: whatever the music \
        suggests, inside the base's margins and grid.
        - Decoration: patterns and motifs drawn from the titles or the sound (waves, stars, grids, plants, \
        geometric forms, maps), print textures the scene used (halftone, risograph grain, photocopy), and \
        original illustration or abstract imagery of your own.
        - Artwork: the album's artwork may be the cover as it is, cropped, duotoned, repeated or framed, or \
        left out for a design of your own. Don't repaint or distort it.

        STILL NEVER: logos or trademarks of any kind (no real record-label, band, manufacturer or noise-reduction \
        marks such as Dolby, and no imitation of them; set any imprint's name as plain type), fake barcodes, \
        misspelled or gibberish text, text beyond what's listed below, song lyrics, likenesses of real people, \
        watermarks, glossy 3D-rendered or cinematic AI looks. Fewer, larger words beat a garbled paragraph.

        Reply with JSON only, with exactly these keys:
        {
          "year": "4-digit year that fits the music (the album's own year if it's one album)",
          "country": "the album's country if it's one album, else empty",
          "label": "the album's real label if it's one album, else a short imprint name of your own",
          "catalog": "a catalogue number in that imprint's style",
          "realEdition": false,
          "directions": ["the three one-line directions you considered"],
          "sides": {"A": [song titles], "B": [song titles]}  (the titles exactly as listed above, every song \
        once; keep the order, splitting where it suits the running times and the flow),
          "design": "1-2 plain sentences: the direction you chose and why it fits this music",
          "typography": "the typefaces you used and where",
          "palette": "the inks and the card stock",
          "front": "what the front shows",
          "inside": "what's set on the reverse of the card",
          "shellLabel": "the shell label: paper colour, inks, what sits where",
          "insert": "a paper insert from the case that suits the music (a lyric-free zine page, a poster fold, \
        a mail-order slip, a note from the person who made the tape)",
          "credits": "the credits, one per line, where they're documented",
          "recording": {"studio": "where", "dates": "when", "producer": "who", "engineer": "who", \
        "gear": "what shaped the sound", "story": "150-220 words on how this music was made"},
          "songs": [ {"title": "exact title as listed above", "note": "40-80 words: how this song came about \
        and what it's about"} ]  (every song),
          "cards": [ {"title": "short heading", "body": "60-110 words"} ]  (6 cards: the scene and moment the \
        music came out of; what ties these songs together; the people on it; the sound and how it was got; \
        what it became and how it's remembered; a story from around it),
          "look": \(lookSchema(studio: studio))  (the cassette itself, chosen to match the design: the shell, \
        tape and case should feel like part of the same object as the card)
        }

        Everything you write is the printed text of the package and its liner notes: never mention ChatGPT, AI, \
        Spindle, this request or "imagined", never describe the pictures, no disclaimers or captions. Real people \
        and events: only well-documented facts, never invented quotes. No song lyrics anywhere.

        \(artworkNote(tape, title: title, artist: artist))

        Do all of this in one go, without asking me anything:

        STEP 1, the details: write that JSON, and add one more key to it: "spindle_tape": "\(tape.id.uuidString)".

        STEP 2, the pictures, all in the direction you chose, as one set:
        front.png: J-CARD FRONT, portrait 1024×1536, filling the frame. The cover panel of the J-card: the \
        artist and title, the design's main image or type, the imprint's name as plain type.
        inside.png: J-CARD REVERSE, landscape 1536×1024, filling the frame. The back of the whole card laid flat \
        with faint fold lines (flap, spine, panel): Side A and Side B song titles exactly as in your JSON with \
        their times, a short credits block, the imprint's name, catalogue number and ℗/© line, in the set's type \
        and colours. Decoration may continue here; keep the text easy to read.
        spine.png: J-CARD SPINE, landscape 1536×1024. Only the spine strip, laid flat horizontally and centred: \
        one long thin strip about eight times as long as it is tall, about 90% of the picture's width, with flat \
        pure magenta #FF00FF showing on all four sides of it. Artist, title and catalogue number in one line, \
        reading left to right, in the set's type and colours, every letter well inside the strip with clear room \
        at both ends. Shorten the title rather than squeeze it.
        label.png: SHELL LABEL, square 1024×1024. The paper label from the cassette shell, laid flat and centred, \
        about twice as wide as it is tall, about 90% of the picture's width, on a flat pure magenta #FF00FF \
        background showing on all four sides, every word well inside its edges. Designed in the same set (any \
        paper colour, pattern or motif that fits), with a plain band across its middle (about the middle 60% of \
        the width and 35% of the height) where the window is punched; artist and title above it, catalogue \
        number and ℗ line below. No side letter, no shell, no screws, no reels.
        \(insert ? "insert.png: INSERT, portrait 1024×1536, filling the frame. The paper insert you described, in the same set, no lyrics." : "")

        STEP 3, the package: with Python, put details.json (the JSON from step 1) and \(pictures) (the pictures \
        from step 2, full resolution, exactly those file names) into ONE zip file named \(zip), and give me its \
        download link. That zip is all I need. If Python can't reach the pictures, still give me the zip with \
        details.json, then show the pictures so I can save them.
        """
    }

    /// The album's original cassette release, as it was or would have been (the prompt
    /// from before the rework, kept as the second mode).
    private static func originalPrompt(_ tape: Tape, insert: Bool, facts: String?) -> String {
        let title = Originals.cleanTitle(tape.original?.title ?? tape.title)
        let artist = tape.original?.artist ?? tape.artist
        let zip = packageName(tape)
        let pictures = "front.png, inside.png, spine.png, label.png" + (insert ? " and insert.png" : "")
        return """
        \(dossierPrompt(tape, title: title, artist: artist, facts: facts))

        \(artworkNote(tape, title: title, artist: artist))

        Do all of this in one go, without asking me anything:

        STEP 1, the details: write that JSON, and add one more key to it: "spindle_tape": "\(tape.id.uuidString)".

        STEP 2, the pictures. Design an ORIGINAL cassette package for this album: new artwork of your own, \
        not a copy of any real cassette, J-card or label. Make it look like a real, ordinary, mass-produced \
        cassette from that year, genre and scene, printed the way cassettes were then: photographed or \
        scanned flat like a well-kept object a collector owns, with authentic period printing and materials. \
        Use the real history (the label's era, the country, the recording culture) as inspiration for the \
        look, never as a template to reproduce.
        How cassette printing of the time looked: flat areas of one to four process inks on thin matte card; \
        one or two ordinary typefaces set small and plain, left-aligned or centred like a printer would; lots \
        of empty space; nothing decorative that the period and genre wouldn't have had. Scanned flat and \
        square-on, evenly lit, sharp, true colour, clean and well kept.
        Never: glow, neon, gradients, chrome, bevels, drop shadows, outlines on text, lens flare, sunsets, \
        grids, scan lines, cosmic or fantasy imagery, ornate frames, badges or seals, painterly or 3D-rendered \
        or hyper-detailed illustration, cinematic lighting, vignettes, sepia or "vintage" filters, heavy \
        grunge, stains, creases, torn edges, collage clutter, and no text beyond what's listed below: no \
        slogans, taglines, quotes, stickers, fake barcodes, filler or gibberish. Spell every word exactly; \
        fewer, larger words beat a misspelled paragraph, so leave something out rather than garble it.
        No logos or trademarks of any kind: no real record-label, band, manufacturer or noise-reduction \
        logos or marks (no Dolby or similar), and no imitation of them. Where a logo would sit, set the \
        label's name in plain type as a simple typographic wordmark of your own design. Tape-type and \
        noise-reduction details, where wanted, are plain words ("Type II · High Bias", "NR On"), not marks.
        Pictures on the card: the ONLY picture allowed anywhere is the album's artwork. Never make up any \
        other image: no photographs, no band or people, no instruments, studios, stages, rooms, places, \
        objects, landscapes, illustrations, patterns or textures. Everything else is type on card.
        front.png: J-CARD FRONT, portrait 1024×1536, filling the frame. The album's artwork as the \
        cover picture (don't repaint, extend or "improve" it), reduced to fit the panel inside your own \
        J-card layout, usually with a plain strip or margin carrying the artist and title in period type and \
        the label's name as a plain wordmark. If there is no artwork to use, a plain typographic cover of your own \
        design in the style of the period.
        inside.png: J-CARD REVERSE, landscape 1536×1024, filling the frame. The back of the whole card laid \
        flat with faint fold lines (flap, spine, panel): typeset text on plain card in one or two inks. Side A \
        and Side B song titles exactly as in your JSON with their times, a short credits block, the label's \
        name as a plain wordmark, catalogue number and ℗/© line. No pictures and no logos.
        spine.png: J-CARD SPINE, landscape 1536×1024. Only the spine strip, laid flat horizontally and \
        centred: one long thin strip about eight times as long as it is tall, about 90% of the picture's \
        width, with flat pure magenta #FF00FF showing on all four sides of it (above, below and beyond both \
        ends). Printed like the front's title strip: artist, title and catalogue number in one line of the \
        period type, reading left to right, no logo. Keep every letter well inside the strip: a \
        clear margin of plain card before the first word and after the last, nothing touching or running \
        off either end. Shorten the title rather than squeeze it.
        label.png: SHELL LABEL, square 1024×1024. The paper label from the cassette shell, laid flat and \
        centred, about twice as wide as it is tall, about 90% of the picture's width, on a flat pure magenta \
        #FF00FF background showing on all four sides, every word well inside the label's edges. Printed like real shell labels: white or one paper colour, one or two \
        inks, small plain type. Keep a plain band across its middle (about the middle 60% of the width and \
        35% of the height) where the window is punched; artist, title and the label's name in plain type \
        above it, catalogue number and ℗ line below. No side letter, no shell, no screws, no reels.
        \(insert ? "insert.png: INSERT, portrait 1024×1536, filling the frame. A plain paper insert from the case (the label's catalogue of other releases, a fan-club slip or a mail-order form), typeset like the inside of the card, text only, no pictures; no lyrics." : "")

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

    /// The tape a package belongs to: the one it names, else `fallback` (the tape whose
    /// screen it was imported on), else the one its zip is named after, else the one
    /// waiting for ChatGPT, else the one whose songs it lists.
    static func owner(of files: [String: Data], fileName: String? = nil, library: TapeLibrary, fallback: Tape?) -> Tape? {
        let d = details(in: files)
        if let s = d?["spindle_tape"] as? String, let id = UUID(uuidString: s.trimmingCharacters(in: .whitespaces)),
           let t = library.tape(id) ?? (fallback?.id == id ? fallback : nil) {
            return t
        }
        if let fallback { return fallback }
        if let t = tape(namedBy: fileName, library: library) { return t }
        if let t = pendingTape.flatMap({ library.tape($0) }) { return t }
        return d.flatMap { tape(listing: $0, library: library) }
    }

    /// "spindle-1a2b3c4d.zip", "spindle-1a2b3c4d (1).zip", "Spindle-1A2B3C4D-2.zip": the
    /// tape whose id starts with those eight characters.
    static func tape(namedBy fileName: String?, library: TapeLibrary) -> Tape? {
        guard let name = fileName?.lowercased(), let r = name.range(of: "spindle-") else { return nil }
        let hex = name[r.upperBound...].prefix(8)
        guard hex.count == 8, hex.allSatisfy(\.isHexDigit) else { return nil }
        let matches = library.tapes.filter { $0.id.uuidString.lowercased().hasPrefix(hex) }
        return matches.count == 1 ? matches.first : nil
    }

    /// The one tape whose songs the details' sides list (most of them, and clearly more
    /// than any other tape).
    static func tape(listing d: [String: Any], library: TapeLibrary) -> Tape? {
        guard let sides = d["sides"] as? [String: Any] else { return nil }
        let listed = Set(((sides["A"] as? [String] ?? []) + (sides["B"] as? [String] ?? [])).map(Self.songKey))
        guard listed.count >= 2 else { return nil }
        let scored = library.tapes.map { t -> (Tape, Double) in
            let mine = Set((t.sideA + t.sideB).map { Self.songKey($0.title) })
            guard !mine.isEmpty else { return (t, 0) }
            return (t, Double(mine.intersection(listed).count) / Double(max(mine.count, listed.count)))
        }.sorted { $0.1 > $1.1 }
        guard let best = scored.first, best.1 >= 0.6 else { return nil }
        if scored.count > 1, scored[1].1 > best.1 - 0.15 { return nil }
        return best.0
    }

    private static func songKey(_ title: String) -> String {
        title.lowercased().filter { $0.isLetter || $0.isNumber }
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

    enum Opened {
        /// Put on its tape.
        case dressed(Tape)
        /// Usable, but nothing says which tape it's for: ask.
        case needsTape([String: Data])
        /// Nothing Spindle can use in it.
        case nothing
    }

    /// A zip opened with Spindle (from ChatGPT's download, Files or the share sheet).
    static func openPackage(_ url: URL, library: TapeLibrary, deck: DeckController) -> Opened {
        let found = files(from: [url])
        if url.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: url) }
        guard usable(found) else { return .nothing }
        guard let tape = owner(of: found, fileName: url.lastPathComponent, library: library, fallback: nil) else {
            return .needsTape(found)
        }
        guard let t = dress(tape, with: found, library: library, deck: deck) else { return .nothing }
        return .dressed(t)
    }

    /// Put a package on the tape chosen for it.
    static func dress(_ tape: Tape, with files: [String: Data], library: TapeLibrary, deck: DeckController) -> Tape? {
        guard let t = apply(files, to: library.tape(tape.id) ?? tape, library: library) else { return nil }
        commit(t, library: library, deck: deck)
        return library.tape(t.id) ?? t
    }

    /// Whether there's anything `apply` could use: the details or a picture.
    static func usable(_ files: [String: Data]) -> Bool {
        if details(in: files) != nil { return true }
        return files.contains { name, data in
            let n = name.lowercased()
            return !n.contains("__macosx") && !(n as NSString).lastPathComponent.hasPrefix(".")
                && ["jpg", "jpeg", "png", "heic", "webp"].contains((n as NSString).pathExtension) && UIImage(data: data) != nil
        }
    }

    /// Whether a file opened with Spindle is a zip, whatever it's called.
    static func isZip(_ url: URL) -> Bool {
        if url.pathExtension.lowercased() == "zip" { return true }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let h = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? h.close() }
        return (try? h.read(upToCount: 4)).map { Array($0) == [0x50, 0x4B, 0x03, 0x04] } ?? false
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
        // Band and studio scenes are never kept: only real artwork, and type, belong on the card.
        _ = (photo, studio)
        let images = saveImported(tape, front: front, inside: inside, label: label, insert: insert,
                                  spine: spine, library: library)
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
    /// Open a tape's liner notes on the shelf, if it's showing (object: the tape's UUID).
    static let showLinerNotes = Notification.Name("showLinerNotes")
}


/// What ChatGPT is asked to make for a tape.
enum ImagineStyle: String, CaseIterable, Identifiable {
    /// A design made for this tape's music on Spindle's own base (the default).
    case designed
    /// The album's original cassette release, as it was or would have been.
    case original

    var id: String { rawValue }
    static let storageKey = "imagineStyle"

    var title: String {
        switch self {
        case .designed: "Designed for this tape"
        case .original: "Original release"
        }
    }

    var note: String {
        switch self {
        case .designed: "A J-card, spine, shell label and cassette made for the music on this tape: Spindle's own proportions and paper, with the colours, type, layout and decoration taken from the songs."
        case .original: "The album's original cassette release, as it was or would have been: label, catalogue number, year and the look of its time."
        }
    }

    /// The one chosen in the ChatGPT screen, kept between launches.
    static var current: ImagineStyle {
        UserDefaults.standard.string(forKey: storageKey).flatMap(ImagineStyle.init(rawValue:)) ?? .designed
    }
}
