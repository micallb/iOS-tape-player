import Foundation
import MediaPlayer
import StoreKit
import UIKit

/// The whole Apple Music catalogue, searched through Apple's public search service (no
/// developer key, so it works in a sideloaded build). Songs are played by their catalogue
/// IDs through the system music player, streaming with the listener's subscription.
enum AppleMusicCatalog {
    struct Album: Identifiable, Hashable {
        let id: Int
        let title: String
        let artist: String
        let trackCount: Int
        let year: String?
        let artworkURL: URL?
    }

    struct Song: Identifiable, Hashable {
        let id: Int
        let title: String
        let artist: String
        let album: String
        let albumID: Int
        let artworkURL: URL?
        var duration: Double = 180

        /// The song as it goes on a tape: streamed by its catalogue ID.
        var track: TrackRef {
            TrackRef(title: title, artist: artist, duration: duration, storeID: String(id))
        }
    }

    // MARK: storefront

    private static var storefrontCode: String?

    /// The listener's Apple Music country, so catalogue IDs are ones their account can play.
    @MainActor
    static func storefront() async -> String {
        if let storefrontCode { return storefrontCode }
        var code: String?
        if MusicLibrary.isUsable, SKCloudServiceController.authorizationStatus() == .authorized {
            code = await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
                SKCloudServiceController().requestStorefrontCountryCode { c, _ in cont.resume(returning: c) }
            }
        }
        let resolved = (code ?? Locale.current.region?.identifier ?? "us").lowercased()
        if code != nil { storefrontCode = resolved }
        return resolved
    }

    /// Whether this phone's account can stream from the catalogue (nil: couldn't tell).
    @MainActor
    static func canStream() async -> Bool? {
        guard MusicLibrary.isUsable, SKCloudServiceController.authorizationStatus() == .authorized else { return nil }
        return await withCheckedContinuation { (cont: CheckedContinuation<Bool?, Never>) in
            SKCloudServiceController().requestCapabilities { caps, error in
                cont.resume(returning: error == nil ? caps.contains(.musicCatalogPlayback) : nil)
            }
        }
    }

    // MARK: search

    private struct Response: Decodable { let results: [Item] }
    private struct Item: Decodable {
        let wrapperType: String?
        let kind: String?
        let collectionId: Int?
        let trackId: Int?
        let collectionName: String?
        let trackName: String?
        let artistName: String?
        let collectionArtistName: String?
        let trackCount: Int?
        let trackTimeMillis: Double?
        let discNumber: Int?
        let trackNumber: Int?
        let releaseDate: String?
        let artworkUrl100: String?
        let isStreamable: Bool?
    }

    private static func get(_ path: String, _ query: [String: String]) async -> [Item] {
        var c = URLComponents(string: "https://itunes.apple.com/" + path)
        c?.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = c?.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        guard let reply = try? await URLSession.shared.data(for: req),
              (reply.1 as? HTTPURLResponse)?.statusCode == 200,
              let r = try? JSONDecoder().decode(Response.self, from: reply.0) else { return [] }
        return r.results
    }

    private static func art(_ s: String?, size: Int) -> URL? {
        guard let s else { return nil }
        return URL(string: s.replacingOccurrences(of: "100x100bb", with: "\(size)x\(size)bb"))
    }

    @MainActor
    static func search(_ term: String) async -> (albums: [Album], songs: [Song]) {
        let q = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return ([], []) }
        let country = await storefront()
        async let a = get("search", ["term": q, "media": "music", "entity": "album", "limit": "25", "country": country])
        async let s = get("search", ["term": q, "media": "music", "entity": "song", "limit": "25", "country": country])
        let albumItems = await a, songItems = await s
        let albums = albumItems.compactMap { i -> Album? in
            guard let id = i.collectionId, let title = i.collectionName else { return nil }
            return Album(id: id, title: title, artist: i.artistName ?? "", trackCount: i.trackCount ?? 0,
                         year: i.releaseDate.map { String($0.prefix(4)) }, artworkURL: art(i.artworkUrl100, size: 120))
        }
        let songs = songItems.compactMap { i -> Song? in
            guard let id = i.trackId, let title = i.trackName, let album = i.collectionId else { return nil }
            return Song(id: id, title: title, artist: i.artistName ?? "", album: i.collectionName ?? "",
                        albumID: album, artworkURL: art(i.artworkUrl100, size: 120),
                        duration: max(1, (i.trackTimeMillis ?? 180_000) / 1000))
        }
        return (albums, songs)
    }

    /// Just songs, more of them: for picking a mixtape.
    @MainActor
    static func searchSongs(_ term: String) async -> [Song] {
        let q = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let country = await storefront()
        return await get("search", ["term": q, "media": "music", "entity": "song", "limit": "50", "country": country])
            .compactMap { i -> Song? in
                guard let id = i.trackId, let title = i.trackName, let album = i.collectionId else { return nil }
                return Song(id: id, title: title, artist: i.artistName ?? "", album: i.collectionName ?? "",
                            albumID: album, artworkURL: art(i.artworkUrl100, size: 120),
                            duration: max(1, (i.trackTimeMillis ?? 180_000) / 1000))
            }
    }

    /// Everything needed to record an album onto a tape: its songs in order and its cover.
    @MainActor
    static func album(_ id: Int) async -> TapeDraftSource? {
        let country = await storefront()
        let items = await get("lookup", ["id": String(id), "entity": "song", "limit": "200", "country": country])
        guard let info = items.first(where: { $0.wrapperType == "collection" }) else { return nil }
        let songs = items
            .filter { $0.wrapperType == "track" && ($0.kind ?? "song") == "song" && $0.trackId != nil }
            .sorted { ($0.discNumber ?? 1, $0.trackNumber ?? 0) < ($1.discNumber ?? 1, $1.trackNumber ?? 0) }
        guard !songs.isEmpty else { return nil }
        let tracks = songs.map { i in
            TrackRef(title: i.trackName ?? "Untitled", artist: i.artistName ?? "",
                     duration: max(1, (i.trackTimeMillis ?? 180_000) / 1000),
                     storeID: i.trackId.map(String.init))
        }
        var artwork: UIImage?
        if let url = art(info.artworkUrl100, size: 1000),
           let reply = try? await URLSession.shared.data(from: url) {
            artwork = UIImage(data: reply.0)
        }
        return TapeDraftSource(title: info.collectionName ?? "Untitled",
                               artist: info.collectionArtistName ?? info.artistName ?? "",
                               tracks: tracks, source: .musicLibrary, artwork: artwork)
    }
}

extension Notification.Name {
    /// Posted with a sentence for the listener when Apple Music won't play a tape.
    static let appleMusicProblem = Notification.Name("SpindleAppleMusicProblem")
}
