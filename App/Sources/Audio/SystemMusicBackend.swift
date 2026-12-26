import MediaPlayer
import QuartzCore

/// Watches the Apple Music player from PLAY until it's really heard. Its own word isn't
/// enough: `prepareToPlay` sometimes never answers, and after `play()` it can sit paused or
/// stopped for seconds while the first song of a new tape comes down. That was read as
/// "someone stopped it" or "the music is over", so the tape refused to play until another
/// tape had woken the player up (MB). Now only its clock moving counts as playing; until
/// then it's asked again, then started over with a fresh queue, and only then given up on.
struct AppleMusicStart {
    enum Step: Equatable { case wait, play, restart, giveUp, rolling }

    static let attempts = 3
    /// Seconds: for the queue to answer before playing anyway; between asking again; for
    /// one attempt to be heard; for all of them.
    static let prepareLimit = 5.0, nudgeEvery = 1.5, attemptLimit = 10.0, totalLimit = 32.0

    let began: Double
    private(set) var attempt = 1
    private(set) var asked = false
    private var attemptAt: Double
    private var askedAt = 0.0
    private var firstTime: Double?

    init(now: Double) {
        began = now
        attemptAt = now
    }

    /// `play()` was just called.
    mutating func didAsk(now: Double) {
        asked = true
        askedAt = now
    }

    /// The queue was just set again from the start.
    mutating func didRestart(now: Double) {
        attempt += 1
        attemptAt = now
        asked = false
        firstTime = nil
    }

