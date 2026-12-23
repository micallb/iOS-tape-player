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
    /// An Apple Music link from Share › Spindle, waiting to be made into a tape.
    @State var sharedLink: SharedLinkRequest?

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
        .onTable(settings.activeEnvironment, matched: settings.matchRoomAppearance)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .sheet(isPresented: $showShelf) {
            CatalogView { showShelf = false }
                .environment(hand)
                .onTable(settings.activeEnvironment, matched: settings.matchRoomAppearance)
                .presentationDetents([.medium, .large], selection: $shelfDetent)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationDragIndicator(.visible)
                .presentationBackground(.black)
        }
        .sheet(isPresented: $showSettings) {
            // Settings stays iOS's own; only its player catalogue takes the room's type.
            SettingsView()
                .environment(\.roomAppearance, settings.matchRoomAppearance ? settings.activeEnvironment.appearance : nil)
        }
        .preferredColorScheme(.dark)
        // Every sheet's 3D stage is lit for the room too.
        .environment(\.spindleEnvironment, settings.activeEnvironment)
        .environment(\.stageLook, StudioLook.shared.stage(for: settings.activeEnvironment))
        .onAppear {
            if settings.motionLighting { light.start() }
            // Watch the connection, and what each tape needs to play.
            Availability.shared.start(library)
            deck.restore()
            // Ask for the music library straight away, not halfway through a search.
            // iOS shows this once; after that Settings has a way back to it.
            Task {
                if await MusicLibrary.requestAccess() { Availability.shared.refresh() }
            }
            Task { await Podcasts.repairRecordings(library) }
            if UserDefaults.standard.bool(forKey: "screenshotPlay") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    if deck.tape == nil, let t = library.tapes.first { deck.insert(t, silent: true) }
                    deck.pressPlay()
                }
            }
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
            if url.scheme?.lowercased() == "spindle" {
                // Share › Spindle from Apple Music (the share extension opens spindle://share).
                guard let shared = AppleMusicLink.shared(url) else { return }
                Task { @MainActor in
                    let resolved = await AppleMusicLink.resolve(shared)
                    if let link = AppleMusicLink(resolved) {
                        // Over everything: a sheet already open (the shelf, Settings) closes first.
                        if showShelf || showSettings {
                            showShelf = false
                            showSettings = false
                            try? await Task.sleep(for: .milliseconds(500))
                        }
                        sharedLink = SharedLinkRequest(link: link)
                    } else {
                        await showToast("Spindle takes albums, songs, playlists and artists from Apple Music")
                    }
                }
            } else if url.pathExtension.lowercased() == Backup.fileExtension {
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
        .sheet(item: $sharedLink) { request in
            AppleMusicShareSheet(link: request.link) { note in
                sharedLink = nil
                if let note { Task { await showToast(note) } }
            }
        }
        .sheet(item: $unclaimedPackage) { package in
            PackageTapePicker(files: package.files) { tape in
                unclaimedPackage = nil
                if let tape, let t = Imagine.dress(tape, with: package.files, library: library, deck: deck) { dressed(t) }
            }
        }
    }

    /// An imagined original arrived from ChatGPT: say so, and show its liner notes.
    private func dressed(_ t: Tape) {
        Task { await showToast("The imagined original of \(t.title) is on the tape") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            NotificationCenter.default.post(name: .showLinerNotes, object: t.id)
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

/// Just Listen's side of the room, where the tapes were: empty table to look at, a tap
/// anywhere on it to come back, and a small key at its top edge that says so (for
/// VoiceOver too). Nothing here touches the player or what's playing.
private struct JustListenPane: View {
    let leave: () -> Void
    @Environment(\.tableSurface) private var surface
    @Environment(\.roomAppearance) private var room

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(perform: leave)
                .accessibilityHidden(true)
            Button(action: leave) {
                Label("Your tapes", systemImage: "square.stack.3d.down.right")
                    .font(room?.body(14, bold: true, relativeTo: .subheadline) ?? .subheadline.weight(.semibold))
                    .foregroundStyle(.tableInk(0.85))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(surface.chip))
                    .overlay(Capsule().strokeBorder(surface.chipEdge))
            }
            .buttonStyle(.plain)
            .padding(16)
            .accessibilityLabel("Leave Just Listen")
            .accessibilityHint("Shows your tapes again")
        }
        .transition(.opacity)
    }
}

