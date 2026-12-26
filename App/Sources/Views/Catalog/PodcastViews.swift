import SwiftUI

/// Find a podcast in the Apple Podcasts directory and record its episodes onto tapes.
struct PodcastSearchView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PodcastBrowser()
                .sheetBottom(close: "Done") { dismiss() }
        }
    }
}

/// The shows you've recorded from, those downloaded in Apple's Podcasts app, and a search of
/// the whole directory.
struct PodcastBrowser: View {
    @Environment(TapeLibrary.self) private var library
    @State private var query = ""
    @State private var results: [Podcasts.Show] = []
    @State private var searching = false
    /// The words the results are for, so "nothing found" is only said once a search is done.
    @State private var searched = ""

    @State private var downloaded: [DownloadedShow] = []
    @State private var remembered: [Podcasts.Show] = []

    /// Shows already on tapes, newest first, then those whose tapes are gone.
    private var yourShows: [Podcasts.Show] {
        var seen = Set<String>()
        var out: [Podcasts.Show] = []
        for t in library.tapes.sorted(by: { $0.created > $1.created }) {
            guard let p = t.podcast, !seen.contains(p.feedURL), let show = Podcasts.Show(p) else { continue }
            seen.insert(p.feedURL)
            // As remembered, with its author, if it is.
            out.append(remembered.first { $0.feedURL == show.feedURL } ?? show)
        }
        return out + remembered.filter { !seen.contains($0.feedURL.absoluteString) }
    }

    private func onTape(_ show: Podcasts.Show) -> Bool {
        library.tapes.contains { $0.podcast?.feedURL == show.feedURL.absoluteString }
    }

    /// Shows downloaded in Apple's Podcasts app that aren't among yours already.
    private var fromApple: [DownloadedShow] {
        let yours = Set(yourShows.map { Podcasts.plainName($0.title) })
        return downloaded.filter { !yours.contains(Podcasts.plainName($0.title)) }
    }

