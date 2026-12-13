import AVFoundation
import CoreHaptics
import UIKit

/// Mechanical sounds of the deck. Each play is pitched a hair differently so repeated
/// presses never sound like the same sample.
final class SoundFX {
    enum Effect: String, CaseIterable {
        case keyDown = "key_down", keyUp = "key_up", stop, pause
        case doorOpen = "door_open", doorClose = "door_close", insert, flip
        case autostop, click, reverse
    }

    var volume: Float = 0.8
    private var pools: [Effect: [AVAudioPlayer]] = [:]
    private var next: [Effect: Int] = [:]
    private var wind: AVAudioPlayer?
    private var motor: AVAudioPlayer?
    private var fadeTimers: [ObjectIdentifier: Timer] = [:]

    init() {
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

    func play(_ e: Effect, gain: Float = 1) {
        guard volume > 0, let pool = pools[e], !pool.isEmpty else { return }
        let i = (next[e] ?? 0) % pool.count
        next[e] = i + 1
        let p = pool[i]
        p.currentTime = 0
        p.rate = Float.random(in: 0.96...1.04)
        p.volume = volume * gain * Float.random(in: 0.9...1.0)
        p.play()
    }

    func startWind(speed: Float = 1) {
        guard let wind else { return }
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
        guard let motor else { return }
        fade(motor, to: volume * 0.16 * max(0, min(1, level)), duration: 0.3)
    }

    func stopMotor() {
        guard let motor else { return }
        fade(motor, to: 0, duration: 0.2)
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
