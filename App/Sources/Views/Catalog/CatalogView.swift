import SwiftUI
import UniformTypeIdentifiers

enum BrowserMode: String, CaseIterable, Identifiable {
    case rack, cases, list, now, booklet
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .rack: "shippingbox"
        case .cases: "square.stack.3d.down.right"
        case .list: "list.bullet"
        case .now: "music.note.list"
        case .booklet: "book.pages"
        }
    }
    /// The views offered beside each other. The crate is one of them, however it's drawn:
    /// top-down or in 3D is a choice in Settings, not a button here.
    static let offered: [BrowserMode] = [.rack, .list, .now, .booklet]
    var name: String {
        switch self {
        case .rack: "Crate"
        case .cases: "Crate"
        case .list: "List"
        case .now: "Songs on the tape in the deck"
        case .booklet: "Cassette, J-card and booklet of the tape in the deck"
        }
    }
}

/// Which crate of tapes you're looking through: your music, or podcast episodes
/// recorded off the air.
enum TapeShelf: String, CaseIterable, Identifiable {
    case tapes, podcasts
    var id: String { rawValue }
    var name: String { self == .tapes ? "Tapes" : "Podcasts" }
    func holds(_ t: Tape) -> Bool { (t.podcast != nil) == (self == .podcasts) }
}

/// How the tapes are put in order, in every view.
enum TapeSort: String, CaseIterable, Identifiable {
    case shelf, added, played, title, artist, year, length
    var id: String { rawValue }
    var name: String {
        switch self {
        case .shelf: "Shelf order"
        case .added: "Recently added"
        case .played: "Recently played"
        case .title: "Title"
        case .artist: "Artist"
        case .year: "Year"
        case .length: "Length"
        }
    }
    var symbol: String {
        switch self {
        case .shelf: "books.vertical"
        case .added: "calendar.badge.plus"
        case .played: "clock.arrow.circlepath"
        case .title: "textformat"
        case .artist: "person"
        case .year: "calendar"
        case .length: "timer"
        }
    }

    /// The tapes in this order (or its reverse).
    func sorted(_ tapes: [Tape], reversed: Bool) -> [Tape] {
        func words(_ s: String) -> String {
            var t = s.trimmingCharacters(in: .whitespaces)
            for article in ["the ", "a ", "an "] where t.lowercased().hasPrefix(article) {
                t = String(t.dropFirst(article.count))
                break
            }
            return t
        }
        func asc(_ a: String, _ b: String) -> ComparisonResult { a.localizedStandardCompare(b) }
        let out: [Tape]
        switch self {
        case .shelf:
            out = tapes
        case .added:
            out = tapes.sorted { $0.created > $1.created }
        case .played:
            out = tapes.sorted { ($0.lastPlayed ?? .distantPast) > ($1.lastPlayed ?? .distantPast) }
        case .title:
            out = tapes.sorted { asc(words($0.title), words($1.title)) == .orderedAscending }
        case .artist:
            out = tapes.sorted { a, b in
                let c = asc(words(a.artist), words(b.artist))
                if c != .orderedSame { return c == .orderedAscending }
                let ya = a.original?.year ?? "9999", yb = b.original?.year ?? "9999"
                if ya != yb { return ya < yb }
                return asc(words(a.title), words(b.title)) == .orderedAscending
            }
        case .year:
            out = tapes.sorted { a, b in
                let ya = a.original?.year ?? "9999", yb = b.original?.year ?? "9999"
                if ya != yb { return ya < yb }
                return asc(words(a.artist), words(b.artist)) == .orderedAscending
            }
        case .length:
            out = tapes.sorted { $0.allTracks.reduce(0) { $0 + $1.duration } < $1.allTracks.reduce(0) { $0 + $1.duration } }
        }
        return reversed ? out.reversed() : out
    }
}

/// Your tapes: a rack of spines to pull from, a crate of cases to flick through, or a
/// plain list. Tap (or drag onto the player) to load.
struct CatalogView: View {
    var onPicked: () -> Void = {}
    /// Beside the player on the opened Duo: the table under both is drawn once, behind
    /// the whole screen, so the two halves read as one surface across the fold.
    var studio = false
    /// Beside the player with the opened Duo held upright: the tapes have a short, wide
    /// pane above the player, so the 3D crate is drawn as a shelf of cases side by side.
    var portraitShelf = false
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @Environment(AppSettings.self) var settings
    @Environment(\.tableSurface) var surface
    @Environment(\.roomAppearance) var room
    @AppStorage("browserMode") var mode: BrowserMode = .rack
    @AppStorage("tapeSort") var sort: TapeSort = .shelf
    @AppStorage("tapeSortReversed") var sortReversed = false
    @AppStorage("tapeShelf") var shelf: TapeShelf = .tapes
    @State var shelfEdge: Edge = .trailing
    @State var showPodcasts = false
    @State var podcastShow: Podcasts.Show?
    @State var query = ""
    @State var focused: UUID?
    /// The tape you were on, kept by its id so folding or unfolding (which builds this
    /// view afresh) comes back to it.
    @AppStorage("catalogFocus") var savedFocus = ""
    @State var showNew = false
    @State var editing: Tape?
    /// The designer's place from before iOS ended Spindle, to open it again as it was.
    @State var restoringEditor: EditorRestore?
    @State var liner: Tape?
    @State var imagining: Tape?
    @State var confirmDelete: Tape?
    /// With the controls down the side, search opens its own row on demand.
    @State var searching = false
    /// The shelf order, being put in order by hand.
    @State var arranging = false
    /// The opened Duo: the tape in the deck, shown in 3D on this screen while it plays
    /// (MB: "when you load and play a tape, it starts displaying the tape as 3D on the
    /// left side"). Any view picked in the control column puts the crate back.
    @State var showingPlaying3D = false
    /// The tape the 3D view last came up for, so it comes up once per tape played.
    @State var shown3DFor: UUID?
    @FocusState var searchFocused: Bool

    private var filtered: [Tape] {
        sort.sorted(matching, reversed: sortReversed)
    }

