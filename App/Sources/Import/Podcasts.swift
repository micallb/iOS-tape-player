import AVFoundation
import Foundation
import Observation
import UIKit

/// Podcasts from the Apple Podcasts directory (Apple's public search service, the same
/// one the album search uses), read from each show's own feed. An episode is recorded
/// onto a tape: its audio is fetched into Spindle, so it plays like any imported tape,
/// hiss, wow and all, and keeps playing with no signal.
enum Podcasts {
    struct Show: Identifiable, Hashable {
        let id: Int
        let title: String
        let author: String
        let feedURL: URL
        let artworkURL: URL?
        let genre: String?
        let episodeCount: Int?
    }

    struct Episode: Identifiable, Hashable {
        /// The feed's guid (or the audio address when it has none).
        let id: String
        let title: String
        let published: Date?
        let duration: Double?
        let audioURL: URL
        let summary: String
        let imageURL: URL?
    }

    // MARK: directory

    private struct Response: Decodable { let results: [Item] }
    private struct Item: Decodable {
        let collectionId: Int?
        let collectionName: String?
        let artistName: String?
        let feedUrl: String?
        let artworkUrl600: String?
        let artworkUrl100: String?
        let primaryGenreName: String?
        let trackCount: Int?
    }

    private static func shows(_ query: [String: String], path: String = "search") async -> [Show] {
        var c = URLComponents(string: "https://itunes.apple.com/" + path)
        c?.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = c?.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        guard let reply = try? await URLSession.shared.data(for: req),
              (reply.1 as? HTTPURLResponse)?.statusCode == 200,
              let r = try? JSONDecoder().decode(Response.self, from: reply.0) else { return [] }
        return r.results.compactMap { i in
            guard let id = i.collectionId, let feed = i.feedUrl, let feedURL = URL(string: feed) else { return nil }
            return Show(id: id, title: i.collectionName ?? "Podcast", author: i.artistName ?? "",
                        feedURL: feedURL, artworkURL: (i.artworkUrl600 ?? i.artworkUrl100).flatMap(URL.init(string:)),
                        genre: i.primaryGenreName, episodeCount: i.trackCount)
        }
    }

    @MainActor
    static func search(_ term: String) async -> [Show] {
        let q = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let country = await AppleMusicCatalog.storefront()
        return await shows(["term": q, "media": "podcast", "entity": "podcast", "limit": "30", "country": country])
    }

    /// A show you already have a tape from, by its directory ID.
    static func lookup(_ id: Int) async -> Show? {
        await shows(["id": String(id), "entity": "podcast"], path: "lookup").first
    }

    // MARK: shared links

    /// What a link shared from Apple Podcasts points at: a show, or one episode of it
    /// (podcasts.apple.com/<country>/podcast/<name>/id<show>?i=<episode>).
    struct Link: Equatable {
        let show: Int
        let episode: Int?
        let country: String?
        let page: URL

        init?(_ url: URL) {
            guard let host = url.host?.lowercased(), host.hasSuffix("podcasts.apple.com") || host.hasSuffix("itunes.apple.com"),
                  let id = url.pathComponents.lazy.compactMap({ c -> Int? in
                      guard c.hasPrefix("id") else { return nil }
                      return Int(c.dropFirst(2))
                  }).first else { return nil }
            show = id
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            episode = items.first { $0.name == "i" }?.value.flatMap { Int($0) }
            let first = url.pathComponents.dropFirst().first ?? ""
            country = first.count == 2 ? first.lowercased() : nil
            page = url
        }

