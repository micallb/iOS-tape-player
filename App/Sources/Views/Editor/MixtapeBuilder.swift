import SwiftUI
import MediaPlayer

/// The songs of a mixtape being put together, in order.
@Observable
final class MixtapeDraft {
    var title = ""
    var tracks: [TrackRef] = []

    var length: Double { tracks.reduce(0) { $0 + $1.duration } }

    func contains(store id: String?, library pid: UInt64?) -> Bool {
        tracks.contains { t in
            (id != nil && t.storeID == id) || (pid != nil && t.persistentID == pid)
        }
    }

    /// Add a song, or take it off again if it's already on.
    func toggle(_ t: TrackRef) {
        if let i = tracks.firstIndex(where: { same($0, t) }) {
            tracks.remove(at: i)
        } else {
            tracks.append(t)
        }
    }

    func add(_ list: [TrackRef]) {
        for t in list where !tracks.contains(where: { same($0, t) }) { tracks.append(t) }
    }

    private func same(_ a: TrackRef, _ b: TrackRef) -> Bool {
        if let x = a.storeID, x == b.storeID { return true }
        if let x = a.persistentID, x == b.persistentID { return true }
        return false
    }
}

/// Make your own mixtape: search Apple Music and your library for songs, pull songs (or
/// whole playlists) in from your playlists, put them in order, then label the tape.
struct MixtapeBuilder: View {
    let onPick: (TapeDraftSource) -> Void
    @State private var mix: MixtapeDraft
    @State private var adding: Adding?

    /// A new mixtape, or one started with songs (shared from Apple Music) and a title.
    init(start: [TrackRef] = [], title: String = "", onPick: @escaping (TapeDraftSource) -> Void) {
        self.onPick = onPick
        let m = MixtapeDraft()
        m.title = title
        m.tracks = start
        _mix = State(initialValue: m)
    }

    enum Adding: String, Identifiable {
        case search, playlists
        var id: String { rawValue }
    }