    private var matching: [Tape] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let here = library.tapes.filter { shelf.holds($0) }
        guard !q.isEmpty else { return here }
        return here.filter { t in
            t.title.lowercased().contains(q) || t.artist.lowercased().contains(q)
                || t.allTracks.contains { $0.title.lowercased().contains(q) || $0.artist.lowercased().contains(q) }
        }
    }

    private func browser(railed: Bool) -> some View {
        VStack(spacing: 12) {
            if holdingTape {
                // Looking at the tape in the deck: the whole pane is its own (searching is
                // for the crate, a tap away).
            } else if !railed {
                toolbar
            } else if searching || !query.isEmpty {
                searchRow
            }
            // Beside the player the player's header shows it; over it, the sheet does.
            if !studio { OfflineIndicator() }
            if [BrowserMode.rack, .cases, .list].contains(mode) && !(studio && showingPlaying3D) { shelfTabs }
            if let rec = PodcastRecorder.shared.status {
                HStack(spacing: 6) {
                    Image(systemName: "record.circle.fill").foregroundStyle(.red).symbolEffect(.pulse)
                    Text(rec).font(.caption.monospacedDigit().weight(.semibold)).lineLimit(1)
                }
                .foregroundStyle(.tableInk(0.85))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(surface.chip))
            }
            if studio, showingPlaying3D, let t = deck.tape {
                playing3D(t)
            } else {
                switch mode {
                case .rack, .cases, .list:
                    Group {
                        if shelf == .podcasts && filtered.isEmpty && query.isEmpty {
                            emptyPodcasts
                        } else if filtered.isEmpty && !query.isEmpty {
                            noResults
                        } else {
                            switch mode {
                            case .rack, .cases:
                                if settings.crateStyle == .topDown {
                                    TapeRack(tapes: filtered, focused: $focused, actions: actions)
                                        .simultaneousGesture(crateSwipe)
                                } else if filtered.isEmpty {
                                    NewTapeCard { showNew = true }
                                        .frame(width: 180, height: 280)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                } else if studio && portraitShelf {
                                    // Swiped sideways to browse the cases, so the tabs (not a
                                    // sideways swipe) change between tapes and podcasts here.
                                    TapeCrate(tapes: filtered, focused: $focused, actions: actions,
                                              arrangement: .shelf)
                                } else {
                                    TapeCrate(tapes: filtered, focused: $focused, actions: actions,
                                              onSideways: { dir in switchShelf(by: dir) })
                                }
                            default:
                                TapeList(tapes: filtered, actions: actions)
                                    .simultaneousGesture(crateSwipe)
                            }
                        }
                    }
                    .id(shelf)
                    .transition(.push(from: shelfEdge))
                case .now:
                    JCardTracklist().padding(.horizontal, 4)
                case .booklet:
                    if let t = deck.tape {
                        TapeObjectViewer(tape: library.tape(t.id) ?? t, onBack: studio ? { backToCrate() } : nil)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "book.pages").font(.system(size: 34, weight: .light))
                            Text("No tape in the deck").font(.headline)
                            Text("Put a tape in to look through its case while it plays.").font(.subheadline)
                        }
                        .foregroundStyle(.tableInk(0.55))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .padding(.top, holdingTape ? ChromeSpace.xs : 14)
    }

    /// The opened Duo with the tape in the deck on show in this pane, to turn over and read.
    private var holdingTape: Bool {
        studio && (showingPlaying3D || mode == .booklet) && deck.tape != nil
    }

    private func backToCrate() {
        withAnimation(.easeInOut(duration: 0.25)) {
            showingPlaying3D = false
            if mode == .booklet { mode = .rack }
        }
    }

    var body: some View {
        GeometryReader { geo in
            // On the closed Duo the screen keeps a column down one side for its camera and
            // status. The crate's controls always go down it (no longer a setting), so the
            // crate gets the rows they took and the column isn't left empty.
            let column = studio ? nil : SideColumn(geo.safeAreaInsets)
            HStack(spacing: 0) {
                if let c = column, c.edge == .leading { rail(c, in: geo) }
                browser(railed: column != nil)
                    .padding(column?.edge == .leading ? .trailing : .leading, column?.other ?? 0)
                if let c = column, c.edge == .trailing { rail(c, in: geo) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea(.container, edges: column == nil ? [] : .horizontal)
        }
        .background { if !studio { CatalogBackground() } }
        // The cover screen's shelf steps down out of the way only once a tape is really
        // being carried toward the player: dragged to the foot of the shelf. A long press
        // that opens the tape's menu never moves it (MB: the sheet slid halfway down).
        .onDrop(of: [.plainText, .text], delegate: ShelfEdgeDrop(active: !studio))
        // Making and editing a tape take the whole screen: no drawer to drag half shut, no
        // margin of the table showing round it (MB's review).
        .fullScreenCover(isPresented: $showNew) { NewTapeFlow() }
        // Panes cover the whole screen: no slivers of the room round their edges (MB).
        .fullScreenCover(isPresented: $showPodcasts) { PodcastSearchView() }
        .fullScreenCover(item: $podcastShow) { show in
            NavigationStack {
                PodcastShowView(show: show)
                    .sheetBottom(close: "Done") { podcastShow = nil }
            }
        }
        .fullScreenCover(item: $editing, onDismiss: { restoringEditor = nil }) { tape in
            NavigationStack { TapeEditor(draft: tape, isNew: false, restore: restoringEditor) }
        }
        .fullScreenCover(item: $liner) { tape in LinerNotesView(tape: tape) }
        .fullScreenCover(isPresented: $arranging) {
            ShelfArranger(shelfHolds: { shelf.holds($0) }, close: { arranging = false })
        }
        .onReceive(NotificationCenter.default.publisher(for: .crateArrange)) { _ in
            if studio { arranging = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showLinerNotes)) { n in
            // An imagined original shared in from ChatGPT: show what it made. (With the
            // Imagine screen open, that screen opens them itself when it closes.)
            guard imagining == nil, liner == nil, editing == nil, let id = n.object as? UUID else { return }
            liner = library.tape(id)
        }
        .fullScreenCover(item: $imagining) { tape in
            ImagineView(tape: tape) { dressed in
                let current = library.tape(dressed.id) ?? tape
                if deck.tape?.id == dressed.id, deck.transport != .stopped {
                    // Playing: keep the sides as they are so the music doesn't jump.
                    let gentle = Originals.keepingSides(dressed, from: current)
                    library.update(gentle)
                    deck.tapeEdited(gentle)
                } else {
                    library.update(dressed)
                    if deck.tape?.id == dressed.id { deck.tapeEdited(dressed) }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { liner = library.tape(dressed.id) }
            }
        }
        .confirmationDialog("Delete \"\(confirmDelete?.title ?? "")\"?",
                            isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Delete tape", role: .destructive) {
                if let t = confirmDelete {
                    deck.tapeDeleted(t.id)
                    library.delete(t.id)
                }
                confirmDelete = nil
            }
        } message: {
            Text("The audio files stay in your library.")
        }
        .onAppear {
            if studio, focused == nil, let id = UUID(uuidString: savedFocus),
               let t = library.tape(id), shelf.holds(t) {
                focused = id
            }
            if focused == nil { focused = deck.tape?.id ?? library.tapes.first?.id }
            // iOS ended Spindle with a tape open in the designer: open it again as it was,
            // with its unsaved edits (MB: switching apps lost the design).
            // The same after a fold or unfold rebuilt the screens under an open designer:
            // a moment later, once the old screens are gone, it opens here as it was.
            reopenDesignerIfLeft()
            // The 3D crate used to be its own button; it's the crate now, drawn as Settings say.
            if mode == .cases { mode = .rack }
        }
        .onChange(of: focused) { _, id in if let id { savedFocus = id.uuidString } }
        // The player's control column, beside the tapes on the opened Duo.
        .onReceive(NotificationCenter.default.publisher(for: .crateNewTape)) { _ in
            guard studio else { return }
            if shelf == .podcasts { showPodcasts = true } else { showNew = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .crateModeChosen)) { _ in
            guard studio else { return }
            withAnimation(.easeInOut(duration: 0.25)) { showingPlaying3D = false }
        }
        .onChange(of: deck.transport) { _, now in
            // A tape put in and played on the opened Duo comes up in 3D here, once.
            guard studio, settings.playingTapeIn3D, now == .playing,
                  let id = deck.tape?.id, id != shown3DFor else { return }
            shown3DFor = id
            withAnimation(.easeInOut(duration: 0.3)) { showingPlaying3D = true }
        }
        .onChange(of: deck.tape?.id) { _, id in
            if id == nil { showingPlaying3D = false }
        }
    }

    /// The tape in the deck in 3D, to turn over, open and read while it plays, with the way
    /// back to the crate among its own keys (and in the control column).
    private func playing3D(_ t: Tape) -> some View {
        TapeObjectViewer(tape: library.tape(t.id) ?? t, onBack: { backToCrate() })
            .transition(.opacity)
    }

    /// A design left open when the screens were rebuilt (a fold, an unfold) or when iOS
    /// ended Spindle: open it again here, on its tab, with its edits. Never a second copy
    /// of a designer that's still open.
    private func reopenDesignerIfLeft() {
        guard EditorRestore.pending() != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            guard editing == nil, let r = EditorRestore.pending(), !EditorRestore.live.contains(r.draft.id) else { return }
            restoringEditor = r
            editing = r.draft
        }
    }

    private var actions: TapeActions {
        TapeActions(
            load: { t, play in
                if play && !settings.resumeTapes {
                    // From the very start of side A, at once, unless Settings say to pick
                    // up where it stopped (MB: no rewinding or winding to sit through).
                    if deck.tape?.id == t.id {
                        deck.playFromStart()
                    } else {
                        var fresh = library.tape(t.id) ?? t
                        fresh.wound = 0; fresh.faceUp = .a; fresh.reversed = false
                        library.update(fresh)
                        deck.insert(fresh, autoplay: true)
                    }
                } else if deck.tape?.id == t.id {
                    if play { deck.pressPlay() }
                } else {
                    deck.insert(t, autoplay: play)
                }
                onPicked()
            },
            edit: { editing = $0 },
            liner: { liner = $0 },
            imagine: { imagining = $0 },
            rewind: { tape in
                var t = tape
                t.wound = 0; t.faceUp = .a; t.reversed = false
                if deck.tape?.id == tape.id { deck.removeTape() }
                library.update(t)
            },
            delete: { confirmDelete = $0 },
            new: { if shelf == .podcasts { showPodcasts = true } else { showNew = true } },
            unload: { t in if deck.tape?.id == t.id { deck.unload() } },
            isLoaded: { deck.tape?.id == $0.id },
            moreEpisodes: { t in podcastShow = t.podcast.flatMap { Podcasts.Show($0) } }
        )
    }

    /// A sideways swipe across the crate moves to the crate beside it (scrolling up and
    /// down is left alone: only a clearly sideways flick counts).
    private var crateSwipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { g in
                let dx = g.translation.width, dy = g.translation.height
                guard abs(dx) > 70, abs(dx) > abs(dy) * 1.8 else { return }
                switchShelf(by: dx < 0 ? 1 : -1)
            }
    }

    /// Move to the crate beside this one (swiping the crate sideways, or tapping its tab).
    private func switchShelf(by dir: Int) {
        let all = TapeShelf.allCases
        guard let i = all.firstIndex(of: shelf) else { return }
        let j = i + dir
        guard all.indices.contains(j) else { return }
        select(all[j])
    }

    private func select(_ next: TapeShelf) {
        guard next != shelf else { return }
        let forward = (TapeShelf.allCases.firstIndex(of: next) ?? 0) > (TapeShelf.allCases.firstIndex(of: shelf) ?? 0)
        shelfEdge = forward ? .trailing : .leading
        deck.fx.play(.click)
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            shelf = next
            let here = sort.sorted(library.tapes.filter { next.holds($0) }, reversed: sortReversed)
            focused = here.first { $0.id == deck.tape?.id }?.id ?? here.first?.id
        }
    }

    /// Stencilled crate labels: TAPES · PODCASTS.
    private var shelfTabs: some View {
        HStack(spacing: 18) {
            ForEach(TapeShelf.allCases) { s in
                let count = library.tapes.filter { s.holds($0) }.count
                Button { select(s) } label: {
                    VStack(spacing: 3) {
                        Text("\(s.name.uppercased())  \(count)")
                            .font(room?.windowText(11.5, bold: true) ?? .system(size: 11, weight: .heavy, design: .monospaced))
                            .tracking(room == nil ? 2 : 1.4)
                            .foregroundStyle(.tableInk(s == shelf ? 0.9 : (room == nil ? 0.4 : 0.6)))
                        Capsule().fill(s == shelf ? AnyShapeStyle(TableAccent()) : AnyShapeStyle(Color.clear)).frame(width: 26, height: 2.5)
                    }
                }
                .buttonStyle(PressDim())
                .accessibilityAddTraits(s == shelf ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Crates")
    }

    /// A search that found nothing: say so, and offer the way back, without a new-tape card.
    private var noResults: some View {
        VStack(spacing: ChromeSpace.m) {
            Image(systemName: "magnifyingglass").font(.system(size: 34, weight: .light)).accessibilityHidden(true)
            Text("No tapes or songs match \u{201C}\(query)\u{201D}").font(.headline).multilineTextAlignment(.center)
            Text("Try a title, an artist or a song name.").font(.subheadline)
            Button("Clear the search") { query = "" }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(TableAccent())
                .frame(minHeight: ChromeMetrics.hit)
        }
        .foregroundStyle(.tableInk(0.7))
        .padding(ChromeSpace.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }

    private var emptyPodcasts: some View {
        VStack(spacing: 12) {
            Image(systemName: "dot.radiowaves.up.forward").font(.system(size: 38, weight: .light))
            Text("No podcasts recorded yet").font(.headline)
            Text("Find a show in Apple Podcasts and record its episodes onto tapes.")
                .font(.subheadline).multilineTextAlignment(.center)
            Button { showPodcasts = true } label: { Label("Find a podcast", systemImage: "magnifyingglass") }
                .buttonStyle(.borderedProminent)
                .tint(TableAccent())
                .frame(minHeight: ChromeMetrics.hit)
            PodcastLinkPaste()
        }
        .foregroundStyle(.tableInk(0.7))
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 30).onEnded { g in
            if abs(g.translation.width) > abs(g.translation.height), abs(g.translation.width) > 60 {
                switchShelf(by: g.translation.width < 0 ? 1 : -1)
            }
        })
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            searchField
            // Beside the player, the views, sort and record keys are in the player's one
            // column of controls down the right side (MB: one column, not a split between
            // the top and the side). The search field stays here, over the tapes it finds.
            if !studio {
                Picker("View", selection: $mode) {
                    ForEach(BrowserMode.offered) { m in
                        Image(systemName: m.symbol).tag(m).accessibilityLabel(m.name)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 172)
                .layoutPriority(-1)
                sortMenu
                newButton
            }
        }
        .padding(.horizontal, 16)
        // The search field's hint and the view switcher are system controls: on a light
        // table they're drawn light, so they read; everything they open is unchanged.
        .environment(\.colorScheme, surface.isLight ? .light : .dark)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.tableInk(0.5))
            TextField("Search tapes and songs", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(.tableInk())
                .focused($searchFocused)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tableInk(0.5))
                        .frame(minWidth: 30, minHeight: 38)
                        .contentShape(Rectangle().inset(by: -3))
                }
                .accessibilityLabel("Clear the search")
            }
        }
        .padding(.horizontal, 12)
        .frame(minWidth: 96)
        .frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 12).fill(surface.chip))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(surface.chipEdge))
    }

    /// Search, opened from the side column: the whole width, and Done puts it away.
    private var searchRow: some View {
        HStack(spacing: 10) {
            searchField
            // A real round key, not a bare word (Button Shapes underlined the word).
            Button {
                query = ""
                searchFocused = false
                withAnimation(.easeOut(duration: 0.2)) { searching = false }
            } label: {
                ColumnFace(symbol: "xmark")
            }
            .buttonStyle(PressDim())
            .accessibilityLabel("Close the search")
        }
        .padding(.horizontal, 16)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort by", selection: $sort) {
                ForEach(TapeSort.allCases) { o in
                    Label(o.name, systemImage: o.symbol).tag(o)
                }
            }
            Divider()
            Toggle(isOn: $sortReversed) {
                Label("Reverse order", systemImage: "arrow.up.arrow.down")
            }
            Divider()
            Button { arranging = true } label: { Label("Arrange the shelf", systemImage: "line.3.horizontal") }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 15, weight: .bold))
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 12).fill(sort == .shelf && !sortReversed ? surface.chip : Color.black.opacity(0.7)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(surface.chipEdge))
                .foregroundStyle(sort == .shelf && !sortReversed ? AnyShapeStyle(.tableInk(0.9)) : AnyShapeStyle(TableAccent()))
                // The key stays 38 points; the place to tap reaches the full 44.
                .contentShape(Rectangle().inset(by: -3))
        }
        .menuStyle(.button)
        .buttonStyle(PressDim())
        .accessibilityLabel("Sort tapes: \(sort.name)")
    }

    private var newButton: some View {
        Button { if shelf == .podcasts { showPodcasts = true } else { showNew = true } } label: {
            Image(systemName: shelf == .podcasts ? "dot.radiowaves.up.forward" : "plus")
                .font(.system(size: 17, weight: .bold))
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 12).fill(surface.chip))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(surface.chipEdge))
                .foregroundStyle(.tableInk(0.9))
                .contentShape(Rectangle().inset(by: -3))
        }
        .buttonStyle(PressDim())
        .accessibilityLabel(shelf == .podcasts ? "Record a podcast" : "Record a new tape")
    }

    /// The crate's controls stacked down the screen's side column, under its camera.
    private func rail(_ column: SideColumn, in geo: GeometryProxy) -> some View {
        // Stacked from the foot of the column up: the top of the column is where the cover
        // screen's camera, Dynamic Island and status sit, and they covered the first buttons.
        let width = max(column.width, SideColumn.minWidth)
        return ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 8) {
                railButton(searching || !query.isEmpty, symbol: "magnifyingglass", label: "Search tapes and songs") {
                    withAnimation(.easeOut(duration: 0.2)) { searching = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { searchFocused = true }
                }
                newButton
                Capsule().fill(.white.opacity(0.12)).frame(width: 22, height: 1.5).padding(.vertical, 2)
                ForEach(BrowserMode.offered) { m in
                    railButton(mode == m, symbol: m.symbol, label: m.name) {
                        deck.fx.play(.click)
                        mode = m
                    }
                }
                Capsule().fill(.white.opacity(0.12)).frame(width: 22, height: 1.5).padding(.vertical, 2)
                sortMenu
                // Back to the player from the foot of the rail, where the hand is, rather
                // than by dragging the sheet down from its top (MB's review).
                if !studio {
                    Capsule().fill(.white.opacity(0.12)).frame(width: 22, height: 1.5).padding(.vertical, 2)
                    railButton(false, symbol: "chevron.down", label: "Back to the player") { onPicked() }
                }
            }
            .frame(width: width)
            .padding(.top, 14)
            .padding(.bottom, 14)
            .frame(minHeight: geo.size.height, alignment: .bottom)
        }
        .defaultScrollAnchor(.bottom)
        .frame(width: width)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Crate controls")
    }

    private func railButton(_ on: Bool, symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(on ? 0.7 : 0.4)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(on ? AnyShapeStyle(TableAccent().opacity(0.7)) : AnyShapeStyle(Color.clear), lineWidth: 1))
                .foregroundStyle(on ? AnyShapeStyle(TableAccent()) : AnyShapeStyle(Color.white.opacity(0.9)))
                .contentShape(Rectangle().inset(by: -3))
        }
        .buttonStyle(PressDim())
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A column the screen keeps clear down one side only, such as the iPhone Duo cover
/// screen's camera and status column. Phones in landscape keep both sides alike and
/// have none.
struct SideColumn {
    var edge: HorizontalEdge
    var width: CGFloat
    /// The other side's inset, still kept.
    var other: CGFloat
    /// Narrower columns are widened to this, so the buttons in them fit.
    static let minWidth: CGFloat = 54

