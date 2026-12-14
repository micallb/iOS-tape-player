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
    @State var hand = TapeHand()
    /// The shelf on the cover screen: half height while a tape is carried to the player.
    @State var shelfDetent: PresentationDetent = .large

    var body: some View {
        GeometryReader { geo in
            let expanded = isExpanded(geo.size)
            ZStack {
                Backdrop()
                if expanded {
                    StudioLayout(size: geo.size, showSettings: { showSettings = true })
                        .frame(width: geo.size.width, height: geo.size.height)
                        .transition(.opacity)
                } else {
                    PlayerFace(fullBleed: true, showTapes: { shelfDetent = .large; showShelf = true }, showSettings: { showSettings = true })
                        .dropDestination(for: String.self) { items, _ in drop(items) } isTargeted: { deck.hoverTape($0) }
                        .transition(.opacity)
                }
                TapeInHand()
                PocketDimmer()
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
        // The keyboard is not a fold: measuring the screen without it keeps the opened Duo
        // from "closing" (and tearing down whatever sheet is open) while you type.
        .ignoresSafeArea(.keyboard)
        .environment(hand)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .sheet(isPresented: $showShelf) {
            CatalogView { showShelf = false }
                .environment(hand)
                .presentationDetents([.medium, .large], selection: $shelfDetent)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationDragIndicator(.visible)
                .presentationBackground(.black)
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .preferredColorScheme(.dark)
        .onAppear {
            if settings.motionLighting { light.start() }
            deck.restore()
            // Find the original cassette editions of albums recorded before 1.2.
            Originals.backfill(library: library, deck: deck) { t in
                Task { await showToast("Found the original cassette of \(t.title)") }
            }
            if UserDefaults.standard.bool(forKey: "screenshotPlay") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    if deck.tape == nil, let t = library.tapes.first { deck.insert(t, silent: true) }
                    deck.pressPlay()
                }
            }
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
        .onReceive(NotificationCenter.default.publisher(for: .tapeDragBegan)) { _ in
            // Carrying a tape out of the shelf: it steps down so the player is in reach.
            if showShelf { withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { shelfDetent = .medium } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .appleMusicProblem)) { n in
            if let text = n.object as? String { Task { await showToast(text) } }
        }
        .onOpenURL { url in
            if url.scheme?.lowercased() == "spindle" {
                // A podcast shared to Spindle from Apple Podcasts (by the share extension).
                let shared = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "url" }?.value ?? ""
                if let link = Podcasts.Link.find(in: shared) {
                    Task { await recordShared(link) }
                } else {
                    Task { await showToast("That link isn't a podcast Spindle can find") }
                }
            } else if ["zip", "json"].contains(url.pathExtension.lowercased()) {
                // ChatGPT's package for an imagined original, opened with Spindle.
                if let t = Imagine.openPackage(url, library: library, deck: deck) {
                    Task { await showToast("The imagined original of \(t.title) is on the tape") }
                } else {
                    Task { await showToast("That zip has no Spindle original in it") }
                }
            } else {
                Task { await adopt() }
            }
        }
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
        if showShelf { showShelf = false }
        return true
    }

    /// Record a shared episode (or a shared show's newest) onto a tape in the podcasts
    /// crate: fetched whole into Spindle, so it plays with no signal.
    @MainActor private func recordShared(_ link: Podcasts.Link) async {
        withAnimation { toast = "Finding the episode…" }
        guard let found = await Podcasts.resolve(link) else {
            await showToast("Couldn't find that episode in the podcast's feed")
            return
        }
        let (show, episode) = found
        UserDefaults.standard.set(TapeShelf.podcasts.rawValue, forKey: "tapeShelf")
        if library.tapes.contains(where: { $0.podcast?.episodeID == episode.id && $0.podcast?.feedURL == show.feedURL.absoluteString }) {
            await showToast("\(episode.title) is already on a tape")
            return
        }
        deck.fx.play(.keyDown)
        let label = "REC  \(episode.title)"
        withAnimation { toast = label }
        let artwork = await Podcasts.image(episode.imageURL ?? show.artworkURL)
        var shown = -1
        do {
            _ = try await Podcasts.record(episode, of: show, artwork: artwork, library: library) { p in
                let pct = Int(p * 100)
                guard pct != shown else { return }
                shown = pct
                toast = "REC \(pct)%  \(episode.title)"
            }
            deck.fx.play(.stop)
            await showToast("\(episode.title) is on a tape in your podcasts")
        } catch {
            await showToast("The recording of \(episode.title) didn't finish")
        }
    }

    @MainActor private func adopt() async {
        let n = await AudioImporter.adoptLooseDocuments(into: library)
        guard n > 0 else { return }
        await showToast("Added \(n) song\(n == 1 ? "" : "s") — tap + in your tapes to record one")
    }

    @MainActor private func showToast(_ text: String) async {
        withAnimation { toast = text }
        try? await Task.sleep(nanoseconds: 3_500_000_000)
        if toast == text { withAnimation { toast = nil } }
    }
}

/// What the deck sits on. Drawn as a background so a photo that is taller than the
/// screen can never stretch the layout (that pushed the keys off the bottom in 1.1).
private struct Backdrop: View {
    var body: some View {
        Color.black
            .overlay {
                if let skin = Skin.image("backdrop") {
                    Image(uiImage: skin).resizable().scaledToFill().allowsHitTesting(false)
                } else {
                    // Same surface as the tape browser, so the opened Duo reads as one table.
                    CatalogBackground()
                }
            }
            .clipped()
            .ignoresSafeArea()
    }
}

/// The Duo opened up: your tapes on one side, the player on the other, both live.
private struct StudioLayout: View {
    let size: CGSize
    let showSettings: () -> Void
    @Environment(AppSettings.self) var settings
    @Environment(DeckController.self) var deck
    @Environment(TapeLibrary.self) var library

    var body: some View {
        let wide = size.width >= size.height * 0.95
        let family = settings.player.family
        let plate = PlateAssets.find(settings.player)
        // Boomboxes and home decks are landscape machines: give them more width.
        let faceShare: CGFloat = family == .portable ? 0.5 : 0.6
        Group {
            if wide {
                // A photographed machine gets the width its shape needs at full height.
                let drawnW = family == .portable ? min(size.width * faceShare, size.height * 0.78) : size.width * faceShare
                let faceW = plate.map { min(max(FacePlan.idealExtent(for: $0, wide: true, across: size.height), size.width * 0.36), size.width * 0.64) } ?? drawnW
                HStack(spacing: 0) {
                    CatalogView(studio: true)
                        .frame(width: size.width - faceW, height: size.height)
                    face
                        .padding(12)
                        .frame(width: faceW, height: size.height)
                }
            } else {
                // …and the height its shape needs at full width.
                let faceH = plate.map { min(max(FacePlan.idealExtent(for: $0, wide: false, across: size.width), size.height * 0.34), size.height * 0.66) } ?? size.height * 0.56
                VStack(spacing: 0) {
                    CatalogView(studio: true)
                        .frame(width: size.width, height: size.height - faceH)
                    face
                        .padding(12)
                        .frame(width: size.width, height: faceH)
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private var face: some View {
        PlayerFace(fullBleed: false, showSettings: showSettings)
            .dropDestination(for: String.self) { items, _ in
                guard let s = items.first, let id = UUID(uuidString: s), let t = library.tape(id) else { return false }
                deck.insert(t)
                return true
            } isTargeted: { deck.hoverTape($0) }
    }
}
