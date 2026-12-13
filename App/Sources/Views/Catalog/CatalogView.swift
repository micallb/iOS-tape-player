import SwiftUI

/// Your tapes as cases in a carousel, with search and a tracklist view.
/// Tap a case (or drag it onto the player) to load it.
struct CatalogView: View {
    var onPicked: () -> Void = {}
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @State var query = ""
    @State var mode = 0
    @State var focused: UUID?
    @State var showNew = false
    @State var editing: Tape?
    @State var confirmDelete: Tape?

    private var filtered: [Tape] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return library.tapes }
        return library.tapes.filter { t in
            t.title.lowercased().contains(q) || t.artist.lowercased().contains(q)
                || t.allTracks.contains { $0.title.lowercased().contains(q) || $0.artist.lowercased().contains(q) }
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            toolbar
            if mode == 0 {
                GeometryReader { geo in
                    let cardH = min(geo.size.height * 0.68, 420)
                    let cardW = cardH * 0.64
                    VStack(spacing: 14) {
                        carousel(cardW: cardW, cardH: cardH, width: geo.size.width)
                            .frame(height: cardH + 24)
                        details
                        Spacer(minLength: 0)
                    }
                }
            } else {
                JCardTracklist()
                    .padding(.horizontal, 4)
            }
        }
        .padding(.vertical, 14)
        .background(CatalogBackground())
        .sheet(isPresented: $showNew) { NewTapeFlow() }
        .sheet(item: $editing) { tape in NavigationStack { TapeEditor(draft: tape, isNew: false) } }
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
        .onAppear { if focused == nil { focused = deck.tape?.id ?? library.tapes.first?.id } }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.5))
                TextField("Search tapes and songs", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(.white)
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5)) }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.35)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.1)))
            Picker("View", selection: $mode) {
                Image(systemName: "square.stack").tag(0)
                Image(systemName: "list.bullet").tag(1)
            }
            .pickerStyle(.segmented)
            .frame(width: 96)
            Button { showNew = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.35)))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .accessibilityLabel("Record a new tape")
        }
        .padding(.horizontal, 16)
    }

    private func carousel(cardW: CGFloat, cardH: CGFloat, width: CGFloat) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 18) {
                ForEach(filtered) { tape in
                    TapeCaseView(tape: tape, loaded: deck.tape?.id == tape.id)
                        .frame(width: cardW, height: cardH)
                        .scrollTransition(axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.84)
                                .opacity(phase.isIdentity ? 1 : 0.7)
                                .rotation3DEffect(.degrees(phase.value * -28), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                        }
                        .onTapGesture {
                            if focused == tape.id {
                                deck.insert(tape)
                                onPicked()
                            } else {
                                withAnimation(.snappy) { focused = tape.id }
                            }
                        }
                        .draggable(tape.id.uuidString) {
                            TapeCaseView(tape: tape, loaded: false).frame(width: cardW * 0.6, height: cardH * 0.6)
                        }
                        .contextMenu { menu(tape) }
                        .id(tape.id)
                }
                NewTapeCard { showNew = true }
                    .frame(width: cardW, height: cardH)
                    .scrollTransition(axis: .horizontal) { content, phase in
                        content.scaleEffect(phase.isIdentity ? 1 : 0.84).opacity(phase.isIdentity ? 1 : 0.7)
                    }
            }
            .scrollTargetLayout()
            .padding(.vertical, 12)
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $focused, anchor: .center)
        .contentMargins(.horizontal, max(16, (width - cardW) / 2), for: .scrollContent)
    }

    @ViewBuilder private var details: some View {
        if let id = focused, let tape = library.tape(id) {
            VStack(spacing: 4) {
                Text(tape.title)
                    .font(tape.ink.font(26))
                    .foregroundStyle(Color(red: 0.98, green: 0.95, blue: 0.88))
                    .lineLimit(1)
                Text("\(tape.artist.isEmpty ? "" : tape.artist + " · ")\(tape.allTracks.count) songs · \(tape.lengthName)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                HStack(spacing: 12) {
                    let loaded = deck.tape?.id == tape.id
                    Button {
                        if loaded { deck.pressPlay() } else { deck.insert(tape, autoplay: true) }
                        onPicked()
                    } label: {
                        Label(loaded ? "Play" : "Load & play", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.91, green: 0.42, blue: 0.18))
                    Button {
                        deck.insert(tape)
                        onPicked()
                    } label: {
                        Label(loaded ? "In the deck" : "Load", systemImage: "arrow.down.to.line")
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)
                    .disabled(loaded)
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder private func menu(_ tape: Tape) -> some View {
        Button { deck.insert(tape, autoplay: true); onPicked() } label: { Label("Load & play", systemImage: "play.fill") }
        Button { editing = tape } label: { Label("Edit label & sides", systemImage: "pencil") }
        Button {
            var t = tape
            t.wound = 0; t.faceUp = .a; t.reversed = false
            if deck.tape?.id == tape.id { deck.removeTape() }
            library.update(t)
        } label: { Label("Rewind to start of side A", systemImage: "backward.end.alt") }
        Button(role: .destructive) { confirmDelete = tape } label: { Label("Delete tape", systemImage: "trash") }
    }
}

/// A Norelco case standing up: J-card art behind clear plastic, hinge ridges on the left.
struct TapeCaseView: View {
    let tape: Tape
    let loaded: Bool
    @Environment(TapeLibrary.self) var library
    @Environment(MotionLight.self) var light

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .top) {
                // J-card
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
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tape.title)
                            .font(tape.ink.font(w * 0.085))
                            .foregroundStyle(tape.ink.color)
                            .lineLimit(2)
                        Text(tape.artist)
                            .font(tape.ink.font(w * 0.06))
                            .foregroundStyle(tape.ink.color.opacity(0.7))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        HStack {
                            Text("\(tape.lengthName) · TYPE \(tape.tapeType.roman)")
                            Spacer()
                            Text(tape.source == .musicLibrary ? "LIBRARY" : "FILES")
                        }
                        .font(.system(size: max(7, w * 0.035), weight: .heavy))
                        .foregroundStyle(.black.opacity(0.45))
                    }
                    .padding(w * 0.055)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(paper)
                }
                .clipShape(shape)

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
                .clipShape(shape)
                LinearGradient(stops: [
                    .init(color: .white.opacity(0), location: 0.2 + 0.15 * light.tilt.x),
                    .init(color: .white.opacity(0.3), location: 0.32 + 0.15 * light.tilt.x),
                    .init(color: .white.opacity(0.06), location: 0.4 + 0.15 * light.tilt.x),
                    .init(color: .white.opacity(0), location: 0.55 + 0.15 * light.tilt.x),
                ], startPoint: .topLeading, endPoint: .bottomTrailing)
                .clipShape(shape)
                .blendMode(.screen)
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.15), .black.opacity(0.4)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
            }
            .overlay(alignment: .topTrailing) {
                if loaded {
                    Text("IN DECK")
                        .font(.system(size: 9, weight: .heavy))
                        .tracking(1.2)
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(Capsule().fill(Color(red: 0.91, green: 0.42, blue: 0.18)))
                        .foregroundStyle(.white)
                        .padding(8)
                }
            }
        }
        .shadow(color: .black.opacity(0.6), radius: 12, y: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tape.title) by \(tape.artist)\(loaded ? ", in the deck" : "")")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private var paper: some View {
        if let skin = Skin.image("jcard_paper") {
            Color.clear.overlay(Image(uiImage: skin).resizable().scaledToFill())
        } else {
            Color(red: 0.96, green: 0.93, blue: 0.86).grain(0.12, blend: .multiply)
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
            case .artwork, .minimal:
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
                Text("Record a tape").font(InkStyle.marker.font(18))
            }
            .foregroundStyle(.white.opacity(0.75))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [7, 6])))
        }
        .buttonStyle(.plain)
    }
}

struct CatalogBackground: View {
    var body: some View {
        if let skin = Skin.image("shelf_wood") {
            Color.clear
                .overlay(Image(uiImage: skin).resizable().scaledToFill())
                .overlay(LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                .clipped()
        } else {
            LinearGradient(colors: [Color(red: 0.36, green: 0.22, blue: 0.13), Color(red: 0.2, green: 0.12, blue: 0.07)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .grain(0.15)
        }
    }
}