    init?(_ insets: EdgeInsets) {
        let l = insets.leading, t = insets.trailing
        guard abs(l - t) > 1, max(l, t) >= 16 else { return nil }
        edge = t > l ? .trailing : .leading
        width = max(l, t)
        other = min(l, t)
    }
}

/// What the browser views can ask for.
struct TapeActions {
    var load: (Tape, Bool) -> Void
    var edit: (Tape) -> Void
    var liner: (Tape) -> Void
    var imagine: (Tape) -> Void
    var rewind: (Tape) -> Void
    var delete: (Tape) -> Void
    var new: () -> Void
    /// Take this tape out of the deck, if it is the one in there.
    var unload: (Tape) -> Void = { _ in }
    var isLoaded: (Tape) -> Bool = { _ in false }
    /// The show a recorded podcast came from, to record more of it.
    var moreEpisodes: (Tape) -> Void = { _ in }
}

/// A tape's options, in groups (MB's order): playing it, looking at and changing it,
/// sharing it, and deleting it last and apart. iOS adds Ask Siri under them.
struct TapeMenu: View {
    let tape: Tape
    let actions: TapeActions
    @Environment(TapeLibrary.self) private var library
    @Environment(DeckController.self) private var deck

    var body: some View {
        // Playback
        Section {
            Button { actions.load(tape, true) } label: { Label("Play", systemImage: "play.fill") }
            Button { actions.rewind(tape) } label: { Label("Rewind to start of side A", systemImage: "backward.end.alt") }
            if actions.isLoaded(tape) {
                Button { actions.unload(tape) } label: { Label("Take out of the deck", systemImage: "eject") }
            } else {
                Button { actions.load(tape, false) } label: { Label("Put in the deck", systemImage: "square.and.arrow.down") }
            }
        }
        // Look and read
        Section {
            Button { actions.liner(tape) } label: { Label("Liner notes", systemImage: "doc.richtext") }
            Button { actions.edit(tape) } label: { Label("Customize tape", systemImage: "paintbrush") }
            Button { actions.imagine(tape) } label: {
                Label(tape.original?.imagined == true ? "Imagine the original again" : "Imagine the original", systemImage: "wand.and.stars")
            }
            if tape.podcast != nil {
                Button { actions.moreEpisodes(tape) } label: { Label("More episodes of this show", systemImage: "dot.radiowaves.up.forward") }
            }
            if tape.allTracks.contains(where: { $0.storeID != nil }) {
                Button { Task { await OfflineMusic.keep(tape) } } label: {
                    Label("Add songs to my library", systemImage: "plus.circle")
                }
            }
            if OfflineMusic.applies(to: tape) {
                Button { Task { await OfflineMusic.openInMusic(tape) } } label: {
                    Label("Download in Apple Music", systemImage: "arrow.down.circle")
                }
            }
        }
        // Share
        Section {
            Menu {
                // Spindle Studio: each offers Studio first while it isn't unlocked.
                ForEach([StudioExportKind.jcardPDF, .artwork, .loopVideo]) { kind in
                    Button {
                        StudioExports.open(kind, tape: tape, library: library, deck: deck)
                    } label: {
                        Label(Studio.shared.allows(kind.item) ? kind.title : "\(kind.title) · Studio", systemImage: kind.symbol)
                    }
                }
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            }
        }
        // Destructive, last and apart (it asks first).
        Section {
            Button(role: .destructive) { actions.delete(tape) } label: { Label("Delete tape", systemImage: "trash") }
        }
    }
}

