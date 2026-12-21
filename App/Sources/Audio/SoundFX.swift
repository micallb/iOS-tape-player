import AVFoundation
import CoreHaptics
import UIKit

/// Mechanical sounds of the deck. Each play is pitched a hair differently so repeated
/// presses never sound like the same sample.
final class SoundFX {
    enum Effect: String, CaseIterable {
        case keyDown = "key_down", keyUp = "key_up", stop, pause
        case doorOpen = "door_open", doorClose = "door_close", insert, remove, flip
        case autostop, click, reverse
    }

    /// Every sound the deck makes, as Settings lists them to switch off one by one.
    static let catalogue: [(id: String, name: String, detail: String)] = [
        ("key_down", "Keys going down", "Play, fast wind"),
        ("key_up", "Keys springing up", "Releasing a key"),
        ("stop", "Stop key", "Stop, with the keys popping up"),
        ("pause", "Pause key", "Pausing and carrying on"),
        ("insert", "Loading a tape", "The cassette sliding into the door"),
        ("remove", "Taking a tape out", "The cassette pulled out of the door"),
        ("door_open", "Eject", "The door springing open"),
        ("door_close", "Door shutting", "The door latching closed"),
        ("flip", "Turning the tape over", "Out, over and back in"),
        ("reverse", "Auto-reverse", "The head turning round at the end of a side"),
        ("autostop", "Auto-stop", "The mechanism letting go at the end of the tape"),
        ("click", "Clicks", "Small switches, the counter, flicking through cases"),
        ("wind_loop", "Fast winding", "Reels spinning on fast forward and rewind"),
        ("motor_loop", "Motor hum", "Under the music, with tape hiss turned up"),
        ("radio_static", "Radio static", "Between stations as you turn the dial"),
    ]

    var volume: Float = 0.8
    /// The voicing of the tape in the deck (Studio): deeper and louder, lighter, or quiet.
    var character: SoundCharacter = .standard
    /// Sounds switched off in Settings (by file name).
    var muted: Set<String> = [] {
        didSet {
            if muted.contains("wind_loop") { stopWind() }
            if muted.contains("motor_loop") { stopMotor() }
            if muted.contains("radio_static") { setStatic(0) }
        }
    }
    private var pools: [Effect: [AVAudioPlayer]] = [:]
    private var next: [Effect: Int] = [:]
    private var wind: AVAudioPlayer?
    private var motor: AVAudioPlayer?
    private var hissLoop: AVAudioPlayer?
    private var fadeTimers: [ObjectIdentifier: Timer] = [:]

    init() { load() }

    /// Every sound made again (after iOS resets its audio, the old players are dead).
    func reload() {
        for t in fadeTimers.values { t.invalidate() }
        fadeTimers = [:]
        pools = [:]
        next = [:]
        load()
    }

    private func load() {
        for e in Effect.allCases {
            guard let url = Bundle.main.url(forResource: e.rawValue, withExtension: "wav") else { continue }
            pools[e] = (0..<3).compactMap { _ in
                let p = try? AVAudioPlayer(contentsOf: url)
                p?.enableRate = true
                p?.prepareToPlay()
                return p
            }
        }
        wind = loop("wind_loop")
        motor = loop("motor_loop")
        hissLoop = loop("radio_static")
    }

    /// The radio's static, at 0...1 of full (follows the dial every frame, so no fade).
    func setStatic(_ level: Float) {
        guard let hissLoop else { return }
        let v = muted.contains("radio_static") ? 0 : volume * 0.7 * max(0, min(1, level))
        if let t = fadeTimers[ObjectIdentifier(hissLoop)] { t.invalidate(); fadeTimers[ObjectIdentifier(hissLoop)] = nil }
        hissLoop.volume = v
        if v > 0.001 {
            if !hissLoop.isPlaying { hissLoop.play() }
        } else if hissLoop.isPlaying {
            hissLoop.pause()
        }
    }

