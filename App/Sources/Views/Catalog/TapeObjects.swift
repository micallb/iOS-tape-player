import SwiftUI

/// A tape as things to hold: the cassette to turn over in your fingers, the J-card to
/// flip from its front to the inside, and the booklet to read.
struct TapeObjectViewer: View {
    let tape: Tape
    @AppStorage("objectStation") private var station: Station = .jcard

    enum Station: String, CaseIterable, Identifiable {
        case cassette, jcard, booklet
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .cassette: "recordingtape"
            case .jcard: "menucard"
            case .booklet: "book.pages"
            }
        }
        var name: String {
            switch self {
            case .cassette: "Cassette"
            case .jcard: "J-card"
            case .booklet: "Booklet"
            }
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            Picker("Show", selection: $station) {
                ForEach(Station.allCases) { s in
                    Image(systemName: s.symbol).tag(s).accessibilityLabel(s.name)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 180)
            Group {
                switch station {
                case .cassette: CassetteInHand(tape: tape)
                case .jcard: JCardInHand(tape: tape)
                case .booklet: Booklet(tape: tape)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.2), value: station)
    }
}

// MARK: - The cassette

private struct CassetteInHand: View {
    let tape: Tape

    var body: some View {
        GeometryReader { geo in
            let w = max(160, min(geo.size.width - 56, (geo.size.height - 56) * 1.574, 640))
            Turnable(front: face(.a, w), back: face(.b, w))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func face(_ side: Side, _ w: CGFloat) -> some View {
        CassetteView(tape: tape, side: side)
            .frame(width: w, height: w / 1.574)
            .shadow(color: .black.opacity(0.55), radius: 16, y: 12)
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
                        withAnimation(.spring(response: 0.6, dampingFraction: 0.78)) {
                            angle = target
                            tilt = 0
                        }
                    }
            )
            .onTapGesture {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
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