struct TapeDetails: View {
    let tape: Tape
    let actions: TapeActions
    /// One row, the name on the left and round buttons on the right: under the shelf on
    /// the opened Duo held upright, where every point of height goes to the cases.
    var compact = false
    @Environment(DeckController.self) var deck
    @Environment(\.tableSurface) var surface
    /// The room's own type (Match room appearance): the selected tape's name as a serif
    /// heading, the dense row and the details under it in the room's sans.
    @Environment(\.roomAppearance) var room

    var body: some View {
        if compact { row } else { stacked }
    }

    private var row: some View {
        let ink = surface.isLight ? surface.ink : Color.white
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tape.title)
                    .font(room?.body(18, bold: true, relativeTo: .headline) ?? .system(size: 19, weight: .heavy))
                    .foregroundStyle(surface.isLight ? surface.ink : (room?.onDark ?? Color(red: 0.98, green: 0.95, blue: 0.88)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 4) {
                    Text([tape.artist, tape.contentsName, tape.lengthName].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(room?.body(12.5, relativeTo: .caption) ?? .system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.tableInk(0.55))
                        .lineLimit(1)
                    AvailabilityIcons(tape: tape)
                        .padding(.vertical, -6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if Availability.shared.isUnavailable(tape) {
                OfflinePlayButton(tape: tape)
            } else {
                Button { actions.load(tape, true) } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: Self.keyHeight, height: Self.keyHeight)
                        .background(Circle().fill(Self.playColour))
                        .frame(width: ChromeMetrics.hit, height: ChromeMetrics.hit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressDim())
                // One action: Play puts the tape in the deck and plays it. Putting it in
                // without playing stays in the tape's menu ("Put in the deck").
                .accessibilityLabel("Play")
            }
            // The liner notes say so in words: a bare page icon read as a cassette or a
            // J-card and nobody knew what it did (MB's review).
            linerNotesButton(ink: ink)
            moreButton(ink: ink)
        }
    }

    static let playColour = Color(red: 0.91, green: 0.42, blue: 0.18)
    /// Play, Liner notes and More: a normal button's height round their words (MB: at 48
    /// points they stood tall and looked temporary). The place to tap stays 44 points.
    static let keyHeight: CGFloat = 36

    /// More (…): every option for this tape, the same menu a long press on its spine
    /// opens, so the options are there to find (MB). The same height as Play and Liner notes.
    private func moreButton(ink: Color) -> some View {
        Menu {
            TapeMenu(tape: tape, actions: actions)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(ink.opacity(0.85))
                .frame(width: Self.keyHeight, height: Self.keyHeight)
                .background(Circle().fill(ink.opacity(0.1)))
                .frame(width: ChromeMetrics.hit, height: ChromeMetrics.hit)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(PressDim())
        .accessibilityLabel("More options for \(tape.title)")
    }

    /// Liner notes: the songs, the notes and the J-card, named in words beside its icon.
    private func linerNotesButton(ink: Color) -> some View {
        Button { actions.liner(tape) } label: {
            Label("Liner notes", systemImage: "doc.richtext")
                .labelStyle(.titleAndIcon)
                .font(ChromeType.control)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(ink.opacity(0.85))
                .padding(.horizontal, ChromeSpace.l)
                .frame(height: Self.keyHeight)
                .background(Capsule().fill(ink.opacity(0.1)))
                .frame(minHeight: ChromeMetrics.hit)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressDim())
        .accessibilityLabel("Liner notes")
        .accessibilityHint("The songs, the notes and the J-card")
    }

    private var stacked: some View {
        let loaded = deck.tape?.id == tape.id
        // Printed on the table below the crate (or on the dark felt of the rack).
        let ink = surface.isLight ? surface.ink : Color.white
        return VStack(spacing: 4) {
            Text(tape.title)
                .font(room?.heading(27, relativeTo: .title2) ?? .system(size: 22, weight: .heavy))
                .foregroundStyle(surface.isLight ? surface.ink : (room?.onDark ?? Color(red: 0.98, green: 0.95, blue: 0.88)))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(spacing: 4) {
                Text([tape.artist, tape.contentsName, tape.lengthName, tape.original?.summary ?? ""]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(room?.body(13, relativeTo: .caption) ?? .system(size: 12, weight: .semibold))
                    .foregroundStyle(.tableInk(0.55))
                    .lineLimit(1)
                AvailabilityIcons(tape: tape)
                    .padding(.vertical, -6)
            }
            // One primary action that never wraps, then the liner notes named in words
            // (MB's review: Load & play beside Load wrapped and read as the same thing).
            HStack(spacing: ChromeSpace.s) {
                if Availability.shared.isUnavailable(tape) {
                    OfflinePlayButton(tape: tape)
                } else {
                    // One height for the three (MB: Play stood taller than Liner notes),
                    // drawn alike rather than by two different system button styles.
                    Button { actions.load(tape, true) } label: {
                        Label("Play", systemImage: "play.fill")
                            .labelStyle(.titleAndIcon)
                            .font(ChromeType.control)
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundStyle(.white)
                            .padding(.horizontal, ChromeSpace.xl)
                            .frame(height: Self.keyHeight)
                            .background(Capsule().fill(Self.playColour))
                            .frame(minHeight: ChromeMetrics.hit)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressDim())
                    .layoutPriority(1)
                    .accessibilityHint(loaded ? "" : "Puts this tape in the deck and plays it")
                }
                linerNotesButton(ink: ink)
                moreButton(ink: ink)
                    .layoutPriority(1)
            }
            // Inside the panel: Liner notes gives way (its words shrink a little) before More
            // is pushed past the edge (MB: More was cut off at the right).
            .frame(maxWidth: .infinity)
            .frame(height: ChromeMetrics.hit)
            .padding(.horizontal, ChromeSpace.m)
            .padding(.top, ChromeSpace.xs)
        }
    }
}

/// A spine that takes another tape dropped on it: the dropped tape moves into its place
/// in the shelf order, and the crate shows the shelf order so you see where it went.
private struct ShelfDropTarget: ViewModifier {
    let tape: Tape
    @Environment(TapeLibrary.self) private var library
    @Environment(DeckController.self) private var deck
    @AppStorage("tapeSort") private var sort: TapeSort = .shelf
    @AppStorage("tapeSortReversed") private var sortReversed = false
    @State private var over = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                // Where it will go: a lit line along the top of this spine.
                Capsule().fill(TableAccent()).frame(height: 3).offset(y: -3).opacity(over ? 1 : 0)
            }
            .dropDestination(for: String.self) { items, _ in
                guard let s = items.first, let id = UUID(uuidString: s), id != tape.id, library.tape(id) != nil else { return false }
                withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                    library.move(id, to: tape.id)
                    sort = .shelf
                    sortReversed = false
                }
                deck.fx.play(.click)
                return true
            } isTargeted: { over = $0 }
    }
}

