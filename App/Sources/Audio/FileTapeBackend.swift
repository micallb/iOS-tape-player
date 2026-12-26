import AVFoundation

/// Shared between the audio render/tap threads and the main thread.
/// Plain stores of Float are fine here: a torn read just means one odd meter frame.
final class AudioShared {
    var hissTarget: Float = 0
    var hissAmp: Float = 0
    var seedL: UInt32 = 0x1234_5678
    var seedR: UInt32 = 0x0BAD_F00D
    var pinkL: (Float, Float, Float) = (0, 0, 0)
    var pinkR: (Float, Float, Float) = (0, 0, 0)
    private let lock = NSLock()
    private var levelL: Float = 0
    private var levelR: Float = 0
    /// Loudest sample out of the recording itself (before volume), since it last started.
    private var music: Float = 0
    private var musicBuffers = 0

    func heard(_ peak: Float) {
        lock.lock(); music = max(music, peak); musicBuffers += 1; lock.unlock()
    }

    func resetMusic() {
        lock.lock(); music = 0; musicBuffers = 0; lock.unlock()
    }

    func musicHeard() -> (peak: Float, buffers: Int) {
        lock.lock(); defer { lock.unlock() }
        return (music, musicBuffers)
    }

    func setLevels(_ l: Float, _ r: Float) {
        lock.lock(); levelL = l; levelR = r; lock.unlock()
    }

    func levels() -> (Float, Float) {
        lock.lock(); defer { lock.unlock() }
        return (levelL, levelR)
    }
}

/// Plays imported audio files through a tape-emulation chain:
/// player → adapter → varispeed (wow & flutter, cue) → EQ (tape formulation) → mixer ← hiss
///
/// Recordings come in every shape (podcasts are often mono, 22 or 48 kHz). The adapter is
/// a mixer, so it converts whatever the player gives it; everything after it runs at one
/// fixed stereo 44.1 kHz and is never rewired.
final class FileTapeBackend: TapeBackend {
    var onMusicFinished: (() -> Void)?
    var onExternalPause: (() -> Void)?
    let supportsEffects = true

    private let library: TapeLibrary
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let adapter = AVAudioMixerNode()
    private let varispeed = AVAudioUnitVarispeed()
    private let eq = AVAudioUnitEQ(numberOfBands: 3)
    private let shared = AudioShared()
    private var hissNode: AVAudioSourceNode?
    private var configObserver: NSObjectProtocol?

    private var urls: [URL?] = []
    private var durations: [Double] = []
    private var starts: [Double] = []
    private var files: [Int: AVAudioFile] = [:]
    private var connectedFormat: AVAudioFormat?
    private var generation = 0
    private var playStart: Double = 0
    private var pausedAt: Double = 0
    private var lastScheduled = -1
    private var idleFrames = 0
    private(set) var isPlaying = false

