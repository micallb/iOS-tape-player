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

enum DeckFinish: String, CaseIterable, Identifiable {
    case silver, graphite, sport, cobalt, pearl
    var id: String { rawValue }
    var name: String {
        switch self {
        case .silver: "Brushed silver"
        case .graphite: "Graphite"
        case .sport: "Sport yellow"
        case .cobalt: "Cobalt"
        case .pearl: "Pearl white"
        }
    }
    /// Colour multiplied over the brushed-metal texture.
    var tint: Color {
        switch self {
        case .silver: Color(red: 0.86, green: 0.86, blue: 0.88)
        case .graphite: Color(red: 0.26, green: 0.26, blue: 0.29)
        case .sport: Color(red: 0.98, green: 0.78, blue: 0.12)
        case .cobalt: Color(red: 0.2, green: 0.33, blue: 0.62)
        case .pearl: Color(red: 0.95, green: 0.94, blue: 0.91)
        }
    }
    var engraving: Color {
        switch self {
        case .graphite, .cobalt: Color.white.opacity(0.78)
        default: Color.black.opacity(0.72)
        }
    }
    var isDark: Bool { self == .graphite || self == .cobalt }
}

/// User preferences, persisted to UserDefaults when `save()` is called.
@Observable
final class AppSettings {
    var layoutMode: LayoutMode = .auto
    /// Deck-style ritual: insert a tape on the inner screen, close the phone, music starts.
    var foldToPlay = true
    var unfoldToPause = false
    var autoReverse: AutoReverseMode = .once
    var hiss: Double = 0.35
    var wowFlutter: Double = 0.5
    var tapeEQ = true
    var mechanicalSounds: Double = 0.8
    var haptics = true
    var motionLighting = true
    var keepAwake = false
    var finish: DeckFinish = .silver
    var volume: Double = 0.85

    private let d = UserDefaults.standard

    init() {
        if let v = d.string(forKey: "layoutMode").flatMap(LayoutMode.init(rawValue:)) { layoutMode = v }
        if let v = d.string(forKey: "autoReverse").flatMap(AutoReverseMode.init(rawValue:)) { autoReverse = v }
        if let v = d.string(forKey: "finish").flatMap(DeckFinish.init(rawValue:)) { finish = v }
        if d.object(forKey: "foldToPlay") != nil { foldToPlay = d.bool(forKey: "foldToPlay") }
        if d.object(forKey: "unfoldToPause") != nil { unfoldToPause = d.bool(forKey: "unfoldToPause") }
        if d.object(forKey: "hiss") != nil { hiss = d.double(forKey: "hiss") }
        if d.object(forKey: "wowFlutter") != nil { wowFlutter = d.double(forKey: "wowFlutter") }
        if d.object(forKey: "tapeEQ") != nil { tapeEQ = d.bool(forKey: "tapeEQ") }
        if d.object(forKey: "mechanicalSounds") != nil { mechanicalSounds = d.double(forKey: "mechanicalSounds") }
        if d.object(forKey: "haptics") != nil { haptics = d.bool(forKey: "haptics") }
        if d.object(forKey: "motionLighting") != nil { motionLighting = d.bool(forKey: "motionLighting") }
        if d.object(forKey: "keepAwake") != nil { keepAwake = d.bool(forKey: "keepAwake") }
        if d.object(forKey: "volume") != nil { volume = d.double(forKey: "volume") }
    }

    func save() {
        d.set(layoutMode.rawValue, forKey: "layoutMode")
        d.set(autoReverse.rawValue, forKey: "autoReverse")
        d.set(finish.rawValue, forKey: "finish")
        d.set(foldToPlay, forKey: "foldToPlay")
        d.set(unfoldToPause, forKey: "unfoldToPause")
        d.set(hiss, forKey: "hiss")
        d.set(wowFlutter, forKey: "wowFlutter")
        d.set(tapeEQ, forKey: "tapeEQ")
        d.set(mechanicalSounds, forKey: "mechanicalSounds")
        d.set(haptics, forKey: "haptics")
        d.set(motionLighting, forKey: "motionLighting")
        d.set(keepAwake, forKey: "keepAwake")
        d.set(volume, forKey: "volume")
    }
}