/// The shelf in a list to put in order: drag each tape by its handle (MB: shelf order was
/// a sort with no way to set it).
struct ShelfArranger: View {
    let shelfHolds: (Tape) -> Bool
    let close: () -> Void
    @Environment(TapeLibrary.self) private var library
    @AppStorage("tapeSort") private var sort: TapeSort = .shelf
    @AppStorage("tapeSortReversed") private var sortReversed = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(library.tapes.filter(shelfHolds)) { tape in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tape.title)
                            if !tape.artist.isEmpty {
                                Text(tape.artist).font(ChromeType.secondary).foregroundStyle(.secondary)
                            }
                        }
                        .frame(minHeight: ChromeMetrics.row - 8, alignment: .leading)
                    }
                    .onMove { from, to in
                        var ids = library.tapes.filter(shelfHolds).map(\.id)
                        ids.move(fromOffsets: from, toOffset: to)
                        library.arrange(ids)
                        sort = .shelf
                        sortReversed = false
                    }
                } footer: {
                    Text("Drag a tape by its handle to move it along the shelf. In the crate you can also carry a tape onto another tape's spine to put it there.")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Arrange the shelf")
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheetBottom(close: "Done", action: close)
    }
}

/// A tape carried over the shelf: near its foot, the shelf is asked to step down so the
/// player behind it is in reach. Nothing is dropped here.
private struct ShelfEdgeDrop: DropDelegate {
    let active: Bool
    func validateDrop(info: DropInfo) -> Bool { false }
    func dropEntered(info: DropInfo) { check(info) }
    func dropUpdated(info: DropInfo) -> DropProposal? { check(info); return DropProposal(operation: .forbidden) }
    func performDrop(info: DropInfo) -> Bool { false }
    private func check(_ info: DropInfo) {
        guard active else { return }
        let height = UIScreen.main.bounds.height
        if info.location.y > height * 0.72 {
            NotificationCenter.default.post(name: .tapeDragNearPlayer, object: nil)
        }
    }
}

/// "In player": the tag on the spine of the tape that's in the deck.
// MARK: - Rack

/// A tower rack of tape cases seen spine-on. Tap a spine to pull the tape out; tap
/// again to put it in the deck.
private struct TapeRack: View {
    let tapes: [Tape]
    @Binding var focused: UUID?
    let actions: TapeActions
    @Environment(DeckController.self) var deck

    var body: some View {
        GeometryReader { geo in
            // Leave room either side for a pulled case, so it never meets the panel's edge
            // (beside the player that edge is the Duo's fold).
            let rackW = max(200, min((geo.size.width - 40) / 1.12, 540))
            let spineH = max(38, min(58, rackW / 8.2))
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        RackCap()
                        VStack(spacing: 3) {
                            ForEach(tapes) { tape in
                                RackSlot(tape: tape, pulled: focused == tape.id, loaded: deck.tape?.id == tape.id,
                                         rackW: rackW, spineH: spineH, actions: actions) {
                                    withAnimation(.spring(response: 0.32, dampingFraction: 0.75)) { focused = tape.id }
                                    deck.fx.play(.click)
                                }
                                .id(tape.id)
                                // Drop a tape carried from the crate onto another spine and it
                                // goes there: the shelf order, arranged by hand (MB).
                                .modifier(ShelfDropTarget(tape: tape))
                            }
                            Button(action: actions.new) {
                                Label("Record a tape", systemImage: "plus")
                                    .font(.system(size: 14, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: spineH)
                                    .foregroundStyle(.white.opacity(0.7))
                                    .background(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
                            }
                            .buttonStyle(PressDim())
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(RackBody())
                        // Inside the crate it's dark whatever the room.
                        .onFelt()
                        RackCap()
                    }
                    .frame(width: rackW)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 24)
                }
                .onAppear { if let f = focused { proxy.scrollTo(f, anchor: .center) } }
                // Put in the player: its row closes up to just the empty slot.
                .onChange(of: deck.tape?.id) { _, id in
                    guard let id, focused == id else { return }
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.85)) { focused = nil }
                }
            }
            // Fade the ends of the scroll into the table instead of cutting them off.
            .mask(
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.035),
                                       .init(color: .black, location: 0.95), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            )
        }
    }
}

private struct RackSlot: View {
    @Environment(TapeLibrary.self) var library
    @Environment(MotionLight.self) var light
    @Environment(DeckController.self) var deck
    let tape: Tape
    let pulled: Bool
    let loaded: Bool
    let rackW: CGFloat
    let spineH: CGFloat
    let actions: TapeActions
    let pull: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if loaded {
                    // Its case has gone to stand under the player: an empty slot is left
                    // where it lives (MB's idea, in place of a spine sticking out).
                    EmptySlot(tape: tape)
                        .transition(.opacity)
                } else {
                    TapeSpine(tape: tape, loaded: false, unavailable: Availability.shared.isUnavailable(tape))
                        // Lifted up out of the crate toward you: a touch bigger, its shadow
                        // dropping onto the cases below. It stays between the crate's boards.
                        .scaleEffect(pulled ? 1.025 : 1)
                        .shadow(color: .black.opacity(pulled ? 0.75 : 0), radius: pulled ? 12 : 5, y: pulled ? 9 : 3)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
                .frame(height: spineH)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: loaded)
                .zIndex(pulled ? 1 : 0)
                .onTapGesture { if pulled && !loaded { actions.load(tape, false) } else { pull() } }
                .tapeDrag(tape.id) {
                    // Drag previews are drawn outside this view tree: hand them what they read.
                    // Out of its case, the cassette itself is what you carry to the deck.
                    CassetteView(tape: tape, side: tape.faceUp).frame(width: 200, height: 127)
                        .environment(library).environment(deck).environment(light)
                }
                .contextMenu { TapeMenu(tape: tape, actions: actions) }
            if pulled {
                // Clear of the spine above it: the title doesn't touch the case's edge (MB).
                TapeDetails(tape: tape, actions: actions)
                    .padding(.top, 22)
                    .padding(.bottom, 12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

/// The slot a case has been taken from: the crate's dark floor, in the shadow of the cases
/// either side of it.
private struct EmptySlot: View {
    let tape: Tape

    var body: some View {
        Rectangle()
            .fill(Color(red: 0.03, green: 0.025, blue: 0.02))
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom).frame(height: 12)
            }
            .overlay(alignment: .bottom) {
                // The top edge of the next case, catching a little light.
                LinearGradient(colors: [.clear, .white.opacity(0.05)], startPoint: .top, endPoint: .bottom).frame(height: 8)
            }
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel("Empty slot. \(tape.title) is in the player")
            .accessibilityAddTraits(.isButton)
    }
}

/// The side of a tape case: clear plastic with its ridges, the J-card spine inside.
struct TapeSpine: View {
    let tape: Tape
    let loaded: Bool
    /// Needs a connection while the phone is offline.
    var unavailable = false
    @Environment(TapeLibrary.self) var library
    @Environment(MotionLight.self) var light

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            // No badge for the tape in the player: its case stands under the player and its
            // slot in the crate is empty (RackSlot).
            ZStack {
                SpineCard(tape: tape, width: geo.size.width, height: h)
                    .padding(.vertical, h * 0.14)
                    .padding(.horizontal, h * 0.1)
                    .allowsHitTesting(false)
                // Clear case edge: two ridges, a highlight that follows tilt, dark ends.
                VStack(spacing: 0) {
                    LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.12)], startPoint: .top, endPoint: .bottom).frame(height: h * 0.12)
                    Spacer()
                    LinearGradient(colors: [.white.opacity(0.08), .black.opacity(0.35)], startPoint: .top, endPoint: .bottom).frame(height: h * 0.12)
                }
                LinearGradient(stops: [
                    .init(color: .white.opacity(0), location: 0.15 + 0.2 * light.tilt.x),
                    .init(color: .white.opacity(0.22), location: 0.25 + 0.2 * light.tilt.x),
                    .init(color: .white.opacity(0), location: 0.34 + 0.2 * light.tilt.x),
                ], startPoint: .leading, endPoint: .trailing)
                .blendMode(.screen)
                HStack {
                    Rectangle().fill(.white.opacity(0.25)).frame(width: 1.5)
                    Spacer()
                    Rectangle().fill(.black.opacity(0.4)).frame(width: 2)
                }
            }
            .background(Color(white: 0.08))
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.18), lineWidth: 0.8))
            // Clear of the in-deck light at the end of the spine.
            .unavailableTape(unavailable, cornerRadius: 3, mark: max(9, h * 0.26), alignment: .trailing,
                             inset: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 8))
        }
        // Exactly the case's own rectangle answers touches — nothing that spills past it.
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tape.title) by \(tape.artist)\(loaded ? ", in the deck" : "")\(unavailable ? ", needs a connection" : "")")
        .accessibilityAddTraits(.isButton)
    }
}

