import Foundation

/// Settings' six pages, by what the listener means to do. The root lists them in this
/// order; each names the stored preferences (AppSettings keys) its controls change, so a
/// test can tell that every preference has exactly one home and none is lost.
enum SettingsRoute: String, CaseIterable, Identifiable, Hashable {
    case listeningSpace, display, playback, music, studio, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .listeningSpace: "Your listening space"
        case .display: "Display & controls"
        case .playback: "Playback & sound"
        case .music: "Music & library"
        case .studio: "Spindle Studio"
        case .about: "About & support"
        }
    }

    var symbol: String {
        switch self {
        case .listeningSpace: ChromeSymbol.listeningSpace
        case .display: ChromeSymbol.display
        case .playback: ChromeSymbol.playback
        case .music: ChromeSymbol.music
        case .studio: ChromeSymbol.studio
        case .about: ChromeSymbol.about
        }
    }

    /// The AppSettings keys this page's controls change.
    var keys: [String] {
        switch self {
        case .listeningSpace:
            ["environment", "playerID", "matchRoomAppearance", "crateStyle", "playerStyle"]
        case .display:
            ["nowPlayingRibbon", "nowPlayingInDrawer", "scrubNowPlaying", "keysInDrawer", "layoutMode",
             "foldToPlay", "unfoldToPause", "motionLighting", "showHints", "playingTapeIn3D", "justListenFillsScreen",
             "columnOrder", "columnHidden"]
        case .playback:
            ["volume", "autoReverse", "resumeTapes", "mechanicalSounds", "mutedSounds", "soundsFollowPlayer", "haptics",
             "hiss", "wowFlutter", "keepAwake", "pocketMode"]
        case .music:
            ["versions"]
        case .studio, .about:
            []
        }
    }

    /// Keys AppSettings writes that no control sets directly: bookkeeping, not choices.
    /// Tape EQ is one: it's kept on, but no longer a choice (every tape is metal, whose
    /// curve you can't hear).
    static let bookkeeping: Set<String> = ["lastFreePlayerID", "cleanByDefault", "tapeEQ"]

    /// What's on the page, in words someone might search for.
    var searchTerms: [String] {
        switch self {
        case .listeningSpace: ["crate", "3D", "2D", "lighting", "material", "icon", "match room appearance"]
        case .display: ["now playing", "expanded", "compact", "drawer", "scrub", "keys", "fold", "unfold", "tilt", "layout", "hints", "tips", "3D tape", "just listen", "zen", "full screen",
                         "sidebar", "column", "buttons", "reorder", "hide"]
        case .playback: ["volume", "auto reverse", "resume", "start", "beginning", "hiss", "wow", "flutter", "EQ", "haptics", "keep awake", "pocket", "sound effects"]
        case .music: ["library", "versions", "backup", "restore", "import"]
        case .studio: ["purchase", "restore purchases", "unlock", "journal"]
        case .about: ["tip", "support", "version"]
        }
    }

    /// Words people may look for that changed name in the control center.
    var formerNames: [String] {
        switch self {
        case .listeningSpace: ["Look", "Room", "Player", "App icon", "2D player"]
        case .display: ["iPhone Duo", "Deck", "Lock Screen", "Now playing bar"]
        case .playback: ["Tape character", "Sounds", "Deck"]
        case .music: ["Apple Music", "Recording version", "Backup"]
        case .studio: ["Studio", "Listening journal", "Designs"]
        case .about: ["Tip jar", "Version"]
        }
    }
}
