import SwiftUI
import MediaPlayer

/// "Record" a new tape: pick songs from Files, from songs already imported, from the
/// music library or from the whole Apple Music catalogue, then label it in the editor.
struct NewTapeFlow: View {
    @Environment(\.dismiss) var dismiss
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @State var importing = false
    @State var busy = false
    @State var draft: Tape?

    enum Route: Hashable { case imported, library, appleMusic, mixtape, podcast }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { importing = true } label: {
                        row("doc.badge.plus", "Import audio files", "MP3, M4A, WAV, AIFF, FLAC from Files, iCloud Drive, a USB drive…")
                    }
                    NavigationLink(value: Route.mixtape) {
                        row("square.and.pencil", "Make a mixtape", "Pick songs from Apple Music, your library and your playlists")
                    }
                    NavigationLink(value: Route.imported) {
                        row("music.note.list", "Mixtape from imported songs", "\(library.looseTracks.count) songs already in Spindle")
                    }
                    .disabled(library.looseTracks.isEmpty)
                    NavigationLink(value: Route.library) {
                        row("music.note.house", "From your music library", "Albums and playlists synced or downloaded to this phone")
                    }
                    NavigationLink(value: Route.appleMusic) {
                        row("magnifyingglass", "Search Apple Music", "Any album in the catalogue, streamed with your subscription")
                    }
                    NavigationLink(value: Route.podcast) {
                        row("dot.radiowaves.up.forward", "Record a podcast", "Episodes from Apple Podcasts, each onto a tape of its own")
                    }
                } footer: {
                    Text("Tip: in the Files app you can also drop songs into On My iPhone › Spindle, or use Share › Spindle. They show up under imported songs.")
                }
            }
            .navigationTitle("Record a tape")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        Imagine.reopenDraft = nil
                        dismiss()
                    }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .imported: LooseTrackPicker { src in draft = NewTapeFlow.makeTape(src, library: library) }
                case .library:
                    MusicLibraryPicker(onPick: { src in draft = NewTapeFlow.makeTape(src, library: library) },
                                       onPickMany: recordAll)
                case .appleMusic: AppleMusicSearch { src in draft = NewTapeFlow.makeTape(src, library: library) }
                case .mixtape: MixtapeBuilder { src in draft = NewTapeFlow.makeTape(src, library: library) }
                case .podcast: PodcastBrowser()
                }
            }
            .navigationDestination(item: $draft) { t in
                TapeEditor(draft: t, isNew: true) { dismiss() }
            }
            .onAppear {
                // Back from ChatGPT and the screens were reset: reopen the tape being recorded.
                if draft == nil, let id = Imagine.reopenDraft, let t = library.tape(id) { draft = t }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: AudioImporter.audioTypes, allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result, !urls.isEmpty else { return }
                busy = true
                Task {
                    let src = await AudioImporter.importFiles(urls, into: library)
                    busy = false
                    if !src.tracks.isEmpty { draft = NewTapeFlow.makeTape(src, library: library) }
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
    }

    /// Several albums or playlists at once: each becomes its own tape on the shelf, and
    /// the album ones look up their original cassette in the background, one by one.
    private func recordAll(_ sources: [TapeDraftSource]) {
        for src in sources where !src.tracks.isEmpty {
            library.add(NewTapeFlow.makeTape(src, library: library))
        }
        Originals.backfill(library: library, deck: deck) { _ in }
        dismiss()
    }

    private func row(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title2).frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    static func makeTape(_ src: TapeDraftSource, library: TapeLibrary) -> Tape {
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
            t.shell = [.smoke, .clear, .black, .white, .red, .cobalt].randomElement() ?? .smoke
            t.label = [.classic, .stripes, .kraft].randomElement() ?? .classic
            t.ink = InkStyle.allCases.randomElement() ?? .typewriter
        }
        t.tapeType = .metal
        if let art = src.artwork { t.artworkFile = library.saveArtwork(art) }
        return t
    }
}

struct LooseTrackPicker: View {
    let onPick: (TapeDraftSource) -> Void
    @Environment(TapeLibrary.self) var library
    @State var chosen: [UUID] = []