/// The J-card's spine: the scan of the original when there is one, else printed or lettered by hand.
struct SpineCard: View {
    let tape: Tape
    let width: CGFloat
    let height: CGFloat
    @Environment(TapeLibrary.self) var library

    var body: some View {
        Group {
            if let look = tape.look, (look.spineText?.isEmpty == false) || look.spineColor != nil {
                OwnSpine(tape: tape, look: look, height: height)
            } else {
                spine
            }
        }
        .environment(\.letteringColour, Color(hexString: tape.look?.lettering))
    }

    @ViewBuilder private var spine: some View {
        let h = height
        let pal = library.palette(for: tape)
        if let family = tape.jcard {
            // A Studio J-card chosen for this tape: its spine, over any scan.
            StudioSpine(tape: tape, family: family, height: h)
        } else if let scan = library.spineImage(for: tape) {
            let vertical = scan.size.height > scan.size.width
            let long = vertical ? scan.size.height : scan.size.width
            let short = max(1, vertical ? scan.size.width : scan.size.height)
            // Close to the slot's shape: stretch the last few percent. Otherwise fit the
            // whole strip (never cut its ends off) on the card's own colour.
            let ratio = (long / short) / (width / max(1, h))
            let stretch = ratio > 0.85 && ratio < 1.18
            Color.clear.overlay(
                Group {
                    if stretch {
                        Image(uiImage: scan).resizable()
                    } else {
                        Image(uiImage: scan).resizable().scaledToFit()
                    }
                }
                .frame(width: vertical ? h : width, height: vertical ? width : h)
                .rotationEffect(.degrees(vertical ? -90 : 0))
            )
            .background(SpineEdge.color(scan))
            .clipped()
        } else if let family = tape.label.studioFamily {
            // A Studio label family: the spine printed to match the label.
            StudioSpine(tape: tape, family: family, height: h)
        } else if tape.label.isPrinted || tape.podcast != nil {
            // Printed, like a shop-bought tape. A recorded podcast is printed too: the show's
            // artwork and name, and the episode, which matters most, gets the room.
            let podcast = tape.podcast != nil
            HStack(spacing: 10) {
                if let art = library.artwork(for: tape) {
                    Image(uiImage: art).resizable().scaledToFill()
                        .frame(width: h * 0.55, height: h * 0.55).clipped()
                }
                Text(tape.artist.uppercased())
                    .font(.system(size: h * (podcast ? 0.2 : 0.28), weight: .black))
                    .lineLimit(1)
                    .layoutPriority(podcast ? 0 : 1)
                Text(tape.title)
                    .font(.system(size: h * 0.26, weight: .semibold))
                    .lineLimit(1)
                    .opacity(0.85)
                    .layoutPriority(podcast ? 1 : 0)
                Spacer(minLength: 4)
                Text(tape.original?.catalog ?? tape.lengthName)
                    .font(.system(size: h * 0.18, weight: .bold))
                    .opacity(0.6)
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(pal.ink)
            .padding(.horizontal, h * 0.3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(pal.background)
        } else {
            HStack(spacing: 10) {
                Lettering(text: tape.title, style: tape.ink, size: h * 0.34)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .layoutPriority(1)
                if !tape.artist.isEmpty {
                    Lettering(text: tape.artist, style: tape.ink, size: h * 0.24, opacity: 0.8)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(tape.lengthName)
                    .font(.system(size: h * 0.18, weight: .heavy))
                    .foregroundStyle(.black.opacity(0.4))
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, h * 0.3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(BlankCardStock(spine: true))
        }
    }
}

/// The colour of a spine's card stock, from the edges of its picture, to fill around a
/// strip that's fitted rather than cropped.
enum SpineEdge {
    private static let cache = NSCache<UIImage, UIColor>()

    static func color(_ img: UIImage) -> Color {
        if let c = cache.object(forKey: img) { return Color(uiColor: c) }
        let w = 64, h = 8
        var px = [UInt8](repeating: 0, count: w * h * 4)
        var out = UIColor(white: 0.9, alpha: 1)
        if let cg = img.cgImage,
           let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            var r = 0, g = 0, b = 0, n = 0
            for y in 0..<h {
                for x in 0..<w where x < 2 || x >= w - 2 || y == 0 || y == h - 1 {
                    let i = (y * w + x) * 4
                    r += Int(px[i]); g += Int(px[i + 1]); b += Int(px[i + 2]); n += 1
                }
            }
            if n > 0 {
                out = UIColor(red: CGFloat(r) / CGFloat(n * 255), green: CGFloat(g) / CGFloat(n * 255),
                              blue: CGFloat(b) / CGFloat(n * 255), alpha: 1)
            }
        }
        cache.setObject(out, forKey: img)
        return Color(uiColor: out)
    }
}

/// Moulded black plastic of the rack, with a faint sheen.
/// The same pine boards as the 3D crate, seen from straight above.
/// The room's crate wood (Settings › Look), at the drawn pine's scale.
@MainActor private enum CrateWood {
    private static var made: [String: (across: UIImage, along: UIImage)] = [:]

    static func across(_ look: StageLook) -> UIImage { boards(look.crateTexture).across }
    static func along(_ look: StageLook) -> UIImage { boards(look.crateTexture).along }

    private static func boards(_ name: String) -> (across: UIImage, along: UIImage) {
        if let b = made[name] { return b }
        let src = Objects3D.crateTexture(name)
        // A photograph is drawn down to the pine's 512 px, so a board shows the same
        // amount of grain whichever wood it is.
        let side: CGFloat = 512
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let across = src.size.width > side
            ? UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
                src.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
            }
            : src
        let b = (across: across, along: Objects3D.rotatedClockwise(across) ?? across)
        made[name] = b
        return b
    }
}

/// Looking down into the crate: its side boards, and the shadowy floor between them that
/// the cases stand on, spines up.
private struct RackBody: View {
    @Environment(\.stageLook) private var env

    var body: some View {
        ZStack {
            Color(red: 0.06, green: 0.05, blue: 0.045)
            LinearGradient(colors: [.white.opacity(0.05), .clear, .white.opacity(0.03)], startPoint: .leading, endPoint: .trailing)
            HStack(spacing: 0) {
                board(light: .leading)
                // The board's shadow falling into the crate.
                LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 12)
                Spacer(minLength: 0)
                LinearGradient(colors: [.clear, .black.opacity(0.45)], startPoint: .leading, endPoint: .trailing).frame(width: 12)
                board(light: .trailing)
            }
        }
        .grain(0.1)
    }

    private func board(light edge: HorizontalEdge) -> some View {
        Image(uiImage: CrateWood.along(env))
            .resizable(resizingMode: .tile)
            .frame(width: 10)
            .overlay(
                // Top face of the board: a lit outer edge, the inner arris in shade.
                LinearGradient(colors: edge == .leading ? [.white.opacity(0.22), .clear, .black.opacity(0.35)]
                                                         : [.black.opacity(0.35), .clear, .white.opacity(0.16)],
                               startPoint: .leading, endPoint: .trailing)
            )
    }
}

/// An end board of the crate, from above: its top face, grain running across.
private struct RackCap: View {
    @Environment(\.stageLook) private var env

    var body: some View {
        Image(uiImage: CrateWood.across(env))
            .resizable(resizingMode: .tile)
            .frame(height: 16)
            .overlay(
                LinearGradient(colors: [.white.opacity(0.2), .clear, .black.opacity(0.3)], startPoint: .top, endPoint: .bottom)
            )
            .clipShape(RoundedRectangle(cornerRadius: 2.5))
            .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(.black.opacity(0.35), lineWidth: 0.75))
            .shadow(color: .black.opacity(0.6), radius: 6, y: 4)
    }
}

// MARK: - List

private struct TapeList: View {
    @Environment(MotionLight.self) var light
    let tapes: [Tape]
    let actions: TapeActions
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @Environment(\.tableSurface) var surface