        /// The first podcast link in whatever was shared (a link, or text with one in it).
        static func find(in text: String) -> Link? {
            if let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), let l = Link(url) { return l }
            guard let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
            let ns = text as NSString
            for m in d.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                if let url = m.url, let l = Link(url) { return l }
            }
            return nil
        }
    }

    private struct EpisodeResponse: Decodable { let results: [EpisodeItem] }
    private struct EpisodeItem: Decodable {
        let wrapperType: String?
        let kind: String?
        let trackId: Int?
        let trackName: String?
        let episodeUrl: String?
        let episodeGuid: String?
        let releaseDate: String?
        let trackTimeMillis: Double?
        let description: String?
        let artworkUrl600: String?
    }

    /// The show a shared link names.
    static func resolveShow(_ link: Link) async -> Show? {
        var query = ["id": String(link.show), "entity": "podcast"]
        if let c = link.country { query["country"] = c }
        return await shows(query, path: "lookup").first
    }

    /// The show a shared link names, and the episode to record: the one shared, or
    /// the newest when the whole show was shared.
    static func resolve(_ link: Link) async -> (show: Show, episode: Episode)? {
        guard let show = await resolveShow(link) else { return nil }
        let (feed, _) = await episodes(show.feedURL)
        guard let wanted = link.episode else {
            let newest = feed.max { ($0.published ?? .distantPast) < ($1.published ?? .distantPast) } ?? feed.first
            return newest.map { (show, $0) }
        }
        // The directory knows the episode by number; the feed by its guid and title.
        var c = URLComponents(string: "https://itunes.apple.com/lookup")
        c?.queryItems = [URLQueryItem(name: "id", value: String(link.show)),
                         URLQueryItem(name: "entity", value: "podcastEpisode"),
                         URLQueryItem(name: "limit", value: "200")]
            + (link.country.map { [URLQueryItem(name: "country", value: $0)] } ?? [])
        var item: EpisodeItem?
        if let url = c?.url, let reply = try? await URLSession.shared.data(from: url),
           let r = try? JSONDecoder().decode(EpisodeResponse.self, from: reply.0) {
            item = r.results.first { $0.trackId == wanted }
        }
        if let item {
            if let g = item.episodeGuid, let e = feed.first(where: { $0.id == g }) { return (show, e) }
            if let t = item.trackName, let e = feed.first(where: { same($0.title, t) }) { return (show, e) }
            if let a = item.episodeUrl, let audio = URL(string: a) {
                if let e = feed.first(where: { $0.audioURL.lastPathComponent == audio.lastPathComponent }) { return (show, e) }
                let date = item.releaseDate.flatMap { ISO8601DateFormatter().date(from: $0) }
                return (show, Episode(id: item.episodeGuid ?? a, title: item.trackName ?? "Episode", published: date,
                                      duration: item.trackTimeMillis.map { $0 / 1000 }, audioURL: audio,
                                      summary: item.description ?? "", imageURL: item.artworkUrl600.flatMap(URL.init(string:))))
            }
        }
        // An older episode than the directory lists: find it by the title on its page.
        if let title = await pageTitle(link.page), let e = feed.first(where: { same($0.title, title) || title.contains($0.title) }) {
            return (show, e)
        }
        return nil
    }

    private static func same(_ a: String, _ b: String) -> Bool {
        func norm(_ s: String) -> String {
            s.lowercased().filter { $0.isLetter || $0.isNumber }
        }
        return norm(a) == norm(b)
    }

    /// The episode's title from its Apple Podcasts page.
    private static func pageTitle(_ page: URL) async -> String? {
        guard let reply = try? await URLSession.shared.data(from: page),
              let html = String(data: reply.0, encoding: .utf8),
              let r = html.range(of: #"<meta property="og:title" content="([^"]+)""#, options: .regularExpression) else { return nil }
        let tag = String(html[r])
        guard let start = tag.range(of: "content=\"")?.upperBound else { return nil }
        return String(tag[start...].dropLast())
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&quot;", with: "\"")
    }

    // MARK: feeds

    static func episodes(_ feed: URL) async -> (episodes: [Episode], image: URL?) {
        var req = URLRequest(url: feed)
        req.timeoutInterval = 20
        guard let reply = try? await URLSession.shared.data(for: req) else { return ([], nil) }
        let reader = FeedReader()
        let parser = XMLParser(data: reply.0)
        parser.delegate = reader
        parser.shouldProcessNamespaces = false
        parser.parse()
        return (reader.episodes, reader.channelImage)
    }

    /// "1:02:03", "62:03" or "3723" → seconds.
    static func seconds(_ s: String) -> Double? {
        let parts = s.trimmingCharacters(in: .whitespaces).split(separator: ":").compactMap { Double($0) }
        guard !parts.isEmpty else { return nil }
        return parts.reduce(0) { $0 * 60 + $1 }
    }

    // MARK: recording

    /// Record an episode onto a new tape and put it in the library.
    @MainActor
    static func record(_ episode: Episode, of show: Show, artwork: UIImage?, library: TapeLibrary,
                       progress: @escaping (Double) -> Void) async throws -> Tape {
        let file = try await Download.fetch(episode.audioURL, progress: progress)
        // Named by what the audio really is, not by its address (hosts serve AAC behind
        // .mp3-looking links, or no extension at all): the player goes by the name.
        guard let kind = AudioKind.sniff(file) ?? AudioKind.guess(episode.audioURL) else {
            try? FileManager.default.removeItem(at: file)
            throw URLError(.cannotDecodeContentData)
        }
        let id = UUID().uuidString
        var name = id + "." + kind
        var dest = library.musicDir.appendingPathComponent(name)
        try FileManager.default.moveItem(at: file, to: dest)
        if !AudioKind.opens(dest) {
            // A format the tape player can't read: dub it onto AAC.
            let dub = library.musicDir.appendingPathComponent(id + ".m4a")
            guard await AudioKind.dub(dest, to: dub) else {
                try? FileManager.default.removeItem(at: dest)
                throw URLError(.cannotDecodeContentData)
            }
            try? FileManager.default.removeItem(at: dest)
            name = id + ".m4a"
            dest = dub
        }
        let meta = await AudioImporter.metadata(for: dest)
        let duration = meta.duration > 1 ? meta.duration : (episode.duration ?? 1800)
        let track = TrackRef(title: episode.title, artist: show.title, duration: duration, fileName: name)
        var t = Tape(title: episode.title, artist: show.title, source: .files, sideA: [track], sideB: [],
                     minutesPerSide: Tape.standardMinutes(fitting: duration))
        // An off-air recording: a plain blank with the show's picture on the label.
        t.shell = [.white, .clear, .smoke].randomElement() ?? .white
        t.label = artwork != nil ? .artwork : .classic
        t.ink = .typewriter
        t.tapeType = .normal
        t.originalChecked = true
        if let artwork { t.artworkFile = library.saveArtwork(artwork) }
        t.podcast = PodcastInfo(show: show.title, feedURL: show.feedURL.absoluteString, episodeID: episode.id,
                                published: episode.published, artworkURL: show.artworkURL?.absoluteString)
        t.created = Date()
        library.add(t)
        return t
    }

    /// Episodes recorded before the files were named by their contents: rename any that
    /// the player can't open, so they play.
    @MainActor
    static func repairRecordings(_ library: TapeLibrary) async {
        for tape in library.tapes where tape.podcast != nil {
            var t = tape
            var changed = false
            for side in [Side.a, .b] {
                var tracks = side == .a ? t.sideA : t.sideB
                for i in tracks.indices {
                    guard let url = library.fileURL(for: tracks[i]),
                          FileManager.default.fileExists(atPath: url.path), !AudioKind.opens(url),
                          let kind = AudioKind.sniff(url), kind != url.pathExtension.lowercased() else { continue }
                    let name = url.deletingPathExtension().lastPathComponent + "." + kind
                    let to = library.musicDir.appendingPathComponent(name)
                    guard (try? FileManager.default.moveItem(at: url, to: to)) != nil else { continue }
                    tracks[i].fileName = name
                    changed = true
                }
                if side == .a { t.sideA = tracks } else { t.sideB = tracks }
            }
            if changed { library.update(t) }
        }
    }

    static func image(_ url: URL?) async -> UIImage? {
        guard let url, let reply = try? await URLSession.shared.data(from: url) else { return nil }
        return UIImage(data: reply.0)
    }
}

