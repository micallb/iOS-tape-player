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

/// How the crate of tapes is shown: looked down into, spines up, or as solid cases to flick through.
enum CrateStyle: String, CaseIterable, Identifiable {
    case topDown, threeD
    var id: String { rawValue }
    var name: String { self == .topDown ? "Top-down" : "3D" }
}

/// Where the tape crate's buttons sit on the closed Duo: down the cover screen's side
/// column, which is otherwise left empty, or along the top as before.
/// How tall the now playing bar is when it slides out of the side drawer, like a
/// ribbon: compact (one line) or expanded (more room for the song and its time).
enum RibbonSize: String, CaseIterable, Identifiable {
    case compact, expanded
    var id: String { rawValue }
    var name: String { self == .compact ? "Compact" : "Expanded" }
}

/// How the player is shown: its flat face, or the solid machine to turn round and press.
enum PlayerStyle: String, CaseIterable, Identifiable {
    case flat, threeD
    var id: String { rawValue }
    var name: String { self == .flat ? "2D" : "3D" }
}

/// Which edition to record when an album or song comes both explicit and clean.
enum VersionPreference: String, CaseIterable, Identifiable {
    case explicit, clean, both
    var id: String { rawValue }
    var name: String {
        switch self {
        case .explicit: "Explicit"
        case .clean: "Clean"
        case .both: "Show both, I'll pick"
        }
    }
}

/// User preferences, persisted to UserDefaults when `save()` is called.
@Observable
final class AppSettings {
    var layoutMode: LayoutMode = .auto
    /// Deck-style ritual: insert a tape on the inner screen, close the phone, music starts.
    /// Off unless chosen, like unfold to pause (MB's review, 1.29.92).
    var foldToPlay = false
    var unfoldToPause = false
    /// A tape plays through, side A then side B, and stops: the default experience.
    var autoReverse: AutoReverseMode = .once
    /// A little tape character by default: some hiss and hum, a touch of wow & flutter.
    var hiss: Double = 0.25
    var wowFlutter: Double = 0.05
    /// The formulation's tone curve. No longer offered in Settings: every tape is Type IV
    /// metal, whose curve is all but flat, so the switch changed nothing you could hear.
    /// Kept (on) so a stored value still reads.
    var tapeEQ = true
    var mechanicalSounds: Double = 0.8
    /// Individual sounds switched off (SoundFX file names).
    var mutedSounds: Set<String> = []
    /// The deck's key and door sounds take the player's own voicing (a home deck deeper,
    /// a soft-keyed portable lighter) for tapes that don't set their own. Off: as recorded.
    var soundsFollowPlayer = true
    var haptics = true
    var motionLighting = true
    var keepAwake = false
    /// Show the tape on the Lock Screen and in the Dynamic Island, with working keys.
    /// While playing, never lock: dim to black instead, and wake to the player on a tap.
    var pocketMode = false
    var playerID: String = PlayerModel.defaultID
    /// The player as used: the saved one, or, if it's a Studio player and Studio is
    /// definitely not unlocked, the last free one (the Studio choice stays saved).
    var player: PlayerModel {
        let m = PlayerModel.find(playerID)
        if Studio.shared.keeps(m.studioItem) { return m }
        return PlayerModel.find(d.string(forKey: "lastFreePlayerID") ?? PlayerModel.defaultID)
    }
    var volume: Double = 0.85
    var crateStyle: CrateStyle = .topDown
    var playerStyle: PlayerStyle = .flat
    /// The room everything is set in (Settings › Look). Stored by its stable name.
    var environment: SpindleEnvironment = .standard
    /// The room as drawn: the saved choice, unless it's a Studio room and Studio is
    /// definitely not unlocked (or a personal room that's gone), when it's the standard
    /// room. The saved choice is never overwritten by this.
    var activeEnvironment: SpindleEnvironment {
        let e = environment
        guard Studio.shared.keeps(e.studioItem) else { return .standard }
        if e == .personal, PersonalRooms.shared.active == nil { return .standard }
        return e
    }
    /// A room with its own type and colours (The Listening Room) brings them with it.
    /// Off keeps the room's photographs and light with Spindle's usual look. Stored apart
    /// from the room, so choosing another room and coming back finds it as it was left.
    var matchRoomAppearance = true
    var versions: VersionPreference = .explicit
    /// 2D: a machine's side keys wait in a drawer at the right edge, so the machine fills
    /// the screen. Off: they stand beside it, as before 1.30.
    var keysInDrawer = true
    /// 2D: the now playing bar (tape/radio switch, song, skip) waits in a drawer at the
    /// bottom edge. Off: it sits under the machine, always in view.
    var nowPlayingInDrawer = true
    /// Drag across the now playing bar to wind through the song.
    var scrubNowPlaying = true
    /// How tall the now playing bar is when it slides out of the side drawer.
    var nowPlayingRibbon: RibbonSize = .expanded
    /// A tape picked from the crate and played starts from the very start of side A.
    /// On: it picks up where it was last played, as before 1.29.94.
    var resumeTapes = false
    /// The little hints (what a gesture does, where a button went) show once each and
    /// then never again. On brings every one of them back (MB: hints show once).
    var showHints = false
    /// The opened Duo: the tape you put in and play shows in 3D on the left screen.
    var playingTapeIn3D = true
    /// Just Listen on the opened Duo: the player takes the whole screen. Off: it keeps
    /// its own size, beside the room.
    var justListenFillsScreen = false
    /// The control column down the right edge: the keys in their order, and the ones
    /// switched off (MB: let people reorder and hide them; today's set is the default).
    var columnOrder: [ColumnItem] = ColumnItem.allCases
    var columnHidden: Set<ColumnItem> = []
    /// The column's keys as shown: in the chosen order (any key added since goes at the
    /// end), without the hidden ones. Settings always shows.
    var columnItems: [ColumnItem] {
        columnOrderShown.filter { !$0.canHide || !columnHidden.contains($0) }
    }
    /// The machine's side keys go to the column: chosen, and not hidden from it (hidden,
    /// they stand beside the machine instead, so a player never loses its keys).
    var keysToColumn: Bool { keysInDrawer && !columnHidden.contains(.keys) }
    /// The now playing bar waits for its key: chosen, and the key not hidden (hidden, the
    /// bar sits under the machine).
    var stripAway: Bool { nowPlayingInDrawer && !columnHidden.contains(.nowPlaying) }
    /// Every key in the chosen order, any key added since at the end.
    var columnOrderShown: [ColumnItem] {
        var order: [ColumnItem] = []
        for item in columnOrder where !order.contains(item) { order.append(item) }
        for item in ColumnItem.allCases where !order.contains(item) { order.append(item) }
        return order
    }

