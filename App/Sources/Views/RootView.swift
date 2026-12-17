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
    /// A Spindle backup opened from Files or AirDrop, waiting to be checked and restored.
    @State var openedBackup: URL?
    @State var hand = TapeHand()
    /// The shelf on the cover screen: half height while a tape is carried to the player.
    @State var shelfDetent: PresentationDetent = .large
    /// ChatGPT's zip for an imagined original that doesn't say which tape it's for.
    @State var unclaimedPackage: UnclaimedPackage?
    #if DEBUG
    /// Screenshot mode (see MarketingSeed): screens opened from launch arguments.
    @State var shotPlayers = false
    @State var shotEditor: Tape?
    @State var shotLiner: Tape?
    @State var shotGallery = false
    @State var shotInspect: Tape?
    #endif

    var body: some View {
        GeometryReader { geo in
            let expanded = isExpanded(geo.size)
            ZStack {
                Backdrop()
                if expanded {
                    StudioLayout(size: geo.size, showSettings: { showSettings = true })
                        .frame(width: geo.size.width, height: geo.size.height)
                } else {
                    PlayerFace(fullBleed: true, showTapes: { shelfDetent = .large; showShelf = true }, showSettings: { showSettings = true })
                        // The cover screen is the player: its whole width, edge to edge (the
                        // face keeps its own margin, so nothing sits on the very edge).
                        .ignoresSafeArea(.container, edges: .horizontal)
                        .dropDestination(for: String.self) { items, _ in drop(items) } isTargeted: { deck.hoverTape($0) }
                }
                TapeInHand()
                #if DEBUG
                if shotGallery { LabelGallery() }
                #endif
                PocketDimmer()
                if let toast = PodcastRecorder.shared.status ?? toast {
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
            // Folding or unfolding moves the app to the other screen while that screen is
            // still waking up. Animating the change across it could leave the layout stuck
            // part way, at the wrong size, until the app was quit. So the change is never
            // animated, and the views are built afresh for the new screen, the same as a
            // fresh launch on it.
            .id(expanded)
            .transaction(value: geo.size) { t in
                t.animation = nil
                t.disablesAnimations = true
            }
            .onChange(of: expanded) { _, now in deck.foldChanged(expanded: now) }
            .onChange(of: geo.size) { _, _ in FoldSettle.afterScreenChange() }
        }
        // The keyboard is not a fold: measuring the screen without it keeps the opened Duo
        // from "closing" (and tearing down whatever sheet is open) while you type.
        .ignoresSafeArea(.keyboard)
        .environment(hand)
        // The room (Settings › Look): the table everything stands on, its light and the
        // crate's wood. Sheets that need the dark felt set it back themselves.
        .onTable(settings.environment)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .sheet(isPresented: $showShelf) {
            CatalogView { showShelf = false }
                .environment(hand)
                .onTable(settings.environment)
                .presentationDetents([.medium, .large], selection: $shelfDetent)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationDragIndicator(.visible)
                .presentationBackground(.black)
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .preferredColorScheme(.dark)
        // Every sheet's 3D stage is lit for the room too.
        .environment(\.spindleEnvironment, settings.environment)
        .onAppear {
            if settings.motionLighting { light.start() }
            // Watch the connection, and what each tape needs to play.
            Availability.shared.start(library)
            deck.restore()
            Task { await Podcasts.repairRecordings(library) }
            if UserDefaults.standard.bool(forKey: "screenshotPlay") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    if deck.tape == nil, let t = library.tapes.first { deck.insert(t, silent: true) }
                    deck.pressPlay()
                }
            }
            #if DEBUG
            screenshotSetup()
            #endif
        }
        // Opening or closing a screen takes the keyboard with it.
        .onChange(of: showShelf) { _, _ in Keyboard.dismiss() }
        .onChange(of: showSettings) { _, _ in Keyboard.dismiss() }
        .onChange(of: phase) { _, p in
            switch p {
            case .active:
                if settings.motionLighting { light.start() }
                Availability.shared.refresh()
                FoldSettle.afterScreenChange()
                Task { await adopt() }
            case .background:
                light.stop()
                settings.save()
                library.save()
            default: break
            }
        }
        // Tapes recorded, edited or deleted: look at what they need again.
        .onChange(of: Availability.signature(library.tapes)) { _, _ in Availability.shared.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .tapeDragBegan)) { _ in
            // Carrying a tape out of the shelf: it steps down so the player is in reach.
            if showShelf { withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { shelfDetent = .medium } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tapeHint)) { _ in
            Task { await showToast("Hold the tape, then slide it out · double-tap to turn it over") }
        }
        .onReceive(NotificationCenter.default.publisher(for: .appleMusicProblem)) { n in
            if let text = n.object as? String { Task { await showToast(text) } }
        }
        .onOpenURL { url in
            if url.pathExtension.lowercased() == Backup.fileExtension {
                openedBackup = url
            } else if url.pathExtension.lowercased() == "json" || Imagine.isZip(url) {
                // ChatGPT's package for an imagined original, opened with Spindle.
                switch Imagine.openPackage(url, library: library, deck: deck) {
                case .dressed(let t): dressed(t)
                case .needsTape(let files): unclaimedPackage = UnclaimedPackage(files: files)
                case .nothing: Task { await showToast("That zip has no Spindle original in it") }
                }
            } else {
                Task { await adopt() }
            }
        }
        .modifier(OpenedBackupPrompt(file: $openedBackup) { text in Task { await showToast(text) } })
        .sheet(item: $unclaimedPackage) { package in
            PackageTapePicker(files: package.files) { tape in
                unclaimedPackage = nil
                if let tape, let t = Imagine.dress(tape, with: package.files, library: library, deck: deck) { dressed(t) }
            }
        }
        #if DEBUG
        .sheet(isPresented: $shotPlayers) { NavigationStack { PlayerPicker().navigationTitle("Player") } }
        .sheet(item: $shotEditor) { tape in NavigationStack { TapeEditor(draft: tape, isNew: false) }.environment(hand) }
        .sheet(item: $shotLiner) { tape in LinerNotesView(tape: tape).environment(hand).onTable(settings.environment) }
        .sheet(item: $shotInspect) { tape in
            TapeObjectViewer(tape: tape).environment(hand)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(CatalogBackground())
                .onTable(settings.environment)
        }
        #endif
    }

    /// An imagined original arrived from ChatGPT: say so, and show its liner notes.
    private func dressed(_ t: Tape) {
        Task { await showToast("The imagined original of \(t.title) is on the tape") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            NotificationCenter.default.post(name: .showLinerNotes, object: t.id)
        }
    }

    #if DEBUG
    /// Launch arguments for review screenshots; see MarketingSeed.
    private func screenshotSetup() {
        let d = UserDefaults.standard
        guard MarketingSeed.isOn else { return }
        let index = d.object(forKey: "screenshotTape") != nil ? d.integer(forKey: "screenshotTape") : 0
        let tape = library.tapes.indices.contains(index) ? library.tapes[index] : library.tapes.first
        if let tape, deck.tape?.id != tape.id { deck.insert(tape, silent: true) }
        if d.bool(forKey: "screenshotLandscape"),
           let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
        }
        let screen = d.string(forKey: "screenshotScreen") ?? ""
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            switch screen {
            case "shelf":
                shelfDetent = d.string(forKey: "screenshotDetent") == "medium" ? .medium : .large
                showShelf = true
            case "settings": showSettings = true
            case "players": shotPlayers = true
            case "editor": shotEditor = tape
            case "liner": shotLiner = tape
            case "labels": shotGallery = true
            case "inspect": shotInspect = tape
            default: break
            }
        }
    }
    #endif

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
