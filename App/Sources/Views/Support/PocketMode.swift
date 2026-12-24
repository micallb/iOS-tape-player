import SwiftUI
import UIKit

/// Pocket mode: while a tape plays the phone never locks. After a while without a
/// touch the screen fades to near-black (and to minimum brightness); a tap brings the
/// player straight back, no unlock needed.
struct PocketDimmer: View {
    @Environment(AppSettings.self) var settings
    @Environment(DeckController.self) var deck
    @Environment(\.scenePhase) var phase
    @State var lastTouch = Date()
    @State var dimmed = false
    @State var savedBrightness: CGFloat?
    /// The window the player is in. On a phone with two displays (the iPhone Duo) "the
    /// main screen" is ambiguous, so the screen to dim is always the one this window is on.
    @State private var host = HostWindow()
    /// The screen that was dimmed, so waking restores the same one even after a fold.
    @State private var dimmedScreen: UIScreen?

    /// Only while pocket mode is on, a tape is running and Spindle is on screen is there
    /// anything to watch for: no clock ticks the rest of the time.
    private var watching: Bool { settings.pocketMode && deck.isRunning && phase == .active }

    var body: some View {
        ZStack {
            TouchWatcher(host: host) { lastTouch = Date() }
                .allowsHitTesting(false)
            if dimmed {
                Color.black
                    .opacity(0.96)
                    .ignoresSafeArea()
                    .overlay(alignment: .bottom) {
                        Text(deck.currentTrackRef?.title ?? "Spindle")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.25))
                            .padding(.bottom, 40)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { wake() }
                    .transition(.opacity)
                    .accessibilityLabel("Screen dimmed. Tap to show the player.")
            }
        }
        // A check every two seconds, made by a task that exists only while watching (a
        // timer kept in the view itself was made again at every redraw of the view).
        .task(id: watching) {
            guard watching else {
                if dimmed { wake() }
                return
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                if !dimmed, Date().timeIntervalSince(lastTouch) > 20 { dim() }
            }
        }
        .onChange(of: phase) { _, p in if p != .active, dimmed { wake() } }
    }

    private func dim() {
        let screen = host.window?.windowScene?.screen
        dimmedScreen = screen
        savedBrightness = screen?.brightness
        withAnimation(.easeInOut(duration: 1.2)) { dimmed = true }
        screen?.brightness = 0.02
    }

    private func wake() {
        if let b = savedBrightness, let screen = dimmedScreen { screen.brightness = b }
        savedBrightness = nil
        dimmedScreen = nil
        lastTouch = Date()
        withAnimation(.easeOut(duration: 0.25)) { dimmed = false }
    }
}

/// A weak hold on the window a view is in (filled in by `TouchWatcher`).
private final class HostWindow {
    weak var window: UIWindow?
}

/// Notices every touch on the window without taking it from the views underneath.
private struct TouchWatcher: UIViewRepresentable {
    let host: HostWindow
    let onTouch: () -> Void

    func makeUIView(context: Context) -> WatcherView {
        let v = WatcherView()
        v.host = host
        v.onTouch = onTouch
        return v
    }

    func updateUIView(_ uiView: WatcherView, context: Context) {
        uiView.host = host
        uiView.onTouch = onTouch
    }

    final class WatcherView: UIView {
        var onTouch: (() -> Void)?
        var host: HostWindow?
        private var recognizer: Recognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            host?.window = window
            if let r = recognizer { r.view?.removeGestureRecognizer(r) }
            guard let window else { return }
            let r = Recognizer(target: nil, action: nil)
            r.onTouch = { [weak self] in self?.onTouch?() }
            r.cancelsTouchesInView = false
            r.delaysTouchesBegan = false
            r.delaysTouchesEnded = false
            window.addGestureRecognizer(r)
            recognizer = r
        }
    }

    final class Recognizer: UIGestureRecognizer {
        var onTouch: (() -> Void)?
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            onTouch?()
            state = .failed
        }
        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    }
}
