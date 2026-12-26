import Foundation
import MusicKit

/// A shared Apple Music playlist through MusicKit, Apple's own way to read one: its name,
/// who made it, its cover and every song in order. Used by the App Store build. It needs
/// MusicKit switched on for the App ID (docs/APP_STORE.md) and the listener's permission.
enum AppleMusicPlaylist {
    @MainActor
    static func load(_ link: URL) async -> SharedMusic? {
        guard let id = playlistID(link), await MusicLibrary.requestAccess(),
              await MusicAuthorization.request() == .authorized else { return nil }
        do {
            let request = MusicCatalogResourceRequest<MusicKit.Playlist>(matching: \.id, equalTo: MusicItemID(id))
            guard let found = try await request.response().items.first else { return nil }
            let playlist = try await found.with([.tracks])
            var tracks: [TrackRef] = []
            var batch = playlist.tracks
            while let songs = batch {
                tracks += songs.compactMap(ref)
                batch = songs.hasNextBatch ? try await songs.nextBatch() : nil
            }
            guard !tracks.isEmpty else { return nil }
            let art = await AppleMusicCatalog.artwork(playlist.artwork?.url(width: 600, height: 600))
            return SharedMusic(kind: .playlist, title: playlist.name, byline: playlist.curatorName ?? "",
                               tracks: tracks, artwork: art)
        } catch {
            return nil
        }
    }

    /// "pl.u-abc123" from https://music.apple.com/us/playlist/name/pl.u-abc123.
    static func playlistID(_ link: URL) -> String? {
        let last = link.lastPathComponent
        return last.hasPrefix("pl.") ? last : nil
    }

    /// A song that can be played, as it goes on a tape. Music videos are left out.
    private static func ref(_ track: MusicKit.Track) -> TrackRef? {
        guard case .song(let song) = track, song.playParameters != nil else { return nil }
        return TrackRef(title: song.title, artist: song.artistName, duration: song.duration ?? 0, storeID: song.id.rawValue)
    }
}
