import MediaPlayer
import QuartzCore

/// Plays songs from the user's music library, or streams them from the Apple Music
/// catalogue by their store IDs, through the system player. Audio is rendered by iOS, so tape effects can't be applied — the
/// deck still provides the mechanics, reels, sounds and visuals.
final class SystemMusicBackend: TapeBackend {
    var onMusicFinished: (() -> Void)?
    var onExternalPause: (() -> Void)?
    let supportsEffects = false

    private let player = MPMusicPlayerController.applicationQueuePlayer
    private var items: [MPMediaItem?] = []
    private var storeIDs: [String?] = []
    /// A tape made from the catalogue: the queue is built from store IDs and streams.
    private var streaming = false
    /// Waiting for a streamed queue to buffer; the reels hold still meanwhile.
    private var starting = false
    private var startRequested: CFTimeInterval = 0
    private var request = 0
    private var queueToTrack: [Int] = []
    private var durations: [Double] = []
    private var starts: [Double] = []
    private var pausedAt: Double = 0
    private var lastPosition: Double = 0
    private var startedAt = Date.distantPast
    private(set) var isPlaying = false

    init() {
        player.repeatMode = .none
        player.shuffleMode = .off
    }

    static func item(for id: UInt64) -> MPMediaItem? {
        // Querying the library without permission (or without the usage string) is fatal.
        guard MusicLibrary.isUsable, MPMediaLibrary.authorizationStatus() == .authorized else { return nil }
        let q = MPMediaQuery.songs()
        q.addFilterPredicate(MPMediaPropertyPredicate(value: NSNumber(value: id), forProperty: MPMediaItemPropertyPersistentID))
        return q.items?.first
    }

    private var total: Double { (starts.last ?? 0) + (durations.last ?? 0) }

    func load(tracks: [TrackRef]) -> [Double] {
        if isPlaying { player.pause() }
        isPlaying = false
        starting = false
        request += 1
        items = tracks.map { t in
            if let item = t.persistentID.flatMap(SystemMusicBackend.item(for:)) { return item }
            // A catalogue song you've added to your library and downloaded plays from the
            // phone, so a tape that's all downloaded plays with no connection.
            if let id = t.storeID, let copy = OfflineMusic.localCopy(of: id) { return SystemMusicBackend.item(for: copy) }
            return nil
        }
        // A library song can stream by its catalogue ID too, so a mixtape that mixes your
        // library with the catalogue plays as one stream.
        storeIDs = zip(tracks, items).map { t, item in
            if let id = t.storeID, !id.isEmpty { return id }
            if let id = item?.playbackStoreID, !id.isEmpty, id != "0" { return id }
            return nil
        }
        streaming = zip(items, storeIDs).contains { $0 == nil && $1 != nil }
        durations = zip(tracks, items).map { t, item in
            if let d = item?.playbackDuration, d > 0 { return d }
            return t.duration
        }
        var run = 0.0
        starts = durations.map { d in defer { run += d }; return run }
        if streaming {
            queueToTrack = [] // built when it plays, from the song it starts on
        } else {
            queueToTrack = items.indices.filter { items[$0] != nil }
            let queue = items.compactMap { $0 }
            if !queue.isEmpty {
                player.setQueue(with: MPMediaItemCollection(items: queue))
            }
        }
        pausedAt = 0
        lastPosition = 0
        return durations
    }

    func play(at requested: Double) {
        let t = requested.isFinite ? max(0, requested) : 0
        if streaming { stream(at: t); return }
        guard let idx = durations.indices.first(where: { t < starts[$0] + durations[$0] - 0.05 && items[$0] != nil }),
              let item = items[idx] else {
            pausedAt = t
            isPlaying = false
            return
        }
        if item.isCloudItem && !Availability.shared.online {
            // In your library but not downloaded: it can't come down with no connection.
            pausedAt = t
            isPlaying = false
            DispatchQueue.main.async { [weak self] in
                NotificationCenter.default.post(name: .appleMusicProblem,
                                                object: "Offline · \(item.title ?? "this song") isn't downloaded to this iPhone")
                self?.onExternalPause?()
            }
            return
        }
        let offset = t.isFinite ? max(0, t - starts[idx]) : 0
        player.nowPlayingItem = item
        player.play()
        player.currentPlaybackTime = offset
        pausedAt = starts[idx] + offset
        lastPosition = pausedAt
        anchor(pausedAt)
        startedAt = Date()
        lastPoll = CACurrentMediaTime()
        isPlaying = true
    }

