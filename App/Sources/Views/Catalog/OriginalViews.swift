import SwiftUI

/// Pick which real cassette edition a tape is (UK 1981, US 1981, a 1990 reissue…).
struct OriginalPicker: View {
    @Binding var draft: Tape
    @Environment(TapeLibrary.self) var library
    @Environment(\.dismiss) var dismiss
    @State var title = ""
    @State var artist = ""
    @State var results: [OriginalCandidate] = []
    @State var searching = false
    @State var applying: String?
    @State var error: String?
    @State var imagining = false

    var body: some View {
        List {
            Section {
                TextField("Album", text: $title)
                TextField("Artist", text: $artist)
                Button {
                    Task { await search() }
                } label: {
                    if searching { ProgressView() } else { Label("Search cassette editions", systemImage: "magnifyingglass") }
                }
                .disabled(searching || title.isEmpty)
            }
            if let error {
                Section { Text(error).foregroundStyle(.secondary) }
            }
            Section {
                Button { imagining = true } label: {
                    Label(draft.original?.imagined == true ? "Imagine it again" : "Imagine the original with ChatGPT", systemImage: "wand.and.stars")
                }
            } footer: {
                Text("No edition here, or none you like? Your ChatGPT can design the original cassette this album would have come out as: J-card, inside spread, label and notes.")
            }
            if !results.isEmpty {
                Section("Cassette editions") {
                    ForEach(results) { c in
                        Button {
                            Task { await choose(c) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(c.artist) — \(c.title)").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                    Text(c.summary).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if applying == c.id { ProgressView() }
                                else if draft.original?.mbid == c.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                        .disabled(applying != nil)
                    }
                }
            }
        }
        .sheet(isPresented: $imagining) {
            ImagineView(tape: draft) { draft = $0 }
        }
        .navigationTitle("Original cassette")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if title.isEmpty { title = Originals.cleanTitle(draft.title); artist = draft.artist }
            if results.isEmpty { Task { await search() } }
        }
    }

    private func search() async {
        searching = true
        error = nil
        defer { searching = false }
        do {
            results = try await Originals.search(title: title, artist: artist)
            if results.isEmpty { error = "No cassette edition of this album on MusicBrainz yet. Try a shorter title, or the artist's name as it was printed." }
        } catch {
            self.error = "Couldn't reach MusicBrainz. Check your connection and try again."
        }
    }

    private func choose(_ c: OriginalCandidate) async {
        applying = c.id
        defer { applying = nil }
        do {
            draft = try await Originals.apply(c, to: draft, library: library)
            dismiss()
        } catch {
            self.error = "Couldn't download that edition. Try again in a moment."
        }
    }
}

/// The J-card and inserts of a tape: scans of the original when there are some,
/// otherwise the printed card unfolded.
struct LinerNotesView: View {
    let tape: Tape
    @Environment(TapeLibrary.self) var library
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            TabView {
                ForEach(tape.original?.images ?? [], id: \.file) { img in
                    if let ui = library.image(named: img.file) {
                        VStack(spacing: 10) {
                            Image(uiImage: ui).resizable().scaledToFit()
                                .shadow(color: .black.opacity(0.6), radius: 12, y: 8)
                            Text(([img.types.joined(separator: " · ")] + [img.comment ?? ""]).filter { !$0.isEmpty }.joined(separator: " — "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(20)
                    }
                }
                ForEach(tape.original?.cards ?? [], id: \.title) { card in
                    ReleaseCardView(card: card, imagined: tape.original?.imagined == true)
                        .padding(24)
                }
                JCardUnfolded(tape: tape)
                    .padding(20)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .background(CatalogBackground())
            .navigationTitle(tape.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                if let url = tape.original?.pageURL {
                    ToolbarItem(placement: .topBarLeading) {
                        Link(destination: url) { Image(systemName: "info.circle") }
                            .accessibilityLabel("Release details on MusicBrainz")
                    }
                }
            }
        }
    }
}

/// A J-card laid flat: back flap, spine, front panel — and the inside with both sides.
struct JCardUnfolded: View {
    let tape: Tape
    @Environment(TapeLibrary.self) var library

    var body: some View {
        let pal = library.palette(for: tape)
        GeometryReader { geo in
            // Real proportions: flap 15 mm, spine 12.5 mm, front 63.5 mm; height 101.6 mm.
            let total: CGFloat = 15 + 12.5 + 63.5
            let k = min(geo.size.width / total, geo.size.height / 101.6)
            VStack(spacing: 18) {
                HStack(spacing: 0) {
                    flap(pal).frame(width: 15 * k)
                    spine(pal, k: k).frame(width: 12.5 * k)
                    front(pal).frame(width: 63.5 * k)
                }
                .frame(height: 101.6 * k)
                .overlay(HStack(spacing: 0) {
                    Color.clear.frame(width: 15 * k)
                    Rectangle().fill(.black.opacity(0.12)).frame(width: 0.6)
                    Color.clear.frame(width: 12.5 * k - 1.2)
                    Rectangle().fill(.black.opacity(0.12)).frame(width: 0.6)
                    Color.clear
                })
                .shadow(color: .black.opacity(0.55), radius: 12, y: 8)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func front(_ pal: TapePalette) -> some View {
        ZStack(alignment: .bottom) {
            pal.background
            VStack(spacing: 0) {
                if let scan = library.originalImage(for: tape, "Front") {
                    Color.clear.overlay(Image(uiImage: scan).resizable().scaledToFill()).clipped()
                } else if let art = library.artwork(for: tape) {
                    Image(uiImage: art).resizable().scaledToFill()
                        .frame(maxHeight: .infinity)
                        .clipped()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tape.artist.uppercased()).font(.system(size: 13, weight: .black))
                        Text(tape.title).font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(pal.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(pal.background)
                } else {
                    Lettering(text: tape.title, style: tape.ink, size: 20)
                        .multilineTextAlignment(.center)
                        .padding(12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(BlankCardStock())
                }
            }
        }
        .clipped()
    }

    private func spine(_ pal: TapePalette, k: CGFloat) -> some View {
        ZStack {
            pal.background
            Text("\(tape.artist.uppercased())  ·  \(tape.title)")
                .font(.system(size: max(7, 4.2 * k), weight: .heavy))
                .foregroundStyle(pal.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .fixedSize()
                .rotationEffect(.degrees(-90))
        }
        .clipped()
    }

    private func flap(_ pal: TapePalette) -> some View {
        ZStack {
            pal.background.mix(.black, 0.12)
            VStack(spacing: 6) {
                Text(tape.original?.label?.uppercased() ?? "SPINDLE")
                Text(tape.original?.catalog ?? tape.lengthName)
                Text("TYPE IV")
            }
            .font(.system(size: 7, weight: .heavy))
            .foregroundStyle(pal.ink.opacity(0.7))
            .rotationEffect(.degrees(-90))
            .fixedSize()
        }
        .clipped()
    }
}


/// One of an imagined release's notes, typed on an index card.
struct ReleaseCardView: View {
    let card: ReleaseCard
    var imagined = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(card.title.uppercased())
                    .font(.system(size: 13, weight: .black))
                    .tracking(2)
                    .foregroundStyle(Color(red: 0.7, green: 0.12, blue: 0.1))
                Rectangle().fill(Color(red: 0.75, green: 0.2, blue: 0.2).opacity(0.5)).frame(height: 1)
                Text(card.body)
                    .font(.system(size: 16, weight: .regular, design: .serif))
                    .foregroundStyle(Color(white: 0.12))
                    .lineSpacing(5)
                if imagined {
                    Text("Imagined")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color(white: 0.4))
                        .padding(.top, 6)
                }
            }
            .padding(22)
            .frame(maxWidth: 520, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(red: 0.98, green: 0.96, blue: 0.9))
                    .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
            )
            .frame(maxWidth: .infinity)
            .padding(.vertical, 30)
        }
    }
}
