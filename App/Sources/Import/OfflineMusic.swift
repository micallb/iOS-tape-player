import MediaPlayer
import SwiftUI
import UIKit

/// Apple Music songs on a tape, kept for listening with no signal. Spindle can't hold
/// Apple Music's audio itself (only the Music app can), so it does the next best thing:
/// it adds the tape's songs to your library, where the Music app's Automatic Downloads
/// saves them onto the phone, and it checks which of them are on the phone yet.
enum OfflineMusic {
    struct Status: Equatable {
        /// Songs on the tape from Apple Music or the music library.
        var total = 0
        /// Of those, on this phone.
        var downloaded = 0
        /// Not in your library at all yet.
        var notInLibrary = 0
        /// Couldn't look (no permission to see the library).
        var unknown = false

        var isMusic: Bool { total > 0 }
        var isOffline: Bool { total > 0 && downloaded == total && !unknown }
        /// In your library (whether or not downloaded yet).
        var inLibrary: Int { unknown ? 0 : total - notInLibrary }
    }

    /// Only tapes with Apple Music or library songs on them.
    static func applies(to tape: Tape) -> Bool {
        tape.allTracks.contains { $0.isLibraryItem }
    }

    static var authorised: Bool {
        MusicLibrary.isUsable && MPMediaLibrary.authorizationStatus() == .authorized
    }

    /// The library's songs, by persistent ID and by catalogue ID.
    private static func index() -> (byID: [UInt64: MPMediaItem], byStore: [String: MPMediaItem]) {
        var byID: [UInt64: MPMediaItem] = [:], byStore: [String: MPMediaItem] = [:]
        for item in MPMediaQuery.songs().items ?? [] {
            byID[item.persistentID] = item
            let s = item.playbackStoreID
            if !s.isEmpty, s != "0" { byStore[s] = item }
        }
        return (byID, byStore)
    }

    private static func find(_ t: TrackRef, in idx: (byID: [UInt64: MPMediaItem], byStore: [String: MPMediaItem])) -> MPMediaItem? {
        if let p = t.persistentID, let item = idx.byID[p] { return item }
        if let s = t.storeID, let item = idx.byStore[s] { return item }
        return nil
    }

    /// How much of the tape is on the phone.
    static func status(_ tape: Tape) async -> Status {
        await statuses([tape])[tape.id] ?? Status()
    }

    /// How much of each tape is on the phone, from one look through the library.
    static func statuses(_ tapes: [Tape]) async -> [UUID: Status] {
        let wanted = tapes.filter { applies(to: $0) }
        guard authorised else {
            return Dictionary(wanted.map { t in
                (t.id, Status(total: t.allTracks.filter(\.isLibraryItem).count, unknown: true))
            }, uniquingKeysWith: { a, _ in a })
        }
        return await Task.detached(priority: .utility) {
            let idx = index()
            // Remember which catalogue songs have a copy on the phone, so the player can
            // play that copy instead of streaming it.
            var copies: [String: UInt64] = [:]
            for (store, item) in idx.byStore where !item.isCloudItem { copies[store] = item.persistentID }
            localCopies.withLock { $0 = copies }
            var out: [UUID: Status] = [:]
            for tape in wanted {
                let tracks = tape.allTracks.filter { $0.isLibraryItem }
                var s = Status(total: tracks.count)
                for t in tracks {
                    if let item = find(t, in: idx) {
                        if !item.isCloudItem { s.downloaded += 1 }
                    } else {
                        s.notInLibrary += 1
                    }
                }
                out[tape.id] = s
            }
            return out
        }.value
    }

    /// Catalogue songs (by store ID) downloaded to the phone, as library items.
    private static let localCopies = LockedValue<[String: UInt64]>([:])

    /// The library item holding a downloaded copy of a catalogue song, if there is one.
    static func localCopy(of storeID: String) -> UInt64? {
        localCopies.withLock { $0[storeID] }
    }

    /// Put the tape's catalogue songs in your library (where Automatic Downloads, if it's
    /// on, saves them to the phone). Returns how many were added.
    @discardableResult
    static func keep(_ tape: Tape) async -> Int {
        let tracks = tape.allTracks.filter { $0.storeID != nil }
        guard !tracks.isEmpty, await MusicLibrary.requestAccess() else { return 0 }
        let idx = await Task.detached(priority: .utility) { index() }.value
        var added = 0
        for t in tracks where find(t, in: idx) == nil {
            guard let id = t.storeID, !id.isEmpty else { continue }
            let ok: Bool = await withCheckedContinuation { cont in
                MPMediaLibrary.default().addItem(withProductID: id) { entities, error in
                    cont.resume(returning: error == nil && !entities.isEmpty)
                }
            }
            if ok { added += 1 }
        }
        return added
    }

    /// Open the tape's first song that isn't on the phone yet in the Music app (on its
    /// album, where the download button is).
    @MainActor
    static func openInMusic(_ tape: Tape) async {
        let idx: (byID: [UInt64: MPMediaItem], byStore: [String: MPMediaItem])? =
            authorised ? await Task.detached(priority: .utility) { index() }.value : nil
        let waiting = tape.allTracks.first { t in
            guard t.isLibraryItem else { return false }
            guard let idx, let item = find(t, in: idx) else { return true }
            return item.isCloudItem
        }
        var store: String? = waiting?.storeID
        if store == nil, let waiting, let idx, let item = find(waiting, in: idx) { store = item.playbackStoreID }
        let country = await AppleMusicCatalog.storefront()
        var target = URL(string: "music://")!
        if let store, !store.isEmpty, store != "0" {
            target = URL(string: "https://music.apple.com/\(country)/song/\(store)")!
            // The album page is the one with the download button.
            if let album = await albumID(of: store, country: country) {
                target = URL(string: "https://music.apple.com/\(country)/album/\(album)?i=\(store)")!
            }
        }
        _ = await UIApplication.shared.open(target)
    }

    private struct Lookup: Decodable { let results: [Item] }
    private struct Item: Decodable { let collectionId: Int? }

    private static func albumID(of song: String, country: String) async -> Int? {
        guard let url = URL(string: "https://itunes.apple.com/lookup?id=\(song)&country=\(country)"),
              let reply = try? await URLSession.shared.data(from: url),
              let r = try? JSONDecoder().decode(Lookup.self, from: reply.0) else { return nil }
        return r.results.lazy.compactMap { $0.collectionId }.first
    }
}

/// A value shared between threads behind a lock.
final class LockedValue<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()
    init(_ value: Value) { self.value = value }
    func withLock<T>(_ body: (inout Value) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}
