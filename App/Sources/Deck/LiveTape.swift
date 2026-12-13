import ActivityKit
import SwiftUI

/// Keeps the Lock Screen / Dynamic Island Live Activity in step with the deck.
final class LiveTape {
    private var activity: Activity<TapeActivityAttributes>?
    private var activityPlayer: String?
    private var lastState: TapeActivityAttributes.ContentState?

    init() {
        // Activities outlive the app; clear any left from a previous run.
        for a in Activity<TapeActivityAttributes>.activities {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func update(deck: DeckController, settings: AppSettings, library: TapeLibrary) {
        guard settings.liveActivity, let tape = deck.tape else {
            end()
            return
        }
        // Appears once a tape is played; then stays (showing PLAY) until the tape comes out.
        if activity == nil && !deck.isRunning { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let m = settings.player
        let pal = library.palette(for: tape)
        var start: Date?
        var end: Date?
        var progress = 0.0
        if let i = deck.currentTrack, i < deck.sideDurations.count {
            let elapsed = max(0, deck.positionInSide - deck.trackStarts[i])
            let duration = deck.sideDurations[i]
            progress = duration > 0 ? elapsed / duration : 0
            if deck.isRunning {
                start = Date().addingTimeInterval(-elapsed)
                end = start?.addingTimeInterval(duration)
            }
        }
        let printed = tape.label.isPrinted
        let state = TapeActivityAttributes.ContentState(
            tapeTitle: tape.title,
            artist: tape.artist,
            song: deck.currentTrackRef?.title ?? (deck.isRunning ? "Blank tape" : tape.title),
            side: deck.playingSide.letter,
            playing: deck.isRunning,
            songStart: start,
            songEnd: end,
            progress: progress,
            shellHex: tape.shell.color.hex,
            labelHex: printed ? pal.background.hex : "F2EBD9",
            inkHex: printed ? pal.ink.hex : tape.ink.color.hex)
        if let activity, activityPlayer == m.id {
            guard state != lastState else { return }
            lastState = state
            Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
            return
        }
        // New activity (first play, or a different player was chosen).
        if let old = activity { Task { await old.end(nil, dismissalPolicy: .immediate) } }
        let attributes = TapeActivityAttributes(
            playerName: m.code, bodyHex: m.body.hex, bandHex: m.band.hex,
            accentHex: m.accent.hex, keyHex: m.keyColor.hex, darkBody: m.isDark)
        do {
            activity = try Activity.request(attributes: attributes, content: ActivityContent(state: state, staleDate: nil))
            activityPlayer = m.id
            lastState = state
        } catch {
            activity = nil
        }
    }

    func end() {
        guard let a = activity else { return }
        activity = nil
        lastState = nil
        Task { await a.end(nil, dismissalPolicy: .immediate) }
    }
}
