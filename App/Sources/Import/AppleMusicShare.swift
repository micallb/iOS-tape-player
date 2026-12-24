import SwiftUI
import UIKit

/// A link to something in Apple Music: what Share › Spindle hands over from the Music app,
/// or a link pasted in. Albums, songs (an album link with `?i=`, or a song link),
/// playlists (the public page of any shared playlist) and artists.
enum AppleMusicLink: Hashable {
    case album(Int, song: Int?)
    case song(Int)
    case playlist(URL)
    case artist(Int)

    /// From a music.apple.com (or older itunes.apple.com) link; nil for anything else.
    init?(_ url: URL) {
        guard let host = url.host?.lowercased(),
              host.hasSuffix("music.apple.com") || host.hasSuffix("itunes.apple.com") else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard let k = parts.firstIndex(where: { ["album", "song", "playlist", "artist"].contains($0) }) else { return nil }
        let rest = Array(parts[(k + 1)...])
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        // The ID is the last part: "1440857781", or "id1440857781" in older links.
        func number(_ s: String?) -> Int? {
            guard let s else { return nil }
            return Int(s.hasPrefix("id") ? String(s.dropFirst(2)) : s)
        }
        switch parts[k] {
        case "album":
            guard let id = number(rest.last) else { return nil }
            self = .album(id, song: query.first { $0.name == "i" }?.value.flatMap { Int($0) })
        case "song":
            guard let id = number(rest.last) else { return nil }
            self = .song(id)
        case "artist":
            guard let id = number(rest.last) else { return nil }
            self = .artist(id)
        case "playlist":
            guard rest.last?.hasPrefix("pl.") == true else { return nil }
            self = .playlist(url)
        default:
            return nil
        }
    }

    /// The link inside Spindle's own `spindle://share?url=…`, from Share › Spindle.
    static func shared(_ url: URL) -> URL? {
        guard url.scheme?.lowercased() == "spindle", url.host?.lowercased() == "share",
              let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "url" })?.value
        else { return nil }
        return URL(string: value)
    }

    /// The first web link in some text ("Listen to … on Apple Music https://…").
    static func firstLink(in text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, options: [], range: range).compactMap(\.url).first { $0.scheme?.hasPrefix("http") == true }
    }

    /// Short apple.co links lead to a music.apple.com one: follow them first.
    static func resolve(_ url: URL) async -> URL {
        guard url.host?.lowercased().hasSuffix("apple.co") == true else { return url }
        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 10
        if let reply = try? await URLSession.shared.data(for: req), let final = reply.1.url { return final }
        return url
    }
}

/// What a shared link turned out to be, with its songs looked up and ready for a tape.
struct SharedMusic {
    enum Kind { case album, song, playlist, artist }
    let kind: Kind
    let title: String
    /// The artist, or nobody for a playlist.
    let byline: String
    let tracks: [TrackRef]
    let artwork: UIImage?
    /// For a song: the album it's on, to record that instead.
    var albumID: Int?

    var length: Double { tracks.reduce(0) { $0 + $1.duration } }

    /// The songs as one tape's worth of recording.
    var source: TapeDraftSource {
        // A playlist is dressed as a mixtape (its cover kept); an album as the shop-bought tape.
        TapeDraftSource(title: title, artist: kind == .playlist ? "" : byline, tracks: tracks,
                        source: .musicLibrary, artwork: artwork)
    }

    /// A long playlist across several tapes, each at most 90 minutes (45 a side), split
    /// between songs.
    var severalTapes: [TapeDraftSource] {
        var out: [[TrackRef]] = [[]]
        var run = 0.0
        for t in tracks {
            if run + t.duration > 88 * 60, !(out.last ?? []).isEmpty {
                out.append([])
                run = 0
            }
            out[out.count - 1].append(t)
            run += t.duration
        }
        return out.enumerated().map { i, list in
            TapeDraftSource(title: "\(title) (\(i + 1) of \(out.count))", artist: "", tracks: list,
                            source: .musicLibrary, artwork: artwork)
        }
    }
}