    /// Queue the catalogue songs from the one under the head onwards, let them buffer,
    /// then roll from the exact point on the tape.
    private func stream(at t: Double) {
        guard let idx = durations.indices.first(where: { t < starts[$0] + durations[$0] - 0.05 && storeIDs[$0] != nil }) else {
            pausedAt = t
            isPlaying = false
            return
        }
        guard Availability.shared.online else {
            // Offline: say so straight away, rather than after Apple Music gives up.
            pausedAt = t
            isPlaying = false
            request += 1
            DispatchQueue.main.async { [weak self] in
                NotificationCenter.default.post(name: .appleMusicProblem,
                                                object: "Offline · this tape streams from Apple Music and needs a connection")
                self?.onExternalPause?()
            }
            return
        }
        let offset = t > starts[idx] ? t - starts[idx] : 0
        let from = Array(idx..<durations.count).filter { storeIDs[$0] != nil }
        queueToTrack = from
        player.setQueue(with: MPMusicPlayerStoreQueueDescriptor(storeIDs: from.compactMap { storeIDs[$0] }))
        request += 1
        let r = request
        let start = starts[idx] + offset
        pausedAt = start
        lastPosition = start
        isPlaying = true
        starting = true
        startRequested = CACurrentMediaTime()
        player.prepareToPlay { [weak self] error in
            DispatchQueue.main.async {
                guard let self, r == self.request, self.isPlaying else { return }
                self.starting = false
                if let error {
                    self.isPlaying = false
                    let e = error as NSError
                    if !(e.domain == MPError.errorDomain && e.code == MPError.cancelled.rawValue) {
                        SystemMusicBackend.report(e)
                        self.onExternalPause?()
                    }
                    return
                }
                self.player.play()
                if offset > 0.5 { self.player.currentPlaybackTime = offset }
                self.anchor(start)
                self.startedAt = Date()
                self.lastPoll = CACurrentMediaTime()
            }
        }
    }

    private static func report(_ e: NSError) {
        var text = "Apple Music couldn't play this tape"
        if e.domain == MPError.errorDomain {
            switch MPError.Code(rawValue: e.code) ?? .unknown {
            case .permissionDenied: text = "Allow Spindle into Media & Apple Music in Settings to play this tape"
            case .cloudServiceCapabilityMissing: text = "Playing from Apple Music needs an Apple Music subscription"
            case .networkConnectionFailed, .requestTimedOut: text = "Can't reach Apple Music right now"
            case .notFound: text = "This album isn't in Apple Music in your country"
            default: break
            }
        }
        NotificationCenter.default.post(name: .appleMusicProblem, object: text)
    }

    func pause() {
        if starting {
            // Still buffering: forget the request so it doesn't start behind our back.
            request += 1
            starting = false
            isPlaying = false
            return
        }
        pausedAt = position
        isPlaying = false
        player.pause()
    }

    // Every call into MPMusicPlayerController is a synchronous round trip to the system
    // media service. Asking it for the time 60 times a second froze the interface, so the
    // position runs on a local clock and is re-synced with the real player once a second.
    private var anchorPos: Double = 0
    private var anchorTime: CFTimeInterval = 0
    private var lastPoll: CFTimeInterval = 0

    private func anchor(_ pos: Double) {
        anchorPos = pos
        anchorTime = CACurrentMediaTime()
    }

    var position: Double {
        guard isPlaying, !starting else { return pausedAt }
        return min(total, anchorPos + (CACurrentMediaTime() - anchorTime))
    }

    /// Reads the real player's position (one round trip each for index and time).
    private func polledPosition() -> Double? {
        let q = player.indexOfNowPlayingItem
        guard q != NSNotFound, q < queueToTrack.count else { return nil }
        let t = player.currentPlaybackTime
        return starts[queueToTrack[q]] + (t.isFinite ? max(0, t) : 0)
    }

    func tick() {
        guard isPlaying else { return }
        let now = CACurrentMediaTime()
        if starting {
            if now - startRequested > 25 {
                // Never came back from buffering.
                request += 1
                starting = false
                isPlaying = false
                SystemMusicBackend.report(NSError(domain: MPError.errorDomain, code: MPError.requestTimedOut.rawValue, userInfo: nil))
                onExternalPause?()
            }
            return
        }
        guard now - lastPoll >= 1.0 else { return }
        lastPoll = now
        guard Date().timeIntervalSince(startedAt) > 1.2 else { return }
        let state = player.playbackState
        if state == .playing || state == .seekingForward || state == .seekingBackward {
            if let real = polledPosition() {
                lastPosition = real
                // Re-anchor only on real drift so the reels never jump for nothing.
                if abs(real - position) > 0.35 { anchor(real) }
            }
            return
        }
        isPlaying = false
        if player.nowPlayingItem == nil || lastPosition > total - 3 || state == .stopped {
            pausedAt = total
            onMusicFinished?()
        } else {
            pausedAt = lastPosition
            onExternalPause?()
        }
    }

    func setRate(_ rate: Float) {}
    func setHiss(_ amplitude: Float) {}
    func setVolume(_ volume: Float) {}
    func applyTone(_ type: TapeType, enabled: Bool) {}
    func levels() -> (Float, Float)? { nil }

    func unload() {
        request += 1
        if isPlaying { player.stop() }
        isPlaying = false
        starting = false
    }
}
