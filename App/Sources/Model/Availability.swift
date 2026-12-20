import Foundation
import MediaPlayer
import Network
import Observation
import QuartzCore

/// What a tape needs in order to play. These are separate facts, not one state: a tape
/// can hold files Spindle keeps and Apple Music songs at once, and a song in your
/// library isn't necessarily on the phone.
struct TapeAvailability: Equatable {
    /// Songs that are audio files Spindle keeps on the phone (imported, or podcast
    /// episodes recorded off the air).
    var files = 0
    /// Of those, files that aren't there any more.
    var filesMissing = 0
    /// Its Apple Music and music library songs, as the library reports them.
    var music = OfflineMusic.Status()

    /// Audio stored on this phone by Spindle itself.
    var hasLocalAudio: Bool { files > filesMissing }
    /// Apple Music or library songs on it at all.
    var hasMusic: Bool { music.isMusic }
    /// Every Apple Music song on it is in your library.
    var inLibrary: Bool { music.isMusic && !music.unknown && music.notInLibrary == 0 }
    /// Some, not all, of its Apple Music songs are in your library.
    var partlyInLibrary: Bool { music.isMusic && !music.unknown && music.inLibrary > 0 && music.notInLibrary > 0 }
    /// Songs that can only play with a connection, as far as can be told. Songs the
    /// library can't be asked about count: nothing is claimed that can't be checked.
    var needsConnection: Int { music.unknown ? music.total : music.total - music.downloaded }
    /// Plays all the way through with no connection.
    var playsOffline: Bool { needsConnection == 0 }
    /// Nothing on it is on the phone: it only streams.
    var streamingOnly: Bool { music.isMusic && !music.unknown && music.downloaded == 0 && files == 0 }
    /// Whether it plays offline couldn't be checked (no permission to see the library).
    var unknown: Bool { music.unknown }
}

/// Whether the phone is online, and what each tape needs to play. Watched by the tape
/// views so a tape that can't play without a connection is dimmed the moment the
/// connection goes, and brightens again when it comes back.
@Observable
final class Availability {
    static let shared = Availability()

    /// The phone can reach the internet (assumed until the system says otherwise).
    private(set) var online = true
    /// Each tape's needs, from the last look.
    private(set) var tapes: [UUID: TapeAvailability] = [:]

    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private weak var library: TapeLibrary?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var watchingLibrary = false
    @ObservationIgnored private var running = false
    @ObservationIgnored private var again = false
    @ObservationIgnored private var lastRun: CFTimeInterval = 0
    @ObservationIgnored private var pathToken = 0

    /// Start watching the connection and the music library (once; later calls refresh).
    func start(_ library: TapeLibrary) {
        self.library = library
        guard !started else { refresh(); return }
        started = true
        monitor.pathUpdateHandler = { [weak self] path in
            let up = path.status == .satisfied
            DispatchQueue.main.async { self?.pathChanged(up) }
        }
        monitor.start(queue: DispatchQueue(label: "spindle.connectivity", qos: .utility))
        NotificationCenter.default.addObserver(forName: .MPMediaLibraryDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        refresh()
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "shelfOffline") { setOnline(false) }
        #endif
    }

    /// The connection came or went. Going offline waits a moment, so the handover from
    /// Wi-Fi to cellular doesn't flicker every tape; coming back is shown at once.
    private func pathChanged(_ up: Bool) {
        pathToken += 1
        let token = pathToken
        if up {
            setOnline(true)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard let self, self.pathToken == token else { return }
                self.setOnline(false)
            }
        }
    }

    private func setOnline(_ up: Bool) {
        #if DEBUG
        let up = UserDefaults.standard.bool(forKey: "shelfOffline") ? false : up
        #endif
        guard up != online else { return }
        online = up
        NotificationCenter.default.post(name: .connectivityChanged, object: up)
        refresh()
    }

    /// What a tape needs, if it has been looked at yet.
    func status(of tape: Tape) -> TapeAvailability? { tapes[tape.id] }

    /// Can't play right now: offline, and something on it needs a connection (or it
    /// couldn't be checked, so it can't be promised to play).
    func isUnavailable(_ tape: Tape) -> Bool {
        guard !online else { return false }
        if let s = tapes[tape.id] { return !s.playsOffline }
        return OfflineMusic.applies(to: tape)
    }

    /// Look at every tape again: which files are there, which songs are in the library
    /// and downloaded. Calls close together are folded into one.
    func refresh() {
        guard let library else { return }
        if running { again = true; return }
        let now = CACurrentMediaTime()
        // The library sends a change for every song while an album downloads.
        if now - lastRun < 2 {
            running = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2 - (now - lastRun)) { [weak self] in
                guard let self else { return }
                self.running = false
                self.again = false
                self.refresh()
            }
            return
        }
        running = true
        lastRun = now
        if !watchingLibrary, OfflineMusic.authorised {
            watchingLibrary = true
            MPMediaLibrary.default().beginGeneratingLibraryChangeNotifications()
        }
        let all = library.tapes
        let dir = library.musicDir
        Task { @MainActor [weak self] in
            async let music = OfflineMusic.statuses(all)
            async let files = Task.detached(priority: .utility) { Availability.files(all, in: dir) }.value
            let (m, f) = await (music, files)
            guard let self else { return }
            var out: [UUID: TapeAvailability] = [:]
            for t in all {
                var a = f[t.id] ?? TapeAvailability()
                a.music = m[t.id] ?? OfflineMusic.Status()
                out[t.id] = a
            }
            if out != self.tapes { self.tapes = out }
            self.running = false
            if self.again {
                self.again = false
                self.refresh()
            }
        }
    }

    private static func files(_ tapes: [Tape], in dir: URL) -> [UUID: TapeAvailability] {
        let fm = FileManager.default
        var out: [UUID: TapeAvailability] = [:]
        for t in tapes {
            var a = TapeAvailability()
            for track in t.allTracks {
                guard let name = track.fileName else { continue }
                a.files += 1
                if !fm.fileExists(atPath: dir.appendingPathComponent(name).path) { a.filesMissing += 1 }
            }
            out[t.id] = a
        }
        return out
    }

    /// Changes worth looking again for: tapes added or removed, songs changed.
    static func signature(_ tapes: [Tape]) -> Int {
        var h = Hasher()
        for t in tapes {
            h.combine(t.id)
            for track in t.allTracks {
                h.combine(track.fileName)
                h.combine(track.persistentID)
                h.combine(track.storeID)
            }
        }
        return h.finalize()
    }
}

extension Notification.Name {
    /// The phone went online (object true) or offline (false).
    static let connectivityChanged = Notification.Name("SpindleConnectivityChanged")
}
