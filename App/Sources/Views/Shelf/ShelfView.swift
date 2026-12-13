import SwiftUI

/// Tapes stacked on a wooden shelf, spines out. Tap one to load it into the deck.
struct ShelfView: View {
    var compact = false
    var onPicked: () -> Void = {}
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @State var showNew = false
    @State var editing: Tape?
    @State var confirmDelete: Tape?

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(library.tapes) { tape in
                        let loaded = deck.tape?.id == tape.id
                        TapeSpine(tape: tape, loaded: loaded)
                            .onTapGesture {
                                deck.insert(tape, autoplay: false)
                                onPicked()
                            }
                            .contextMenu {
                                Button { deck.insert(tape, autoplay: true); onPicked() } label: { Label("Load & play", systemImage: "play.fill") }
                                Button { editing = tape } label: { Label("Edit label & sides", systemImage: "pencil") }
                                Button {
                                    var t = tape; t.wound = 0; t.faceUp = .a; t.reversed = false
                                    if loaded { deck.removeTape() }
                                    library.update(t)
                                } label: { Label("Rewind to start of side A", systemImage: "backward.end.alt") }
                                Button(role: .destructive) { confirmDelete = tape } label: { Label("Delete tape", systemImage: "trash") }
                            }
                            .draggable(tape.id.uuidString)
                    }
                    if library.tapes.isEmpty {
                        Text("No tapes yet.\nTap + to record your first one.")
                            .font(InkStyle.ballpoint.font(18))
                            .foregroundStyle(.white.opacity(0.7))
                            .multilineTextAlignment(.center)
                            .padding(.top, 40)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
        .background(ShelfBackground())
        .sheet(isPresented: $showNew) { NewTapeFlow() }
        .sheet(item: $editing) { tape in
            NavigationStack { TapeEditor(draft: tape, isNew: false) }
        }
        .confirmationDialog("Delete \"\(confirmDelete?.title ?? "")\"?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }), titleVisibility: .visible) {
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
    }

    private var header: some View {
        HStack {
            Text("Tapes")
                .font(.system(size: 22, weight: .heavy, design: .serif))
                .foregroundStyle(Color(red: 0.98, green: 0.93, blue: 0.82))
                .shadow(color: .black.opacity(0.6), radius: 0, y: 1)
            Text("\(library.tapes.count)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
            Spacer()
            Button { showNew = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 38, height: 34)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.black.opacity(0.3)))
                    .foregroundStyle(Color(red: 0.98, green: 0.93, blue: 0.82))
            }
            .accessibilityLabel("New tape")
        }
        .padding(.horizontal, 18)
        .padding(.top, compact ? 18 : 14)
        .padding(.bottom, 6)
    }
}

private struct ShelfBackground: View {
    var body: some View {
        if let skin = Skin.image("shelf_wood") {
            Image(uiImage: skin).resizable().scaledToFill().ignoresSafeArea()
        } else {
            LinearGradient(colors: [Color(red: 0.36, green: 0.22, blue: 0.13), Color(red: 0.22, green: 0.13, blue: 0.08)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(WoodGrain().opacity(0.5).blendMode(.multiply))
                .grain(0.15)
                .ignoresSafeArea()
        }
    }
}

private struct WoodGrain: View {
    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 7
            func rnd() -> CGFloat {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1
                return CGFloat(seed >> 40) / CGFloat(1 << 24)
            }
            var y: CGFloat = 0
            while y < size.height {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: y))
                let amp = 2 + rnd() * 6
                var x: CGFloat = 0
                while x < size.width {
                    x += 20
                    p.addLine(to: CGPoint(x: x, y: y + sin(x / (60 + rnd() * 40)) * amp))
                }
                ctx.stroke(p, with: .color(Color(red: 0.2, green: 0.1, blue: 0.05).opacity(0.25 + rnd() * 0.35)), lineWidth: 0.6 + rnd() * 1.6)
                y += 3 + rnd() * 7
            }
        }
    }
}

/// The spine of a tape in its clear case: J-card colours, handwriting, length.
struct TapeSpine: View {
    let tape: Tape
    let loaded: Bool
    @Environment(TapeLibrary.self) var library

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        HStack(spacing: 10) {
            ZStack {
                if let art = library.artwork(for: tape) {
                    Image(uiImage: art).resizable().scaledToFill()
                } else {
                    tape.shell.color
                    Text(tape.lengthName)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(tape.shell.isLight ? Color.black.opacity(0.6) : Color.white.opacity(0.75))
                }
            }
            .frame(width: 44, height: 40)
            .clipped()
            VStack(alignment: .leading, spacing: 0) {
                Text(tape.title)
                    .font(tape.ink.font(19))
                    .foregroundStyle(tape.ink.color)
                    .lineLimit(1)
                Text(tape.artist)
                    .font(tape.ink.font(12))
                    .foregroundStyle(tape.ink.color.opacity(0.7))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(tape.sideA.count + tape.sideB.count) songs")
                Text(tape.source == .musicLibrary ? "LIBRARY" : tape.tapeType.name.uppercased())
            }
            .font(.system(size: 8.5, weight: .bold))
            .foregroundStyle(.black.opacity(0.45))
            .padding(.trailing, 10)
        }
        .frame(height: 46)
        .background(
            ZStack {
                Color(red: 0.95, green: 0.92, blue: 0.85)
                spineBand
            }
            .grain(0.12, blend: .multiply)
        )
        .clipShape(shape)
        // Clear case: edge highlight + hinge ridge.
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.15), .black.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
        .overlay(
            LinearGradient(stops: [.init(color: .white.opacity(0.35), location: 0), .init(color: .white.opacity(0), location: 0.35)],
                           startPoint: .top, endPoint: .bottom)
                .clipShape(shape)
                .allowsHitTesting(false)
        )
        .shadow(color: .black.opacity(0.5), radius: 2, y: 2)
        .offset(x: loaded ? 26 : 0)
        .opacity(loaded ? 0.45 : 1)
        .overlay(alignment: .leading) {
            if loaded {
                Text("IN DECK")
                    .font(.system(size: 9, weight: .heavy))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.8))
                    .rotationEffect(.degrees(-90))
                    .fixedSize()
                    .frame(width: 20)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: loaded)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tape.title) by \(tape.artist)\(loaded ? ", in the deck" : "")")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private var spineBand: some View {
        HStack(spacing: 0) {
            Spacer()
            switch tape.label {
            case .stripes:
                HStack(spacing: 0) {
                    Color(red: 0.93, green: 0.42, blue: 0.18).frame(width: 5)
                    Color(red: 0.97, green: 0.66, blue: 0.22).frame(width: 5)
                    Color(red: 0.98, green: 0.84, blue: 0.4).frame(width: 5)
                }
            case .classic:
                HStack(spacing: 0) {
                    Color(red: 0.78, green: 0.16, blue: 0.12).frame(width: 7)
                    Color(red: 0.12, green: 0.2, blue: 0.45).frame(width: 3)
                }
            case .kraft:
                Color(red: 0.74, green: 0.6, blue: 0.43).frame(width: 12)
            case .artwork, .minimal:
                tape.shell.color.frame(width: 8)
            }
        }
    }
}