/// A download that reports how far along it is.
private final class Download: NSObject, URLSessionDownloadDelegate {
    private var progress: (Double) -> Void
    private var done: CheckedContinuation<URL, Error>?

    init(progress: @escaping (Double) -> Void) { self.progress = progress }

    static func fetch(_ url: URL, progress: @escaping (Double) -> Void) async throws -> URL {
        let d = Download(progress: progress)
        let session = URLSession(configuration: .default, delegate: d, delegateQueue: .main)
        defer { session.finishTasksAndInvalidate() }
        return try await withCheckedThrowingContinuation { cont in
            d.done = cont
            session.downloadTask(with: url).resume()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        progress(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // The file is gone once this returns: keep it.
        let keep = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            if let code = (downloadTask.response as? HTTPURLResponse)?.statusCode, code >= 400 {
                throw URLError(.badServerResponse)
            }
            try FileManager.default.moveItem(at: location, to: keep)
            done?.resume(returning: keep)
        } catch {
            done?.resume(throwing: error)
        }
        done = nil
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        done?.resume(throwing: error)
        done = nil
    }
}

/// Reads the episodes out of a podcast's RSS feed.
private final class FeedReader: NSObject, XMLParserDelegate {
    var episodes: [Podcasts.Episode] = []
    var channelImage: URL?
    private var inItem = false
    private var text = ""
    private var title = "", guid = "", summary = "", pubDate = "", duration = ""
    private var audio: URL?
    private var image: URL?

    private static let dates: [DateFormatter] = ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz", "dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm Z"].map {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = $0
        return f
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        text = ""
        switch name {
        case "item":
            inItem = true
            title = ""; guid = ""; summary = ""; pubDate = ""; duration = ""
            audio = nil; image = nil
        case "enclosure":
            if inItem, let u = attributes["url"], let url = URL(string: u.trimmingCharacters(in: .whitespaces)) {
                let type = attributes["type"] ?? ""
                if audio == nil || type.hasPrefix("audio") { audio = url }
            }
        case "itunes:image":
            if let h = attributes["href"], let url = URL(string: h) {
                if inItem { image = url } else if channelImage == nil { channelImage = url }
            }
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        text += String(data: CDATABlock, encoding: .utf8) ?? ""
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard inItem else { return }
        switch name {
        case "title": if title.isEmpty { title = value }
        case "guid": guid = value
        case "pubDate": pubDate = value
        case "itunes:duration": duration = value
        case "itunes:summary", "description":
            if summary.isEmpty || name == "itunes:summary" { summary = Self.plain(value) }
        case "item":
            inItem = false
            guard let audio else { return }
            let date = Self.dates.lazy.compactMap { $0.date(from: self.pubDate) }.first
            episodes.append(Podcasts.Episode(id: guid.isEmpty ? audio.absoluteString : guid,
                                             title: title.isEmpty ? "Episode" : title,
                                             published: date, duration: Podcasts.seconds(duration),
                                             audioURL: audio, summary: summary, imageURL: image))
        default: break
        }
    }

