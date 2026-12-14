import SwiftUI
import Observation

enum LayoutMode: String, CaseIterable, Identifiable {
    case auto, portable, studio
    var id: String { rawValue }
    var name: String {
        switch self {
        case .auto: "Automatic (follows the fold)"
        case .portable: "Always pocket player"
        case .studio: "Always studio deck"
        }
    }
}

enum AutoReverseMode: String, CaseIterable, Identifiable {
    case off, once, loop
    var id: String { rawValue }
    var name: String {
        switch self {
        case .off: "Off – stop at end of side"
        case .once: "Play side B, then stop"
        case .loop: "Continuous"
        }
    }
    var symbol: String { switch self { case .off: "→"; case .once: "⇄"; case .loop: "∞" } }
}

/// User preferences, persisted to UserDefaults when `save()` is called.
@Observable
final class AppSettings {
    var layoutMode: LayoutMode = .auto
    /// Deck-style ritual: insert a tape on the inner screen, close the phone, music starts.
    var foldToPlay = true
    var unfoldToPause = false
    var autoReverse: AutoReverseMode = .off
    /// Tape character is opt-in: clean playback unless the user dials it in.
    var hiss: Double = 0
    var wowFlutter: Double = 0
    var tapeEQ = true
    var mechanicalSounds: Double = 0.8
    /// Individual sounds switched off (SoundFX file names).
    var mutedSounds: Set<String> = []
    var haptics = true
    var motionLighting = true
    var keepAwake = false
    /// Show the tape on the Lock Screen and in the Dynamic Island, with working keys.
    /// While playing, never lock: dim to black instead, and wake to the player on a tap.
    var pocketMode = false
    var playerID: String = PlayerModel.defaultID
    var player: PlayerModel { PlayerModel.find(playerID) }
    var volume: Double = 0.85

    private let d = UserDefaults.standard

    init() {
        if let v = d.string(forKey: "layoutMode").flatMap(LayoutMode.init(rawValue:)) { layoutMode = v }
        if let v = d.string(forKey: "autoReverse").flatMap(AutoReverseMode.init(rawValue:)) { autoReverse = v }
        if let v = d.string(forKey: "playerID") { playerID = PlayerModel.find(v).id }
        if d.object(forKey: "foldToPlay") != nil { foldToPlay = d.bool(forKey: "foldToPlay") }
        if d.object(forKey: "unfoldToPause") != nil { unfoldToPause = d.bool(forKey: "unfoldToPause") }
        if d.object(forKey: "hiss") != nil { hiss = d.double(forKey: "hiss") }
        if d.object(forKey: "wowFlutter") != nil { wowFlutter = d.double(forKey: "wowFlutter") }
        if d.object(forKey: "tapeEQ") != nil { tapeEQ = d.bool(forKey: "tapeEQ") }
        if d.object(forKey: "mechanicalSounds") != nil { mechanicalSounds = d.double(forKey: "mechanicalSounds") }
        if d.object(forKey: "haptics") != nil { haptics = d.bool(forKey: "haptics") }
        if d.object(forKey: "motionLighting") != nil { motionLighting = d.bool(forKey: "motionLighting") }
        if d.object(forKey: "keepAwake") != nil { keepAwake = d.bool(forKey: "keepAwake") }
        if d.object(forKey: "pocketMode") != nil { pocketMode = d.bool(forKey: "pocketMode") }
        if d.object(forKey: "volume") != nil { volume = d.double(forKey: "volume") }
        if let m = d.stringArray(forKey: "mutedSounds") { mutedSounds = Set(m) }
        // 1.2: hiss and wow & flutter became opt-in. Reset the old non-zero defaults once.
        if !d.bool(forKey: "cleanByDefault") {
            hiss = 0
            wowFlutter = 0
            autoReverse = .off
            d.set(AutoReverseMode.off.rawValue, forKey: "autoReverse")
            d.set(true, forKey: "cleanByDefault")
            d.set(0.0, forKey: "hiss")
            d.set(0.0, forKey: "wowFlutter")
        }
    }

    func save() {
        d.set(layoutMode.rawValue, forKey: "layoutMode")
        d.set(autoReverse.rawValue, forKey: "autoReverse")
        d.set(playerID, forKey: "playerID")
        d.set(foldToPlay, forKey: "foldToPlay")
        d.set(unfoldToPause, forKey: "unfoldToPause")
        d.set(hiss, forKey: "hiss")
        d.set(wowFlutter, forKey: "wowFlutter")
        d.set(tapeEQ, forKey: "tapeEQ")
        d.set(mechanicalSounds, forKey: "mechanicalSounds")
        d.set(haptics, forKey: "haptics")
        d.set(motionLighting, forKey: "motionLighting")
        d.set(keepAwake, forKey: "keepAwake")
        d.set(pocketMode, forKey: "pocketMode")
        d.set(volume, forKey: "volume")
        d.set(Array(mutedSounds).sorted(), forKey: "mutedSounds")
    }
}
