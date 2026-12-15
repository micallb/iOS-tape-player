import SwiftUI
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
        var rating: Rating = .plain
    }

    struct Artist: Identifiable, Hashable {
        let id: Int
        let name: String
        let genre: String?
    }

    /// What a search looks for, like the row of choices along the top of Apple Music's search.
    enum Scope: String, CaseIterable, Identifiable {
        case top, artists, albums, songs
        var id: String { rawValue }
        var name: String {
            switch self {
            case .top: "Top Results"
            case .artists: "Artists"
            case .albums: "Albums"
            case .songs: "Songs"
            }
        }
    }

    struct Results {
        var artists: [Artist] = []
        var albums: [Album] = []
        var songs: [Song] = []
        var isEmpty: Bool { artists.isEmpty && albums.isEmpty && songs.isEmpty }
    }

    struct Song: Identifiable, Hashable {
        let id: Int
        let title: String
        let artist: String
        let album: String
        let albumID: Int
        let artworkURL: URL?
        var duration: Double = 180
        var rating: Rating = .plain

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
        let artistId: Int?
        let artistType: String?
        let primaryGenreName: String?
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
        let collectionExplicitness: String?
        let trackExplicitness: String?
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
    static func search(_ term: String, scope: Scope = .top, prefer: VersionPreference = .explicit) async -> Results {
        let q = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return Results() }
        let country = await storefront()
        // Top results asks for a few of everything; a scope asks for plenty of one kind.
        let top = scope == .top
        async let ar = find(q, "musicArtist", top ? 4 : 30, country, on: top || scope == .artists)
        async let al = find(q, "album", top ? 25 : 60, country, on: top || scope == .albums)
        async let so = find(q, "song", top ? 25 : 60, country, on: top || scope == .songs)
        let artistItems = await ar, albumItems = await al, songItems = await so
        var r = Results()
        r.artists = artistItems.compactMap { i in
            guard let id = i.artistId, let name = i.artistName else { return nil }
            return Artist(id: id, name: name, genre: i.primaryGenreName)
        }
        r.albums = choose(albumItems.compactMap(albumItem), prefer, key: albumKey)
        r.songs = choose(songItems.compactMap(song), prefer,
                         key: { "\(plainTitle($0.title))|\($0.artist.lowercased())|\(plainTitle($0.album))" })
        if scope == .top {
            r.albums = Array(r.albums.prefix(8))
            r.songs = Array(r.songs.prefix(8))
        }
        return r
    }

    private static func find(_ q: String, _ entity: String, _ limit: Int, _ country: String, on: Bool) async -> [Item] {
        guard on else { return [] }
        return await get("search", ["term": q, "media": "music", "entity": entity, "limit": String(limit), "country": country])
    }

    /// Everything an artist has out, newest first.
    @MainActor
    static func albums(byArtist id: Int, prefer: VersionPreference = .explicit) async -> [Album] {
        let country = await storefront()
        let items = await get("lookup", ["id": String(id), "entity": "album", "limit": "200", "country": country])
        let albums = items
            .filter { $0.wrapperType == "collection" }
            .sorted { ($0.releaseDate ?? "") > ($1.releaseDate ?? "") }
            .compactMap(albumItem)
        return choose(albums, prefer, key: albumKey)
    }

    private static func albumItem(_ i: Item) -> Album? {
        guard let id = i.collectionId, let title = i.collectionName else { return nil }
        return Album(id: id, title: title, artist: i.artistName ?? "", trackCount: i.trackCount ?? 0,
                     year: i.releaseDate.map { String($0.prefix(4)) }, artworkURL: art(i.artworkUrl100, size: 120),
                     rating: Rating(i.collectionExplicitness))
    }

    private static func albumKey(_ a: Album) -> String { "\(plainTitle(a.title))|\(a.artist.lowercased())" }

    private static func song(_ i: Item) -> Song? {
        guard let id = i.trackId, let title = i.trackName, let album = i.collectionId else { return nil }
        return Song(id: id, title: title, artist: i.artistName ?? "", album: i.collectionName ?? "",
                    albumID: album, artworkURL: art(i.artworkUrl100, size: 120),
                    duration: max(1, (i.trackTimeMillis ?? 180_000) / 1000),
                    rating: Rating(i.trackExplicitness))
    }

    /// Explicit and clean editions of the same record come back side by side: keep the one
    /// you prefer where there's a choice (or both, each marked, to pick yourself).
    private static func choose<T>(_ items: [T], _ prefer: VersionPreference, key: (T) -> String) -> [T]
        where T: Identifiable, T: RatedItem {
        guard prefer != .both else { return items }
        var ratings: [String: Set<Rating>] = [:]
        for i in items { ratings[key(i), default: []].insert(i.rating) }
        return items.filter { i in
            let here = ratings[key(i)] ?? []
            switch prefer {
            case .explicit: return !(i.rating == .clean && here.contains(.explicit))
            case .clean: return !(i.rating == .explicit && here.contains(.clean))
            case .both: return true
            }
        }
    }

    /// A title without the "(Clean)" or "[Explicit]" some editions carry.
    private static func plainTitle(_ s: String) -> String {
        s.lowercased()
            .replacingOccurrences(of: #"\s*[\(\[](clean|explicit|clean version|explicit version)[\)\]]"#, with: "",
                                  options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// Just songs, more of them: for picking a mixtape.
    @MainActor
    static func searchSongs(_ term: String, prefer: VersionPreference = .explicit) async -> [Song] {
        let q = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let country = await storefront()
        let songs = await get("search", ["term": q, "media": "music", "entity": "song", "limit": "50", "country": country])
            .compactMap(song)
        return choose(songs, prefer, key: { "\(plainTitle($0.title))|\($0.artist.lowercased())|\(plainTitle($0.album))" })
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

/// Whether a record is the explicit edition, the cleaned-up one, or has nothing to clean.
enum Rating: Hashable {
    case explicit, clean, plain
    init(_ s: String?) {
        switch s {
        case "explicit": self = .explicit
        case "cleaned": self = .clean
        default: self = .plain
        }
    }
}

protocol RatedItem { var rating: Rating { get } }
extension AppleMusicCatalog.Album: RatedItem {}
extension AppleMusicCatalog.Song: RatedItem {}

/// The little mark Apple Music puts beside an edition: E for explicit, CLEAN for clean.
struct RatingBadge: View {
    let rating: Rating
    var body: some View {
        switch rating {
        case .explicit:
            Image(systemName: "e.square.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Explicit")
        case .clean:
            Text("CLEAN")
                .font(.system(size: 8, weight: .heavy))
                .padding(.horizontal, 3).padding(.vertical, 1.5)
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(.secondary, lineWidth: 0.8))
                .foregroundStyle(.secondary)
                .accessibilityLabel("Clean version")
        case .plain:
            EmptyView()
        }
    }
}

extension Notification.Name {
    /// Posted with a sentence for the listener when Apple Music won't play a tape.
    static let appleMusicProblem = Notification.Name("SpindleAppleMusicProblem")
}
