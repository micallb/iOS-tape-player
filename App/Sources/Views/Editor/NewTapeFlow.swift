import SwiftUI
import MediaPlayer

/// "Record" a new tape: pick songs from Files, from songs already imported, from the
/// music library or from the whole Apple Music catalogue, then label it in the editor.
struct NewTapeFlow: View {
    @Environment(\.dismiss) var dismiss
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @Environment(AppSettings.self) var settings
    @State var importing = false
    @State var busy = false
    @State var draft: Tape?
    @State private var path = NavigationPath()
    @State private var pasteNote: String?

    enum Route: Hashable {
        case imported, library, appleMusic, mixtape, podcast
        /// An Apple Music link pasted in, and a mixtape started from it.
        case shared(AppleMusicLink)
        case mixWith(MixStart)
    }

    var body: some View {
        NavigationStack(path: $path) {
            // Three places a tape can come from (MB: everything else is a variation of one of
            // these, and belongs in the flow after it).
            List {
                Section {
                    NavigationLink(value: Route.appleMusic) {
                        row("music.note", "Apple Music", "Albums, playlists, or your own mix of songs")
                    }
                    if library.looseTracks.isEmpty {
                        Button { importing = true } label: { row("folder", "Files", Self.fileTypes) }
                            .buttonStyle(PressDim())
                    } else {
                        NavigationLink(value: Route.imported) { row("folder", "Files", Self.fileTypes) }
                    }
                    NavigationLink(value: Route.podcast) {
                        row("dot.radiowaves.up.forward", "Apple Podcasts", "Episodes, a tape each")
                    }
                }
            }
            .navigationTitle("Record a tape")
            .navigationBarTitleDisplayMode(.inline)
            .sheetBottom(close: "Cancel") {
                Imagine.reopenDraft = nil
                dismiss()
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .imported:
                    LooseTrackPicker(onImport: { importing = true }) { src in
                        draft = NewTapeFlow.makeTape(src, library: library, look: settings.activeEnvironment)
                    }
                case .library:
                    MusicLibraryPicker(onPick: { src in draft = NewTapeFlow.makeTape(src, library: library, look: settings.activeEnvironment) },
                                       onPickMany: recordAll)
                case .appleMusic:
                    AppleMusicSearch(openLink: { url in Task { @MainActor in await openLink(url) } }, linkNote: pasteNote) { src in
                        draft = NewTapeFlow.makeTape(src, library: library, look: settings.activeEnvironment)
                    }
                case .mixtape: MixtapeBuilder { src in draft = NewTapeFlow.makeTape(src, library: library, look: settings.activeEnvironment) }
                case .podcast: PodcastBrowser()
                case .shared(let link):
                    AppleMusicShareView(link: link, record: { src in
                        draft = NewTapeFlow.makeTape(src, library: library, look: settings.activeEnvironment)
                    }, recordMany: recordAll, mix: { start in
                        path.append(Route.mixWith(start))
                    })
                    .navigationTitle("From Apple Music")
                    .navigationBarTitleDisplayMode(.inline)
                case .mixWith(let start):
                    MixtapeBuilder(start: start.tracks, title: start.title) { src in
                        draft = NewTapeFlow.makeTape(src, library: library, look: settings.activeEnvironment)
                    }
                }
            }
            .navigationDestination(item: $draft) { t in
                TapeEditor(draft: t, isNew: true) { dismiss() }
            }
            .onAppear {
                // Back from ChatGPT and the screens were reset: reopen the tape being recorded.
                if draft == nil, let id = Imagine.reopenDraft, let t = library.tape(id) { draft = t }
            }
        }
        // On the flow, not on its first page, so it opens from the pages after it too.
        .fileImporter(isPresented: $importing, allowedContentTypes: AudioImporter.audioTypes, allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            busy = true
            Task {
                let src = await AudioImporter.importFiles(urls, into: library)
                busy = false
                if !src.tracks.isEmpty { draft = NewTapeFlow.makeTape(src, library: library, look: settings.activeEnvironment) }
            }
        }
        .overlay {
            if busy {
                ProgressView("Copying songs…")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private static let fileTypes = "MP3, M4A, WAV, AIFF or FLAC"

    /// A pasted link: what it is, with ways to make a tape of it.
    @MainActor
    private func openLink(_ url: URL) async {
        let resolved = await AppleMusicLink.resolve(url)
        if let link = AppleMusicLink(resolved) {
            pasteNote = nil
            path.append(Route.shared(link))
        } else {
            pasteNote = "That isn't an Apple Music link to an album, song, playlist or artist."
        }
    }

    /// Several albums or playlists at once: each becomes its own tape on the shelf.
    private func recordAll(_ sources: [TapeDraftSource]) {
        for src in sources where !src.tracks.isEmpty {
            library.add(NewTapeFlow.makeTape(src, library: library, look: settings.activeEnvironment))
        }
        dismiss()
    }

    private func row(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        FlowRow(symbol: icon, title: title, subtitle: subtitle)
    }

    static func makeTape(_ src: TapeDraftSource, library: TapeLibrary, look: SpindleEnvironment) -> Tape {
        let split = Tape.balancedSplit(src.tracks)
        let a = Array(src.tracks.prefix(split)), b = Array(src.tracks.dropFirst(split))
        let longest = max(a.reduce(0) { $0 + $1.duration }, b.reduce(0) { $0 + $1.duration })
        var t = Tape(title: src.title, artist: src.artist, source: src.source, sideA: a, sideB: b,
                     minutesPerSide: Tape.standardMinutes(fitting: longest))
        let isAlbum = src.artwork != nil && !src.artist.isEmpty
        if isAlbum {
            // An album: dress it as the shop-bought cassette until the real edition is found.
            t.shell = .clear
            t.label = .original
            t.ink = .typewriter
        } else {
            // A mixtape: dressed to suit the room it was made in (every shell, label and
            // lettering is still there to choose in the editor).
            t.shell = look.newMixtapeShell
            t.label = look.newMixtapeLabel
            t.ink = look.newMixtapeInk
            // Or the look chosen for new tapes (Studio), when there is one.
            if let preset = AppearancePresets.shared.defaultPreset, Studio.shared.allows(.tapeDetails) {
                preset.apply(to: &t)
            }
        }
        t.tapeType = .metal
        if let art = src.artwork { t.artworkFile = library.saveArtwork(art) }
        return t
    }
}

/// Files: import more, or pick from the songs already in Spindle.
struct LooseTrackPicker: View {
    let onImport: () -> Void
    let onPick: (TapeDraftSource) -> Void
    @Environment(TapeLibrary.self) var library
    @State var chosen: [UUID] = []

    /// How long the chosen songs run, in order.
    private var chosenLength: Double {
        chosen.compactMap { id in library.looseTracks.first { $0.id == id }?.duration }.reduce(0, +)
    }

    var body: some View {
        List {
            Section {
                Button(action: onImport) {
                    FlowRow(symbol: "folder", title: "Choose files", subtitle: "They go straight onto a new tape")
                }
            }
            Section {
                ForEach(library.looseTracks) { t in
                    Button {
                        if let i = chosen.firstIndex(of: t.id) { chosen.remove(at: i) } else { chosen.append(t.id) }
                    } label: {
                        HStack {
                            ZStack {
                                Circle().strokeBorder(.secondary, lineWidth: 1.5).frame(width: 24, height: 24)
                                if let n = chosen.firstIndex(of: t.id) {
                                    Circle().fill(Color.accentColor).frame(width: 24, height: 24)
                                    Text("\(n + 1)").font(.caption.bold()).foregroundStyle(.white)
                                }
                            }
                            VStack(alignment: .leading) {
                                Text(t.title).foregroundStyle(Color.primary)
                                Text(t.artist).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(t.duration.mmss).font(.caption.monospacedDigit()).fixedSize().foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                }
                .onDelete { idx in
                    let ids = idx.filter { library.looseTracks.indices.contains($0) }.map { library.looseTracks[$0].id }
                    for id in ids { library.removeLoose(id) }
                }
            } header: {
                Text("Already in Spindle")
            } footer: {
                Text(chosen.isEmpty ? "Tap songs in the order you want them on the tape."
                                    : "\(chosen.count) song\(chosen.count == 1 ? "" : "s") chosen · \(chosenLength.mmss)")
            }
        }
        .buttonStyle(PressDim())
        .navigationTitle("Files")
        // Next, full width at the foot, in reach (no small text button).
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ActionButton(title: "Next", symbol: "arrow.right", kind: .primary) {
                let tracks = chosen.compactMap { id in library.looseTracks.first { $0.id == id } }
                let artists = Set(tracks.map(\.artist))
                onPick(TapeDraftSource(title: "Mixtape", artist: artists.count == 1 ? (artists.first ?? "") : "Various",
                                       tracks: tracks.map { var t = $0; t.id = UUID(); return t }, source: .files, artwork: nil))
            }
            .frame(height: ChromeMetrics.pairedHeight)
            .disabled(chosen.isEmpty)
            .padding(.horizontal, ChromeSpace.l)
            .padding(.vertical, ChromeSpace.s)
        }
    }
}

struct MusicLibraryPicker: View {
    let onPick: (TapeDraftSource) -> Void
    var onPickMany: ([TapeDraftSource]) -> Void = { _ in }
    @Environment(TapeLibrary.self) var library
    @State var mode = 0
    @State var state: LoadState = .loading
    @State var albums: [MusicLibrary.Collection] = []
    @State var playlists: [MusicLibrary.Collection] = []
    @State private var selecting = false
    @State private var chosen: Set<UInt64> = []
    @State private var query = ""
    @State private var making = false
    @State private var shelved: Set<String> = []

    enum LoadState { case loading, denied, ready }

    private var shown: [MusicLibrary.Collection] {
        let all = mode == 0 ? albums : playlists
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { $0.title.lowercased().contains(q) || $0.artist.lowercased().contains(q) }
    }

    /// Already a tape on the shelf (same title and artist).
    private func onShelf(_ c: MusicLibrary.Collection) -> Bool {
        shelved.contains(Self.key(c.title, c.artist))
    }

    private static func key(_ title: String, _ artist: String) -> String {
        title.lowercased() + "\u{1F}" + artist.lowercased()
    }

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView()
            case .denied:
                ContentUnavailableView {
                    Label("No access to your music library", systemImage: "lock")
                } description: {
                    Text(MusicLibrary.isUsable
                         ? "Allow access in Settings › Privacy › Media & Apple Music. Songs that are only streamed (not downloaded) can't be played by other apps."
                         : "This copy of the app can't ask for library access. Import audio files instead.")
                }
            case .ready:
                List {
                    Picker("", selection: $mode) {
                        Text("Albums").tag(0)
                        Text("Playlists").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    if selecting {
                        HStack {
                            Button(allShownChosen ? "Deselect all" : "Select all") { toggleAll() }
                            Spacer()
                            Text("\(chosen.count) selected").font(.caption).foregroundStyle(.secondary)
                        }
                        .buttonStyle(RowAction())
                    }
                    ForEach(shown) { c in
                        Button {
                            if selecting {
                                if chosen.contains(c.id) { chosen.remove(c.id) } else { chosen.insert(c.id) }
                            } else {
                                onPick(MusicLibrary.draft(from: c))
                            }
                        } label: {
                            row(c).contentShape(Rectangle())
                        }
                        .buttonStyle(PressDim())
                    }
                }
                .searchable(text: $query, prompt: mode == 0 ? "Albums or artists" : "Playlists")
                .safeAreaInset(edge: .bottom) {
                    if selecting && !chosen.isEmpty {
                        Button(action: makeChosen) {
                            HStack {
                                if making { ProgressView().tint(.white) }
                                Text(chosen.count == 1 ? "Record 1 tape" : "Record \(chosen.count) tapes")
                                    .font(.headline)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(making)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                    }
                }
            }
        }
        .navigationTitle("Music library")
        // Select (or stop selecting), a real button at the foot, in reach.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if state == .ready {
                ActionButton(title: selecting ? "Stop selecting" : "Select several", symbol: selecting ? "xmark" : "checkmark.circle") {
                    selecting.toggle()
                    if !selecting { chosen = [] }
                }
                .frame(height: ChromeMetrics.pairedHeight)
                .padding(.horizontal, ChromeSpace.l)
                .padding(.vertical, ChromeSpace.s)
            }
        }
        .onChange(of: mode) { _, _ in chosen = [] }
        .task {
            shelved = Set(library.tapes.map { Self.key($0.title, $0.artist) })
            if await MusicLibrary.requestAccess() {
                albums = MusicLibrary.albums()
                playlists = MusicLibrary.playlists()
                state = .ready
            } else {
                state = .denied
            }
        }
    }

    private var allShownChosen: Bool {
        let ids = shown.map(\.id)
        return !ids.isEmpty && ids.allSatisfy { chosen.contains($0) }
    }

    /// Select everything listed that isn't on the shelf yet (or clear the selection).
    private func toggleAll() {
        if allShownChosen {
            for c in shown { chosen.remove(c.id) }
        } else {
            for c in shown where !onShelf(c) { chosen.insert(c.id) }
        }
    }

    private func makeChosen() {
        making = true
        let pool = mode == 0 ? albums : playlists
        let picked = pool.filter { chosen.contains($0.id) }
        // Let the button show it's working before the artwork is copied.
        Task {
            await Task.yield()
            onPickMany(picked.map(MusicLibrary.draft(from:)))
            making = false
        }
    }

    private func row(_ c: MusicLibrary.Collection) -> some View {
        HStack(spacing: 12) {
            if selecting {
                Image(systemName: chosen.contains(c.id) ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(chosen.contains(c.id) ? Color.accentColor : Color.secondary)
            }
            Group {
                if let img = c.artwork?.image(at: CGSize(width: 96, height: 96)) {
                    Image(uiImage: img).resizable()
                } else {
                    Color.gray.opacity(0.3).overlay(Image(systemName: "music.note"))
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading) {
                Text(c.title).foregroundStyle(Color.primary).lineLimit(1)
                Text(c.artist.isEmpty ? "\(c.count) songs" : "\(c.artist) · \(c.count) songs")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if onShelf(c) {
                Text("On a tape").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

/// Search the whole Apple Music catalogue; pick an album (or a song, for its album) and it
/// goes straight onto a tape. Before a search: a mixtape, your own library, or a link.
struct AppleMusicSearch: View {
    let openLink: (URL) -> Void
    let linkNote: String?
    let onPick: (TapeDraftSource) -> Void
    @Environment(AppSettings.self) private var settings
    @AppStorage("appleMusicScope") private var scope: AppleMusicCatalog.Scope = .top
    @State private var query = ""
    @State private var results = AppleMusicCatalog.Results()
    @State private var searching = false
    @State private var searched = ""
    @State private var opening: Int?
    @State private var problem: String?
    @State private var canStream: Bool?
    /// Try again after an offline search.
    @State private var attempt = 0

    /// Nothing typed yet.
    private var starting: Bool { query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && results.isEmpty }

    var body: some View {
        List {
            if canStream == false {
                Section {
                    Label("Playing these needs an Apple Music subscription on this phone.", systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if let problem {
                Section { StatusRow(state: .problem(problem)) }
            }
            if starting {
                Section {
                    NavigationLink(value: NewTapeFlow.Route.mixtape) {
                        FlowRow(symbol: "square.and.pencil", title: "Make a mixtape", subtitle: "Your own songs, in your own order")
                    }
                    NavigationLink(value: NewTapeFlow.Route.library) {
                        FlowRow(symbol: "books.vertical", title: "Your albums and playlists", subtitle: "From your music library")
                    }
                    HStack {
                        FlowRow(symbol: "link", title: "Paste a link", subtitle: linkNote ?? "Copied from the Music app")
                        PasteButton(payloadType: URL.self) { urls in
                            if let url = urls.first { openLink(url) }
                        }
                        .labelStyle(.iconOnly)
                        .buttonBorderShape(.capsule)
                    }
                } footer: {
                    Text("Or search above: any album in Apple Music becomes a tape.")
                }
            }
            if !results.artists.isEmpty {
                Section {
                    ForEach(results.artists) { a in
                        NavigationLink {
                            ArtistAlbums(artist: a, onPick: onPick)
                        } label: {
                            ArtistRow(artist: a)
                        }
                    }
                } header: {
                    header("Artists", .artists)
                }
            }
            if !results.albums.isEmpty {
                Section {
                    ForEach(results.albums) { a in
                        let d = CatalogRow.describe(a)
                        Button { open(a.id) } label: {
                            CatalogRow(art: a.artworkURL, title: d.title, subtitle: d.subtitle, rating: a.rating, busy: opening == a.id)
                        }
                        .buttonStyle(PressDim())
                        .disabled(opening != nil)
                    }
                } header: {
                    header("Albums", .albums)
                }
            }
            if !results.songs.isEmpty {
                Section {
                    ForEach(results.songs) { s in
                        Button { open(s.albumID) } label: {
                            CatalogRow(art: s.artworkURL, title: s.title, subtitle: "Song · \(s.artist) · \(CatalogRow.plain(s.album))",
                                       rating: s.rating, busy: opening == s.albumID)
                        }
                        .buttonStyle(PressDim())
                        .disabled(opening != nil)
                    }
                } header: {
                    header("Songs", .songs)
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !starting { ScopeBar(scope: $scope) }
        }
        .overlay {
            if results.isEmpty, !starting {
                if searching {
                    StatusRow(state: .working("Searching Apple Music…")).padding(ChromeSpace.xl)
                } else if !searched.isEmpty, !Availability.shared.online {
                    // Not "no results": the search couldn't reach Apple Music at all.
                    StatusRow(state: .problem("You're offline", remedy: "Searching Apple Music needs a connection."),
                              retry: { attempt += 1 })
                        .padding(ChromeSpace.xl)
                } else if !searched.isEmpty {
                    ContentUnavailableView.search(text: searched)
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
        .autocorrectionDisabled()
        .navigationTitle("Apple Music")
        .task(id: "\(query)|\(scope.rawValue)|\(settings.versions.rawValue)|\(attempt)") {
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !q.isEmpty else {
                results = AppleMusicCatalog.Results(); searched = ""; searching = false
                return
            }
            // Wait for a pause in typing before asking (a new scope asks straight away).
            if q != searched {
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard !Task.isCancelled else { return }
            }
            searching = true
            let found = await AppleMusicCatalog.search(q, scope: scope, prefer: settings.versions)
            guard !Task.isCancelled else { return }
            results = found
            searched = q
            searching = false
        }
        .task {
            if await MusicLibrary.requestAccess() {
                canStream = await AppleMusicCatalog.canStream()
            }
        }
    }

    private var prompt: String {
        switch scope {
        case .top: "Artists, albums, songs"
        case .artists: "Artists"
        case .albums: "Albums"
        case .songs: "Songs"
        }
    }

    /// A section title, with "See All" to jump to that scope from the top results.
    private func header(_ title: String, _ to: AppleMusicCatalog.Scope) -> some View {
        HStack {
            Text(title)
            Spacer()
            if scope == .top {
                Button("See All") { withAnimation(.snappy) { scope = to } }
                    .font(.footnote.weight(.semibold))
                    .textCase(nil)
            }
        }
    }

    private func open(_ albumID: Int) {
        guard opening == nil else { return }
        opening = albumID
        problem = nil
        Task {
            defer { opening = nil }
            let r = await CatalogRow.load(albumID)
            if let src = r.source { onPick(src) } else { problem = r.problem }
        }
    }
}

/// The choices along the top of the search, the way Apple Music lays them out.
private struct ScopeBar: View {
    @Binding var scope: AppleMusicCatalog.Scope

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AppleMusicCatalog.Scope.allCases) { s in
                    let on = scope == s
                    Button { withAnimation(.snappy) { scope = s } } label: {
                        Text(s.name)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .foregroundStyle(on ? Color(.systemBackground) : Color.primary)
                            .background(Capsule().fill(on ? Color.primary : Color.secondary.opacity(0.16)))
                            // The chip keeps its size; the place to tap reaches 44 points.
                            .contentShape(Rectangle().inset(by: -5))
                    }
                    .buttonStyle(PressDim())
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
        .background(.bar)
    }
}

/// An artist's records, newest first: albums, then singles and EPs.
struct ArtistAlbums: View {
    let artist: AppleMusicCatalog.Artist
    let onPick: (TapeDraftSource) -> Void
    @Environment(AppSettings.self) private var settings
    @State private var albums: [AppleMusicCatalog.Album]?
    @State private var opening: Int?
    @State private var problem: String?

    var body: some View {
        let all = albums ?? []
        let short = all.filter { CatalogRow.describe($0, artist: false).short }
        let full = all.filter { !CatalogRow.describe($0, artist: false).short }
        List {
            if let problem {
                Section { Text(problem).font(.footnote).foregroundStyle(.secondary) }
            }
            if !full.isEmpty { section("Albums", full) }
            if !short.isEmpty { section("Singles & EPs", short) }
        }
        .overlay {
            if albums == nil {
                ProgressView()
            } else if all.isEmpty {
                ContentUnavailableView("Nothing to record", systemImage: "square.stack",
                                       description: Text("Apple Music has no albums for \(artist.name) here."))
            }
        }
        .navigationTitle(artist.name)
        .navigationBarTitleDisplayMode(.large)
        .task(id: settings.versions.rawValue) {
            albums = await AppleMusicCatalog.albums(byArtist: artist.id, prefer: settings.versions)
        }
    }

    private func section(_ title: String, _ list: [AppleMusicCatalog.Album]) -> some View {
        Section(title) {
            ForEach(list) { a in
                let d = CatalogRow.describe(a, artist: false)
                Button {
                    guard opening == nil else { return }
                    opening = a.id
                    problem = nil
                    Task {
                        defer { opening = nil }
                        let r = await CatalogRow.load(a.id)
                        if let src = r.source { onPick(src) } else { problem = r.problem }
                    }
                } label: {
                    CatalogRow(art: a.artworkURL, title: d.title, subtitle: d.subtitle, rating: a.rating, busy: opening == a.id)
                }
                .disabled(opening != nil)
            }
        }
    }
}

private struct ArtistRow: View {
    let artist: AppleMusicCatalog.Artist

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(LinearGradient(colors: [Color(white: 0.55), Color(white: 0.3)], startPoint: .top, endPoint: .bottom))
                .overlay(Text(initials).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(.white))
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(artist.name).foregroundStyle(Color.primary).lineLimit(1)
                Text(["Artist", artist.genre].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private var initials: String {
        let words = artist.name.split(separator: " ").prefix(2)
        return words.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}

/// One record in a catalogue list: its cover, its name in the ordinary text colour (not
/// the tint), and a line about it.
struct CatalogRow: View {
    let art: URL?
    let title: String
    let subtitle: String
    var rating: Rating = .plain
    var busy = false

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: art) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                Color.gray.opacity(0.25).overlay(Image(systemName: "music.note").foregroundStyle(.secondary))
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(title).foregroundStyle(Color.primary).lineLimit(1)
                    RatingBadge(rating: rating)
                }
                Text(subtitle).font(.caption).foregroundStyle(Color.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if busy { ProgressView() }
        }
        .contentShape(Rectangle())
    }

    /// The catalogue calls a single "Name - Single": Apple Music shows "Name", and "Single" underneath.
    static func describe(_ a: AppleMusicCatalog.Album, artist: Bool = true) -> (title: String, subtitle: String, short: Bool) {
        var title = a.title
        var kind: String?
        for k in ["Single", "EP"] where title.hasSuffix(" - \(k)") {
            title = String(title.dropLast(k.count + 3))
            kind = k
        }
        let count = a.trackCount == 1 ? "1 song" : a.trackCount > 1 ? "\(a.trackCount) songs" : nil
        let parts: [String?] = [kind ?? (artist ? "Album" : nil), artist ? a.artist : nil, a.year, kind == nil ? count : nil]
        return (title, parts.compactMap { $0 }.joined(separator: " · "), kind != nil)
    }

    static func plain(_ album: String) -> String {
        for k in [" - Single", " - EP"] where album.hasSuffix(k) { return String(album.dropLast(k.count)) }
        return album
    }

    @MainActor
    static func load(_ albumID: Int) async -> (source: TapeDraftSource?, problem: String?) {
        guard await MusicLibrary.requestAccess() else {
            return (nil, "Allow Spindle into Media & Apple Music in Settings to play Apple Music tapes.")
        }
        if let src = await AppleMusicCatalog.album(albumID) { return (src, nil) }
        return (nil, "Couldn't load that album. Check your connection and try again.")
    }
}