    private func loop(_ name: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return nil }
        p.numberOfLoops = -1
        p.enableRate = true
        p.volume = 0
        p.prepareToPlay()
        return p
    }

    /// Key clunks and clicks are for someone looking at the deck. In the background (a
    /// headphone or Lock Screen press, AirPods taken out, the end of a side) they would
    /// come out of nowhere, so they only sound while Spindle is on screen.
    private var onScreen: Bool { UIApplication.shared.applicationState == .active }

    func play(_ e: Effect, gain: Float = 1) {
        guard onScreen, volume > 0, !muted.contains(e.rawValue), let pool = pools[e], !pool.isEmpty else { return }
        let i = (next[e] ?? 0) % pool.count
        next[e] = i + 1
        let p = pool[i]
        p.currentTime = 0
        p.rate = Float.random(in: 0.96...1.04) * character.rate
        p.volume = min(1, volume * gain * character.gain * Float.random(in: 0.9...1.0))
        p.play()
    }

    /// Hear a voicing once, a key going down and up, without changing the deck's own (the
    /// tape editor, as a sound is chosen). Music playing goes on underneath.
    func preview(character c: SoundCharacter) {
        func once(_ e: Effect) {
            let keep = character
            character = c
            play(e)
            character = keep
        }
        once(.keyDown)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [weak self] in
            guard let self else { return }
            let keep = self.character
            self.character = c
            self.play(.keyUp)
            self.character = keep
        }
    }

    /// Play one sound by its file name, to hear it in Settings (even when it's off).
    func preview(_ id: String) {
        if let e = Effect(rawValue: id), let p = pools[e]?.first {
            p.currentTime = 0
            p.rate = 1
            p.volume = max(0.3, volume)
            p.play()
        } else if let p = id == "wind_loop" ? wind : (id == "motor_loop" ? motor : (id == "radio_static" ? hissLoop : nil)) {
            fade(p, to: max(0.3, volume) * 0.6, duration: 0.15)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self, weak p] in
                if let self, let p { self.fade(p, to: 0, duration: 0.25) }
            }
        }
    }

    func startWind(speed: Float = 1) {
        guard onScreen, let wind, !muted.contains("wind_loop") else { return }
        wind.rate = 0.9 + 0.2 * speed
        fade(wind, to: volume * 0.55, duration: 0.25)
    }

    func stopWind() {
        guard let wind else { return }
        fade(wind, to: 0, duration: 0.18)
    }

    /// The capstan motor's hum under the music. It's noise, so it follows the Tape hiss
    /// setting (level 0...1) and is silent unless you ask for hiss.
    func startMotor(level: Float) {
        guard let motor, !muted.contains("motor_loop") else { return }
        fade(motor, to: volume * 0.16 * max(0, min(1, level)), duration: 0.3)
    }

    func stopMotor() {
        guard let motor else { return }
        fade(motor, to: 0, duration: 0.2)
    }

    /// Every sound stopped at once, no fades (fades need the run loop, which stops when
    /// the app is suspended): before the audio session is handed back to other apps.
    func silence() {
        for t in fadeTimers.values { t.invalidate() }
        fadeTimers = [:]
        for p in [wind, motor, hissLoop].compactMap({ $0 }) {
            p.volume = 0
            if p.isPlaying { p.pause() }
        }
        for pool in pools.values { for p in pool where p.isPlaying { p.stop() } }
    }

    private func fade(_ p: AVAudioPlayer, to target: Float, duration: TimeInterval) {
        let key = ObjectIdentifier(p)
        fadeTimers[key]?.invalidate()
        if target > 0, !p.isPlaying { p.volume = 0; p.play() }
        let startVol = p.volume
        let start = Date()
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self, weak p] t in
            guard let p else { t.invalidate(); return }
            let k = Float(min(1, Date().timeIntervalSince(start) / duration))
            p.volume = startVol + (target - startVol) * k
            if k >= 1 {
                t.invalidate()
                self?.fadeTimers[key] = nil
                if target == 0 { p.pause() }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        fadeTimers[key] = timer
    }
}

/// Key clunks, door latches and the rumble of the motor under your thumb.
final class Haptics {
    var enabled = true
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private var engine: CHHapticEngine?
    private var rumble: CHHapticAdvancedPatternPlayer?

    init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        engine?.isAutoShutdownEnabled = true
        engine?.resetHandler = { [weak self] in try? self?.engine?.start() }
    }

    func latch() { guard enabled else { return }; heavy.impactOccurred(intensity: 0.9) }
    func tap() { guard enabled else { return }; rigid.impactOccurred(intensity: 0.7) }
    func release() { guard enabled else { return }; soft.impactOccurred(intensity: 0.6) }

    func startRumble(intensity: Float) {
        guard enabled, let engine else { return }
        stopRumble()
        do {
            try engine.start()
            let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.15),
            ], relativeTime: 0, duration: 30)
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let p = try engine.makeAdvancedPlayer(with: pattern)
            p.loopEnabled = true
            try p.start(atTime: CHHapticTimeImmediate)
            rumble = p
        } catch {
            rumble = nil
        }
    }

    func stopRumble() {
        try? rumble?.stop(atTime: CHHapticTimeImmediate)
        rumble = nil
    }
}
