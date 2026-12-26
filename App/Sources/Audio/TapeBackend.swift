import Foundation

/// Something that can play the *music* portion of one side of a tape.
/// The deck owns the physical clock; a backend only knows about music time
/// (0 ... sum of track durations for the side).
protocol TapeBackend: AnyObject {
    /// Called when the last track of the side has finished.
    var onMusicFinished: (() -> Void)? { get set }
    /// Called when playback was stopped from outside (Control Center, another app…).
    var onExternalPause: (() -> Void)? { get set }
    /// Whether the backend can render its own effects (EQ, hiss, wow & flutter, cue).
    var supportsEffects: Bool { get }

    /// Prepare a side. Returns the real duration of every track.
    func load(tracks: [TrackRef]) -> [Double]
    func play(at musicTime: Double)
    func pause()
    var position: Double { get }
    var isPlaying: Bool { get }

    /// Playback-rate multiplier (wow & flutter, cue). 1 = normal.
    func setRate(_ rate: Float)
    func setHiss(_ amplitude: Float)
    func setVolume(_ volume: Float)
    func applyTone(_ type: TapeType, enabled: Bool)
    /// Latest output level (0...1) per channel, or nil if the backend can't meter.
    func levels() -> (Float, Float)?
    /// Called every frame by the deck.
    func tick()
    func unload()
    /// Nothing is meant to sound: let the audio hardware go now (in the background the
    /// deck's frame clock stops, so the backend can't wait to notice by itself).
    func sleep()
    /// Whether the music is really going, asking whatever plays it.
    var isSounding: Bool { get }
    /// The music was paused by someone else: note where, without touching the player.
    func wasPausedOutside()
}

extension TapeBackend {
    func sleep() {}
    var isSounding: Bool { isPlaying }
    func wasPausedOutside() { pause() }
}
