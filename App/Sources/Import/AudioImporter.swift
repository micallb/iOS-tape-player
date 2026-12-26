import AVFoundation
import MediaPlayer
import UIKit
import UniformTypeIdentifiers

/// What the user picked, before it becomes a tape in the editor.
struct TapeDraftSource {
    var title: String
    var artist: String
    var tracks: [TrackRef]
    var source: TapeSource
    var artwork: UIImage?
}

enum AudioImporter {
    static let audioTypes: [UTType] = [.audio, .mp3, .mpeg4Audio, .wav, .aiff]

    /// Copy files into the app and read their tags.
    @MainActor static func importFiles(_ urls: [URL], into library: TapeLibrary) async -> TapeDraftSource {
        var tracks: [TrackRef] = []
        var album: String?
        var albumArtist: String?
        var artwork: UIImage?
        let sorted = urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        for url in sorted {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let ext = url.pathExtension.isEmpty ? "m4a" : url.pathExtension
            let name = UUID().uuidString + "." + ext
            let dest = library.musicDir.appendingPathComponent(name)
            do {
                try FileManager.default.copyItem(at: url, to: dest)
            } catch {
                continue
            }
            let meta = await metadata(for: dest)
            let fallback = url.deletingPathExtension().lastPathComponent
            tracks.append(TrackRef(title: meta.title ?? cleanName(fallback), artist: meta.artist ?? "",
                                   duration: meta.duration, fileName: name))
            album = album ?? meta.album
            albumArtist = albumArtist ?? meta.artist
            artwork = artwork ?? meta.artwork
        }
        library.addLoose(tracks)
        return TapeDraftSource(title: album ?? (tracks.count == 1 ? tracks[0].title : "Mixtape"),
                               artist: albumArtist ?? "", tracks: tracks, source: .files, artwork: artwork)
    }

    /// Handle "Open in Spindle" / files dropped in the Documents folder.
    @MainActor static func adoptLooseDocuments(into library: TapeLibrary) async -> Int {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var found: [URL] = []
        for dir in [docs, docs.appendingPathComponent("Inbox")] {
            let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            found += items.filter { u in
                guard let t = UTType(filenameExtension: u.pathExtension) else { return false }
                return t.conforms(to: .audio)
            }
        }
        guard !found.isEmpty else { return 0 }
        let draft = await importFiles(found, into: library)
        for u in found { try? fm.removeItem(at: u) }
        return draft.tracks.count
    }

    private static func cleanName(_ s: String) -> String {
        // "03 - Song Name" → "Song Name"
        let trimmed = s.replacingOccurrences(of: "_", with: " ")
        if let r = trimmed.range(of: #"^\d{1,3}\s*[-.]?\s*"#, options: .regularExpression) {
            let rest = String(trimmed[r.upperBound...])
            return rest.isEmpty ? trimmed : rest
        }
        return trimmed
    }

    struct Meta {
        var title: String?
        var artist: String?
        var album: String?
        var artwork: UIImage?
        var duration: Double = 0
    }

    static func metadata(for url: URL) async -> Meta {
        var m = Meta()
        let asset = AVURLAsset(url: url)
        if let d = try? await asset.load(.duration) {
            m.duration = max(0, CMTimeGetSeconds(d))
        }
        if let f = try? AVAudioFile(forReading: url) {
            m.duration = Double(f.length) / f.processingFormat.sampleRate
        }
        guard let items = try? await asset.load(.commonMetadata) else { return m }
        for item in items {
            guard let key = item.commonKey else { continue }
            switch key {
            case .commonKeyTitle: m.title = try? await item.load(.stringValue)
            case .commonKeyArtist: m.artist = try? await item.load(.stringValue)
            case .commonKeyAlbumName: m.album = try? await item.load(.stringValue)
            case .commonKeyArtwork:
                if let data = try? await item.load(.dataValue) { m.artwork = UIImage(data: data) }
            default: break
            }
        }
        return m
    }
}

