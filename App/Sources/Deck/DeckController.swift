import AVFoundation
import MediaPlayer
import Observation
import QuartzCore
import SwiftUI

/// Values that change every frame. Kept apart from `DeckController` so only the
/// views that animate (reels, meters, counter) redraw at 60–120 Hz.
@Observable
final class DeckMotion {
    /// Seconds of tape wound onto the side-A take-up reel (the physical tape position).
    var x: Double = 0
    var leftAngle: Double = 0
    var rightAngle: Double = 0
    /// Angular speed of the faster reel, rad/s (drives motion blur).
    var angularSpeed: Double = 0
    var needleL: Double = 0
    var needleR: Double = 0
    var counter: Double = 0
}

private final class DisplayLinkProxy: NSObject {
    let handler: (CADisplayLink) -> Void
    init(_ handler: @escaping (CADisplayLink) -> Void) { self.handler = handler }
    @objc func step(_ link: CADisplayLink) { handler(link) }
}

@Observable
final class DeckController {
    enum Transport { case stopped, playing, fastForward, rewind }
    enum Direction { case forward, reverse }

    let motion = DeckMotion()
    let library: TapeLibrary
    let settings: AppSettings
    let fx = SoundFX()
    let haptics = Haptics()
    /// The radio built into every player.
    let radio = RadioTuner()

    private(set) var tape: Tape?
    private(set) var faceUp: Side = .a
    private(set) var direction: Direction = .forward
    private(set) var transport: Transport = .stopped
    private(set) var isPaused = false
    /// +1 while FF is held during play (cue), -1 while REW is held (review).
    private(set) var cue = 0
    private(set) var doorOpen = false
    /// Index of the song under the head on the playing side (nil = blank tape).
    private(set) var currentTrack: Int?
    private(set) var sideDurations: [Double] = []
    /// Bumped every time the cassette is turned over, so views can animate it.
    private(set) var flipCount = 0
    @ObservationIgnored private var flipping = false
    var counterOffset: Double = 0

    @ObservationIgnored private var backend: TapeBackend?
    @ObservationIgnored private var backendSide: Side?
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var proxy: DisplayLinkProxy?
    @ObservationIgnored private var bgTimer: Timer?
    /// The sound is going to a car's screen (any car with CarPlay, whether or not Spindle
    /// itself is on it): its Now Playing shows the player in place of the cover.
    @ObservationIgnored private var inCar = false
    /// Spindle's own CarPlay screen is up. The app then counts as on screen even with the
    /// phone locked, when the display's clock stops, so the deck keeps one of its own.
    @ObservationIgnored var carConnected = false {
        didSet {
            guard carConnected != oldValue else { return }
            bgTimer?.invalidate()
            bgTimer = nil
            runBackgroundClock()
            settleInBackground()
            updateNowPlaying()
        }
    }
    /// Paused by a call or another app taking the audio, to carry on when it's over.
    @ObservationIgnored private var pausedBySystem = false
    /// The same for the radio.
    @ObservationIgnored private var radioHeldBySystem = false
    /// When the car or headphones went and the tape paused for it. A call in a car does this
    /// too, as the sound moves over to the phone call, just before iOS says it's a call.
    @ObservationIgnored private var routeLostAt: CFTimeInterval = -100
    @ObservationIgnored private var startTask = UIBackgroundTaskIdentifier.invalid
    @ObservationIgnored private var lastTick: CFTimeInterval = 0
    @ObservationIgnored private var clock: Double = 0
    @ObservationIgnored private var windSpeed: Double = 0
    @ObservationIgnored private var windTarget: Double?
    @ObservationIgnored private var windMax: Double = 45
    @ObservationIgnored private var playAfterWind = false
    /// Winding through the blank leader after the last song, on the way to the end of the side.
    @ObservationIgnored private var runout = false
    /// When the deck last asked silent audio to start again (see `keepSounding`).
    @ObservationIgnored private var lastAudioRetry: CFTimeInterval = 0
    @ObservationIgnored private var spinUpStart: CFTimeInterval = 0
    @ObservationIgnored private var lastPersist: CFTimeInterval = 0
    @ObservationIgnored private var idleFrames = 0
    @ObservationIgnored private var simLevel: Double = 0
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var hoverOpened = false
    @ObservationIgnored private var lastInsertAt: CFTimeInterval = 0