    private let d: UserDefaults

    /// The defaults to read and write: the app's own, or a test's.
    init(defaults: UserDefaults = .standard) {
        d = defaults
        reload()
    }

    /// Read the preferences from UserDefaults (at launch, and after a restore).
    func reload() {
        if let v = d.string(forKey: "layoutMode").flatMap(LayoutMode.init(rawValue:)) { layoutMode = v }
        if let v = d.string(forKey: "autoReverse").flatMap(AutoReverseMode.init(rawValue:)) { autoReverse = v }
        if let v = d.string(forKey: "playerID") { playerID = PlayerModel.find(v).id }
        if d.object(forKey: "foldToPlay") != nil { foldToPlay = d.bool(forKey: "foldToPlay") }
        if d.object(forKey: "resumeTapes") != nil { resumeTapes = d.bool(forKey: "resumeTapes") }
        if d.object(forKey: "showHints") != nil { showHints = d.bool(forKey: "showHints") }
        if d.object(forKey: "playingTapeIn3D") != nil { playingTapeIn3D = d.bool(forKey: "playingTapeIn3D") }
        if d.object(forKey: "justListenFillsScreen") != nil { justListenFillsScreen = d.bool(forKey: "justListenFillsScreen") }
        if let raw = d.stringArray(forKey: "columnOrder") {
            let order = raw.compactMap(ColumnItem.init(rawValue:))
            if !order.isEmpty { columnOrder = order }
        }
        if let raw = d.stringArray(forKey: "columnHidden") {
            columnHidden = Set(raw.compactMap(ColumnItem.init(rawValue:)))
        }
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
        // A tape left almost silent (a talk-over dip that stuck, a slip of the knob) plays
        // as if broken: start each launch audible.
        if volume < 0.3 { volume = 0.85 }
        if let m = d.stringArray(forKey: "mutedSounds") { mutedSounds = Set(m) }
        if d.object(forKey: "soundsFollowPlayer") != nil { soundsFollowPlayer = d.bool(forKey: "soundsFollowPlayer") }
        if let v = d.string(forKey: "crateStyle").flatMap(CrateStyle.init(rawValue:)) {
            crateStyle = v
        } else if d.string(forKey: "browserMode") == "cases" {
            // Before 1.22 the crate's look was a button beside the others; keep what was chosen.
            crateStyle = .threeD
        }
        if let v = d.string(forKey: "playerStyle").flatMap(PlayerStyle.init(rawValue:)) { playerStyle = v }
        // A brand-new install (nothing ever saved: not even the one-time clean-playback
        // mark every launch since 1.2 writes) opens in the signature room, saved straight
        // away so the next launch reads it back. Anything else with no room saved (settings
        // or a backup from before rooms), or a name this version doesn't know: the
        // standard room, exactly as before, so nobody's room changes under them.
        if let stored = d.string(forKey: "environment") {
            let room = SpindleEnvironment(rawValue: stored) ?? .standard
            // A room that's no longer offered reads as the standard room.
            environment = SpindleEnvironment.retired.contains(room) ? .standard : room
        } else if AppSettings.isFirstLaunch(d) {
            environment = .firstLaunch
            d.set(environment.rawValue, forKey: "environment")
        } else {
            environment = .standard
        }
        if d.object(forKey: "matchRoomAppearance") != nil { matchRoomAppearance = d.bool(forKey: "matchRoomAppearance") }
        if let v = d.string(forKey: "versions").flatMap(VersionPreference.init(rawValue:)) { versions = v }
        if d.object(forKey: "keysInDrawer") != nil { keysInDrawer = d.bool(forKey: "keysInDrawer") }
        if d.object(forKey: "nowPlayingInDrawer") != nil { nowPlayingInDrawer = d.bool(forKey: "nowPlayingInDrawer") }
        if d.object(forKey: "scrubNowPlaying") != nil { scrubNowPlaying = d.bool(forKey: "scrubNowPlaying") }
        // Expanded unless a size is stored: a missing or unknown value (a new install, or a
        // backup from before the setting) reads as Expanded every time. A stored Compact is
        // kept, chosen or not: older versions saved their Compact default too, and there's
        // no telling those apart from a real choice.
        nowPlayingRibbon = d.string(forKey: "nowPlayingRibbon").flatMap(RibbonSize.init(rawValue:)) ?? .expanded
        // The Studio look (crate material, lighting) and personal rooms, from the same
        // defaults (so a restored backup brings them back).
        StudioLook.shared.reload()
        PersonalRooms.shared.reload()
        AppearancePresets.shared.reload()
        // Once per install, the first time this runs (a new install, or one from before
        // 1.2): the current defaults, written down so they read back from then on. Every
        // other install has its own values stored and keeps them.
        if !d.bool(forKey: "cleanByDefault") {
            hiss = 0.25
            wowFlutter = 0.05
            autoReverse = .once
            d.set(AutoReverseMode.once.rawValue, forKey: "autoReverse")
            d.set(true, forKey: "cleanByDefault")
            d.set(0.25, forKey: "hiss")
            d.set(0.05, forKey: "wowFlutter")
        }
    }

