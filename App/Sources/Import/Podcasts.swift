import AVFoundation
import Foundation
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
        let ext = ["mp3", "m4a", "aac", "mp4", "wav", "aiff"].contains(episode.audioURL.pathExtension.lowercased())
            ? episode.audioURL.pathExtension.lowercased() : "mp3"
        let name = UUID().uuidString + "." + ext
        let dest = library.musicDir.appendingPathComponent(name)
        try FileManager.default.moveItem(at: file, to: dest)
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