    /// What to do now, from what the player says: whether it's playing, and its clock.
    mutating func step(now: Double, playing: Bool, time: Double) -> Step {
        if asked, playing, time.isFinite {
            // A big jump is the seek to the tape's place landing, not music: measure from there.
            if let first = firstTime, time >= first, time - first < 2 {
                if time - first > 0.02 { return .rolling }
            } else {
                firstTime = time
            }
        }
        if now - began > Self.totalLimit { return .giveUp }
        if now - attemptAt > Self.attemptLimit { return attempt < Self.attempts ? .restart : .giveUp }
        if !asked { return now - attemptAt > Self.prepareLimit ? .play : .wait }
        if !playing, now - askedAt > Self.nudgeEvery { return .play }
        return .wait
    }
}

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
    /// From PLAY until the player is really heard; the reels hold still meanwhile.
    private var start: AppleMusicStart?
    private var starting: Bool { start != nil }
    private var saidWaiting = false
    private var request = 0
    /// The player still holds this side's queue, paused where the tape is: PLAY just goes on.
    private var queueReady = false
    private var rolledAt: CFTimeInterval = 0
    /// Looks at the player in a row that found it not playing.
    private var silentLooks = 0
    /// Where the player last lost its queue, so one that keeps losing it isn't restarted forever.
    private var lostAt: Double?
    private var queueToTrack: [Int] = []
    private var durations: [Double] = []
    private var starts: [Double] = []
    private var pausedAt: Double = 0
    private var lastPosition: Double = 0
    private(set) var isPlaying = false

    /// Starting, or only just heard. iOS tells every other audio session, the deck's own
    /// too, when the Apple Music player takes the audio, so an interruption now is most
    /// likely our own music starting, not a call or another app.
    var isSettling: Bool { starting || (isPlaying && CACurrentMediaTime() - rolledAt < 4) }

    /// Paused from outside (the car, the Lock Screen, a call), not stopped or failed.
    private(set) var heldOutside = false
    /// The music started again without the deck: iOS's own player answered the car's button.
    var onExternalPlay: (() -> Void)?
    private var quietSince: CFTimeInterval = 0
    private var stateObserver: NSObjectProtocol?

    init() {
        player.repeatMode = .none
        player.shuffleMode = .off
        player.beginGeneratingPlaybackNotifications()
        stateObserver = NotificationCenter.default.addObserver(
            forName: .MPMusicPlayerControllerPlaybackStateDidChange, object: player, queue: .main
        ) { [weak self] _ in self?.noticeOutsidePlay() }
    }

    deinit {
        if let stateObserver { NotificationCenter.default.removeObserver(stateObserver) }
        player.endGeneratingPlaybackNotifications()
    }

    /// Paused as far as the deck knows, but playing: tell it. Not in the moment after a
    /// pause, when the player may still say it's playing.
    func noticeOutsidePlay() {
        guard !isPlaying, queueReady, CACurrentMediaTime() - quietSince > 1.5, player.playbackState == .playing else { return }
        onExternalPlay?()
    }

    var isSounding: Bool { isPlaying && (starting || player.playbackState == .playing) }

    func wasPausedOutside() {
        guard isPlaying else { return }
        // The player's own clock: the deck's ran on if Spindle was asleep.
        if let real = polledPosition() { lastPosition = real }
        pausedAt = lastPosition
        isPlaying = false
        heldOutside = true
        quietSince = CACurrentMediaTime()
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
        start = nil
        queueReady = false
        lostAt = nil
        queueToTrack = [] // built when it plays, from the song it starts on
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
        pausedAt = 0
        lastPosition = 0
        return durations
    }

    /// Whether a song on this side can be played (in the library, or by its catalogue ID).
    private func playable(_ i: Int) -> Bool { streaming ? storeIDs[i] != nil : items[i] != nil }

    private func hold(at t: Double, _ problem: String? = nil) {
        request += 1
        start = nil
        pausedAt = t
        isPlaying = false
        heldOutside = false
        guard let problem else { return }
        DispatchQueue.main.async { [weak self] in
            NotificationCenter.default.post(name: .appleMusicProblem, object: problem)
            self?.onExternalPause?()
        }
    }

    func play(at requested: Double) {
        let t = requested.isFinite ? max(0, requested) : 0
        guard let idx = durations.indices.first(where: { t < starts[$0] + durations[$0] - 0.05 && playable($0) }) else {
            hold(at: t)
            return
        }
        // Offline: say so straight away, rather than after Apple Music gives up.
        if !Availability.shared.online {
            if streaming {
                hold(at: t, "Offline · this tape streams from Apple Music and needs a connection")
                return
            }
            if let item = items[idx], item.isCloudItem {
                hold(at: t, "Offline · \(item.title ?? "this song") isn't downloaded to this iPhone")
                return
            }
        }
        // Only paused, and still where the tape is: carry on, with nothing to load again.
        let resuming = queueReady && abs(t - pausedAt) < 0.5
        pausedAt = max(t, starts[idx])
        lastPosition = pausedAt
        isPlaying = true
        heldOutside = false
        saidWaiting = false
        start = AppleMusicStart(now: CACurrentMediaTime())
        if resuming {
            request += 1
            ask(from: nil)
        } else {
            queueUp()
        }
    }

    /// Queue the songs from the one under the head onwards, let them buffer, then ask for
    /// the exact point on the tape.
    private func queueUp() {
        guard let idx = durations.indices.first(where: { pausedAt < starts[$0] + durations[$0] - 0.05 && playable($0) }) else { return }
        let from = Array(idx..<durations.count).filter(playable)
        queueToTrack = from
        queueReady = false
        if streaming {
            player.setQueue(with: MPMusicPlayerStoreQueueDescriptor(storeIDs: from.compactMap { storeIDs[$0] }))
        } else {
            player.setQueue(with: MPMediaItemCollection(items: from.compactMap { items[$0] }))
        }
        request += 1
        let r = request, offset = pausedAt - starts[idx]
        player.prepareToPlay { [weak self] error in
            DispatchQueue.main.async {
                guard let self, r == self.request, self.isPlaying, self.start?.asked == false else { return }
                if let error {
                    let e = error as NSError
                    let hopeless: [MPError.Code] = [.permissionDenied, .cloudServiceCapabilityMissing, .notFound]
                    if e.domain == MPError.errorDomain, let code = MPError.Code(rawValue: e.code), hopeless.contains(code) {
                        self.giveUp(e)
                    }
                    // Anything else may pass: `tick` asks for it anyway, then starts over.
                    return
                }
                self.ask(from: offset)
            }
        }
    }

    /// Ask the player to play, from a point in its first song (nil: from where it is).
    private func ask(from offset: Double?) {
        player.play()
        if let offset, offset > 0.5 { player.currentPlaybackTime = offset }
        start?.didAsk(now: CACurrentMediaTime())
    }

    private func giveUp(_ e: NSError) {
        heldOutside = false
        request += 1
        start = nil
        isPlaying = false
        queueReady = false
        player.stop()
        SystemMusicBackend.report(e)
        onExternalPause?()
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
            // Not heard yet: forget the request so it doesn't start behind our back.
            request += 1
            start = nil
            isPlaying = false
            queueReady = false
            player.pause()
            return
        }
        pausedAt = position
        isPlaying = false
        quietSince = CACurrentMediaTime()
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
        if starting { watchStart(now); return }
        guard now - lastPoll >= 1.0 else { return }
        lastPoll = now
        let state = player.playbackState
        if state == .playing || state == .seekingForward || state == .seekingBackward {
            silentLooks = 0
            if let real = polledPosition() {
                lastPosition = real
                // Re-anchor only on real drift so the reels never jump for nothing.
                if abs(real - position) > 0.35 { anchor(real) }
            }
            return
        }
        // Between two songs it can look stopped for a moment: look twice.
        silentLooks += 1
        guard silentLooks >= 2 else { lastPoll = now - 0.6; return }
        silentLooks = 0
        let end = queueToTrack.last.map { starts[$0] + durations[$0] } ?? total
        if lastPosition > end - 5 {
            isPlaying = false
            queueReady = false
            pausedAt = total
            onMusicFinished?()
        } else if state == .stopped || player.nowPlayingItem == nil {
            queueReady = false
            if let l = lostAt, abs(lastPosition - l) < 15 {
                // Put back once already, and lost again at the same place.
                lostAt = nil
                if let last = queueToTrack.last, lastPosition >= starts[last] {
                    // In the last song: it's shorter than its listed length, so that was the end.
                    isPlaying = false
                    pausedAt = total
                    onMusicFinished?()
                } else {
                    pausedAt = lastPosition
                    giveUp(NSError(domain: MPError.errorDomain, code: MPError.unknown.rawValue, userInfo: nil))
                }
                return
            }
            // It lost its queue part way along: put it back where the tape is.
            lostAt = lastPosition
            play(at: lastPosition)
        } else {
            wasPausedOutside()
            onExternalPause?()
        }
    }

    /// From PLAY until it's heard (see AppleMusicStart).
    private func watchStart(_ now: CFTimeInterval) {
        guard now - lastPoll >= 0.25, var s = start else { return }
        lastPoll = now
        let step = s.step(now: now, playing: player.playbackState == .playing, time: player.currentPlaybackTime)
        start = s
        if !saidWaiting, step != .rolling, now - s.began > 3 {
            saidWaiting = true
            NotificationCenter.default.post(name: .appleMusicProblem, object: "Waiting for Apple Music…")
        }
        switch step {
        case .wait:
            break
        case .play:
            // The first ask of this queue goes to the tape's place; later ones just repeat it.
            let first = queueToTrack.first.map { max(0, pausedAt - starts[$0]) }
            ask(from: s.asked ? nil : first)
        case .restart:
            start?.didRestart(now: now)
            player.stop()
            queueUp()
        case .giveUp:
            giveUp(NSError(domain: MPError.errorDomain, code: MPError.requestTimedOut.rawValue, userInfo: nil))
        case .rolling:
            start = nil
            queueReady = true
            silentLooks = 0
            rolledAt = now
            anchor(polledPosition() ?? pausedAt)
        }
    }

    func setRate(_ rate: Float) {}
    func setHiss(_ amplitude: Float) {}
    func setVolume(_ volume: Float) {}
    func applyTone(_ type: TapeType, enabled: Bool) {}
    func levels() -> (Float, Float)? { nil }

    func unload() {
        request += 1
        if isPlaying || queueReady { player.stop() }
        isPlaying = false
        start = nil
        queueReady = false
    }
}