    /// Show notes without their HTML.
    private static func plain(_ s: String) -> String {
        s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
}

/// Records podcast links handed to Spindle (shared from Apple Podcasts, or pasted), one
/// at a time, and says how it's going.
@Observable
final class PodcastRecorder {
    static let shared = PodcastRecorder()
    /// What's happening now ("REC 42%  Episode"), or nil.
    private(set) var status: String?

    /// Record a shared episode (or a shared show's newest) onto a tape in the podcasts
    /// crate: fetched whole into Spindle, so it plays with no signal. Returns what to tell
    /// the listener once it's done.
    @MainActor
    func record(_ link: Podcasts.Link, library: TapeLibrary, fx: SoundFX) async -> String? {
        guard status == nil else { return "Already recording, try again in a moment" }
        status = "Finding the episode…"
        defer { status = nil }
        guard let found = await Podcasts.resolve(link) else {
            return "Couldn't find that episode in the podcast's feed"
        }
        let (show, episode) = found
        UserDefaults.standard.set(TapeShelf.podcasts.rawValue, forKey: "tapeShelf")
        if library.tapes.contains(where: { $0.podcast?.episodeID == episode.id && $0.podcast?.feedURL == show.feedURL.absoluteString }) {
            return "\(episode.title) is already on a tape"
        }
        fx.play(.keyDown)
        status = "REC  \(episode.title)"
        let artwork = await Podcasts.image(episode.imageURL ?? show.artworkURL)
        var shown = -1
        do {
            _ = try await Podcasts.record(episode, of: show, artwork: artwork, library: library) { [weak self] p in
                let pct = Int(p * 100)
                guard pct != shown else { return }
                shown = pct
                self?.status = "REC \(pct)%  \(episode.title)"
            }
            fx.play(.stop)
            return "\(episode.title) is on a tape in your podcasts"
        } catch {
            return "The recording of \(episode.title) didn't finish"
        }
    }
}

/// What an audio file really is, from its first bytes.
enum AudioKind {
    static func sniff(_ url: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        var head = [UInt8]((try? h.read(upToCount: 16)) ?? Data())
        // An ID3 tag can sit in front of MP3 or ADTS AAC: look past it.
        if head.count >= 10, head[0] == 0x49, head[1] == 0x44, head[2] == 0x33 {
            let size = Int(head[6] & 0x7F) << 21 | Int(head[7] & 0x7F) << 14 | Int(head[8] & 0x7F) << 7 | Int(head[9] & 0x7F)
            try? h.seek(toOffset: UInt64(10 + size))
            head = [UInt8]((try? h.read(upToCount: 16)) ?? Data())
            if head.isEmpty { return "mp3" }
        }
        func starts(_ s: String, at i: Int = 0) -> Bool {
            let b = Array(s.utf8)
            return head.count >= i + b.count && Array(head[i..<(i + b.count)]) == b
        }
        if starts("ftyp", at: 4) { return "m4a" }
        if starts("RIFF") { return "wav" }
        if starts("FORM") { return "aiff" }
        if starts("fLaC") { return "flac" }
        if starts("caff") { return "caf" }
        if head.count >= 2, head[0] == 0xFF, head[1] & 0xE0 == 0xE0 {
            // Frame sync: layer bits 00 mean ADTS AAC, anything else MPEG audio.
            return (head[1] >> 1) & 0x03 == 0 ? "aac" : "mp3"
        }
        return nil
    }

    /// From the address, when the contents don't say (never a web page).
    static func guess(_ url: URL) -> String? {
        let ext = url.pathExtension.lowercased()
        return ["mp3", "m4a", "aac", "mp4", "wav", "aiff", "caf", "flac"].contains(ext) ? (ext == "mp4" ? "m4a" : ext) : nil
    }

    /// Whether the tape player can read it.
    static func opens(_ url: URL) -> Bool {
        guard let f = try? AVAudioFile(forReading: url) else { return false }
        return f.length > 0
    }

    /// Re-record onto AAC, for anything the tape player can't read as it came.
    static func dub(_ from: URL, to: URL) async -> Bool {
        let asset = AVURLAsset(url: from)
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else { return false }
        export.outputURL = to
        export.outputFileType = .m4a
        await export.export()
        return export.status == .completed && opens(to)
    }
}
