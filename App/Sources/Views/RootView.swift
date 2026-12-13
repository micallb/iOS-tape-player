import SwiftUI

struct RootView: View {
    @Environment(AppSettings.self) var settings
    @Environment(DeckController.self) var deck
    @Environment(TapeLibrary.self) var library
    @Environment(MotionLight.self) var light
    @Environment(\.scenePhase) var phase
    @State var showShelf = false
    @State var showSettings = false
    @State var toast: String?

    var body: some View {
        GeometryReader { geo in
            let expanded = isExpanded(geo.size)
            ZStack {
                Backdrop()
                if expanded {
                    StudioLayout(size: geo.size, showShelf: { showShelf = true }, showSettings: { showSettings = true })
                        .transition(.opacity)
                } else {
                    DeckFace(layout: geo.size.width > geo.size.height ? .landscape : .portrait,
                             showShelf: { showShelf = true }, showSettings: { showSettings = true })
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .dropDestination(for: String.self) { items, _ in drop(items) }
                        .transition(.opacity)
                }
                if let toast {
                    VStack {
                        Text(toast)
                            .font(.callout.weight(.semibold))
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(.top, 8)
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: expanded)
            .onChange(of: expanded) { _, now in deck.foldChanged(expanded: now) }
        }
        .sheet(isPresented: $showShelf) {
            ShelfView(compact: true) { showShelf = false }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .preferredColorScheme(.dark)
        .onAppear {
            if settings.motionLighting { light.start() }
            deck.restore()
        }
        .onChange(of: phase) { _, p in
            switch p {
            case .active:
                if settings.motionLighting { light.start() }
                Task { await adopt() }
            case .background:
                light.stop()
                settings.save()
                library.save()
            default: break
            }
        }
        .onOpenURL { _ in Task { await adopt() } }
    }

    private func isExpanded(_ size: CGSize) -> Bool {
        switch settings.layoutMode {
        case .portable: return false
        case .studio: return true
        case .auto:
            let short = min(size.width, size.height), long = max(size.width, size.height)
            // The Duo's inner screen (and iPads) are close to square; the cover screen is a phone.
            return short >= 560 && short / max(long, 1) >= 0.6
        }
    }

    private func drop(_ items: [String]) -> Bool {
        guard let s = items.first, let id = UUID(uuidString: s), let t = library.tape(id) else { return false }
        deck.insert(t)
        return true
    }

    @MainActor private func adopt() async {
        let n = await AudioImporter.adoptLooseDocuments(into: library)
        guard n > 0 else { return }
        withAnimation { toast = "Added \(n) song\(n == 1 ? "" : "s") — tap + on the shelf to make a tape" }
        try? await Task.sleep(nanoseconds: 3_500_000_000)
        withAnimation { toast = nil }
    }
}

/// What the deck sits on.
private struct Backdrop: View {
    var body: some View {
        Group {
            if let skin = Skin.image("backdrop") {
                Image(uiImage: skin).resizable().scaledToFill()
            } else {
                RadialGradient(colors: [Color(red: 0.16, green: 0.15, blue: 0.17), Color(red: 0.04, green: 0.04, blue: 0.05)],
                               center: .top, startRadius: 0, endRadius: 900)
                    .grain(0.2)
            }
        }
        .ignoresSafeArea()
    }
}

/// The Duo opened up: shelf of tapes, the deck, and the J-card with every song.
private struct StudioLayout: View {
    let size: CGSize
    let showShelf: () -> Void
    let showSettings: () -> Void
    @Environment(DeckController.self) var deck
    @Environment(TapeLibrary.self) var library

    var body: some View {
        let wide = size.width >= size.height * 0.95
        Group {
            if wide {
                HStack(spacing: 14) {
                    ShelfView()
                        .frame(width: min(360, size.width * 0.33))
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    VStack(spacing: 14) {
                        deckFace.frame(height: min(size.height * 0.56, 470))
                        JCardTracklist()
                    }
                }
            } else {
                VStack(spacing: 14) {
                    deckFace.frame(height: min(size.height * 0.46, 480))
                    HStack(spacing: 14) {
                        ShelfView()
                            .frame(width: size.width * 0.42)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        JCardTracklist()
                    }
                }
            }
        }
        .padding(14)
    }

    private var deckFace: some View {
        DeckFace(layout: .landscape, showShelf: showShelf, showSettings: showSettings)
            .dropDestination(for: String.self) { items, _ in
                guard let s = items.first, let id = UUID(uuidString: s), let t = library.tape(id) else { return false }
                deck.insert(t)
                return true
            }
    }
}
