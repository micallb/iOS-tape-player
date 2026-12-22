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
        var artistID: Int?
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
        var artistID: Int?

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
        let (albums, songs) = await withExplicitTwins(albums: albumItems.compactMap(albumItem),
                                                      songs: songItems.compactMap(song), country: country)
        r.albums = choose(albums, prefer, key: albumKey)
        r.songs = choose(songs, prefer, key: songKey)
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
                     rating: Rating(i.collectionExplicitness), artistID: i.artistId)
    }

    private static func songKey(_ s: Song) -> String {
        "\(plainTitle(s.title))|\(s.artist.lowercased())|\(plainTitle(s.album))"
    }

    /// Apple's search service only hands back the clean edition of a record that has
    /// both; the explicit one is still in the catalogue, under its artist. Find each clean
    /// result's explicit twin and put it alongside, so the Versions setting can choose.
    private static func withExplicitTwins(albums: [Album], songs: [Song], country: String) async -> ([Album], [Song]) {
        let cleanAlbums = albums.filter { $0.rating == .clean }
        let cleanSongs = songs.filter { $0.rating == .clean }
        guard !cleanAlbums.isEmpty || !cleanSongs.isEmpty else { return (albums, songs) }
        var artists: [Int] = []
        for id in (cleanAlbums.map(\.artistID) + cleanSongs.map(\.artistID)).compactMap({ $0 }) where !artists.contains(id) {
            artists.append(id)
        }
        guard !artists.isEmpty else { return (albums, songs) }
        let catalogue = await get("lookup", ["id": artists.prefix(8).map(String.init).joined(separator: ","),
                                             "entity": "album", "limit": "200", "country": country])
        func key(_ artist: Int?, _ title: String) -> String { "\(artist ?? 0)|\(plainTitle(title))" }
        var explicitAlbums: [String: Album] = [:]
        for i in catalogue where i.wrapperType == "collection" && i.collectionExplicitness == "explicit" {
            if let a = albumItem(i), explicitAlbums[key(a.artistID, a.title)] == nil { explicitAlbums[key(a.artistID, a.title)] = a }
        }
        guard !explicitAlbums.isEmpty else { return (albums, songs) }

        var outAlbums: [Album] = []
        var seen = Set(albums.map(\.id))
        for a in albums {
            if a.rating == .clean, let twin = explicitAlbums[key(a.artistID, a.title)], !seen.contains(twin.id) {
                seen.insert(twin.id)
                outAlbums.append(twin)
            }
            outAlbums.append(a)
        }

        // Songs: the same song on the explicit edition of its album.
        let twinAlbumIDs = Array(Set(cleanSongs.compactMap { explicitAlbums[key($0.artistID, $0.album)]?.id })).prefix(10)
        guard !twinAlbumIDs.isEmpty else { return (outAlbums, songs) }
        let tracks = await get("lookup", ["id": twinAlbumIDs.map(String.init).joined(separator: ","),
                                          "entity": "song", "limit": "200", "country": country])
        var explicitSongs: [String: Song] = [:]
        for i in tracks where i.wrapperType == "track" {
            if let s = song(i) { explicitSongs["\(s.albumID)|\(plainTitle(s.title))"] = s }
        }
        var outSongs: [Song] = []
        var seenSongs = Set(songs.map(\.id))
        for s in songs {
            if s.rating == .clean, let album = explicitAlbums[key(s.artistID, s.album)],
               let twin = explicitSongs["\(album.id)|\(plainTitle(s.title))"], !seenSongs.contains(twin.id) {
                seenSongs.insert(twin.id)
                outSongs.append(twin)
            }
            outSongs.append(s)
        }
        return (outAlbums, outSongs)
    }

    private static func albumKey(_ a: Album) -> String { "\(plainTitle(a.title))|\(a.artist.lowercased())" }

    private static func song(_ i: Item) -> Song? {
        guard let id = i.trackId, let title = i.trackName, let album = i.collectionId else { return nil }
        return Song(id: id, title: title, artist: i.artistName ?? "", album: i.collectionName ?? "",
                    albumID: album, artworkURL: art(i.artworkUrl100, size: 120),
                    duration: max(1, (i.trackTimeMillis ?? 180_000) / 1000),
                    rating: Rating(i.trackExplicitness), artistID: i.artistId)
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
        let found = await get("search", ["term": q, "media": "music", "entity": "song", "limit": "50", "country": country])
            .compactMap(song)
        let (_, songs) = await withExplicitTwins(albums: [], songs: found, country: country)
        return choose(songs, prefer, key: songKey)
    }

    /// Songs by their catalogue IDs, in the order given (any the store doesn't have here
    /// are left out). Asked in batches, so a long playlist is a few requests.
    @MainActor
    static func songs(ids: [Int]) async -> [Song] {
        guard !ids.isEmpty else { return [] }
        let country = await storefront()
        var found: [Int: Song] = [:]
        var start = 0
        while start < ids.count {
            let batch = ids[start..<min(ids.count, start + 150)]
            let items = await get("lookup", ["id": batch.map(String.init).joined(separator: ","), "country": country])
            for i in items where i.wrapperType == "track" && (i.kind ?? "song") == "song" {
                if let s = song(i) { found[s.id] = s }
            }
            start += 150
        }
        return ids.compactMap { found[$0] }
    }

    /// An artist's name and songs (as many as the store gives, up to `limit`).
    @MainActor
    static func artistSongs(_ id: Int, limit: Int = 150) async -> (name: String, songs: [Song]) {
        let country = await storefront()
        let items = await get("lookup", ["id": String(id), "entity": "song", "limit": String(limit), "country": country])
        let name = items.first(where: { $0.wrapperType == "artist" })?.artistName ?? items.first?.artistName ?? ""
        var seen = Set<String>()
        let songs = items
            .filter { $0.wrapperType == "track" && ($0.kind ?? "song") == "song" }
            .compactMap(song)
            // The same song on several releases (single, album, deluxe): once.
            .filter { seen.insert(plainTitle($0.title)).inserted }
        return (name, songs)
    }

    /// A picture from the store at a usable size, for a cover.
    static func artwork(_ url: URL?) async -> UIImage? {
        guard let url, let reply = try? await URLSession.shared.data(from: url) else { return nil }
        return UIImage(data: reply.0)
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
    /// The tape in the deck was tapped: say how to take it out.
    static let tapeHint = Notification.Name("SpindleTapeHint")
}
