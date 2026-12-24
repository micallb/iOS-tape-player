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
        let deck = DeckController(library: library, settings: settings)
        _deck = State(initialValue: deck)
        SpindleCore.library = library
        SpindleCore.deck = deck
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
                // Studio: what's owned, from StoreKit's verified local record (no sign-in,
                // no sheet), and listening for approvals and refunds for the app's life.
                .task { Studio.shared.start() }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                    Task { @MainActor in await Studio.shared.refresh() }
                }
                // Short of memory: let go of pictures that can be drawn or read again.
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                    Objects3D.purgePrints()
                    library.relieveMemory()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIScene.didActivateNotification)) { _ in Keyboard.install() }
                .onReceive(NotificationCenter.default.publisher(for: UIWindow.didBecomeKeyNotification)) { _ in Keyboard.install() }
        }
    }
}