    init(library: TapeLibrary, settings: AppSettings) {
        self.library = library
        self.settings = settings
        applySettings()
        // The category only: the session is made active when something plays, not at launch.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        let proxy = DisplayLinkProxy { [weak self] link in self?.tick(link.targetTimestamp) }
        let link = CADisplayLink(target: proxy, selector: #selector(DisplayLinkProxy.step(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.proxy = proxy
        self.link = link
        setupRemoteCommands()
        observeSystem()
        radio.fx = fx
        radio.onTurnOn = { [weak self] in self?.yieldToRadio() }
    }

    /// The function switch went to RADIO: the tape stops where it is (a tape that plays
    /// through the system player is queued again when it's played).
    private func yieldToRadio() {
        wake()
        if transport != .stopped { fx.play(.stop); halt() }
        if tape?.source != .files { backendSide = nil }
    }

    /// The function switch: TAPE or RADIO.
    func setFunction(radio on: Bool) {
        guard on != radio.isOn else { return }
        fx.play(.click)
        haptics.tap()
        if on {
            radio.turnOn()
        } else {
            radio.turnOff()
            updateNowPlaying()
            settleInBackground()
        }
    }

    /// A key pressed on the Lock Screen or in the Dynamic Island.
    func remote(_ action: String) {
        switch action {
        case "toggle":
            system(.toggle)
        case "next": if !radio.isOn { skip(1) }
        case "prev": if !radio.isOn { skip(-1) }
        case "flip": flip()
        case "stop": if transport != .stopped { pressStop() }
        default: break
        }
    }

    // MARK: derived

    var playingSide: Side { direction == .forward ? faceUp : faceUp.flipped }
    var sideLength: Double { tape?.sideLength ?? 1800 }
    var musicLength: Double { sideDurations.reduce(0, +) }
    var isRunning: Bool { transport == .playing && !isPaused }
    var hasTape: Bool { tape != nil }

    var positionInSide: Double {
        playingSide == .a ? motion.x : sideLength - motion.x
    }

    private func setPositionInSide(_ p: Double) {
        guard p.isFinite else { return }
        let c = min(sideLength, max(0, p))
        motion.x = playingSide == .a ? c : sideLength - c
    }

    var trackStarts: [Double] {
        var run = 0.0
        return sideDurations.map { d in defer { run += d }; return run }
    }

    func trackIndex(at p: Double) -> Int? {
        let starts = trackStarts
        for i in sideDurations.indices where p >= starts[i] && p < starts[i] + sideDurations[i] { return i }
        return nil
    }

    var currentTrackRef: TrackRef? {
        guard let tape, let i = currentTrack else { return nil }
        let list = tape.tracks(playingSide)
        return i < list.count ? list[i] : nil
    }

    // MARK: settings

    /// How the deck's mechanical sounds are voiced for `t`: the tape's own choice, else the
    /// player's when Settings asks for that, else as recorded.
    func soundCharacter(for t: Tape?) -> SoundCharacter {
        if let own = t?.look?.sounds { return own }
        return settings.soundsFollowPlayer ? settings.player.soundCharacter : .standard
    }

    func applySettings() {
        fx.volume = Float(settings.mechanicalSounds)
        fx.character = soundCharacter(for: tape)
        if fx.muted != settings.mutedSounds { fx.muted = settings.mutedSounds }
        haptics.enabled = settings.haptics
        backend?.setVolume(Float(settings.volume))
        if let tape { backend?.applyTone(tape.tapeType, enabled: settings.tapeEQ) }
        if isRunning { backend?.setHiss(hissAmplitude) }
        if transport == .playing && !isPaused && !runout { fx.startMotor(level: Float(settings.hiss)) }
        updateIdleTimer()
        updateNowPlaying()
    }

    private var hissAmplitude: Float {
        guard let tape else { return 0 }
        let typeScale: Double = tape.tapeType == .normal ? 1 : (tape.tapeType == .chrome ? 0.7 : 0.55)
        return Float(settings.hiss * 0.022 * typeScale)
    }

    func setVolume(_ v: Double) {
        settings.volume = min(1, max(0, v))
        backend?.setVolume(Float(settings.volume))
    }

    /// Dip the music for a moment (talk-over), without touching the saved volume.
    func duck(_ on: Bool) {
        backend?.setVolume(Float(settings.volume * (on ? 0.25 : 1)))
    }

    // MARK: keys

    /// PLAY. `fromSystem`: pressed on the Lock Screen, in the Dynamic Island or on
    /// headphones, where whoever pressed it wants music, not blank tape.
    func pressPlay(fromSystem: Bool = false) {
        wake()
        guard tape != nil else { bounce(); return }
        // Like a radio-cassette with auto function: PLAY takes it back to the tape.
        if radio.isOn { radio.turnOff() }
        if doorOpen { closeDoor() }
        if transport == .playing {
            // PLAY while a held FF or REW is cueing: back to plain play, not a pause.
            if cue != 0 { endCue(); return }
            // A machine with no PAUSE key pauses on PLAY instead.
            if isPaused || settings.player.mechanics.playPauses { togglePause() }
            return
        }
        if transport == .fastForward || transport == .rewind { endWind() }
        // PLAY overrides the automatic wind through blank tape after the music.
        runout = false
        playFromEndIfNeeded(fromSystem: fromSystem)
        fx.play(.keyDown)
        haptics.latch()
        transport = .playing
        isPaused = false
        cue = 0
        startTape()
    }

    /// At the end of a side there's nothing left to play, and PLAY used to stop again at
    /// once, so the deck looked dead (and fell out of step with the system's controls,
    /// which showed it playing). Now PLAY there plays on into the other side from its
    /// start, as an auto-reverse deck does; with no songs on that side, this side again
    /// from its start. From the system's controls the same goes for the blank tape after
    /// the songs, since whoever pressed it wants music.
    private func playFromEndIfNeeded(fromSystem: Bool) {
        guard let tape else { return }
        if backend != nil, backendSide != playingSide { loadSide() }
        let atEnd = positionInSide >= sideLength - 0.5
        let pastSongs = !sideDurations.isEmpty && positionInSide >= musicLength - 0.25
        guard atEnd || (fromSystem && pastSongs) else { return }
        if atEnd, !tape.tracks(playingSide.flipped).isEmpty {
            // The head turns round onto the other side, which starts where this one ends.
            direction = direction == .forward ? .reverse : .forward
            fx.play(.reverse)
            if backend != nil { loadSide() }
        } else if !tape.tracks(playingSide.flipped).isEmpty, positionInSide >= musicLength - 0.25, fromSystem {
            // Blank tape after the songs, from the system's controls: on to the other side.
            direction = direction == .forward ? .reverse : .forward
            fx.play(.reverse)
            if backend != nil { loadSide() }
            setPositionInSide(0)
        } else {
            setPositionInSide(0)
        }
        currentTrack = trackIndex(at: positionInSide)
    }

    /// STOP when running; EJECT (open/close the door) when already stopped, on a
    /// machine whose STOP is also its eject.
    func pressStop() {
        wake()
        if transport != .stopped {
            fx.play(.stop)
            haptics.latch()
            halt()
        } else if settings.player.mechanics.stopEjects {
            toggleDoor()
        } else {
            fx.play(.click)
        }
    }

    /// A separate EJECT button: stops the tape first, then opens (or shuts) the door.
    func pressEject() {
        wake()
        if transport != .stopped {
            fx.play(.stop)
            haptics.latch()
            halt()
        }
        toggleDoor()
    }

    /// The machine's REC key: Spindle records onto tapes in its own maker, so the key opens
    /// "Record a tape".
    func pressRecord() {
        wake()
        fx.play(.click)
        haptics.tap()
        NotificationCenter.default.post(name: .crateNewTape, object: nil)
    }

    /// The control column's STOP: a second press opens (or shuts) the door on every machine,
    /// the ones with an EJECT key of their own too, so the column always does the same thing.
    func pressColumnStop() {
        if transport == .stopped { pressEject() } else { pressStop() }
    }

    /// `quietly`: paused by the system (a call, headphones pulled), not by a finger, so
    /// no key sound or buzz.
    func togglePause(quietly: Bool = false) {
        wake()
        guard transport == .playing else { if !quietly { fx.play(.click) }; return }
        isPaused.toggle()
        if !quietly {
            fx.play(.pause)
            haptics.tap()
        }
        if isPaused {
            backend?.pause()
            restPaused()
        } else {
            pausedBySystem = false
            startTape()
        }
    }

    private func restPaused() {
        backend?.setHiss(0)
        fx.stopMotor()
        persist()
        updateNowPlaying()
        updateIdleTimer()
        settleInBackground()
    }

    /// The music was paused by something other than the deck: pause with it, where it is.
    private func pauseFromOutside() {
        guard isRunning else { return }
        cue = 0
        backend?.wasPausedOutside()
        if let b = backend { setPositionInSide(b.position) }
        isPaused = true
        restPaused()
    }

    /// iOS's own player went on with an Apple Music tape (the car's button can go straight
    /// to it): the deck joins in.
    private func externalPlay() {
        guard tape != nil, !isRunning, !radio.isOn else { return }
        log("music started outside")
        if transport == .playing { togglePause(quietly: true) } else { pressPlay(fromSystem: true) }
    }

    /// FF key. While playing it cues (hold to listen fast); otherwise it latches and winds.
    func pressFastForward(down: Bool) { windKey(.fastForward, down: down) }
    func pressRewind(down: Bool) { windKey(.rewind, down: down) }

    private func windKey(_ which: Transport, down: Bool) {
        wake()
        if !down {
            if cue != 0 { endCue() }
            return
        }
        guard tape != nil, !doorOpen else { bounce(); return }
        if isRunning {
            beginCue(which == .fastForward ? 1 : -1)
        } else if transport != which {
            startWind(which, target: nil, thenPlay: false)
        }
    }

    func toggleDoor() { doorOpen ? closeDoor() : openDoor() }

    func openDoor() {
        wake()
        if transport != .stopped { halt() }
        guard !doorOpen else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) { doorOpen = true }
        fx.play(.doorOpen)
        haptics.release()
    }