/// Reading a shared link: the songs and cover of an album, song, playlist or artist,
/// through Apple's public catalogue (no sign-in, nothing of the listener's sent anywhere).
enum AppleMusicShare {
    @MainActor
    static func load(_ link: AppleMusicLink) async -> SharedMusic? {
        switch link {
        case .album(let id, let song?):
            return await loadSong(song, album: id)
        case .album(let id, nil):
            guard let src = await AppleMusicCatalog.album(id) else { return nil }
            return SharedMusic(kind: .album, title: src.title, byline: src.artist, tracks: src.tracks,
                               artwork: src.artwork, albumID: id)
        case .song(let id):
            return await loadSong(id, album: nil)
        case .artist(let id):
            let found = await AppleMusicCatalog.artistSongs(id)
            guard !found.songs.isEmpty else { return nil }
            return SharedMusic(kind: .artist, title: found.name, byline: found.name,
                               tracks: found.songs.map(\.track), artwork: nil)
        case .playlist(let page):
            #if APPSTORE
            return await AppleMusicPlaylist.load(page)
            #else
            guard let p = await playlistPage(page), !p.ids.isEmpty else { return nil }
            let songs = await AppleMusicCatalog.songs(ids: p.ids)
            guard !songs.isEmpty else { return nil }
            let art = await AppleMusicCatalog.artwork(p.artwork)
            return SharedMusic(kind: .playlist, title: p.title.isEmpty ? "Playlist" : p.title, byline: p.curator,
                               tracks: songs.map(\.track), artwork: art)
            #endif
        }
    }

    @MainActor
    private static func loadSong(_ id: Int, album: Int?) async -> SharedMusic? {
        guard let s = await AppleMusicCatalog.songs(ids: [id]).first else { return nil }
        let bigArt = s.artworkURL.flatMap { URL(string: $0.absoluteString.replacingOccurrences(of: "120x120bb", with: "600x600bb")) }
        return SharedMusic(kind: .song, title: s.title, byline: s.artist, tracks: [s.track],
                           artwork: await AppleMusicCatalog.artwork(bigArt), albumID: album ?? s.albumID)
    }

    #if !APPSTORE
    // The sideloaded build can't sign in to MusicKit (that takes the App Store build's App
    // ID), so it reads the playlist's public page. The App Store build has none of this.

    /// A playlist's public page: its name, who made it, its cover and its songs' IDs in
    /// order. Read from the page's own structured data, or from its song links if that's
    /// missing. Pages list a playlist's first hundred or so songs.
    static func playlistPage(_ url: URL) async -> (title: String, curator: String, ids: [Int], artwork: URL?)? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        guard let reply = try? await URLSession.shared.data(for: req),
              (reply.1 as? HTTPURLResponse)?.statusCode == 200,
              let html = String(data: reply.0, encoding: .utf8) else { return nil }
        var title = meta("og:title", in: html) ?? ""
        var curator = ""
        var ids: [Int] = []
        for block in ldJSON(in: html) {
            guard let obj = try? JSONSerialization.jsonObject(with: Data(block.utf8)) else { continue }
            for dict in dictionaries(obj) where (dict["@type"] as? String) == "MusicPlaylist" {
                if let n = dict["name"] as? String, !n.isEmpty { title = n }
                if let a = dict["author"] as? [String: Any], let n = a["name"] as? String { curator = n }
                let tracks = (dict["track"] as? [[String: Any]]) ?? []
                ids += tracks.compactMap { ($0["url"] as? String).flatMap(songID) }
            }
        }
        if ids.isEmpty { ids = songLinks(in: html) }
        var seen = Set<Int>()
        ids = ids.filter { seen.insert($0).inserted }
        let artwork = meta("og:image", in: html).flatMap { URL(string: $0) }
        return (decodeEntities(title), decodeEntities(curator), ids, artwork)
    }

    // MARK: Reading the page

    private static func meta(_ property: String, in html: String) -> String? {
        let pattern = "<meta[^>]+property=\"\(NSRegularExpression.escapedPattern(for: property))\"[^>]+content=\"([^\"]*)\""
        return firstGroup(pattern, in: html)
    }

    private static func ldJSON(in html: String) -> [String] {
        groups("<script[^>]*type=\"application/ld\\+json\"[^>]*>(.*?)</script>", in: html)
    }

    /// Every dictionary in some JSON, however deeply nested.
    private static func dictionaries(_ obj: Any) -> [[String: Any]] {
        if let d = obj as? [String: Any] { return [d] + d.values.flatMap(dictionaries) }
        if let a = obj as? [Any] { return a.flatMap(dictionaries) }
        return []
    }

    /// A song's ID from its link: …/song/name/123 or …/album/name/456?i=123.
    private static func songID(_ link: String) -> Int? {
        guard let url = URL(string: link) else { return nil }
        switch AppleMusicLink(url) {
        case .song(let id)?: return id
        case .album(_, let song?)?: return song
        default: return nil
        }
    }

    private static func songLinks(in html: String) -> [Int] {
        let pattern = "music\\.apple\\.com/[a-z]{2}/(?:song/[^\"/?]+/(\\d+)|album/[^\"/?]+/\\d+\\?i=(\\d+))"
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = html as NSString
        return re.matches(in: html, range: NSRange(location: 0, length: ns.length)).compactMap { (m: NSTextCheckingResult) -> Int? in
            for g in 1...2 where m.range(at: g).location != NSNotFound {
                if let n = Int(ns.substring(with: m.range(at: g))) { return n }
            }
            return nil
        }
    }

    private static func firstGroup(_ pattern: String, in s: String) -> String? { groups(pattern, in: s).first }

    private static func groups(_ pattern: String, in s: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            m.numberOfRanges > 1 && m.range(at: 1).location != NSNotFound ? ns.substring(with: m.range(at: 1)) : nil
        }
    }

    private static func decodeEntities(_ s: String) -> String {
        s.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: " on Apple Music", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    #endif

    /// An artist mix: their songs shuffled, as many as fill a C60 (about 29 minutes a side).
    static func artistMix(_ tracks: [TrackRef], minutes: Double = 58) -> [TrackRef] {
        var out: [TrackRef] = []
        var run = 0.0
        for t in tracks.shuffled() where run + t.duration <= minutes * 60 {
            out.append(t)
            run += t.duration
        }
        return out
    }
}