    /// Nothing has ever been saved on this install: no clean-playback mark (written at the
    /// first launch of every version since 1.2), no player and no room. A restored backup
    /// always carries the mark, so it never counts as a first launch.
    static func isFirstLaunch(_ d: UserDefaults) -> Bool {
        d.object(forKey: "cleanByDefault") == nil && d.object(forKey: "playerID") == nil
            && d.object(forKey: "environment") == nil
    }

    func save() {
        d.set(layoutMode.rawValue, forKey: "layoutMode")
        d.set(autoReverse.rawValue, forKey: "autoReverse")
        d.set(playerID, forKey: "playerID")
        if !PlayerModel.find(playerID).isStudio { d.set(playerID, forKey: "lastFreePlayerID") }
        d.set(foldToPlay, forKey: "foldToPlay")
        d.set(resumeTapes, forKey: "resumeTapes")
        d.set(showHints, forKey: "showHints")
        d.set(playingTapeIn3D, forKey: "playingTapeIn3D")
        d.set(justListenFillsScreen, forKey: "justListenFillsScreen")
        d.set(columnOrder.map(\.rawValue), forKey: "columnOrder")
        d.set(columnHidden.map(\.rawValue).sorted(), forKey: "columnHidden")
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
        d.set(soundsFollowPlayer, forKey: "soundsFollowPlayer")
        d.set(crateStyle.rawValue, forKey: "crateStyle")
        d.set(playerStyle.rawValue, forKey: "playerStyle")
        d.set(environment.rawValue, forKey: "environment")
        d.set(matchRoomAppearance, forKey: "matchRoomAppearance")
        d.set(versions.rawValue, forKey: "versions")
        d.set(keysInDrawer, forKey: "keysInDrawer")
        d.set(nowPlayingInDrawer, forKey: "nowPlayingInDrawer")
        d.set(scrubNowPlaying, forKey: "scrubNowPlaying")
        d.set(nowPlayingRibbon.rawValue, forKey: "nowPlayingRibbon")
    }
}