    var body: some View {
        List {
            if query.isEmpty && !yourShows.isEmpty {
                Section("Your shows") {
                    ForEach(yourShows) { show in
                        NavigationLink(value: show) { ShowRow(show: show) }
                            .swipeActions {
                                if !onTape(show) {
                                    Button("Remove", role: .destructive) {
                                        Podcasts.Remembered.forget(show)
                                        remembered = Podcasts.Remembered.all()
                                    }
                                }
                            }
                    }
                }
            }
            if query.isEmpty && !fromApple.isEmpty {
                Section {
                    ForEach(fromApple) { show in
                        NavigationLink(value: show) { DownloadedRow(show: show) }
                    }
                } header: {
                    Text("From Apple Podcasts")
                } footer: {
                    Text("Shows with episodes downloaded in the Podcasts app. Search for any others.")
                }
            }
            if !results.isEmpty {
                Section("Apple Podcasts") {
                    ForEach(results) { show in
                        NavigationLink(value: show) { ShowRow(show: show) }
                    }
                }
            } else if searching {
                HStack { Spacer(); ProgressView("Searching…"); Spacer() }
                    .listRowBackground(Color.clear)
            }
        }
        .overlay {
            if results.isEmpty && !searching {
                if query.isEmpty && yourShows.isEmpty && fromApple.isEmpty {
                    EmptyStateView(symbol: "dot.radiowaves.up.forward", title: "Record a podcast onto a tape",
                                   message: "Search for a show, then record an episode. It's fetched into Spindle and plays like any tape, even with no signal.")
                } else if !searched.isEmpty && searched == query {
                    EmptyStateView(symbol: "magnifyingglass", title: "No shows found",
                                   message: "Try other words, or paste a link from Apple Podcasts. Searching needs a connection.")
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search, or paste an Apple Podcasts link")
        .task(id: query) {
            let q = query
            guard !q.trimmingCharacters(in: .whitespaces).isEmpty else { results = []; searched = ""; return }
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            searching = true
            // A link pasted from Apple Podcasts: straight to its show.
            let found: [Podcasts.Show]
            if let link = Podcasts.Link.find(in: q) {
                found = await Podcasts.resolveShow(link).map { [$0] } ?? []
            } else {
                found = await Podcasts.search(q)
            }
            guard !Task.isCancelled else { return }
            results = found
            searched = q
            searching = false
        }
        .onAppear { remembered = Podcasts.Remembered.all() }
        .task { downloaded = await MusicLibrary.downloadedShows() }
        .navigationDestination(for: Podcasts.Show.self) { PodcastShowView(show: $0) }
        .navigationDestination(for: DownloadedShow.self) { DownloadedShowView(show: $0) }
        .navigationTitle("Podcasts")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension Podcasts.Show {
    /// The show a recorded tape came from.
    init?(_ info: PodcastInfo) {
        guard let feed = URL(string: info.feedURL) else { return nil }
        self.init(id: abs(info.feedURL.hashValue), title: info.show, author: "", feedURL: feed,
                  artworkURL: info.artworkURL.flatMap(URL.init(string:)), genre: nil, episodeCount: nil)
    }
}

private struct ShowRow: View {
    let show: Podcasts.Show

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: show.artworkURL) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                RoundedRectangle(cornerRadius: 6).fill(.quaternary)
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(show.title).font(.body.weight(.semibold)).lineLimit(2)
                if !show.author.isEmpty {
                    Text(show.author).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                if let g = show.genre {
                    Text(g).font(.caption2).foregroundStyle(.tertiary)
                }
            }
        }
    }
}

private struct DownloadedRow: View {
    let show: DownloadedShow

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let p = show.picture {
                    Image(uiImage: p).resizable().scaledToFill()
                } else {
                    RoundedRectangle(cornerRadius: 6).fill(.quaternary)
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(show.title).font(.body.weight(.semibold)).lineLimit(2)
                if !show.author.isEmpty {
                    Text(show.author).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Text(show.count == 1 ? "1 episode downloaded" : "\(show.count) episodes downloaded")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
    }
}

/// A show from Apple's Podcasts app, found in the directory by its name: straight to its
/// episodes when there's no doubt, or the likely ones to pick from.
private struct DownloadedShowView: View {
    let show: DownloadedShow
    @State private var found: Podcasts.Show?
    @State private var others: [Podcasts.Show] = []
    @State private var looking = true

    var body: some View {
        if let found {
            PodcastShowView(show: found)
        } else {
            List {
                if !others.isEmpty {
                    Section("Which one is it?") {
                        ForEach(others) { s in
                            NavigationLink(value: s) { ShowRow(show: s) }
                        }
                    }
                }
            }
            .overlay {
                if looking {
                    ProgressView("Finding the show…")
                } else if others.isEmpty {
                    EmptyStateView(symbol: "magnifyingglass", title: "Couldn't find this show",
                                   message: "It may be a private feed, or there's no connection. Go back to search for it.")
                }
            }
            .navigationTitle(show.title)
            .navigationBarTitleDisplayMode(.inline)
            .task {
                let shows = await Podcasts.search(show.title)
                guard !Task.isCancelled else { return }
                found = Podcasts.match(title: show.title, author: show.author, in: shows)
                others = shows
                looking = false
            }
        }
    }
}

/// A podcast link shared to Spindle.
struct SharedPodcastRequest: Identifiable {
    let id = UUID()
    let link: Podcasts.Link
}

/// Share › Spindle from Apple Podcasts: the show, with the episode that was shared first.
struct SharedPodcastView: View {
    let link: Podcasts.Link
    let close: () -> Void
    @State private var show: Podcasts.Show?
    @State private var episode: Podcasts.Episode?
    @State private var looking = true

    var body: some View {
        NavigationStack {
            Group {
                if let show {
                    PodcastShowView(show: show, shared: episode)
                } else if looking {
                    ProgressView("Finding the podcast…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    EmptyStateView(symbol: "magnifyingglass", title: "Couldn't find that podcast",
                                   message: "Check the connection, then share it again. Shows that aren't in Apple's directory can't be found.")
                }
            }
            .sheetBottom(close: "Done", action: close)
        }
        .task {
            if link.episode != nil, let found = await Podcasts.resolve(link) {
                episode = found.episode
                show = found.show
            } else {
                show = await Podcasts.resolveShow(link)
            }
            looking = false
        }
    }
}

/// A show's episodes, each one ready to record onto a tape.
struct PodcastShowView: View {
    let show: Podcasts.Show
    /// The episode shared to Spindle, put before the rest.
    var shared: Podcasts.Episode? = nil
    @Environment(TapeLibrary.self) private var library
    @Environment(DeckController.self) private var deck
    @State private var episodes: [Podcasts.Episode] = []
    @State private var loading = true
    @State private var art: UIImage?
    @State private var recording: [String: Double] = [:]
    @State private var failed: Set<String> = []

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Group {
                        if let art {
                            Image(uiImage: art).resizable().scaledToFill()
                        } else {
                            RoundedRectangle(cornerRadius: 8).fill(.quaternary)
                        }
                    }
                    .frame(width: 92, height: 92)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(show.title).font(.title3.weight(.semibold))
                        if !show.author.isEmpty { Text(show.author).font(.subheadline).foregroundStyle(.secondary) }
                    }
                }
                .listRowBackground(Color.clear)
            }
            if let shared {
                Section("Shared with Spindle") { row(shared) }
            }
            Section {
                if loading {
                    HStack { Spacer(); ProgressView("Reading the show…"); Spacer() }
                } else if episodes.isEmpty {
                    Label("This show's episodes couldn't be read. Check the connection, then come back to try again.",
                          systemImage: "exclamationmark.circle")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(episodes.prefix(120)) { ep in
                    row(ep)
                }
            } header: {
                Text("Episodes")
            } footer: {
                Text("Recording fetches the episode into Spindle onto a tape of its own, so it plays anywhere and keeps its place like any other tape.")
            }
        }
        .navigationTitle(show.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: show.feedURL) {
            let (eps, image) = await Podcasts.episodes(show.feedURL)
            episodes = eps
            loading = false
            art = await Podcasts.image(show.artworkURL ?? image)
        }
    }

    private func recorded(_ ep: Podcasts.Episode) -> Tape? {
        library.tapes.first { $0.podcast?.episodeID == ep.id && $0.podcast?.feedURL == show.feedURL.absoluteString }
    }

    @ViewBuilder private func row(_ ep: Podcasts.Episode) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(ep.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text(detail(ep)).font(.caption).foregroundStyle(.secondary)
                if !ep.summary.isEmpty {
                    Text(ep.summary).font(.caption).foregroundStyle(.tertiary).lineLimit(2)
                }
                if failed.contains(ep.id), recording[ep.id] == nil {
                    Label("Couldn't record it. Check the connection and try again.", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 4)
            if let tape = recorded(ep) {
                Button {
                    deck.insert(tape, autoplay: true)
                } label: {
                    Label(deck.tape?.id == tape.id ? "In the deck" : "Play", systemImage: "play.fill")
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.bordered)
                .font(.caption.weight(.semibold))
                .disabled(deck.tape?.id == tape.id && deck.isRunning)
            } else if let p = recording[ep.id] {
                HStack(spacing: 5) {
                    Image(systemName: "record.circle.fill")
                        .foregroundStyle(.red)
                        .symbolEffect(.pulse)
                    Text("REC \(Int(p * 100))%")
                        .font(.caption.monospacedDigit().weight(.semibold))
                }
                .accessibilityLabel("Recording, \(Int(p * 100)) percent")
            } else {
                Button {
                    record(ep)
                } label: {
                    Label(failed.contains(ep.id) ? "Try again" : "Record", systemImage: "record.circle")
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .font(.caption.weight(.semibold))
            }
        }
        .padding(.vertical, 2)
    }

    private func detail(_ ep: Podcasts.Episode) -> String {
        var parts: [String] = []
        if let d = ep.published { parts.append(d.formatted(date: .abbreviated, time: .omitted)) }
        if let s = ep.duration, s > 0 {
            let m = Int((s / 60).rounded())
            parts.append(m >= 60 ? "\(m / 60) hr \(m % 60) min" : "\(m) min")
        }
        return parts.joined(separator: " · ")
    }

    private func record(_ ep: Podcasts.Episode) {
        // One recording per episode: a second tap while it records, or once it's on a
        // tape, does nothing.
        guard recording[ep.id] == nil, recorded(ep) == nil else { return }
        failed.remove(ep.id)
        recording[ep.id] = 0
        deck.fx.play(.keyDown)
        let artwork = art
        Task { @MainActor in
            do {
                _ = try await Podcasts.record(ep, of: show, artwork: artwork, library: library) { p in
                    recording[ep.id] = p
                }
                deck.fx.play(.stop)
            } catch {
                failed.insert(ep.id)
            }
            recording[ep.id] = nil
        }
    }
}
