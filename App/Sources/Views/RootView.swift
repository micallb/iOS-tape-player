import SwiftUI

struct RootView: View {
    @Environment(AppSettings.self) var settings
    @Environment(DeckController.self) var deck
    @Environment(TapeLibrary.self) var library
    @Environment(MotionLight.self) var light
    @Environment(\.scenePhase) var phase
    @State var showShelf = false
    @State var showSettings = false
    /// "Record a tape" on the cover screen, asked for by a machine's REC key.
    @State var showNewTape = false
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
    @State var sharedPodcast: SharedPodcastRequest?
    /// The fold as last measured with Spindle on screen. While the app is switched away,
    /// iOS resizes its window for the app switcher's snapshots, which can look like a
    /// fold; rebuilding the layout then closed the tape designer and lost its work (MB).
    @State var activeExpanded: Bool?

    var body: some View {
        GeometryReader { geo in
            let measured = isExpanded(geo.size)
            let expanded = phase == .active ? measured : (activeExpanded ?? measured)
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
            .onChange(of: expanded) { _, now in
                // The cover screen's crate sheet belongs to the folded Duo. Opened, the
                // tapes have their own pane, so the sheet goes, rather than staying over
                // the open layout as a faded second crate (MB: the ghost after unfolding).
                if now {
                    var t = Transaction()
                    t.disablesAnimations = true
                    withTransaction(t) { showShelf = false }
                } else {
                    // Folded with a design open on the inner screen: on the cover screen
                    // the tapes (and so the designer) are in the shelf, so open it, and the
                    // designer opens in it as it was.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        if EditorRestore.pending() != nil, !showShelf {
                            shelfDetent = .large
                            showShelf = true
                        }
                    }
                }
                deck.foldChanged(expanded: now)
            }
            .onAppear {
                if activeExpanded == nil { activeExpanded = measured }
                // A design left open when iOS ended Spindle reopens from the tapes: on the
                // cover screen they're in the shelf, so open it.
                if !measured, EditorRestore.pending() != nil { showShelf = true }
            }
            .onChange(of: measured) { _, m in if phase == .active { activeExpanded = m } }
            .onChange(of: phase) { _, p in if p == .active { activeExpanded = isExpanded(geo.size) } }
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
        .onReceive(NotificationCenter.default.publisher(for: .crateNewTape)) { _ in
            // On the opened Duo the tapes' pane beside the player answers this itself.
            guard activeExpanded != true, !showShelf else { return }
            showNewTape = true
        }
        .fullScreenCover(isPresented: $showNewTape) { NewTapeFlow() }
        // Settings covers the whole screen: no slivers of the room round its edges (MB).
        .fullScreenCover(isPresented: $showSettings) {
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
            Podcasts.Remembered.adopt(library.tapes)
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
        .onReceive(NotificationCenter.default.publisher(for: .tapeDragNearPlayer)) { _ in
            // Carrying a tape out of the shelf: once it's dragged to the shelf's foot, the
            // shelf steps down so the player is in reach. The long press that only opens a
            // tape's menu lifts the tape too, but never moves the shelf (MB).
            guard showShelf, shelfDetent != .medium else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { shelfDetent = .medium }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tapeHint)) { _ in
            // A hint: once, then never again unless Settings bring hints back.
            guard settings.showHints || Hints.shows(.takeTapeOut) else { return }
            Hints.seen(.takeTapeOut)
            Task { await showToast("Hold the tape, then slide it out · double-tap to turn it over") }
        }
        .onReceive(NotificationCenter.default.publisher(for: .appleMusicProblem)) { n in
            if let text = n.object as? String { Task { await showToast(text) } }
        }
        .onOpenURL { url in
            if url.scheme?.lowercased() == "spindle" {
                // Share › Spindle from Apple Music or Apple Podcasts (the share extension opens spindle://share).
                guard let shared = AppleMusicLink.shared(url) else { return }
                Task { @MainActor in
                    let resolved = await AppleMusicLink.resolve(shared)
                    let music = AppleMusicLink(resolved)
                    let podcast = music == nil ? Podcasts.Link(resolved) : nil
                    guard music != nil || podcast != nil else {
                        await showToast("Spindle takes music from Apple Music, and shows and episodes from Apple Podcasts")
                        return
                    }
                    // Over everything: a sheet already open (the shelf, Settings) closes first.
                    if showShelf || showSettings || sharedLink != nil || sharedPodcast != nil {
                        showShelf = false
                        showSettings = false
                        sharedLink = nil
                        sharedPodcast = nil
                        try? await Task.sleep(for: .milliseconds(500))
                    }
                    if let music { sharedLink = SharedLinkRequest(link: music) }
                    if let podcast { sharedPodcast = SharedPodcastRequest(link: podcast) }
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
        .fullScreenCover(item: $sharedLink) { request in
            AppleMusicShareSheet(link: request.link) { note in
                sharedLink = nil
                if let note { Task { await showToast(note) } }
            }
        }
        .fullScreenCover(item: $sharedPodcast) { request in
            SharedPodcastView(link: request.link) { sharedPodcast = nil }
        }
        .fullScreenCover(item: $unclaimedPackage) { package in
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
        // The key sits at the foot of the pane, in reach, not along its top edge.
        ZStack(alignment: .bottomLeading) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(perform: leave)
                .accessibilityHidden(true)
            JustListenLeaveKey(leave: leave)
                .padding(16)
        }
        .transition(.opacity)
    }
}

/// The way out of Just Listen: back to your tapes.
private struct JustListenLeaveKey: View {
    let leave: () -> Void
    @Environment(\.tableSurface) private var surface
    @Environment(\.roomAppearance) private var room

    var body: some View {
        Button(action: leave) {
            Label("Your tapes", systemImage: "square.stack.3d.down.right")
                .font(room?.body(14, bold: true, relativeTo: .subheadline) ?? .subheadline.weight(.semibold))
                .foregroundStyle(.tableInk(0.85))
                .padding(.horizontal, 14)
                .frame(height: ChromeMetrics.pairedHeight)
                .background(Capsule().fill(surface.chip))
                .overlay(Capsule().strokeBorder(surface.chipEdge))
        }
        .buttonStyle(PressDim())
        .accessibilityLabel("Leave Just Listen")
        .accessibilityHint("Shows your tapes again")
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
        // Boomboxes and home decks are landscape machines: give them more width.
        let faceShare: CGFloat = family == .portable ? 0.5 : 0.6
        // One layout that turns with the screen, so turning the opened Duo keeps the same
        // tape browser (its search, the tape you were on) rather than building a new one.
        let portable = settings.player.liesDown
        let faceW = plate.map { min(max(FacePlan.idealExtent(for: $0, portable: portable, wide: true, across: size.height), size.width * 0.36), size.width * 0.64) }
            // A photographed machine gets the width its shape needs at full height.
            ?? (family == .portable ? min(size.width * faceShare, size.height * 0.78) : size.width * faceShare)
        // …and only the height its shape needs at full width (never too low for the keys
        // beside it), so everything else goes to the tapes above it (MB: the case, J-card
        // and booklet were laughably small there).
        let keys = ColumnContents(crate: true, transport: settings.playerStyle != .threeD || settings.columnIn3D)
        let least = keys.length(settings) * ColumnContents.tight + FaceMetrics.studioInset * 2
        let faceH: CGFloat = if let plate {
            FacePlan.underTapes(plate, portable: portable, screen: size, keys: least)
        } else {
            size.height * 0.5
        }
        let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        // Just Listen can give the player the whole unfolded screen (Settings, off by default).
        let fill = listening && settings.justListenFillsScreen
        let shownFaceW = fill ? size.width : (faceW)
        let shownFaceH = fill ? size.height : faceH
        layout {
            // Upright, the tapes get a short pane over the player: a wide shelf of cases
            // fits it, where the deep crate would be drawn tiny.
            CatalogView(studio: true, portraitShelf: !wide)
                .frame(width: wide ? size.width - shownFaceW : size.width, height: wide ? size.height : size.height - shownFaceH)
                .opacity(listening ? 0 : 1)
                .allowsHitTesting(!listening)
                .accessibilityHidden(listening)
                .overlay {
                    if listening { JustListenPane(leave: { setListening(false) }) }
                }
            face
                .padding(FaceMetrics.studioInset)
                .frame(width: wide ? shownFaceW : size.width, height: wide ? size.height : shownFaceH)
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .bottomLeading) {
            if fill { JustListenLeaveKey(leave: { setListening(false) }).padding(16).transition(.opacity) }
        }
        // Leaving the app ends it, so coming back finds the tapes where they were.
        .onChange(of: phase) { _, p in if p == .background { listening = false } }
    }

    private func setListening(_ on: Bool) {
        guard on != listening else { return }
        withAnimation(reduceMotion ? nil : Animation.easeInOut(duration: 0.3)) { listening = on }
    }

    private var face: some View {
        PlayerFace(fullBleed: false, showSettings: showSettings,
                   justListen: { setListening(true) }, listening: listening,
                   underTapes: size.width < size.height * 0.95)
            .dropDestination(for: String.self) { items, _ in
                guard let s = items.first, let id = UUID(uuidString: s), let t = library.tape(id) else { return false }
                deck.insert(t)
                return true
            } isTargeted: { deck.hoverTape($0) }
    }
}