    var body: some View {
        List {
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
                                Text(t.title).foregroundStyle(.primary)
                                Text(t.artist).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(t.duration.mmss).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { idx in
                    let ids = idx.filter { library.looseTracks.indices.contains($0) }.map { library.looseTracks[$0].id }
                    for id in ids { library.removeLoose(id) }
                }
            } footer: {
                Text("Tap songs in the order you want them on the tape.")
            }
        }
        .navigationTitle("Pick songs")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Next") {
                    let tracks = chosen.compactMap { id in library.looseTracks.first { $0.id == id } }
                    let artists = Set(tracks.map(\.artist))
                    onPick(TapeDraftSource(title: "Mixtape", artist: artists.count == 1 ? (artists.first ?? "") : "Various",
                                           tracks: tracks.map { var t = $0; t.id = UUID(); return t }, source: .files, artwork: nil))
                }
                .disabled(chosen.isEmpty)
            }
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
                        .buttonStyle(.borderless)
                    }
                    ForEach(shown) { c in
                        Button {
                            if selecting {
                                if chosen.contains(c.id) { chosen.remove(c.id) } else { chosen.insert(c.id) }
                            } else {
                                onPick(MusicLibrary.draft(from: c))
                            }
                        } label: {
                            row(c)
                        }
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
        .toolbar {
            if state == .ready {
                ToolbarItem(placement: .primaryAction) {
                    Button(selecting ? "Cancel" : "Select") {
                        selecting.toggle()
                        if !selecting { chosen = [] }
                    }
                }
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
                Text(c.title).foregroundStyle(.primary).lineLimit(1)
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
/// goes straight onto a tape.
struct AppleMusicSearch: View {
    let onPick: (TapeDraftSource) -> Void
    @Environment(AppSettings.self) private var settings
    @State private var query = ""
    @State private var albums: [AppleMusicCatalog.Album] = []
    @State private var songs: [AppleMusicCatalog.Song] = []
    @State private var searching = false
    @State private var searched = ""
    @State private var opening: Int?
    @State private var problem: String?
    @State private var canStream: Bool?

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
                Section { Text(problem).font(.footnote).foregroundStyle(.secondary) }
            }
            if !albums.isEmpty {
                Section("Albums") {
                    ForEach(albums) { a in
                        Button { open(a.id) } label: {
                            row(a.artworkURL, a.title,
                                [a.artist, a.year, a.trackCount > 0 ? "\(a.trackCount) songs" : nil].compactMap { $0 }.joined(separator: " · "),
                                rating: a.rating, busy: opening == a.id)
                        }
                        .disabled(opening != nil)
                    }
                }
            }
            if !songs.isEmpty {
                Section("Songs") {
                    ForEach(songs) { s in
                        Button { open(s.albumID) } label: {
                            row(s.artworkURL, s.title, "\(s.artist) · \(s.album)", rating: s.rating, busy: opening == s.albumID)
                        }
                        .disabled(opening != nil)
                    }
                }
            }
        }
        .overlay {
            if albums.isEmpty && songs.isEmpty {
                if searching {
                    ProgressView()
                } else if !searched.isEmpty {
                    ContentUnavailableView.search(text: searched)
                } else {
                    ContentUnavailableView("Search Apple Music", systemImage: "magnifyingglass",
                                           description: Text("Any album in the catalogue becomes a tape."))
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Albums, artists, songs")
        .autocorrectionDisabled()
        .navigationTitle("Apple Music")
        .task(id: "\(query)|\(settings.versions.rawValue)") {
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !q.isEmpty else {
                albums = []; songs = []; searched = ""; searching = false
                return
            }
            // Wait for a pause in typing before asking.
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            searching = true
            let found = await AppleMusicCatalog.search(q, prefer: settings.versions)
            guard !Task.isCancelled else { return }
            albums = found.albums
            songs = found.songs
            searched = q
            searching = false
        }
        .task {
            if await MusicLibrary.requestAccess() {
                canStream = await AppleMusicCatalog.canStream()
            }
        }
    }

    private func open(_ albumID: Int) {
        guard opening == nil else { return }
        opening = albumID
        problem = nil
        Task {
            defer { opening = nil }
            guard await MusicLibrary.requestAccess() else {
                problem = "Allow Spindle into Media & Apple Music in Settings to play Apple Music tapes."
                return
            }
            if let src = await AppleMusicCatalog.album(albumID) {
                onPick(src)
            } else {
                problem = "Couldn't load that album. Check your connection and try again."
            }
        }
    }

    private func row(_ art: URL?, _ title: String, _ subtitle: String, rating: Rating = .plain, busy: Bool) -> some View {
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
                    Text(title).foregroundStyle(.primary).lineLimit(1)
                    RatingBadge(rating: rating)
                }
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if busy { ProgressView() }
        }
        .contentShape(Rectangle())
    }
}