/// The Duo opened up: your tapes on one side, the player on the other, both live.
private struct StudioLayout: View {
    let size: CGSize
    let showSettings: () -> Void
    @Environment(AppSettings.self) var settings
    @Environment(DeckController.self) var deck
    @Environment(TapeLibrary.self) var library
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Just Listen: the tapes' pane steps out of sight (kept, with its search and the tape
    /// it was on, just hidden), leaving the room and the same live machine. Only for this
    /// visit: folding rebuilds the layout without it, and leaving the app ends it.
    @State private var listening = false

    var body: some View {
        let wide = size.width >= size.height * 0.95
        let family = settings.player.family
        let plate = PlateAssets.find(settings.player)
        // Drawers are a 2D thing: the 3D machine keeps the room it always had.
        let flat = settings.playerStyle != .threeD
        // Boomboxes and home decks are landscape machines: give them more width.
        let faceShare: CGFloat = family == .portable ? 0.5 : 0.6
        // One layout that turns with the screen, so turning the opened Duo keeps the same
        // tape browser (its search, the tape you were on) rather than building a new one.
        let keysIn = flat && settings.keysInDrawer, stripIn = flat && settings.nowPlayingInDrawer
        let ribbon = FaceMetrics.stripHeight(expanded: settings.nowPlayingRibbon == .expanded, within: size.height)
        let faceW = plate.map { min(max(FacePlan.idealExtent(for: $0, wide: true, across: size.height, keysInDrawer: keysIn, stripInDrawer: stripIn, ribbon: ribbon), size.width * 0.36), size.width * 0.64) }
            // A photographed machine gets the width its shape needs at full height.
            ?? (family == .portable ? min(size.width * faceShare, size.height * 0.78) : size.width * faceShare)
        // …and the height its shape needs at full width, leaving the shelf of cases above
        // at least two fifths of the screen so the cases stand big enough to read.
        let faceH = plate.map { min(max(FacePlan.idealExtent(for: $0, wide: false, across: size.width, keysInDrawer: keysIn, stripInDrawer: stripIn, ribbon: ribbon), size.height * 0.34), size.height * 0.6) } ?? size.height * 0.56
        let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        layout {
            // Upright, the tapes get a short pane over the player: a wide shelf of cases
            // fits it, where the deep crate would be drawn tiny.
            CatalogView(studio: true, portraitShelf: !wide)
                .frame(width: wide ? size.width - faceW : size.width, height: wide ? size.height : size.height - faceH)
                .opacity(listening ? 0 : 1)
                .allowsHitTesting(!listening)
                .accessibilityHidden(listening)
                .overlay {
                    if listening { JustListenPane(leave: { setListening(false) }) }
                }
            face
                .padding(FaceMetrics.studioInset)
                .frame(width: wide ? faceW : size.width, height: wide ? size.height : faceH)
        }
        .frame(width: size.width, height: size.height)
        // Leaving the app ends it, so coming back finds the tapes where they were.
        .onChange(of: phase) { _, p in if p == .background { listening = false } }
    }

    private func setListening(_ on: Bool) {
        guard on != listening else { return }
        withAnimation(reduceMotion ? nil : Animation.easeInOut(duration: 0.3)) { listening = on }
    }

    private var face: some View {
        PlayerFace(fullBleed: false, showSettings: showSettings,
                   justListen: { setListening(true) }, listening: listening)
            .dropDestination(for: String.self) { items, _ in
                guard let s = items.first, let id = UUID(uuidString: s), let t = library.tape(id) else { return false }
                deck.insert(t)
                return true
            } isTargeted: { deck.hoverTape($0) }
    }
}