/// A mixtape started from shared songs: the songs to begin with and a title.
struct MixStart: Hashable, Identifiable {
    let id = UUID()
    let title: String
    let tracks: [TrackRef]
}

/// What a shared Apple Music link offers: the album, song, playlist or artist, with ways
/// to make a tape of it. Used by Share › Spindle and by a pasted link.
struct AppleMusicShareView: View {
    let link: AppleMusicLink
    /// Record these songs on a tape (to the editor).
    let record: (TapeDraftSource) -> Void
    /// Record each onto a tape of its own, straight to the shelf.
    let recordMany: ([TapeDraftSource]) -> Void
    /// Start a mixtape with these songs.
    let mix: (MixStart) -> Void

    @State private var music: SharedMusic?
    @State private var failed = false
    @State private var working = false
    /// Try again after a failed lookup.
    @State private var attempt = 0
    /// An artist's mix as it stands (shuffled again on request).
    @State private var artistPick: [TrackRef] = []

    var body: some View {
        List {
            if let music {
                header(music)
                actions(music)
                preview(music)
            } else if failed {
                Section {
                    StatusRow(state: .problem("Spindle couldn't read that link",
                                              remedy: "Check the connection. The album, song, playlist or artist has to be in the Apple Music catalogue for your country, and a playlist has to be shared. Playlists also need Media & Apple Music turned on for Spindle in Settings."),
                              retry: { attempt += 1 })
                }
            } else {
                Section {
                    StatusRow(state: .working("Looking it up in Apple Music…"))
                }
            }
        }
        .task(id: LoadKey(link: link, attempt: attempt)) {
            music = nil
            failed = false
            let m = await AppleMusicShare.load(link)
            music = m
            failed = m == nil
            if let m, m.kind == .artist { artistPick = AppleMusicShare.artistMix(m.tracks) }
        }
        .overlay {
            if working {
                StatusRow(state: .working("Finding the album…"))
                    .padding(ChromeSpace.l)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: ChromeMetrics.groupRadius))
                    .padding(ChromeSpace.xl)
            }
        }
    }

    private struct LoadKey: Hashable {
        let link: AppleMusicLink
        let attempt: Int
    }

    private func header(_ m: SharedMusic) -> some View {
        Section {
            HStack(spacing: 14) {
                Group {
                    if let art = m.artwork {
                        Image(uiImage: art).resizable().scaledToFill()
                    } else {
                        ZStack {
                            Color.secondary.opacity(0.15)
                            Image(systemName: m.kind == .artist ? "music.mic" : "music.note").foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: ChromeMetrics.groupRadius - 2, style: .continuous))
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(kindName(m.kind)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(m.title).font(.headline).lineLimit(2)
                    if !m.byline.isEmpty, m.kind != .artist {
                        Text(m.byline).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Text(summary(m)).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder private func actions(_ m: SharedMusic) -> some View {
        Section {
            switch m.kind {
            case .album:
                Button { record(m.source) } label: {
                    FlowRow(symbol: "recordingtape", title: "Record the album")
                }
                Button { mix(MixStart(title: "", tracks: m.tracks)) } label: {
                    FlowRow(symbol: "square.and.pencil", title: "Start a mixtape with its songs")
                }
            case .song:
                Button { mix(MixStart(title: "", tracks: m.tracks)) } label: {
                    FlowRow(symbol: "square.and.pencil", title: "Start a mixtape with this song")
                }
                if let albumID = m.albumID {
                    Button { recordAlbum(albumID) } label: {
                        FlowRow(symbol: "recordingtape", title: "Record its album")
                    }
                }
            case .playlist:
                Button { record(m.source) } label: {
                    FlowRow(symbol: "recordingtape", title: "Record the playlist")
                }
                let tapes = m.severalTapes
                if tapes.count > 1 {
                    Button { recordMany(tapes) } label: {
                        FlowRow(symbol: "rectangle.stack", title: "Record it on \(tapes.count) tapes")
                    }
                }
                Button { mix(MixStart(title: m.title, tracks: m.tracks)) } label: {
                    FlowRow(symbol: "square.and.pencil", title: "Pick songs for a mixtape")
                }
            case .artist:
                Button { record(artistSource(m)) } label: {
                    FlowRow(symbol: "recordingtape", title: "Record a mix of their songs")
                }
                .disabled(artistPick.isEmpty)
                Button { mix(MixStart(title: "\(m.title) mix", tracks: artistPick)) } label: {
                    FlowRow(symbol: "square.and.pencil", title: "Change the mix first")
                }
                .disabled(artistPick.isEmpty)
                Button { artistPick = AppleMusicShare.artistMix(m.tracks) } label: {
                    FlowRow(symbol: "shuffle", title: "Shuffle again")
                }
            }
        } footer: {
            Text(footer(m))
        }
    }

    @ViewBuilder private func preview(_ m: SharedMusic) -> some View {
        let shown = m.kind == .artist ? artistPick : m.tracks
        if shown.count > 1 {
            Section(m.kind == .artist ? "This mix" : "Songs") {
                ForEach(Array(shown.prefix(40).enumerated()), id: \.element.id) { i, t in
                    HStack {
                        Text("\(i + 1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 24, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.title).lineLimit(1)
                            if !t.artist.isEmpty, t.artist != m.byline || m.kind == .playlist {
                                Text(t.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        Text(t.duration.mmss).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                if shown.count > 40 {
                    Text("and \(shown.count - 40) more").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func artistSource(_ m: SharedMusic) -> TapeDraftSource {
        TapeDraftSource(title: "\(m.title) mix", artist: m.title, tracks: artistPick, source: .musicLibrary, artwork: nil)
    }

    private func recordAlbum(_ id: Int) {
        guard !working else { return }
        working = true
        Task { @MainActor in
            if let src = await AppleMusicCatalog.album(id) { record(src) }
            working = false
        }
    }

    private func kindName(_ k: SharedMusic.Kind) -> String {
        switch k {
        case .album: "ALBUM"
        case .song: "SONG"
        case .playlist: "PLAYLIST"
        case .artist: "ARTIST"
        }
    }

    private func summary(_ m: SharedMusic) -> String {
        switch m.kind {
        case .song: return m.length.mmss
        case .artist: return "\(m.tracks.count) songs in Apple Music"
        default:
            let mins = Int((m.length / 60).rounded())
            let count: String = m.tracks.count == 1 ? "1 song" : "\(m.tracks.count) songs"
            let time: String = mins >= 60 ? "\(mins / 60) h \(mins % 60) min" : "\(mins) min"
            return count + " · " + time
        }
    }

    private func footer(_ m: SharedMusic) -> String {
        switch m.kind {
        case .album: "Recorded like the shop-bought cassette: both sides, in order. Songs stream with your Apple Music subscription."
        case .song: "Start a mixtape with it and add more songs, or put its whole album on a tape."
        case .playlist: m.severalTapes.count > 1
            ? "It's long for one tape: one tape takes it all with very long sides, or it can go on several tapes of up to 90 minutes each."
            : "Recorded in the playlist's order, split evenly across the two sides."
        case .artist: "A mix picks their songs at random to fill a C60. Shuffle again for another, or change it before recording."
        }
    }
}

/// Share › Spindle from Apple Music, opened over everything: the shared link's choices,
/// then the tape's editor or the mixtape builder.
struct AppleMusicShareSheet: View {
    let link: AppleMusicLink
    let done: (String?) -> Void
    @Environment(TapeLibrary.self) private var library
    @Environment(AppSettings.self) private var settings
    @State private var draft: Tape?
    @State private var mixing: MixStart?

    var body: some View {
        NavigationStack {
            AppleMusicShareView(link: link, record: { src in
                draft = NewTapeFlow.makeTape(src, library: library, look: settings.activeEnvironment)
            }, recordMany: { sources in
                for src in sources { library.add(NewTapeFlow.makeTape(src, library: library, look: settings.activeEnvironment)) }
                done("\(sources.count) tapes are on the shelf")
            }, mix: { start in
                mixing = start
            })
            .navigationTitle("From Apple Music")
            .navigationBarTitleDisplayMode(.inline)
            .sheetBottom(close: "Cancel") { done(nil) }
            .navigationDestination(item: $mixing) { start in
                MixtapeBuilder(start: start.tracks, title: start.title) { src in
                    draft = NewTapeFlow.makeTape(src, library: library, look: settings.activeEnvironment)
                }
            }
            .navigationDestination(item: $draft) { t in
                TapeEditor(draft: t, isNew: true) { done(nil) }
            }
        }
    }
}

/// A link waiting to be shown, for `.sheet(item:)`.
struct SharedLinkRequest: Identifiable {
    let id = UUID()
    let link: AppleMusicLink
}