/// Access to the system music library (songs you own or downloaded from Apple Music).
enum MusicLibrary {
    /// Sideloaded apps run with whatever Info.plist they were built with; if the usage
    /// string is missing (some containers strip it) asking would crash, so check first.
    static var isUsable: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSAppleMusicUsageDescription") != nil
    }

    static func requestAccess() async -> Bool {
        guard isUsable else { return false }
        switch MPMediaLibrary.authorizationStatus() {
        case .authorized: return true
        case .notDetermined:
            return await withCheckedContinuation { cont in
                MPMediaLibrary.requestAuthorization { cont.resume(returning: $0 == .authorized) }
            }
        default: return false
        }
    }

    enum Access { case allowed, notAsked, denied, restricted, unavailable }

    /// Where the music library permission stands now.
    static var access: Access {
        guard isUsable else { return .unavailable }
        switch MPMediaLibrary.authorizationStatus() {
        case .authorized: return .allowed
        case .notDetermined: return .notAsked
        case .restricted: return .restricted
        default: return .denied
        }
    }

    /// Spindle's own page in the Settings app, where Media & Apple Music can be turned on.
    @MainActor static func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    struct Collection: Identifiable {
        let id: UInt64
        let title: String
        let artist: String
        let count: Int
        let items: [MPMediaItem]
        let artwork: MPMediaItemArtwork?
    }

    static func albums() -> [Collection] {
        guard isUsable, MPMediaLibrary.authorizationStatus() == .authorized else { return [] }
        return (MPMediaQuery.albums().collections ?? []).compactMap { c in
            guard let rep = c.representativeItem else { return nil }
            return Collection(id: c.persistentID, title: rep.albumTitle ?? "Untitled",
                              artist: rep.albumArtist ?? rep.artist ?? "", count: c.count,
                              items: c.items, artwork: rep.artwork)
        }
    }

    static func playlists() -> [Collection] {
        guard isUsable, MPMediaLibrary.authorizationStatus() == .authorized else { return [] }
        return (MPMediaQuery.playlists().collections ?? []).compactMap { c in
            guard let p = c as? MPMediaPlaylist, !c.items.isEmpty else { return nil }
            return Collection(id: p.persistentID, title: p.name ?? "Playlist", artist: "", count: c.count,
                              items: c.items, artwork: c.representativeItem?.artwork)
        }
    }

    /// A library song as it goes on a tape (with its catalogue ID, when it has one, so it
    /// can share a tape with songs streamed from Apple Music).
    static func track(_ item: MPMediaItem) -> TrackRef {
        let store = item.playbackStoreID
        return TrackRef(title: item.title ?? "Untitled", artist: item.artist ?? "",
                        duration: item.playbackDuration, persistentID: item.persistentID,
                        storeID: store.isEmpty || store == "0" ? nil : store)
    }

    /// Songs in the library whose title, artist or album matches.
    static func songs(matching term: String) -> [MPMediaItem] {
        let q = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, isUsable, MPMediaLibrary.authorizationStatus() == .authorized else { return [] }
        var seen = Set<UInt64>(), out: [MPMediaItem] = []
        for prop in [MPMediaItemPropertyTitle, MPMediaItemPropertyArtist, MPMediaItemPropertyAlbumTitle] {
            let query = MPMediaQuery.songs()
            query.addFilterPredicate(MPMediaPropertyPredicate(value: q, forProperty: prop, comparisonType: .contains))
            for item in query.items ?? [] where seen.insert(item.persistentID).inserted {
                out.append(item)
                if out.count >= 100 { return out }
            }
        }
        return out
    }

    static func draft(from c: Collection) -> TapeDraftSource {
        let tracks = c.items.map(track)
        return TapeDraftSource(title: c.title, artist: c.artist, tracks: tracks, source: .musicLibrary,
                               artwork: c.artwork?.image(at: CGSize(width: 600, height: 600)))
    }
}