    var body: some View {
        List {
            ForEach(tapes) { tape in
                let loaded = deck.tape?.id == tape.id
                let unavailable = Availability.shared.isUnavailable(tape)
                HStack(spacing: 12) {
                    Group {
                        if let art = library.originalImage(for: tape, "Front") ?? library.artwork(for: tape) {
                            Image(uiImage: art).resizable().scaledToFill()
                        } else {
                            tape.shell.color
                        }
                    }
                    .frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .allowsHitTesting(false)
                    .unavailableTape(unavailable, cornerRadius: 4, mark: 10,
                                     inset: EdgeInsets(top: 3, leading: 3, bottom: 3, trailing: 3))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tape.title).font(.body.weight(.semibold)).lineLimit(1)
                        HStack(spacing: 3) {
                            Text([tape.artist, tape.contentsName, tape.lengthName].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            AvailabilityIcons(tape: tape, size: 10)
                                .padding(.vertical, -6)
                        }
                    }
                    .opacity(unavailable ? 0.5 : 1)
                    Spacer()
                    if loaded {
                        Image(systemName: deck.isRunning ? "speaker.wave.2.fill" : "recordingtape")
                            .foregroundStyle(Color(red: 0.91, green: 0.42, blue: 0.18))
                    }
                }
                // Each row is a dark strip whatever the table, so its words stay light.
                .onFelt()
                .contentShape(Rectangle())
                .onTapGesture { actions.load(tape, true) }
                .tapeDrag(tape.id) {
                    CassetteView(tape: tape, side: tape.faceUp).frame(width: 200, height: 127)
                        .environment(library).environment(deck).environment(light)
                }
                .contextMenu { TapeMenu(tape: tape, actions: actions) }
                // No swipe actions: a sideways swipe goes to the crate beside this one. Edit and
                // Delete are in the menu you get by holding a tape.
                .listRowBackground(surface.row)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

// MARK: - Case

/// A Norelco case standing up: J-card behind clear plastic, hinge ridges on the left.
struct TapeCaseView: View {
    let tape: Tape
    let loaded: Bool
    /// Needs a connection while the phone is offline.
    var unavailable = false
    @Environment(TapeLibrary.self) var library
    @Environment(MotionLight.self) var light

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let pal = library.palette(for: tape)
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .top) {
                if let family = tape.jcard {
                    // A Studio J-card, printed for this tape.
                    StudioJCardFront(tape: tape, family: family, artwork: library.artwork(for: tape))
                        .frame(width: w, height: h)
                        .allowsHitTesting(false)
                } else if let scan = library.originalImage(for: tape, "Front") {
                    // The real J-card of this cassette edition.
                    Color.black
                    Image(uiImage: scan).resizable().scaledToFill()
                        .frame(width: w, height: h)
                        .clipped()
                        .allowsHitTesting(false)
                } else {
                    VStack(spacing: 0) {
                        ZStack {
                            if let art = library.artwork(for: tape) {
                                Image(uiImage: art).resizable().scaledToFill()
                            } else {
                                JCardDesign(tape: tape)
                            }
                        }
                        .frame(width: w, height: w)
                        .clipped()
                        .allowsHitTesting(false)
                        CaseCardText(tape: tape, w: w, pal: pal)
                    }
                }
                // Clear plastic: hinge ridges, edge light and a glare that follows tilt.
                HStack(spacing: 0) {
                    VStack(spacing: h * 0.03) {
                        ForEach(0..<14, id: \.self) { _ in
                            Rectangle().fill(.white.opacity(0.18)).frame(height: 1)
                        }
                    }
                    .frame(width: w * 0.06)
                    .background(.white.opacity(0.06))
                    Spacer()
                }
                LinearGradient(stops: [
                    .init(color: .white.opacity(0), location: 0.2 + 0.15 * light.tilt.x),
                    .init(color: .white.opacity(0.3), location: 0.32 + 0.15 * light.tilt.x),
                    .init(color: .white.opacity(0.06), location: 0.4 + 0.15 * light.tilt.x),
                    .init(color: .white.opacity(0), location: 0.55 + 0.15 * light.tilt.x),
                ], startPoint: .topLeading, endPoint: .bottomTrailing)
                .blendMode(.screen)
                // The case's own plastic (Studio): smoked, tinted or frosted over the card.
                CasePlasticTone(plastic: tape.look?.casePlastic ?? .clear, tint: Color(hexString: tape.look?.caseTint))
                    .allowsHitTesting(false)
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.15), .black.opacity(0.4)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
            }
            .clipShape(shape)
            .unavailableTape(unavailable, cornerRadius: 6, mark: max(11, w * 0.065),
                             inset: EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
        }
        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .environment(\.letteringColour, Color(hexString: tape.look?.lettering))
        .shadow(color: .black.opacity(0.6), radius: 12, y: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tape.title) by \(tape.artist)\(loaded ? ", in the deck" : "")\(unavailable ? ", needs a connection" : "")")
        .accessibilityAddTraits(.isButton)
    }
}

/// The case's plastic over the card: nothing for clear, a smoke, a tint or a frost.
private struct CasePlasticTone: View {
    let plastic: CasePlastic
    let tint: Color?

    var body: some View {
        switch plastic {
        case .clear:
            Color.clear
        case .smoke:
            Color.black.opacity(0.32)
        case .tinted:
            (tint ?? Color(red: 0.25, green: 0.45, blue: 0.8)).opacity(0.28).blendMode(.multiply)
        case .frosted:
            Color.white.opacity(0.3).grain(0.12)
        }
    }
}

/// A spine the tape's owner wrote and coloured (Studio): their words in the tape's
/// lettering on their colour, the length at the end.
private struct OwnSpine: View {
    let tape: Tape
    let look: TapeLook
    let height: CGFloat
    @Environment(TapeLibrary.self) var library

    var body: some View {
        let h = height
        let bg = Color(hexString: look.spineColor) ?? library.palette(for: tape).background
        let words = look.spineText.flatMap { $0.isEmpty ? nil : $0 } ?? tape.title
        let ink = Color(hexString: look.lettering) ?? (bg.luminance < 0.5 ? Color.white : Color(hex: 0x23262D))
        HStack(spacing: 10) {
            InkStyle.withLettering(ink) {
                Lettering(text: words, style: tape.ink, size: h * 0.34)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .layoutPriority(1)
            }
            .environment(\.letteringColour, ink)
            Spacer(minLength: 4)
            Text(tape.lengthName)
                .font(.system(size: h * 0.18, weight: .bold))
                .foregroundStyle(ink.opacity(0.65))
                .fixedSize()
        }
        .padding(.horizontal, h * 0.3)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(bg)
    }
}

/// The text panel under the cover art: printed for album tapes, typed or labelled for mixtapes.
private struct CaseCardText: View {
    let tape: Tape
    let w: CGFloat
    let pal: TapePalette

    var body: some View {
        let printed = tape.label.isPrinted
        let ink = printed ? pal.ink : Color.black
        // In the app's own type (JCardType): title, the artist in tracked capitals, a
        // short accent rule, and the length and type set small along the foot.
        VStack(alignment: .leading, spacing: w * 0.012) {
            if printed {
                Text(tape.title)
                    .font(JCardType.title(w * 0.072))
                    .tracking(JCardType.titleTracking(w * 0.072))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if !tape.artist.isEmpty {
                    Text(tape.artist.uppercased())
                        .font(JCardType.artist(w * 0.036))
                        .tracking(JCardType.artistTracking(w * 0.036))
                        .lineLimit(1)
                        .opacity(0.7)
                }
            } else {
                Lettering(text: tape.title, style: tape.ink, size: w * 0.08)
                    .lineLimit(2)
                if !tape.artist.isEmpty {
                    Lettering(text: tape.artist, style: tape.ink, size: w * 0.058, opacity: 0.8)
                        .lineLimit(1)
                }
            }
            JCardAccentRule(accent: printed ? pal.accent : Color(hex: 0xC8452B), width: w * 0.09)
                .padding(.top, w * 0.014)
            Spacer(minLength: 0)
            JCardRule(ink: ink)
            HStack(alignment: .firstTextBaseline) {
                Text(tape.lengthName).font(JCardType.figure(max(7, w * 0.032)))
                Text(tape.typeLabel.uppercased())
                    .font(JCardType.label(max(6.5, w * 0.028)))
                    .tracking(JCardType.labelTracking(max(6.5, w * 0.028)))
                Spacer()
                Text(tape.original?.label?.uppercased() ?? "")
                    .font(JCardType.label(max(6.5, w * 0.028)))
                    .tracking(JCardType.labelTracking(max(6.5, w * 0.028)))
                    .lineLimit(1)
            }
            .opacity(0.6)
        }
        .foregroundStyle(ink)
        .padding(JCardType.margin(w))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            if printed {
                pal.background
            } else {
                BlankCardStock()
            }
        }
    }
}

/// The front panel of the J-card as printed, without the case: the real scan when
/// there is one, else the album art over the title strip.
struct JCardFrontPrint: View {
    let tape: Tape
    @Environment(TapeLibrary.self) var library

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            if let family = tape.jcard {
                StudioJCardFront(tape: tape, family: family, artwork: library.artwork(for: tape))
                    .frame(width: w, height: h)
            } else if let scan = library.originalImage(for: tape, "Front") {
                Image(uiImage: scan).resizable().scaledToFill()
                    .frame(width: w, height: h)
                    .clipped()
            } else {
                VStack(spacing: 0) {
                    ZStack {
                        if let art = library.artwork(for: tape) {
                            Image(uiImage: art).resizable().scaledToFill()
                        } else {
                            JCardDesign(tape: tape)
                        }
                    }
                    .frame(width: w, height: w)
                    .clipped()
                    CaseCardText(tape: tape, w: w, pal: library.palette(for: tape))
                }
                .frame(width: w, height: h)
            }
        }
    }
}

