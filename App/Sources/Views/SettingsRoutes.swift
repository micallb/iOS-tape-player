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
             "foldToPlay", "unfoldToPause", "crateControls", "motionLighting"]
        case .playback:
            ["volume", "autoReverse", "mechanicalSounds", "mutedSounds", "soundsFollowPlayer", "haptics",
             "hiss", "wowFlutter", "tapeEQ", "keepAwake", "pocketMode"]
        case .music:
            ["versions"]
        case .studio, .about:
            []
        }
    }

    /// Keys AppSettings writes that no control sets directly: bookkeeping, not choices.
    static let bookkeeping: Set<String> = ["lastFreePlayerID", "cleanByDefault"]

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
