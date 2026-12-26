import SwiftUI

/// A tape as things to hold. It starts as the closed case standing on the table: turn
/// it round with a drag; tap the cassette and the lid swings open and the tape comes
/// out for you to turn over in your fingers (tap it to flip it); tap the J-card to take
/// it out and read it, and open its booklet from there.
struct TapeObjectViewer: View {
    let tape: Tape
    /// Just the case to look at and turn, with no hint or buttons (the tape editor's preview).
    var bare = false
    /// Beside the player: the way back to the crate, at the end of the one row of keys.
    var onBack: (() -> Void)? = nil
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

    enum Reading: Hashable {
        case jcard, booklet
    }

    var body: some View {
        ZStack {
            // The words and buttons sit under the case, in their own room, never over it
            // (MB: the hint lay across the foot of the case).
            VStack(spacing: 0) {
                Group {
                    if let stage {
                        ObjectStage(model: stage, deck: deck, mode: mode) { thing in touched(thing) }
                            .grain(0.05)
                    } else {
                        ProgressView().tint(surface.isLight ? surface.ink : .white)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Put aside while the J-card or booklet is held up, so none of it shows
                // round the mat.
                .opacity(reading == nil ? 1 : 0)
                // While the J-card or booklet is held up, its own row is the only one: the
                // case's buttons are not left showing faintly under it (MB).
                if !bare, reading == nil {
                    controls
                        .overlay(alignment: .top) {
                            // Over the row, once, taking no room of its own from the case.
                            Text(hint)
                                .font(.caption)
                                .foregroundStyle(.tableInk(0.55))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .allowsHitTesting(false)
                                .onceHint(.caseObjects)
                                .offset(y: -16)
                        }
                }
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

    /// One small row (MB: the case is what you came to look at, not two rows of big buttons).
    private var controls: some View {
        HStack(spacing: ChromeSpace.s) {
            ObjectKey(mode == .packed ? "Take out" : "Put back",
                      mode == .packed ? "arrow.up.forward.square" : "arrow.uturn.backward.square") {
                mode = mode == .packed ? .out : .packed
            }
            if mode == .out {
                if deck.tape?.id == tape.id {
                    ObjectKey("Out of deck", "eject") { deck.unload() }
                } else {
                    ObjectKey("Into deck", "square.and.arrow.down") { deck.insert(tape, autoplay: false) }
                }
            } else {
                ObjectKey("J-card", "menucard") { reading = .jcard }
            }
            ObjectKey("Booklet", "book.pages") { reading = .booklet }
            backKey
        }
        .disabled(stage == nil)
    }

    @ViewBuilder private var backKey: some View {
        if let onBack { ObjectKey("Tapes", "square.stack.3d.down.right", action: onBack) }
    }

    /// The J-card or the booklet, laid on a felt reading mat over the table: the case behind
    /// softened, one row of actions under the mat, and a tap on the table to put it away.
    /// No see-through black box, no floating close key, nothing drawn over another control
    /// (MB, after 1.29.96).
    private func inspector(_ what: Reading) -> some View {
        ZStack {
            // The table, not a box: tapping anywhere off the mat puts it away.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { reading = nil }
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                ReadingMat {
                    Group {
                        switch what {
                        case .jcard: JCardInHand(tape: tape)
                        case .booklet: Booklet(tape: tape)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                HStack(spacing: ChromeSpace.s) {
                    ObjectKey(what == .jcard ? "Booklet" : "J-card", what == .jcard ? "book.pages" : "menucard") {
                        reading = what == .jcard ? .booklet : .jcard
                    }
                    ObjectKey("Put away", "tray.and.arrow.down") { reading = nil }
                    backKey
                }
            }
            .padding(.horizontal, ChromeSpace.m)
            .padding(.top, ChromeSpace.xs)
        }
    }
}

/// A small key under a tape being looked at: its mark and a word in a low capsule, the
/// place to tap still 44 points high.
private struct ObjectKey: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @Environment(\.tableSurface) private var surface
    @Environment(\.isEnabled) private var enabled

    init(_ title: String, _ symbol: String, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.titleAndIcon)
                .font(.caption.weight(.semibold))
                .imageScale(.small)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(.tableInk(enabled ? 0.85 : 0.35))
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Capsule().fill(surface.chip))
                .overlay(Capsule().strokeBorder(surface.chipEdge))
                .frame(minHeight: ChromeMetrics.hit)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressDim())
    }
}

/// A dark felt mat, stitched round its edge, set down on the table to read a J-card or
/// a booklet on: the room's own material rather than a see-through panel.
struct ReadingMat<Content: View>: View {
    @ViewBuilder let content: Content
    private let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

    var body: some View {
        content
            .padding(ChromeSpace.m)
            .background {
                shape
                    .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.18, blue: 0.17),
                                                  Color(red: 0.10, green: 0.11, blue: 0.105)],
                                         startPoint: .top, endPoint: .bottom))
                    .grain(0.22)
                    .clipShape(shape)
                    // The felt's thickness: a lit top edge and a darker foot.
                    .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.14), .black.opacity(0.35)],
                                                               startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
                    // Its stitching, just inside the edge.
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .padding(7)
                    )
                    // Lying on the table: a close, firm shadow, not a glow.
                    .shadow(color: .black.opacity(0.45), radius: 3, y: 2)
            }
            .onFelt()
    }
}

// MARK: - The J-card

private struct JCardInHand: View {
    let tape: Tape
    @Environment(TapeLibrary.self) var library

    var body: some View {
        GeometryReader { geo in
            // As big as the mat allows, with only the room its shadow needs.
            let room = CGSize(width: geo.size.width - 16, height: geo.size.height - 20)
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