    var body: some View {
        List {
            Section {
                TextField("Mixtape title", text: $mix.title)
                Button { adding = .search } label: {
                    FlowRow(symbol: "magnifyingglass", title: "Add songs", subtitle: "Search Apple Music and your library")
                }
                .foregroundStyle(.primary)
                Button { adding = .playlists } label: {
                    FlowRow(symbol: "music.note.list", title: "Add from your playlists", subtitle: "Single songs or whole playlists")
                }
                .foregroundStyle(.primary)
            } footer: {
                Text(fitNote)
            }
            if !mix.tracks.isEmpty {
                // Where the songs fall, with the sides balanced, and the tape they need.
                Section {
                    HStack(spacing: ChromeSpace.l) {
                        sideTotal("Side A", sideLengths.a)
                        sideTotal("Side B", sideLengths.b)
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Tape").font(.footnote).foregroundStyle(.secondary)
                            Text("C\(Int((Tape.standardMinutes(fitting: max(sideLengths.a, sideLengths.b)) * 2).rounded()))")
                                .font(.body.monospacedDigit().weight(.semibold))
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Section {
                if mix.tracks.isEmpty {
                    Text("No songs yet").foregroundStyle(.secondary)
                }
                ForEach(Array(mix.tracks.enumerated()), id: \.element.id) { i, t in
                    HStack {
                        Text(side(of: i)).font(.caption2.weight(.heavy)).foregroundStyle(.secondary)
                            .frame(width: 22, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.title).lineLimit(1)
                            Text(t.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Text(t.duration.mmss).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                .onDelete { mix.tracks.remove(atOffsets: $0) }
                .onMove { mix.tracks.move(fromOffsets: $0, toOffset: $1) }
            } header: {
                Text(mix.tracks.isEmpty ? "On the tape" : "On the tape · \(mix.tracks.count) songs · \(mix.length.mmss)")
            } footer: {
                if !mix.tracks.isEmpty { Text("Drag to change the order, swipe to take a song off.") }
            }
        }
        .environment(\.editMode, .constant(mix.tracks.isEmpty ? .inactive : .active))
        // One clear way on: the label and the look, in the designer.
        .safeAreaInset(edge: .bottom) {
            if !mix.tracks.isEmpty {
                Button(action: finish) {
                    Text("Next: label your tape").font(.headline).frame(maxWidth: .infinity).frame(minHeight: ChromeMetrics.hit)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal, ChromeSpace.l)
                .padding(.bottom, ChromeSpace.s)
            }
        }
        .navigationTitle("Make a mixtape")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Next", action: finish).disabled(mix.tracks.isEmpty)
            }
        }
        .sheet(item: $adding) { what in
            NavigationStack {
                switch what {
                case .search: MixtapeSongSearch(mix: mix)
                case .playlists: MixtapePlaylists(mix: mix)
                }
            }
        }
    }

    /// Each side's running time with the sides balanced.
    private var sideLengths: (a: Double, b: Double) {
        let split = Tape.balancedSplit(mix.tracks)
        return (mix.tracks.prefix(split).reduce(0) { $0 + $1.duration },
                mix.tracks.dropFirst(split).reduce(0) { $0 + $1.duration })
    }

    private func sideTotal(_ name: String, _ length: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.footnote).foregroundStyle(.secondary)
            Text(length.mmss).font(.body.monospacedDigit().weight(.semibold))
        }
    }

    /// Which side a song lands on with the sides balanced.
    private func side(of i: Int) -> String {
        i < Tape.balancedSplit(mix.tracks) ? "A" : "B"
    }

    private var fitNote: String {
        guard !mix.tracks.isEmpty else {
            return "Songs from Apple Music stream with your subscription; songs in your library play from it."
        }
        let split = Tape.balancedSplit(mix.tracks)
        let a = mix.tracks.prefix(split).reduce(0) { $0 + $1.duration }
        let b = mix.tracks.dropFirst(split).reduce(0) { $0 + $1.duration }
        let m = Tape.standardMinutes(fitting: max(a, b))
        return "Side A \(a.mmss) · side B \(b.mmss): fits a C\(Int((m * 2).rounded()))."
    }

    private func finish() {
        let artists = Set(mix.tracks.map(\.artist))
        let title = mix.title.trimmingCharacters(in: .whitespaces)
        onPick(TapeDraftSource(title: title.isEmpty ? "Mixtape" : title,
                               artist: artists.count == 1 ? (artists.first ?? "") : "Various",
                               tracks: mix.tracks.map { var t = $0; t.id = UUID(); return t },
                               source: .musicLibrary, artwork: nil))
    }
}

// MARK: - Finding songs

/// Search Apple Music and the library at once; tap a song to put it on (or take it off).
private struct MixtapeSongSearch: View {
    let mix: MixtapeDraft
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) var dismiss
    @State private var query = ""
    @State private var catalogue: [AppleMusicCatalog.Song] = []
    @State private var library: [MPMediaItem] = []
    @State private var searching = false
    @State private var searched = ""
    @State private var allowed = true

    var body: some View {
        List {
            if !allowed {
                Section {
                    Text("Allow Spindle into Media & Apple Music in Settings to add songs from Apple Music and your library.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if !library.isEmpty {
                Section("In your library") {
                    ForEach(library, id: \.persistentID) { item in
                        let t = MusicLibrary.track(item)
                        songRow(art: nil, image: item.artwork?.image(at: CGSize(width: 96, height: 96)),
                                title: t.title, subtitle: [t.artist, item.albumTitle].compactMap { $0 }.joined(separator: " · "),
                                length: t.duration, on: mix.contains(store: nil, library: item.persistentID)) {
                            mix.toggle(t)
                        }
                    }
                }
            }
            if !catalogue.isEmpty {
                Section("Apple Music") {
                    ForEach(catalogue) { s in
                        songRow(art: s.artworkURL, image: nil, title: s.title, subtitle: "\(s.artist) · \(s.album)",
                                length: s.duration, rating: s.rating, on: mix.contains(store: String(s.id), library: nil)) {
                            mix.toggle(s.track)
                        }
                    }
                }
            }
        }
        .overlay {
            if catalogue.isEmpty && library.isEmpty {
                if searching {
                    ProgressView()
                } else if !searched.isEmpty {
                    ContentUnavailableView.search(text: searched)
                } else {
                    ContentUnavailableView("Find songs", systemImage: "magnifyingglass",
                                           description: Text("Search Apple Music and your library. Tap a song to put it on the tape."))
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Songs, artists, albums")
        .autocorrectionDisabled()
        .navigationTitle("Add songs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
            ToolbarItem(placement: .status) {
                Text("\(mix.tracks.count) on the tape · \(mix.length.mmss)").font(.caption).foregroundStyle(.secondary)
            }
        }
        .task { allowed = await MusicLibrary.requestAccess() }
        .task(id: query) {
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !q.isEmpty else {
                catalogue = []; library = []; searched = ""; searching = false
                return
            }
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            searching = true
            library = MusicLibrary.songs(matching: q)
            let found = await AppleMusicCatalog.searchSongs(q, prefer: settings.versions)
            guard !Task.isCancelled else { return }
            catalogue = found
            searched = q
            searching = false
        }
    }
}

/// Your playlists: add a whole one, or open it and pick songs.
private struct MixtapePlaylists: View {
    let mix: MixtapeDraft
    @Environment(\.dismiss) var dismiss
    @State private var playlists: [MusicLibrary.Collection] = []
    @State private var loaded = false

    var body: some View {
        List {
            ForEach(playlists) { p in
                NavigationLink {
                    MixtapePlaylistSongs(mix: mix, playlist: p)
                } label: {
                    HStack(spacing: 12) {
                        artwork(p.artwork?.image(at: CGSize(width: 96, height: 96)))
                        VStack(alignment: .leading) {
                            Text(p.title).lineLimit(1)
                            Text("\(p.count) songs").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button("Add all") { mix.add(p.items.map(MusicLibrary.track)) }.tint(.accentColor)
                }
            }
        }
        .overlay {
            if !loaded {
                ProgressView()
            } else if playlists.isEmpty {
                ContentUnavailableView("No playlists", systemImage: "music.note.list",
                                       description: Text("Playlists in your music library show up here."))
            }
        }
        .navigationTitle("Your playlists")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            ToolbarItem(placement: .status) {
                Text("\(mix.tracks.count) on the tape · \(mix.length.mmss)").font(.caption).foregroundStyle(.secondary)
            }
        }
        .task {
            if await MusicLibrary.requestAccess() { playlists = MusicLibrary.playlists() }
            loaded = true
        }
    }
}

private struct MixtapePlaylistSongs: View {
    let mix: MixtapeDraft
    let playlist: MusicLibrary.Collection

    var body: some View {
        List {
            Section {
                Button {
                    mix.add(playlist.items.map(MusicLibrary.track))
                } label: {
                    Label("Add all \(playlist.count) songs", systemImage: "plus.circle.fill")
                }
            }
            Section {
                ForEach(playlist.items, id: \.persistentID) { item in
                    let t = MusicLibrary.track(item)
                    songRow(art: nil, image: item.artwork?.image(at: CGSize(width: 96, height: 96)),
                            title: t.title, subtitle: t.artist, length: t.duration,
                            on: mix.contains(store: nil, library: item.persistentID)) {
                        mix.toggle(t)
                    }
                }
            }
        }
        .navigationTitle(playlist.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Rows

@MainActor @ViewBuilder
private func artwork(_ image: UIImage?, url: URL? = nil) -> some View {
    Group {
        if let image {
            Image(uiImage: image).resizable().scaledToFill()
        } else if let url {
            AsyncImage(url: url) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                Color.gray.opacity(0.25)
            }
        } else {
            Color.gray.opacity(0.25).overlay(Image(systemName: "music.note").foregroundStyle(.secondary))
        }
    }
    .frame(width: 44, height: 44)
    .clipShape(RoundedRectangle(cornerRadius: 6))
    .allowsHitTesting(false)
}

/// A song you can tap to put on the tape (a tick when it's on).
@MainActor
private func songRow(art: URL?, image: UIImage?, title: String, subtitle: String, length: Double,
                     rating: Rating = .plain, on: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: 12) {
            artwork(image, url: art)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(title).foregroundStyle(Color.primary).lineLimit(1)
                    RatingBadge(rating: rating)
                }
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Text(length.mmss).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Image(systemName: on ? "checkmark.circle.fill" : "plus.circle")
                .font(.title3)
                .foregroundStyle(on ? Color.accentColor : Color.secondary)
        }
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
}
