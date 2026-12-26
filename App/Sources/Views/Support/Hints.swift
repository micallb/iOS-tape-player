import SwiftUI

/// The little hints that say what a gesture does or where something is. Each one shows
/// the first time it can help and then never again, unless Settings › Show hints again is
/// on (MB: hints show once, with a setting that turns them back on).
enum Hints {
    /// Every hint, by a stable name.
    enum ID: String, CaseIterable {
        /// "Hold the tape, then slide it out · double-tap to turn it over" (tap on a tape in a deck).
        case takeTapeOut
        /// "Drag to turn · pinch to zoom · press its keys" under the 3D player.
        case turnPlayer
        /// "Tap the cassette to take it out · tap the J-card to read it" under a 3D case.
        case caseObjects
        /// "Drag to move the photo and pinch or slide to zoom" over the cover cropper.
        case cropCover
        /// "Drag to change the order, swipe to take a song off" under a mixtape's songs.
        case reorderMix
        /// "Side A · tap to turn it over" under a label preview.
        case turnCassette
    }

    static let seenKey = "hintsSeen"

    /// Whether this hint should show now.
    static func shows(_ id: ID, defaults: UserDefaults = .standard) -> Bool {
        if defaults.bool(forKey: "showHints") { return true }
        return !(defaults.stringArray(forKey: seenKey) ?? []).contains(id.rawValue)
    }

    /// It has been seen: from now on it stays out of the way.
    static func seen(_ id: ID, defaults: UserDefaults = .standard) {
        var all = defaults.stringArray(forKey: seenKey) ?? []
        guard !all.contains(id.rawValue) else { return }
        all.append(id.rawValue)
        defaults.set(all, forKey: seenKey)
    }

    /// Bring every hint back (Settings › Show hints again).
    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: seenKey)
    }
}

extension View {
    /// Shows `content` only while this hint hasn't been seen, and marks it seen once it
    /// has been on screen for a moment.
    func onceHint(_ id: Hints.ID) -> some View { modifier(OnceHint(id: id)) }
}

private struct OnceHint: ViewModifier {
    let id: Hints.ID
    @Environment(AppSettings.self) private var settings
    @State private var visible: Bool?

    func body(content: Content) -> some View {
        let show = visible ?? (settings.showHints || Hints.shows(id))
        content
            .opacity(show ? 1 : 0)
            .accessibilityHidden(!show)
            .onAppear {
                if visible == nil { visible = settings.showHints || Hints.shows(id) }
                // Seen once it has had time to be read.
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) { Hints.seen(id) }
            }
            .onChange(of: settings.showHints) { _, on in visible = on || Hints.shows(id) }
    }
}
