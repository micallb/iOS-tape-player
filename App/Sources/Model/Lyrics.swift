import AVFoundation
import MediaPlayer

/// Lyrics carried by the user's own songs: embedded in an imported file's tags, or
/// stored with a song synced to the music library. Spindle never fetches lyrics from
/// anywhere else, and never asks ChatGPT for them.
enum Lyrics {
    private static var cache: [UUID: String] = [:]
    private static var missing: Set<UUID> = []

    @MainActor
    static func text(for track: TrackRef, library: TapeLibrary) async -> String? {
        if let hit = cache[track.id] { return hit }
        if missing.contains(track.id) { return nil }
        var found: String?
        if let pid = track.persistentID, let item = SystemMusicBackend.item(for: pid) {
            if let l = clean(item.lyrics) {
                found = l
            } else if let url = item.assetURL {
                found = await fromAsset(url)
            }
        } else if let url = library.fileURL(for: track) {
            found = await fromAsset(url)
        }
        if let found { cache[track.id] = found } else { missing.insert(track.id) }
        return found
    }

    private static func fromAsset(_ url: URL) async -> String? {
        let asset = AVURLAsset(url: url)
        if let l = try? await asset.load(.lyrics), let l = clean(l) { return l }
        guard let items = try? await asset.load(.metadata) else { return nil }
        let ids: [AVMetadataIdentifier] = [.id3MetadataUnsynchronizedLyric, .iTunesMetadataLyrics]
        for item in items {
            let byID = item.identifier.map { ids.contains($0) } ?? false
            let byKey = (item.key as? String).map { ["LYRICS", "UNSYNCEDLYRICS", "USLT"].contains($0.uppercased()) } ?? false
            guard byID || byKey else { continue }
            if let s = try? await item.load(.stringValue), let l = clean(s) { return l }
        }
        return nil
    }

    private static func clean(_ s: String?) -> String? {
        guard let t = s?.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }
}
