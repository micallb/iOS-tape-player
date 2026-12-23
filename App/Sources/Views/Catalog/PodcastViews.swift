import SwiftUI

/// Find a podcast in the Apple Podcasts directory and record its episodes onto tapes.
struct PodcastSearchView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PodcastBrowser()
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// The shows you've recorded from, and a search of the whole directory.
struct PodcastBrowser: View {
    @Environment(TapeLibrary.self) private var library
    @State private var query = ""
    @State private var results: [Podcasts.Show] = []
    @State private var searching = false
    /// The words the results are for, so "nothing found" is only said once a search is done.
    @State private var searched = ""

    /// Shows already on tapes, newest first.
    private var yourShows: [Podcasts.Show] {
        var seen = Set<String>()
        var out: [Podcasts.Show] = []
        for t in library.tapes.sorted(by: { $0.created > $1.created }) {
            guard let p = t.podcast, !seen.contains(p.feedURL), let show = Podcasts.Show(p) else { continue }
            seen.insert(p.feedURL)
            out.append(show)
        }
        return out
    }

    var body: some View {
        List {
            if query.isEmpty && !yourShows.isEmpty {
                Section("Your shows") {
                    ForEach(yourShows) { show in
                        NavigationLink(value: show) { ShowRow(show: show) }
                    }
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
                if query.isEmpty && yourShows.isEmpty {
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
        .navigationDestination(for: Podcasts.Show.self) { PodcastShowView(show: $0) }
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

/// A show's episodes, each one ready to record onto a tape.
struct PodcastShowView: View {
    let show: Podcasts.Show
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
