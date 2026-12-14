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
    }

    /// Only tapes with Apple Music or library songs on them.
    static func applies(to tape: Tape) -> Bool {
        tape.allTracks.contains { $0.isLibraryItem }
    }

    private static var authorised: Bool {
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
        let tracks = tape.allTracks.filter { $0.isLibraryItem }
        var s = Status(total: tracks.count)
        guard !tracks.isEmpty else { return s }
        guard authorised else { s.unknown = true; return s }
        return await Task.detached(priority: .utility) {
            let idx = index()
            var s = Status(total: tracks.count)
            for t in tracks {
                if let item = find(t, in: idx) {
                    if !item.isCloudItem { s.downloaded += 1 }
                } else {
                    s.notInLibrary += 1
                }
            }
            return s
        }.value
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

/// On a tape's details: whether its Apple Music songs will play with no signal, and
/// what to do about it when they won't.
struct OfflineMusicBadge: View {
    let tape: Tape
    @Environment(\.scenePhase) private var phase
    @State private var status: OfflineMusic.Status?
    @State private var working = false

    var body: some View {
        Group {
            if let s = status, s.isMusic {
                HStack(spacing: 8) {
                    Image(systemName: s.isOffline ? "arrow.down.circle.fill" : "icloud")
                        .foregroundStyle(s.isOffline ? Color.green : Color.white.opacity(0.6))
                    Text(text(s))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                    if !s.isOffline {
                        if s.notInLibrary > 0 && tape.allTracks.contains(where: { $0.storeID != nil }) {
                            Button {
                                act { _ = await OfflineMusic.keep(tape) }
                            } label: { Text("Add to library") }
                        } else {
                            Button {
                                act { await OfflineMusic.openInMusic(tape) }
                            } label: { Text("Download in Music") }
                        }
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .tint(.white)
                .disabled(working)
                .accessibilityElement(children: .combine)
            }
        }
        .task(id: tape.id) { await refresh() }
        .onChange(of: phase) { _, p in if p == .active { Task { await refresh() } } }
        // While songs are coming down, keep the count moving.
        .task(id: status?.isOffline == false ? tape.id : nil) {
            while !Task.isCancelled, status?.isOffline == false {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                await refresh()
            }
        }
    }

    private func text(_ s: OfflineMusic.Status) -> String {
        if s.unknown { return "Apple Music · allow Spindle your library to check it's on this iPhone" }
        if s.isOffline { return "On this iPhone · plays with no signal" }
        if s.notInLibrary > 0 { return "\(s.notInLibrary) of \(s.total) songs aren't in your library yet" }
        return "\(s.total - s.downloaded) of \(s.total) songs need a connection"
    }

    private func act(_ work: @escaping () async -> Void) {
        working = true
        Task { @MainActor in
            await work()
            await refresh()
            working = false
        }
    }

    @MainActor private func refresh() async {
        guard OfflineMusic.applies(to: tape) else { status = nil; return }
        status = await OfflineMusic.status(tape)
    }
}