    func closeDoor() {
        guard doorOpen else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { doorOpen = false }
        fx.play(.doorClose)
        haptics.latch()
    }

    func resetCounter() {
        counterOffset = motion.counter
        fx.play(.click, gain: 0.7)
        haptics.tap()
    }

    // MARK: tapes

    /// Put back whatever tape was in the deck when the app last closed.
    func restore() {
        guard tape == nil, let s = UserDefaults.standard.string(forKey: "loadedTape"),
              let id = UUID(uuidString: s), let t = library.tape(id) else { return }
        insert(t, silent: true)
    }

    func insert(_ newTape: Tape, autoplay: Bool = false, silent: Bool = false) {
        wake()
        if tape?.id == newTape.id {
            if doorOpen { closeDoor() }
            if autoplay { pressPlay() }
            return
        }
        let swapping = tape != nil
        lastInsertAt = CACurrentMediaTime()
        hoverOpened = false
        if transport != .stopped { halt() }
        persist()
        backend?.unload()
        backend = nil
        var t = library.tape(newTape.id) ?? newTape
        if !silent {
            t.lastPlayed = Date()
            library.update(t)
        }
        tape = t
        fx.character = soundCharacter(for: t)
        faceUp = t.faceUp
        direction = t.reversed ? .reverse : .forward
        motion.x = min(t.sideLength, max(0, t.wound))
        let b: TapeBackend = t.source == .files ? FileTapeBackend(library: library) : SystemMusicBackend()
        b.onMusicFinished = { [weak self] in self?.updateNowPlaying() }
        b.onExternalPause = { [weak self] in self?.externalStop() }
        (b as? SystemMusicBackend)?.onExternalPlay = { [weak self] in self?.externalPlay() }
        backend = b
        backendSide = nil
        applySettings()
        loadSide()
        UserDefaults.standard.set(t.id.uuidString, forKey: "loadedTape")
        if silent {
            doorOpen = false
            return
        }
        // The Lock Screen shows the new tape, not the last one's song.
        updateNowPlaying()
        // As by hand: eject if the door is shut, take the old tape out, push the new one
        // in, shut the door.
        var at = 0.0
        if !doorOpen {
            fx.play(.doorOpen)
            haptics.release()
            at += 0.3
        }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { doorOpen = true }
        if swapping {
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak self] in self?.fx.play(.remove) }
            at += 0.4
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak self] in
            self?.fx.play(.insert)
            self?.haptics.tap()
        }
        at += 0.45
        DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak self] in
            self?.closeDoor()
            if autoplay {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.pressPlay() }
            }
        }
    }

    /// A tape picked to play, in the crate or in the car: from the very start of side A, at
    /// once, unless Settings say to pick up where it stopped (MB: no rewinding or winding
    /// to sit through).
    func playPicked(_ t: Tape) {
        if settings.resumeTapes {
            if tape?.id == t.id { pressPlay() } else { insert(t, autoplay: true) }
        } else if tape?.id == t.id {
            playFromStart()
        } else {
            var fresh = library.tape(t.id) ?? t
            fresh.wound = 0; fresh.faceUp = .a; fresh.reversed = false
            library.update(fresh)
            insert(fresh, autoplay: true)
        }
    }

    /// Play the tape in the deck from the very start of side A, at once: no rewinding to
    /// sit through (MB: a tape picked from the crate starts at the beginning).
    func playFromStart() {
        wake()
        guard tape != nil else { return }
        if transport != .stopped { halt() }
        if doorOpen { closeDoor() }
        faceUp = .a
        direction = .forward
        motion.x = 0
        persist()
        if let t = tape.flatMap({ library.tape($0.id) }) { tape = t }
        loadSide()
        pressPlay()
    }

    func eject() {
        if transport != .stopped { fx.play(.stop); halt() }
        openDoor()
    }

    /// The cassette pulled out of the open door by hand (the door stays open).
    func takeOut() {
        wake()
        guard tape != nil else { return }
        if transport != .stopped { fx.play(.stop); haptics.latch(); halt() }
        if !doorOpen { openDoor() }
        fx.play(.remove)
        haptics.release()
        removeTape()
    }

    /// The cassette slid out of the deck by hand: playing stops as it leaves the heads,
    /// and with nothing in it the door shuts again.
    func slideOut() {
        takeOut()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, self.tape == nil else { return }
            self.closeDoor()
        }
    }

    /// A tape held over the player: the door springs open for it, and shuts again if it
    /// is carried away without going in.
    func hoverTape(_ over: Bool) {
        if over {
            guard !doorOpen else { hoverOpened = false; return }
            hoverOpened = true
            eject()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self, self.hoverOpened else { return }
                self.hoverOpened = false
                if self.doorOpen, CACurrentMediaTime() - self.lastInsertAt > 1.5 { self.closeDoor() }
            }
        }
    }

    /// Take the tape out by hand: eject if the door is shut, pull the cassette out of
    /// the door, then let the empty door fall shut.
    func unload() {
        wake()
        guard tape != nil, !flipping else { return }
        let wasClosed = !doorOpen
        if transport != .stopped { fx.play(.stop); haptics.latch(); halt() }
        if wasClosed { openDoor() }
        DispatchQueue.main.asyncAfter(deadline: .now() + (wasClosed ? 0.45 : 0.05)) { [weak self] in
            guard let self, self.tape != nil else { return }
            self.fx.play(.remove)
            self.haptics.release()
            withAnimation(.easeIn(duration: 0.25)) { self.removeTape() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                guard let self, self.tape == nil else { return }
                self.closeDoor()
            }
        }
    }

    func removeTape() {
        if transport != .stopped { halt() }
        persist()
        backend?.unload()
        backend = nil
        tape = nil
        UserDefaults.standard.removeObject(forKey: "loadedTape")
        sideDurations = []
        currentTrack = nil
        updateNowPlaying()
    }

    /// Turn the cassette over: the door opens, the tape turns, the door shuts, and if
    /// it was playing it carries on from the other side.
    func flip() {
        wake()
        guard tape != nil, !flipping else { if tape == nil { bounce() }; return }
        flipping = true
        let wasPlaying = isRunning
        if transport != .stopped { fx.play(.stop); halt() }
        let wasClosed = !doorOpen
        if wasClosed { openDoor() }
        DispatchQueue.main.asyncAfter(deadline: .now() + (wasClosed ? 0.3 : 0.05)) { [weak self] in
            guard let self else { return }
            self.fx.play(.flip)
            self.haptics.tap()
            self.faceUp = self.faceUp.flipped
            self.direction = .forward
            self.flipCount += 1
            self.loadSide()
            self.persist()
            self.updateNowPlaying()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if wasClosed || wasPlaying { self.closeDoor() }
                self.flipping = false
                if wasPlaying {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.pressPlay() }
                }
            }
        }
    }

    /// Called after the tape was edited in the library.
    func tapeEdited(_ t: Tape) {
        guard var current = tape, current.id == t.id else { return }
        let tracksChanged = current.sideA != t.sideA || current.sideB != t.sideB || current.minutesPerSide != t.minutesPerSide
        current = t
        fx.character = soundCharacter(for: t)
        current.wound = motion.x
        current.faceUp = faceUp
        current.reversed = direction == .reverse
        tape = current
        if tracksChanged {
            if transport != .stopped { halt() }
            motion.x = min(motion.x, current.sideLength)
            loadSide()
        }
        applySettings()
    }

    func tapeDeleted(_ id: UUID) {
        if tape?.id == id { removeTape() }
    }

    // MARK: track navigation (AMS: the deck winds to the gap, then plays)

    func skip(_ delta: Int) {
        wake()
        guard let tape, !doorOpen, !sideDurations.isEmpty else { bounce(); return }
        // Next, with the songs on this side over: on to the other side's first song, the
        // way PLAY at the end of a side goes on, rather than winding back to the last gap.
        if delta > 0, positionInSide >= musicLength - 0.25, !tape.tracks(playingSide.flipped).isEmpty {
            let wasRunning = isRunning
            if transport != .stopped { halt() }
            direction = direction == .forward ? .reverse : .forward
            fx.play(.reverse)
            loadSide()
            setPositionInSide(0)
            currentTrack = trackIndex(at: positionInSide)
            if wasRunning { pressPlay() } else { updateNowPlaying() }
            return
        }
        let p = positionInSide
        let starts = trackStarts
        let idx = trackIndex(at: p)
        var target: Double
        if delta > 0 {
            let next = (idx ?? (p < 1 ? -1 : sideDurations.count)) + 1
            target = next < sideDurations.count ? starts[next] : musicLength
        } else {
            if let idx, p - starts[idx] > 3 { target = starts[idx] }
            else { target = starts[max(0, (idx ?? sideDurations.count) - 1)] }
        }
        // Paused stays paused: only a tape that's playing plays on after the jump.
        seek(to: target, play: isRunning)
    }

    /// How far into the song playing the tape is, 0 to 1 (nil between songs or with no tape).
    var trackProgress: Double? {
        guard let i = currentTrack, i < sideDurations.count, sideDurations[i] > 0 else { return nil }
        return min(1, max(0, (positionInSide - trackStarts[i]) / sideDurations[i]))
    }

    /// Wind to a point in the song playing, 0 its start and 1 its end (the now playing
    /// bar's scrubber). Plays on if the tape was playing.
    func scrub(to fraction: Double) {
        wake()
        guard tape != nil, !doorOpen, let i = currentTrack, i < sideDurations.count else { bounce(); return }
        let into = min(max(0, fraction), 1) * max(0, sideDurations[i] - 0.5)
        seek(to: trackStarts[i] + into, play: isRunning)
    }

    /// Jump to a song on either side (from the tracklist).
    func select(side: Side, track: Int) {
        wake()
        guard let tape, track >= 0, track < tape.tracks(side).count else { return }
        if doorOpen { closeDoor() }
        if playingSide != side {
            if transport != .stopped { halt() }
            direction = faceUp == side ? .forward : .reverse
            fx.play(.reverse)
            loadSide()
        }
        let starts = trackStarts
        guard track < starts.count else { return }
        seek(to: starts[track], play: true)
    }

    /// Wind to a moment in a song and play (a timestamp in an episode's show notes),
    /// putting its tape in first if another is in the deck.
    func cue(_ t: Tape, side: Side, track: Int, at offset: Double) {
        wake()
        if tape?.id != t.id {
            insert(t)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [weak self] in
                guard let self, self.tape?.id == t.id else { return }
                self.cue(t, side: side, track: track, at: offset)
            }
            return
        }
        guard track >= 0, track < t.tracks(side).count else { return }
        if doorOpen { closeDoor() }
        if playingSide != side {
            if transport != .stopped { halt() }
            direction = faceUp == side ? .forward : .reverse
            fx.play(.reverse)
            loadSide()
        }
        let starts = trackStarts
        guard track < starts.count else { return }
        let into = min(max(0, offset), max(0, sideDurations[track] - 1))
        fx.play(.click, gain: 0.6)
        seek(to: starts[track] + into, play: true)
    }

    private func seek(to target: Double, play: Bool) {
        guard target.isFinite else { return }
        let p = positionInSide
        if abs(target - p) < 0.3 {
            if play, !isRunning { pressPlay() }
            return
        }
        // Fast enough that any jump takes about a second and a half — a "turbo" deck.
        let distance = abs(target - p)
        windMax = max(45, distance / 1.1)
        startWind(target > p ? .fastForward : .rewind, target: target, thenPlay: play)
    }

    // MARK: fold

    /// The screen shape last seen with Spindle on screen: open (true) or closed (false).
    private var foldSeen: Bool?

    /// The Duo was folded (`expanded == false`) or unfolded.
    ///
    /// Only a fold made with Spindle on screen counts. While the app is switched away, iOS
    /// resizes its window for the app switcher's snapshots, and that looks just like a fold:
    /// it used to start a stopped tape again by itself ("Fold to play"), so Stop never stuck.
    func foldChanged(expanded: Bool) {
        guard UIApplication.shared.applicationState == .active else { return }
        let before = foldSeen
        foldSeen = expanded
        // Back on the screen shape it already had: nothing was folded.
        if let before, before == expanded { return }
        if !expanded, settings.foldToPlay, tape != nil, transport == .stopped {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self, self.transport == .stopped, self.foldSeen == false,
                      UIApplication.shared.applicationState == .active else { return }
                self.pressPlay()
            }
        } else if expanded, settings.unfoldToPause, isRunning {
            togglePause()
        }
    }

    // MARK: internals

    private func bounce() {
        fx.play(.click)
        haptics.tap()
    }

    private func loadSide() {
        guard let tape, let backend else { sideDurations = []; return }
        let side = playingSide
        sideDurations = backend.load(tracks: tape.tracks(side))
        backendSide = side
        currentTrack = trackIndex(at: positionInSide)
    }

    /// A file tape takes the audio for itself, as a music app does. An Apple Music tape can't:
    /// iOS plays it from another process, and the deck's own sounds would be fighting it for
    /// the audio (they did from f55b680, when some tapes began refusing to play).
    private var exclusiveAudio: Bool { tape?.source == .files }

    /// An Apple Music tape is just starting: iOS's "someone took the audio" is about our own
    /// music, and pausing for it would stop the tape the instant PLAY is pressed.
    private var takenByOurselves: Bool { (backend as? SystemMusicBackend)?.isSettling == true }

    private func startTape() {
        if backendSide != playingSide { loadSide() }
        setSession(exclusive: exclusiveAudio)
        spinUpStart = CACurrentMediaTime()
        let p = positionInSide
        if p < musicLength - 0.05 { backend?.play(at: p) }
        backend?.setHiss(hissAmplitude)
        fx.startMotor(level: Float(settings.hiss))
        updateNowPlaying()
        updateIdleTimer()
        runBackgroundClock()
    }

    /// Stop every motor and release every key.
    private func halt() {
        runout = false
        backend?.pause()
        backend?.setHiss(0)
        fx.stopMotor()
        fx.stopWind()
        haptics.stopRumble()
        transport = .stopped
        isPaused = false
        cue = 0
        windTarget = nil
        windSpeed = 0
        playAfterWind = false
        pausedBySystem = false
        persist()
        updateNowPlaying()
        updateIdleTimer()
        settleInBackground()
    }

    private func externalStop() {
        guard transport == .playing else { return }
        // Paused from the car or the Lock Screen: paused, so the same button carries on.
        if let b = backend as? SystemMusicBackend, b.heldOutside {
            log("music paused outside")
            if !isPaused {
                setPositionInSide(b.position)
                isPaused = true
                restPaused()
            }
            return
        }
        fx.play(.stop)
        halt()
    }

    private func startWind(_ which: Transport, target: Double?, thenPlay: Bool) {
        if transport == .playing {
            backend?.pause()
            backend?.setHiss(0)
            fx.stopMotor()
        }
        if transport != which { windSpeed = 0 }
        if target == nil {
            windMax = 45
            // A key the listener pressed takes over from the automatic run-out.
            runout = false
        }
        transport = which
        isPaused = false
        cue = 0
        windTarget = target
        playAfterWind = thenPlay
        fx.play(target == nil ? .keyDown : .click)
        fx.startWind(speed: target == nil ? 1 : 1.25)
        haptics.latch()
        haptics.startRumble(intensity: 0.22)
        updateNowPlaying()
        runBackgroundClock()
    }

    private func endWind() {
        fx.stopWind()
        haptics.stopRumble()
        windTarget = nil
        windSpeed = 0
        transport = .stopped
    }

    private func beginCue(_ dir: Int) {
        cue = dir
        fx.play(.click, gain: 0.8)
        haptics.tap()
        if !(dir == 1 && backend?.supportsEffects == true) {
            backend?.pause()
            fx.startWind(speed: 0.7)
        }
    }

    private func endCue() {
        let dir = cue
        cue = 0
        haptics.tap()
        guard transport == .playing else { return }
        if !(dir == 1 && backend?.supportsEffects == true) {
            fx.stopWind()
            let p = positionInSide
            if p < musicLength - 0.05 { backend?.play(at: p) }
        }
        updateNowPlaying()
    }

    private func endOfSide() {
        backend?.pause()
        switch settings.autoReverse {
        case .off:
            autoStop()
        case .once:
            if direction == .forward { reverseHead() } else { autoStop() }
        case .loop:
            reverseHead()
        }
    }

    private func beginRunout() {
        runout = true
        backend?.pause()
        backend?.setHiss(0)
        let remaining = sideLength - positionInSide
        startWind(.fastForward, target: sideLength, thenPlay: false)
        windMax = max(30, remaining / 2.2)
    }

    /// End of a side reached after a run-out: stop, or reverse if auto-reverse is on.
    private func finishSide() {
        switch settings.autoReverse {
        case .off:
            autoStop()
        case .once where direction == .reverse:
            autoStop()
        case .once, .loop:
            transport = .playing
            isPaused = false
            reverseHead()
        }
    }

    private func reverseHead() {
        direction = direction == .forward ? .reverse : .forward
        fx.play(.reverse)
        haptics.tap()
        loadSide()
        startTape()
    }

    private func autoStop() {
        fx.play(.autostop)
        haptics.latch()
        halt()
    }

    private func arrive() {
        if runout {
            runout = false
            fx.stopWind()
            haptics.stopRumble()
            windTarget = nil
            windSpeed = 0
            transport = .stopped
            finishSide()
            return
        }
        let play = playAfterWind
        fx.stopWind()
        haptics.stopRumble()
        windTarget = nil
        windSpeed = 0
        transport = .stopped
        if play {
            transport = .playing
            fx.play(.click)
            startTape()
        } else {
            fx.play(.click, gain: 0.6)
            persist()
            updateNowPlaying()
        }
    }

    private func persist() {
        ListeningJournal.shared.flush()
        guard var t = tape.flatMap({ library.tape($0.id) }) else { return }
        t.wound = motion.x
        t.faceUp = faceUp
        t.reversed = direction == .reverse
        library.update(t)
        lastPersist = CACurrentMediaTime()
    }

    // MARK: frame loop

    private func wake() {
        idleFrames = 0
        link?.isPaused = false
        lastTick = CACurrentMediaTime()
    }

    private func tick(_ now: CFTimeInterval) {
        var dt = now - lastTick
        lastTick = now
        if dt <= 0 || dt > 0.5 { dt = 1.0 / 60 }
        clock += dt
        backend?.tick()
        let before = motion.x

        switch transport {
        case .playing where !isPaused:
            let wasAt = positionInSide
            if cue == -1 || (cue == 1 && backend?.supportsEffects != true) {
                setPositionInSide(positionInSide + Double(cue) * 9 * dt)
                if positionInSide <= 0 { endCue() }
            } else if let b = backend, b.isPlaying {
                setPositionInSide(b.position)
                // Confirmed playback, for the listening journal (not cue/review, not runout).
                if cue == 0, !runout, let tape { ListeningJournal.shared.note(dt, tape: tape) }
            } else {
                setPositionInSide(positionInSide + dt * (cue == 1 ? 3 : 1))
            }
            keepSounding(now)
            if positionInSide >= sideLength - 0.0001 {
                endOfSide()
            } else if cue == 0, !sideDurations.isEmpty, wasAt <= musicLength + 1.2,
                      positionInSide > musicLength + 1.2, positionInSide < sideLength - 1 {
                // The music on this side has just ended in play: stop the audio (and hiss)
                // and wind through the blank tape quickly instead of playing minutes of
                // nothing. Only as the music runs out: PLAY pressed out in the blank
                // stretch plays it, or the key the listener pressed turned into FF.
                beginRunout()
            } else {
                applyWowFlutter(now)
            }
        case .fastForward, .rewind:
            let sign = transport == .fastForward ? 1.0 : -1.0
            windSpeed += (windMax - windSpeed) * min(1, dt * (windTarget == nil ? 1.4 : 3.5))
            let p = positionInSide + sign * windSpeed * dt
            if let target = windTarget, sign > 0 ? p >= target : p <= target {
                setPositionInSide(target)
                arrive()
            } else if p >= sideLength || p <= 0 {
                setPositionInSide(p)
                autoStop()
            } else {
                setPositionInSide(p)
            }
        default:
            break
        }

        updateReels(dx: motion.x - before, dt: dt)
        updateMeters(dt)
        let idx = trackIndex(at: positionInSide)
        if idx != currentTrack {
            currentTrack = idx
            updateNowPlaying()
        }
        if transport != .stopped, now - lastPersist > 10 { persist() }

        if transport == .stopped, motion.needleL < 0.002, motion.needleR < 0.002 {
            idleFrames += 1
            if idleFrames > 45 { link?.isPaused = true; motion.angularSpeed = 0 }
        } else {
            idleFrames = 0
        }
    }

    /// The deck is playing in the music but the recording isn't sounding: its audio
    /// failed to start (after an auto-reverse with the phone locked, say, the audio
    /// engine can't always start again at once), and nothing else would ever try again,
    /// so the reels turned in silence until the app was quit. Ask for the audio session
    /// and start the recording again from where the tape is, every two seconds until it
    /// sounds. Files only: the Apple Music player reports its own stops and failures.
    private func keepSounding(_ now: CFTimeInterval) {
        guard cue == 0, !runout, let b = backend as? FileTapeBackend, !b.isPlaying,
              !sideDurations.isEmpty, positionInSide < musicLength - 0.5,
              now - lastAudioRetry > 2 else { return }
        lastAudioRetry = now
        setSession(exclusive: exclusiveAudio)
        b.play(at: positionInSide)
    }

    private func applyWowFlutter(_ now: CFTimeInterval) {
        guard let backend, backend.supportsEffects else { return }
        let w = settings.wowFlutter
        let t = clock
        var rate = 1 + w * (0.0024 * sin(2 * .pi * 0.55 * t) + 0.0011 * sin(2 * .pi * 1.37 * t + 1.3) + 0.0005 * sin(2 * .pi * 8.7 * t))
        let since = now - spinUpStart
        if since < 0.22 { rate *= 0.86 + 0.14 * (since / 0.22) } // capstan spin-up
        if cue == 1 { rate = 3 }
        backend.setRate(Float(rate))
    }

    private func updateReels(dx: Double, dt: Double) {
        guard let tape else {
            // Empty deck: spindles still turn when a motor runs.
            let spin: Double = transport == .playing && !isPaused ? -3.2 : (transport == .fastForward ? -22 : (transport == .rewind ? 22 : 0))
            motion.leftAngle += spin * dt
            motion.rightAngle += spin * dt
            motion.angularSpeed = abs(spin)
            return
        }
        let L = max(1, tape.sideLength)
        // Tape held by the reel on the right as you look at the cassette.
        let rightAmount = faceUp == .a ? motion.x : L - motion.x
        let dRight = faceUp == .a ? dx : -dx
        let rL = Double(CassetteGeometry.packRadius(fraction: (L - rightAmount) / L, minutesPerSide: tape.minutesPerSide))
        let rR = Double(CassetteGeometry.packRadius(fraction: rightAmount / L, minutesPerSide: tape.minutesPerSide))
        let mm = dRight * CassetteGeometry.tapeSpeed
        // Tape moving left → right turns both reels anticlockwise.
        var dL = -mm / rL, dR = -mm / rR
        let speed = max(abs(dL), abs(dR)) / max(dt, 1e-4)
        motion.angularSpeed = speed
        motion.counter += -dR / (2 * .pi) * 0.5
        // Cap the drawn rotation so fast winding doesn't strobe backwards; blur covers the rest.
        let cap = 26.0 * dt
        if abs(dL) > cap || abs(dR) > cap {
            let k = cap / max(abs(dL), abs(dR))
            dL *= k
            dR *= k
        }
        // Never let a bad number reach the reels: a NaN angle takes the drawing down with it.
        if dL.isFinite, dR.isFinite {
            motion.leftAngle += dL
            motion.rightAngle += dR
        }
        if !motion.angularSpeed.isFinite { motion.angularSpeed = 0 }
        if !motion.counter.isFinite { motion.counter = 0 }
    }

    private func updateMeters(_ dt: Double) {
        var targetL = 0.0, targetR = 0.0
        if isRunning && cue != -1 {
            if let lv = backend?.levels() {
                targetL = Self.vu(Double(lv.0))
                targetR = Self.vu(Double(lv.1))
            } else if backend?.isPlaying == true {
                // System player can't be metered: animate a believable programme level.
                simLevel += (Double.random(in: 0.35...0.85) - simLevel) * min(1, dt * 9)
                let beat = 0.12 * max(0, sin(clock * 2 * .pi * 1.9))
                targetL = simLevel + beat + Double.random(in: -0.04...0.04)
                targetR = simLevel * 0.95 + beat + Double.random(in: -0.04...0.04)
            }
        }
        // VU ballistics: ~300 ms rise, slightly slower fall.
        func ballistic(_ v: Double, _ target: Double) -> Double {
            let tau = target > v ? 0.075 : 0.11
            return v + (target - v) * (1 - exp(-dt / tau))
        }
        let l = ballistic(motion.needleL, targetL), r = ballistic(motion.needleR, targetR)
        motion.needleL = l.isFinite ? l : 0
        motion.needleR = r.isFinite ? r : 0
    }

    /// RMS (0...1) → needle position (0...1) on a -20...+3 VU scale, 0 VU = -16 dBFS.
    static func vu(_ rms: Double) -> Double {
        guard rms > 1e-5 else { return 0 }
        let db = 20 * log10(rms) + 16
        return min(1.08, pow(10, db / 20) / 1.4125)
    }

    // MARK: system integration

    private func setSession(exclusive: Bool) {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default, options: exclusive ? [] : [.mixWithOthers])
        try? s.setActive(true)
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = (settings.keepAwake || settings.pocketMode) && isRunning
    }

    private static var routeIsCar: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { $0.portType == .carAudio }
    }

    private func observeSystem() {
        let nc = NotificationCenter.default
        inCar = Self.routeIsCar
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.inCar != Self.routeIsCar else { return }
            self.inCar.toggle()
            self.updateNowPlaying()
        })
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            switch type {
            case .began:
                self.log("interrupted")
                if self.radio.isOn {
                    if !self.radio.isHeld { self.radio.hold(); self.radioHeldBySystem = true }
                    return
                }
                // The car's sound went over to the call a moment ago and paused the tape:
                // it's the call's doing, so it carries on after that too.
                if self.transport == .playing, self.isPaused, CACurrentMediaTime() - self.routeLostAt < 3 {
                    self.pausedBySystem = true
                }
                // A call or another app took the audio: pause quietly, to carry on after.
                guard self.isRunning, !self.takenByOurselves else { return }
                self.togglePause(quietly: true)
                self.pausedBySystem = true
            case .ended:
                let opts = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt)
                    .map(AVAudioSession.InterruptionOptions.init(rawValue:)) ?? []
                self.log("interruption over, resume=\(opts.contains(.shouldResume))")
                if self.radioHeldBySystem, opts.contains(.shouldResume) {
                    self.stayAwakeToStart()
                    self.radio.release()
                }
                self.radioHeldBySystem = false
                if self.pausedBySystem, opts.contains(.shouldResume), self.transport == .playing, self.isPaused {
                    self.stayAwakeToStart()
                    self.togglePause(quietly: true)
                }
                self.pausedBySystem = false
            @unknown default:
                break
            }
        })
        // Another app's audio asks the ones that mix to fall silent (a recording, a call's
        // sound): pause, as a music app does, and carry on when it's done.
        observers.append(nc.addObserver(forName: AVAudioSession.silenceSecondaryAudioHintNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let raw = note.userInfo?[AVAudioSessionSilenceSecondaryAudioHintTypeKey] as? UInt,
                  let type = AVAudioSession.SilenceSecondaryAudioHintType(rawValue: raw) else { return }
            switch type {
            case .begin:
                guard self.isRunning, !self.takenByOurselves else { return }
                self.togglePause(quietly: true)
                self.pausedBySystem = true
            case .end:
                if self.pausedBySystem, self.transport == .playing, self.isPaused { self.togglePause(quietly: true) }
                self.pausedBySystem = false
            @unknown default:
                break
            }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            // iOS restarted its audio: every player made before is dead. Build them again,
            // with the tape where it was, playing on if it was playing.
            self?.rebuildAudio()
        })
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            guard let self,
                  let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            self.log("lost the car or headphones")
            if self.radio.isOn {
                if !self.radio.isHeld { self.radio.hold() }
                return
            }
            guard self.isRunning else { return }
            self.routeLostAt = CACurrentMediaTime()
            // Headphones pulled: pause, like a real player's jack switch, without a key
            // sound out of the speaker the music just left.
            self.togglePause(quietly: true)
        })
        observers.append(nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.persist()
            // On disk before the app may be suspended.
            self.library.waitForSaves()
            // Keys still held on screen can't be let go once the app is gone.
            if self.cue != 0 { self.endCue() }
            self.runBackgroundClock()
            self.settleInBackground()
        })
        observers.append(nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            if self?.carConnected != true {
                self?.bgTimer?.invalidate()
                self?.bgTimer = nil
            }
            self?.wake()
            // Apple Music may have been paused or started from the car meanwhile.
            (self?.backend as? SystemMusicBackend)?.noticeOutsidePlay()
        })
    }

    /// After iOS resets its audio services: new players for the tape and the sounds.
    private func rebuildAudio() {
        let wasRunning = isRunning
        let wasPaused = transport == .playing && isPaused
        halt()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        fx.reload()
        if let t = tape {
            backend?.unload()
            let b: TapeBackend = t.source == .files ? FileTapeBackend(library: library) : SystemMusicBackend()
            b.onMusicFinished = { [weak self] in self?.updateNowPlaying() }
            b.onExternalPause = { [weak self] in self?.externalStop() }
            (b as? SystemMusicBackend)?.onExternalPlay = { [weak self] in self?.externalPlay() }
            backend = b
            backendSide = nil
            applySettings()
            loadSide()
        }
        if wasRunning || wasPaused, tape != nil {
            pressPlay()
            if wasPaused { togglePause(quietly: true) }
        }
        updateNowPlaying()
    }

    /// The deck's clock while the app is in the background (the display link stops
    /// there): only while a tape is actually playing or winding, never while stopped
    /// or paused.
    private func runBackgroundClock() {
        guard carConnected || UIApplication.shared.applicationState == .background, bgTimer == nil,
              isRunning || transport == .fastForward || transport == .rewind else { return }
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self else { return }
            // In the car with the phone's screen on too, its display is already the clock.
            if !self.carConnected || CACurrentMediaTime() - self.lastTick > 0.2 { self.tick(CACurrentMediaTime()) }
            if !self.isRunning, self.transport != .fastForward, self.transport != .rewind {
                self.bgTimer?.invalidate()
                self.bgTimer = nil
                self.settleInBackground()
            }
        }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        bgTimer = t
    }

    /// In the background with nothing playing: stop the clock and every sound, let the
    /// audio hardware go, and (once stopped) hand the audio back to other apps, so a stopped
    /// or paused Spindle does no work and makes no sound until it's played again.
    private func settleInBackground() {
        guard UIApplication.shared.applicationState == .background,
              !isRunning, transport != .fastForward, transport != .rewind, !radio.isOn else { return }
        bgTimer?.invalidate()
        bgTimer = nil
        haptics.stopRumble()
        fx.silence()
        backend?.sleep()
        // Paused isn't finished: keep the audio session, as music apps do. Given back, the
        // car's PLAY could go to another app, and iOS wouldn't say when a call was over.
        guard transport == .stopped else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    enum SystemCommand: String { case play, pause, toggle }

    /// PLAY or PAUSE from outside the app: a car's steering wheel, headphones, the Lock
    /// Screen. It goes by what is really heard, since a car, a call or iOS's own player may
    /// have paused the music without the deck knowing: a PLAY must then play, not be told
    /// the tape is already running. False with nothing to play.
    @discardableResult
    func system(_ command: SystemCommand) -> Bool {
        log("\(command.rawValue) pressed")
        defer { log("  after \(command.rawValue)") }
        if radio.isOn {
            radioHeldBySystem = false
            if command == .play || (command == .toggle && radio.isHeld) {
                stayAwakeToStart()
                radio.release()
            } else {
                radio.hold()
            }
            return true
        }
        guard tape != nil else { return false }
        if isRunning, cue == 0, !runout, positionInSide < musicLength - 0.5, let b = backend, !b.isSounding { pauseFromOutside() }
        if command == .play || (command == .toggle && !isRunning) {
            if isRunning { return true }
            stayAwakeToStart()
            if transport == .playing { togglePause() } else { pressPlay(fromSystem: true) }
        } else {
            // Paused by hand: a call ending mustn't start it again.
            pausedBySystem = false
            // Asked of the player too, even if it looked quiet: between two songs it does.
            if isRunning { togglePause() } else if transport == .playing { backend?.pause() }
        }
        return true
    }

    /// In the background a paused app is soon put to sleep. Ask for long enough to get the
    /// audio back and hear the music start (Apple Music can take several seconds, and right
    /// after a call the first try may be refused); playing then keeps the app awake itself.
    private func stayAwakeToStart() {
        guard UIApplication.shared.applicationState != .active, startTask == .invalid else { return }
        startTask = UIApplication.shared.beginBackgroundTask(withName: "Start the music") { [weak self] in self?.endStartTask() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.endStartTask() }
    }

    private func endStartTask() {
        guard startTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(startTask)
        startTask = .invalid
    }

    /// The phone-test build's record of what was asked and what happened (ControlsLog).
    private func log(_ what: @autoclosure () -> String) {
        #if SPINDLE_STUDIO_PHONE_TEST
        let route = AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portType.rawValue).joined(separator: "+")
        let source = radio.isOn ? (radio.isHeld ? "radio held" : "radio")
            : "\(tape.map { $0.source.rawValue } ?? "no tape") \(transport)\(isPaused ? " paused" : "") sounding=\(backend?.isSounding == true)"
        let app = UIApplication.shared.applicationState
        ControlsLog.add("\(what()) | \(source) | \(route) | \(app == .active ? "on screen" : app == .background ? "background" : "inactive")")
        #endif
    }

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        let keys: [(MPRemoteCommand, SystemCommand)] = [(c.playCommand, .play), (c.pauseCommand, .pause), (c.togglePlayPauseCommand, .toggle)]
        for (command, ask) in keys {
            command.addTarget { [weak self] _ in
                self?.system(ask) == true ? .success : .noActionableNowPlayingItem
            }
        }
        // On the radio there are no songs to skip: the tape stays where it is.
        c.nextTrackCommand.addTarget { [weak self] _ in
            guard let self, !self.radio.isOn else { return .commandFailed }
            self.skip(1)
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            guard let self, !self.radio.isOn else { return .commandFailed }
            self.skip(-1)
            return .success
        }
        // Dragging the Lock Screen scrubber winds the tape to that point in the song.
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let self, !self.radio.isOn, let e = event as? MPChangePlaybackPositionCommandEvent,
                  let i = self.currentTrack, i < self.sideDurations.count else { return .commandFailed }
            let target = self.trackStarts[i] + min(max(0, e.positionTime), self.sideDurations[i] - 0.5)
            self.seek(to: target, play: self.isRunning)
            return .success
        }
    }

    /// Built outside any actor: the system asks for the image on a background queue.
    private static func artwork(_ art: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: art.size) { @Sendable _ in art }
    }

    /// The cover; in the car, the chosen player with the tape in it.
    private func nowPlayingPicture(_ tape: Tape) -> UIImage? {
        if inCar || carConnected, Thread.isMainThread {
            let player = settings.player, side = faceUp, library = self.library
            if let img = MainActor.assumeIsolated({ PlayerPicture.image(player: player, tape: tape, side: side, library: library) }) {
                return img
            }
        }
        return library.artwork(for: tape)
    }

    private func updateNowPlaying() {
        if radio.isOn { return }
        guard let tape, tape.source == .files else {
            // Apple Music tapes: iOS's player shows its own song. Nothing left over from a
            // file tape may stand beside it, or the car's buttons have two players to choose.
            if MPNowPlayingInfoCenter.default().nowPlayingInfo != nil { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil }
            return
        }
        var info: [String: Any] = [:]
        let p = positionInSide
        if let ref = currentTrackRef, let i = currentTrack, i < sideDurations.count {
            info[MPMediaItemPropertyTitle] = ref.title
            info[MPMediaItemPropertyArtist] = ref.artist
            info[MPMediaItemPropertyPlaybackDuration] = sideDurations[i]
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = max(0, p - trackStarts[i])
        } else {
            info[MPMediaItemPropertyTitle] = "Blank tape"
            info[MPMediaItemPropertyArtist] = tape.artist
            info[MPMediaItemPropertyPlaybackDuration] = sideLength
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = p
        }
        info[MPMediaItemPropertyAlbumTitle] = "\(tape.title) · Side \(playingSide.letter)"
        info[MPNowPlayingInfoPropertyPlaybackRate] = isRunning ? 1.0 : 0.0
        if let art = nowPlayingPicture(tape) {
            info[MPMediaItemPropertyArtwork] = Self.artwork(art)
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isRunning ? .playing : (transport == .stopped ? .stopped : .paused)
    }
}
