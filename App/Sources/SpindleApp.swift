import SwiftUI

@main
struct SpindleApp: App {
    @State private var library: TapeLibrary
    @State private var settings: AppSettings
    @State private var deck: DeckController
    @State private var light = MotionLight()

    init() {
        let library = TapeLibrary()
        let settings = AppSettings()
        _library = State(initialValue: library)
        _settings = State(initialValue: settings)
        _deck = State(initialValue: DeckController(library: library, settings: settings))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .environment(settings)
                .environment(deck)
                .environment(light)
                .scrollDismissesKeyboard(.immediately)
                .onAppear { Keyboard.install() }
                // Tips that finish while Spindle isn't on screen are closed off here.
                .task { TipJar.shared.listen() }
                .onReceive(NotificationCenter.default.publisher(for: UIScene.didActivateNotification)) { _ in Keyboard.install() }
                .onReceive(NotificationCenter.default.publisher(for: UIWindow.didBecomeKeyNotification)) { _ in Keyboard.install() }
        }
    }
}