/// Cover for tapes without album art: the tape's shell colour and label style.
private struct JCardDesign: View {
    let tape: Tape
    var body: some View {
        ZStack {
            tape.shell.color.mix(.black, 0.15)
            switch tape.label {
            case .stripes:
                VStack(spacing: 0) {
                    Spacer()
                    Color(red: 0.93, green: 0.42, blue: 0.18).frame(height: 14)
                    Color(red: 0.97, green: 0.66, blue: 0.22).frame(height: 14)
                    Color(red: 0.98, green: 0.84, blue: 0.4).frame(height: 14)
                    Spacer().frame(height: 24)
                }
            case .classic:
                VStack(spacing: 0) {
                    Spacer()
                    Color(red: 0.78, green: 0.16, blue: 0.12).frame(height: 16)
                    Color(red: 0.12, green: 0.2, blue: 0.45).frame(height: 7)
                    Spacer().frame(height: 26)
                }
            case .kraft:
                Color(red: 0.74, green: 0.6, blue: 0.43)
            case .hifi, .personal, .analog, .studioTake:
                // The design's own artwork, along the foot of the card.
                if let art = tape.label.design.flatMap({ Skin.image($0.asset) }) {
                    VStack(spacing: 0) {
                        Spacer()
                        Image(uiImage: art).resizable().scaledToFit()
                        Spacer().frame(height: 10)
                    }
                    .padding(.horizontal, 10)
                }
            case .archive, .index, .meridian, .vector:
                // A Studio label family with the usual J-card: the family's accent along the foot.
                if let family = tape.label.studioFamily {
                    VStack(spacing: 0) {
                        Spacer()
                        family.accent.frame(height: 16)
                        family.rule.frame(height: 4).padding(.top, 4)
                        Spacer().frame(height: 26)
                    }
                }
            case .artwork, .minimal, .original, .photo:
                EmptyView()
            }
            Text(tape.lengthName)
                .font(.system(size: 44, weight: .black, design: .rounded))
                .foregroundStyle(.white.opacity(0.22))
        }
        .grain(0.15)
    }
}

private struct NewTapeCard: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: "plus").font(.system(size: 34, weight: .light))
                Text("Record a tape").font(.system(size: 16, weight: .semibold))
            }
            .foregroundStyle(.tableInk(0.75))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 6).strokeBorder(.tableInk(0.35), style: StrokeStyle(lineWidth: 2, dash: [7, 6])))
        }
        .buttonStyle(PressDim())
    }
}

/// The surface the tapes sit on: a photo if supplied (Skin/browser_surface), otherwise
/// the room's table (Settings › Look), or the dark felt under a soft overhead light.
struct CatalogBackground: View {
    @Environment(\.tableSurface) private var surface

    var body: some View {
        Color.black
            .overlay {
                if let skin = Skin.image("browser_surface") {
                    Image(uiImage: skin).resizable().scaledToFill().allowsHitTesting(false)
                } else if let plates = surface.plates {
                    RoomPlateView(plates: plates, surface: surface)
                } else if let name = surface.texture {
                    // The room's surface, filling the screen at its own proportions (cropped,
                    // never stretched); on the opened Duo one sheet across both halves.
                    ZStack {
                        surface.base
                        if let photo = Skin.image(name) {
                            Image(uiImage: photo).resizable().scaledToFill()
                        }
                    }
                    .allowsHitTesting(false)
                } else {
                    // Scaled to whatever it covers, so on the opened Duo one pool of light
                    // falls across both halves and the fold.
                    GeometryReader { geo in
                        let r = max(geo.size.width, geo.size.height)
                        ZStack {
                            Color(red: 0.075, green: 0.075, blue: 0.085)
                            RadialGradient(colors: [Color(red: 0.32, green: 0.3, blue: 0.3).opacity(0.55), .clear],
                                           center: UnitPoint(x: 0.45, y: 0.08), startRadius: 0, endRadius: r * 0.8)
                            Color.clear.grain(0.2)
                            RadialGradient(colors: [.clear, .black.opacity(0.55)], center: .center,
                                           startRadius: r * 0.28, endRadius: r * 0.95)
                        }
                    }
                }
            }
            .clipped()
            .ignoresSafeArea()
    }
}

/// A photographed room behind everything: the plate nearest the space's shape, aspect-
/// filled from the top (the back of the table high, the table to the bottom edge), decoded
/// at the pixels it covers. Folding or unfolding crossfades to the other plate; the plate
/// it is likely to need next is decoded ahead.
struct RoomPlateView: View {
    let plates: RoomPlates
    let surface: TableSurface
    @Environment(\.displayScale) private var scale
    @State private var shown: UIImage?
    /// The plate being faded out (after a fold), kept under the new one until it's gone.
    @State private var previous: UIImage?

    var body: some View {
        GeometryReader { geo in
            let shape = plates.shape(for: geo.size)
            let px = Self.pixels(plates.pixels(shape), filling: geo.size, scale: scale, zoom: plates.framing[shape]?.zoom ?? 1)
            // A personal room's framing (the listener's), or a bundled room's own where it
            // sets one (After Hours' open screens); otherwise filled from the top.
            let framing: PlateFraming? = plates.framing[shape] ?? (plates.file == nil ? nil : PlateFraming.standard)
            ZStack(alignment: .topLeading) {
                surface.base
                ForEach([previous, shown].compactMap { $0 }, id: \.self) { img in
                    if let framing {
                        // A personal room: the listener's framing for this screen shape.
                        let r = framing.rect(image: img.size, in: geo.size)
                        Image(uiImage: img)
                            .resizable()
                            .frame(width: r.width, height: r.height)
                            .offset(x: r.minX, y: r.minY)
                            .transition(.opacity)
                    } else {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                            .clipped()
                            .transition(.opacity)
                    }
                }
                if let wash = surface.topWash, surface.washStrength > 0 {
                    LinearGradient(stops: (0...6).map { i -> Gradient.Stop in
                        let t = Double(i) / 6
                        // Eases out, so the wash is strongest under the top bar and gone well above the machines.
                        return Gradient.Stop(color: wash.opacity(surface.washStrength * pow(1 - t, 1.3)), location: t * surface.washEnd)
                    }, startPoint: .top, endPoint: .bottom)
                }
            }
            // Top-leading: a personal room's picture can be larger than the space, and must
            // sit at its framed offset from the corner rather than be centred.
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
            .task(id: "\(plates.file?.lastPathComponent ?? plates.file(shape))@\(px)") {
                guard let img = await load(shape, px), img !== shown else { return }
                previous = shown
                withAnimation(.easeInOut(duration: shown == nil ? 0.15 : 0.3)) { shown = img }
                try? await Task.sleep(for: .milliseconds(350))
                previous = nil
                // The other screen's plate, ready for the fold.
                if plates.file == nil, let next = plates.neighbour(shape) {
                    _ = await Skin.plate(plates.file(next), maxPixels: px)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func load(_ shape: RoomPlates.Shape, _ px: Int) async -> UIImage? {
        if let url = plates.file { return await Skin.plate(at: url, maxPixels: px) }
        return await Skin.plate(plates.file(shape), maxPixels: px)
    }

    /// The longer side, in pixels, the plate needs to fill `size` at this display scale:
    /// rounded up to a step, so a sheet being dragged doesn't decode it again and again,
    /// and never more than the file has.
    static func pixels(_ p: CGSize, filling size: CGSize, scale: CGFloat, zoom: CGFloat = 1) -> Int {
        let fill = max(size.width / p.width, size.height / p.height) * max(1, scale) * max(1, zoom)
        let need = fill * max(p.width, p.height)
        let step: CGFloat = 512
        let rounded = (need / step).rounded(.up) * step
        return Int(min(max(p.width, p.height), max(step, rounded)))
    }
}

/// Record an Apple Podcasts link that was copied (Share › Copy Link in Podcasts).
struct PodcastLinkPaste: View {
    @Environment(TapeLibrary.self) private var library
    @Environment(DeckController.self) private var deck
    @State private var note: String?

    var body: some View {
        VStack(spacing: 4) {
            PasteButton(payloadType: String.self) { strings in
                let text = strings.joined(separator: " ")
                Task { @MainActor in
                    guard let link = Podcasts.Link.find(in: text) else {
                        note = "That isn't an Apple Podcasts link"
                        return
                    }
                    note = await PodcastRecorder.shared.record(link, library: library, fx: deck.fx)
                }
            }
            .buttonBorderShape(.capsule)
            .labelStyle(.titleAndIcon)
            .tint(TableAccent())
            Text(note ?? "Copy an episode's link in Apple Podcasts, then paste it here to record it")
                .font(.caption2)
                .foregroundStyle(.tableInk(0.5))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
        }
    }
}