    init(library: TapeLibrary) {
        self.library = library
        engine.attach(player)
        engine.attach(adapter)
        engine.attach(varispeed)
        engine.attach(eq)
        let stereo = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        let hiss = FileTapeBackend.makeHissNode(shared)
        hissNode = hiss
        engine.attach(hiss)
        engine.connect(hiss, to: engine.mainMixerNode, format: stereo)
        engine.connect(adapter, to: varispeed, fromBus: 0, toBus: 0, format: stereo)
        engine.connect(varispeed, to: eq, fromBus: 0, toBus: 0, format: stereo)
        engine.connect(eq, to: engine.mainMixerNode, fromBus: 0, toBus: 0, format: stereo)
        connectPlayer(stereo)
        installMeter()
        installMusicCheck()
        engine.prepare()
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            self?.handleConfigurationChange()
        }
    }

    deinit {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        engine.mainMixerNode.removeTap(onBus: 0)
        adapter.removeTap(onBus: 0)
        engine.stop()
    }

    // MARK: graph

    private static func makeHissNode(_ s: AudioShared) -> AVAudioSourceNode {
        AVAudioSourceNode { _, _, frameCount, bufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(bufferList)
            var amp = s.hissAmp
            let target = s.hissTarget
            for frame in 0..<Int(frameCount) {
                amp += (target - amp) * 0.0004
                s.seedL = s.seedL &* 1_664_525 &+ 1_013_904_223
                s.seedR = s.seedR &* 1_103_515_245 &+ 12345
                let wl = Float(Int32(bitPattern: s.seedL)) / Float(Int32.max)
                let wr = Float(Int32(bitPattern: s.seedR)) / Float(Int32.max)
                // Paul Kellet's economy pink filter, mixed with white: bright tape hiss.
                s.pinkL = (0.99765 * s.pinkL.0 + wl * 0.0990460, 0.96300 * s.pinkL.1 + wl * 0.2965164, 0.57 * s.pinkL.2 + wl * 1.0526913)
                s.pinkR = (0.99765 * s.pinkR.0 + wr * 0.0990460, 0.96300 * s.pinkR.1 + wr * 0.2965164, 0.57 * s.pinkR.2 + wr * 1.0526913)
                let pl = (s.pinkL.0 + s.pinkL.1 + s.pinkL.2 + wl * 0.1848) * 0.16
                let pr = (s.pinkR.0 + s.pinkR.1 + s.pinkR.2 + wr * 0.1848) * 0.16
                let l = (wl * 0.45 + pl * 0.55) * amp
                let r = (wr * 0.45 + pr * 0.55) * amp
                for (i, buffer) in abl.enumerated() {
                    guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                    data[frame] = i == 0 ? l : r
                }
            }
            s.hissAmp = amp
            return noErr
        }
    }

    /// The player feeds the adapter in the recording's own format.
    private func connectPlayer(_ format: AVAudioFormat) {
        engine.disconnectNodeOutput(player)
        engine.connect(player, to: adapter, fromBus: 0, toBus: 0, format: format)
        adapter.outputVolume = 1
        player.volume = 1
        connectedFormat = format
    }

    /// Listens to what comes out of the recording, before any volume, to tell
    /// "the file is silent" apart from "the volume is down".
    private func installMusicCheck() {
        let s = shared
        adapter.installTap(onBus: 0, bufferSize: 2048, format: nil) { buffer, _ in
            guard let data = buffer.floatChannelData else { return }
            let n = Int(buffer.frameLength)
            var peak: Float = 0
            for c in 0..<Int(buffer.format.channelCount) {
                let p = data[c]
                for i in stride(from: 0, to: n, by: 4) { peak = max(peak, abs(p[i])) }
            }
            s.heard(peak)
        }
    }

    private func installMeter() {
        let s = shared
        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
            guard let data = buffer.floatChannelData else { return }
            let n = Int(buffer.frameLength)
            guard n > 0 else { return }
            let channels = Int(buffer.format.channelCount)
            func rms(_ c: Int) -> Float {
                let p = data[c]
                var sum: Float = 0
                for i in 0..<n { sum += p[i] * p[i] }
                return (sum / Float(n)).squareRoot()
            }
            let l = rms(0)
            s.setLevels(l, channels > 1 ? rms(1) : l)
        }
    }

    /// Starts the engine if it isn't running. Returns whether it runs: starting a player
    /// node on a stopped engine raises an exception and kills the app.
    @discardableResult
    private func startEngine() -> Bool {
        idleFrames = 0
        if engine.isRunning { return true }
        do {
            try engine.start()
        } catch {
            // Usually the audio session lost its route for a moment: ask for it and try once more.
            try? AVAudioSession.sharedInstance().setActive(true)
            do { try engine.start() } catch {
                report("The tape player's audio wouldn't start (\((error as NSError).code))")
            }
        }
        return engine.isRunning
    }

    private func same(_ a: AVAudioFormat, _ b: AVAudioFormat) -> Bool {
        a.sampleRate == b.sampleRate && a.channelCount == b.channelCount
    }

    private func handleConfigurationChange() {
        let wasPlaying = isPlaying
        let pos = position
        isPlaying = false
        generation += 1
        if wasPlaying {
            play(at: pos)
        } else if shared.hissTarget > 0 {
            startEngine()
        }
    }

    // MARK: TapeBackend

    func load(tracks: [TrackRef]) -> [Double] {
        generation += 1
        player.stop()
        isPlaying = false
        files = [:]
        restarts = 0
        urls = tracks.map { library.fileURL(for: $0) }
        durations = tracks.indices.map { i in
            if let f = file(i) { return Double(f.length) / f.processingFormat.sampleRate }
            return tracks[i].duration
        }
        var run = 0.0
        starts = durations.map { d in defer { run += d }; return run }
        pausedAt = 0
        return durations
    }

    private func file(_ i: Int) -> AVAudioFile? {
        if let f = files[i] { return f }
        guard i < urls.count else { return nil }
        guard let url = urls[i] else {
            report("This song on the tape has no recording")
            return nil
        }
        guard FileManager.default.fileExists(atPath: url.path) else {
            report("The recording isn't on this phone any more (\(url.lastPathComponent))")
            return nil
        }
        do {
            let f = try AVAudioFile(forReading: url)
            guard f.length > 0 else {
                report("The recording is empty (\(url.lastPathComponent))")
                return nil
            }
            files[i] = f
            return f
        } catch {
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int).flatMap { $0 } ?? 0
            report("Can't read the recording: \(url.pathExtension.uppercased()), \(size / 1_000_000) MB (\((error as NSError).code))")
            return nil
        }
    }

    /// Say once, on screen, why the tape won't play.
    private var reported = Set<String>()
    private func report(_ text: String) {
        guard !reported.contains(text) else { return }
        reported.insert(text)
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .appleMusicProblem, object: text)
        }
    }

    private func trackIndex(at t: Double) -> Int? {
        guard !durations.isEmpty else { return nil }
        for i in durations.indices where t < starts[i] + durations[i] - 0.01 { return i }
        return nil
    }

    func play(at requested: Double) {
        generation += 1
        let gen = generation
        player.stop()
        isPlaying = false
        let t = requested.isFinite ? max(0, requested) : 0
        guard var idx = trackIndex(at: t) else {
            pausedAt = t
            return
        }
        var offset = max(0, t - starts[idx])
        while idx < durations.count, file(idx) == nil { idx += 1; offset = 0 }
        guard idx < durations.count, let first = file(idx) else {
            pausedAt = t
            DispatchQueue.main.async { [weak self] in
                guard let self, gen == self.generation else { return }
                self.onMusicFinished?()
            }
            return
        }
        let format = first.processingFormat
        if let connectedFormat, same(connectedFormat, format) {
            // keep the graph
        } else {
            if engine.isRunning { engine.stop() }
            connectPlayer(format)
        }
        playFormat = format
        let sr = format.sampleRate
        guard sr > 0, offset.isFinite else { pausedAt = t; return }
        let startFrame = min(AVAudioFramePosition(offset * sr), max(0, first.length - 1))
        playStart = starts[idx] + Double(startFrame) / sr
        pausedAt = playStart
        // The engine must run before anything is scheduled on or played from the player.
        guard startEngine() else { return }
        schedule(first, from: startFrame, count: frames(first.length - startFrame), index: idx, gen: gen)
        var j = idx + 1
        while j < durations.count, let f = file(j), same(f.processingFormat, format) {
            schedule(f, from: 0, count: frames(f.length), index: j, gen: gen)
            j += 1
        }
        lastScheduled = j - 1
        player.play()
        isPlaying = true
        shared.resetMusic()
        playingSince = Date()
        checkedThisPlay = false
    }

    private var playFormat: AVAudioFormat?
    private var playingSince: Date?
    private var checkedThisPlay = false
    private var volume: Float = 1
    private var restarts = 0

    /// A few seconds into playing, check sound is really coming out, and say why if not.
    private func checkSound() {
        guard isPlaying, !checkedThisPlay, let since = playingSince, Date().timeIntervalSince(since) > 4 else { return }
        checkedThisPlay = true
        let (peak, buffers) = shared.musicHeard()
        let fmt = playFormat.map { "\(Int($0.sampleRate / 1000)) kHz, \($0.channelCount == 1 ? "mono" : "\($0.channelCount) ch")" } ?? "?"
        if !engine.isRunning {
            startEngine()
            report("The tape player's audio had stopped; started it again")
        } else if buffers == 0 && restarts < 1 {
            // Nothing even reached the adapter: rebuild the player's link and go again.
            restarts += 1
            let pos = position
            engine.stop()
            connectedFormat = nil
            play(at: pos)
            report("The tape wasn't sounding (\(fmt)); restarted it")
        } else if buffers == 0 {
            report("No sound reaches the tape player (\(fmt))")
        } else if peak < 0.0005 {
            report("The recording is silent here (\(fmt))")
        } else if volume < 0.05 {
            report("The tape volume is turned all the way down")
        }
    }

    private func frames(_ n: AVAudioFramePosition) -> AVAudioFrameCount {
        AVAudioFrameCount(clamping: max(0, n))
    }

    private func schedule(_ f: AVAudioFile, from: AVAudioFramePosition, count: AVAudioFrameCount, index: Int, gen: Int) {
        guard count > 0 else { return }
        player.scheduleSegment(f, startingFrame: from, frameCount: count, at: nil,
                               completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async { self?.segmentFinished(index, gen) }
        }
    }

    private func segmentFinished(_ index: Int, _ gen: Int) {
        guard gen == generation, isPlaying, index == lastScheduled else { return }
        if index + 1 < durations.count {
            play(at: starts[index + 1])
        } else {
            pausedAt = (starts.last ?? 0) + (durations.last ?? 0)
            isPlaying = false
            onMusicFinished?()
        }
    }

    func pause() {
        pausedAt = position
        generation += 1
        player.stop()
        isPlaying = false
    }

    var position: Double {
        guard isPlaying, let nodeTime = player.lastRenderTime, nodeTime.isSampleTimeValid,
              let pt = player.playerTime(forNodeTime: nodeTime), pt.sampleRate > 0 else { return pausedAt }
        return playStart + max(0, Double(pt.sampleTime) / pt.sampleRate)
    }

    func setRate(_ rate: Float) {
        guard rate.isFinite else { return }
        varispeed.rate = min(4, max(0.25, rate))
    }

    func setHiss(_ amplitude: Float) {
        shared.hissTarget = amplitude
        if amplitude > 0 { startEngine() }
    }

    func setVolume(_ volume: Float) {
        self.volume = volume
        engine.mainMixerNode.outputVolume = volume
    }

    func applyTone(_ type: TapeType, enabled: Bool) {
        eq.bypass = !enabled
        let low = eq.bands[0], high = eq.bands[1], cut = eq.bands[2]
        low.filterType = .lowShelf
        low.frequency = 95
        high.filterType = .highShelf
        high.frequency = 8500
        cut.filterType = .lowPass
        cut.bandwidth = 0.5
        switch type {
        case .normal:
            low.gain = 1.8; high.gain = -3.5; cut.frequency = 13_500
        case .chrome:
            low.gain = 1.0; high.gain = -1.5; cut.frequency = 15_500
        case .metal:
            low.gain = 0.6; high.gain = -0.4; cut.frequency = 18_000
        }
        for b in eq.bands { b.bypass = false }
    }

    func levels() -> (Float, Float)? { shared.levels() }

    func tick() {
        checkSound()
        // Let the engine sleep when nothing is audible, to save battery.
        if !isPlaying, shared.hissTarget == 0, shared.hissAmp < 0.0005, engine.isRunning {
            idleFrames += 1
            if idleFrames > 90 {
                engine.pause()
                shared.setLevels(0, 0)
            }
        }
    }

    func sleep() {
        guard !isPlaying else { return }
        shared.hissTarget = 0
        shared.setLevels(0, 0)
        if engine.isRunning { engine.pause() }
    }

    func unload() {
        generation += 1
        player.stop()
        isPlaying = false
        shared.hissTarget = 0
        engine.stop()
    }
}
