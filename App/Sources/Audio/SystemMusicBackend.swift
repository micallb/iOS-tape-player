import MediaPlayer

/// Plays songs from the user's music library (including Apple Music downloads) through
/// the system player. Audio is rendered by iOS, so tape effects can't be applied — the
/// deck still provides the mechanics, reels, sounds and visuals.
final class SystemMusicBackend: TapeBackend {
    var onMusicFinished: (() -> Void)?
    var onExternalPause: (() -> Void)?
    let supportsEffects = false

    private let player = MPMusicPlayerController.applicationQueuePlayer
    private var items: [MPMediaItem?] = []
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
        let q = MPMediaQuery.songs()
        q.addFilterPredicate(MPMediaPropertyPredicate(value: NSNumber(value: id), forProperty: MPMediaItemPropertyPersistentID))
        return q.items?.first
    }

    private var total: Double { (starts.last ?? 0) + (durations.last ?? 0) }

    func load(tracks: [TrackRef]) -> [Double] {
        if isPlaying { player.pause() }
        isPlaying = false
        items = tracks.map { t in t.persistentID.flatMap(SystemMusicBackend.item(for:)) }
        durations = zip(tracks, items).map { t, item in
            if let d = item?.playbackDuration, d > 0 { return d }
            return t.duration
        }
        var run = 0.0
        starts = durations.map { d in defer { run += d }; return run }
        queueToTrack = items.indices.filter { items[$0] != nil }
        let queue = items.compactMap { $0 }
        if !queue.isEmpty {
            player.setQueue(with: MPMediaItemCollection(items: queue))
        }
        pausedAt = 0
        lastPosition = 0
        return durations
    }

    func play(at t: Double) {
        guard let idx = durations.indices.first(where: { t < starts[$0] + durations[$0] - 0.05 && items[$0] != nil }),
              let item = items[idx] else {
            pausedAt = t
            isPlaying = false
            return
        }
        let offset = max(0, t - starts[idx])
        player.nowPlayingItem = item
        player.play()
        player.currentPlaybackTime = offset
        pausedAt = starts[idx] + offset
        lastPosition = pausedAt
        startedAt = Date()
        isPlaying = true
    }

    func pause() {
        pausedAt = position
        isPlaying = false
        player.pause()
    }

    var position: Double {
        guard isPlaying else { return pausedAt }
        let q = player.indexOfNowPlayingItem
        guard q != NSNotFound, q < queueToTrack.count else { return lastPosition }
        let t = player.currentPlaybackTime
        return starts[queueToTrack[q]] + (t.isFinite ? max(0, t) : 0)
    }

    func tick() {
        guard isPlaying, Date().timeIntervalSince(startedAt) > 1.2 else { return }
        let state = player.playbackState
        if state == .playing || state == .seekingForward || state == .seekingBackward {
            lastPosition = position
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
        if isPlaying { player.stop() }
        isPlaying = false
    }
}
