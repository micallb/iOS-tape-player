import SwiftUI

/// A tape as things to hold. It starts as the closed case standing on the table: turn
/// it round with a drag; tap the cassette and the lid swings open and the tape comes
/// out for you to turn over in your fingers (tap it to flip it); tap the J-card to take
/// it out and read it, and open its booklet from there.
struct TapeObjectViewer: View {
    let tape: Tape
    /// Just the case to look at and turn, with no hint or buttons (the tape editor's preview).
    var bare = false
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @State private var stage: ObjectStage.Model?
    @State private var mode: ExploreMode = .packed
    @State private var reading: Reading?
    /// The tape the stage was built for: a new tape starts packed; a new look of the same
    /// tape (an edit in the designer) keeps the case as it was being looked at.
    @State private var builtFor: UUID?
    @Environment(\.tableSurface) private var surface
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Words and buttons on the table round the case.
    private var ink: Color { surface.isLight ? surface.ink : .white }

    enum Reading: Hashable {
        case jcard, booklet
    }

    var body: some View {
        ZStack {
            Group {
                if let stage {
                    ObjectStage(model: stage, deck: deck, mode: mode) { thing in touched(thing) }
                        .grain(0.05)
                } else {
                    ProgressView().tint(ink)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if !bare {
                VStack(spacing: 8) {
                    Spacer()
                    Text(hint)
                        .font(.caption)
                        .foregroundStyle(.tableInk(0.55))
                        .multilineTextAlignment(.center)
                        .allowsHitTesting(false)
                        .onceHint(.caseObjects)
                    controls
                }
                .padding(.bottom, 6)
            }
            if let reading {
                inspector(reading)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: reading)
        // Rebuilt when the tape is relabelled too, so the case shows its new look.
        .task(id: "\(tape.id)|\(tape.lookKey)") {
            // In the editor the look changes at every step of a colour drag: build the
            // scene once it settles, not for every step (each is a new set of prints).
            if bare, stage != nil {
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
            }
            if builtFor != tape.id {
                reading = nil
                mode = .packed
                builtFor = tape.id
            }
            stage = await Objects3D.caseStage(tape, library: library)
        }
    }

    private var hint: String {
        switch mode {
        case .packed: "Tap the cassette to take it out · tap the J-card to read it"
        case .out: deck.tape?.id == tape.id
            ? "This one's in the deck · drag to turn it round"
            : "Drag to turn it round · tap it to flip it over"
        }
    }

    private func touched(_ thing: String) {
        switch thing {
        // In the editor's preview the J-card stays in its case: no reader over the preview.
        case "jcard": if !bare { reading = .jcard }
        case "cassette", "case": if mode == .packed { mode = .out }
        default: break
        }
    }

    private var controls: some View {
        HStack(spacing: 6) {
            Button {
                mode = mode == .packed ? .out : .packed
            } label: {
                Label(mode == .packed ? "Take it out" : "Put it back",
                      systemImage: mode == .packed ? "arrow.up.forward.square" : "arrow.uturn.backward.square")
            }
            if mode == .out {
                if deck.tape?.id == tape.id {
                    Button { deck.unload() } label: { Label("Out of the deck", systemImage: "eject") }
                } else {
                    Button {
                        deck.insert(tape, autoplay: false)
                    } label: { Label("Into the deck", systemImage: "square.and.arrow.down") }
                }
            } else {
                Button { reading = .jcard } label: { Label("J-card", systemImage: "menucard") }
            }
            Button { reading = .booklet } label: { Label("Booklet", systemImage: "book.pages") }
        }
        .font(.footnote.weight(.semibold))
        .buttonStyle(.bordered)
        // Large controls: each key a 44-point target, the same in every viewer.
        .controlSize(.large)
        .tint(ink)
        .disabled(stage == nil)
    }

    /// The J-card or the booklet, held up in front of everything else.
    private func inspector(_ what: Reading) -> some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { reading = nil }
            VStack(spacing: 10) {
                HStack {
                    Text(what == .jcard ? "J-card · drag or tap to turn it over" : "Booklet")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Button { reading = nil } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.white)
                            .frame(minWidth: ChromeMetrics.hit, minHeight: ChromeMetrics.hit)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Close")
                }
                Group {
                    switch what {
                    case .jcard: JCardInHand(tape: tape)
                    case .booklet: Booklet(tape: tape)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Button {
                    reading = what == .jcard ? .booklet : .jcard
                } label: {
                    Label(what == .jcard ? "Read the booklet" : "Back to the J-card",
                          systemImage: what == .jcard ? "book.pages" : "menucard")
                }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(.white)
            }
            .padding(12)
        }
    }
}

// MARK: - The J-card

private struct JCardInHand: View {
    let tape: Tape
    @Environment(TapeLibrary.self) var library

    var body: some View {
        GeometryReader { geo in
            let room = CGSize(width: geo.size.width - 40, height: geo.size.height - 40)
            let frontImg = library.originalImage(for: tape, "Front")
            let insideImg = library.originalImage(for: tape, "Liner", "Back")
            let fs = fit(frontImg.map(aspect) ?? 0.64, room)
            let bs = fit(insideImg.map(aspect) ?? 0.9, room)
            Turnable(front: front(frontImg, fs), back: back(insideImg, bs))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func aspect(_ img: UIImage) -> CGFloat { img.size.width / max(1, img.size.height) }

    private func fit(_ raw: CGFloat, _ room: CGSize) -> CGSize {
        let aspect = raw.isFinite ? min(4, max(0.25, raw)) : 0.64
        let w = max(100, min(room.width, room.height * aspect))
        return CGSize(width: w, height: w / aspect)
    }

    @ViewBuilder private func front(_ img: UIImage?, _ size: CGSize) -> some View {
        if let img {
            card(Image(uiImage: img).resizable().scaledToFill(), size)
        } else {
            TapeCaseView(tape: tape, loaded: false).frame(width: size.width, height: size.height)
        }
    }

    @ViewBuilder private func back(_ img: UIImage?, _ size: CGSize) -> some View {
        if let img {
            card(Image(uiImage: img).resizable().scaledToFill(), size)
        } else {
            JCardUnfolded(tape: tape).frame(width: size.width, height: size.height)
        }
    }

    /// Printed card stock: a faint sheen across the coating and a crisp trimmed edge.
    private func card<V: View>(_ v: V, _ size: CGSize) -> some View {
        v.frame(width: size.width, height: size.height)
            .clipped()
            .overlay(
                Rectangle()
                    .fill(LinearGradient(colors: [Color.white.opacity(0.12), Color.clear, Color.black.opacity(0.06)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .blendMode(.screen)
            )
            .overlay(Rectangle().strokeBorder(.black.opacity(0.2), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.55), radius: 14, y: 10)
    }
}

// MARK: - Turning things over

/// Drag to turn it over (it tilts a little with you and settles face up or face down);
/// tap to flip it.
private struct Turnable<Front: View, Back: View>: View {
    let front: Front
    let back: Back
    @State private var angle: Double = 0
    @State private var drag: Double = 0
    @State private var tilt: Double = 0
    /// Reduce Motion: the card turns over at once rather than spinning.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FlipCard(angle: angle + drag, front: front, back: back)
            .rotation3DEffect(.degrees(tilt), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { v in
                        drag = Double(v.translation.width) * 0.55
                        tilt = max(-20, min(20, -Double(v.translation.height) * 0.12))
                    }
                    .onEnded { v in
                        let fling = Double(v.predictedEndTranslation.width - v.translation.width) * 0.2
                        let target = ((angle + drag + fling) / 180).rounded() * 180
                        var still = Transaction()
                        still.disablesAnimations = true
                        withTransaction(still) {
                            angle += drag
                            drag = 0
                        }
                        withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.78)) {
                            angle = target
                            tilt = 0
                        }
                    }
            )
            .onTapGesture {
                withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.8)) {
                    angle = (angle / 180).rounded() * 180 + 180
                }
            }
    }
}

/// Shows the front or the back depending on how far it has turned, so the swap
/// happens edge-on, mid-turn.
private struct FlipCard<Front: View, Back: View>: View, Animatable {
    var angle: Double
    let front: Front
    let back: Back

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        let a = (angle.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        ZStack {
            if a > 90 && a < 270 {
                back.scaleEffect(x: -1, y: 1)
            } else {
                front
            }
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
    }
}
