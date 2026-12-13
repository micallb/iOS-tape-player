import SwiftUI

/// The paper insert from the tape's case, unfolded: both sides' songs, handwritten.
/// Tap any song and the deck winds straight to it (flipping heads if needed).
struct JCardTracklist: View {
    @Environment(DeckController.self) var deck
    @Environment(TapeLibrary.self) var library

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        ZStack {
            if let tape = deck.tape {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        header(tape)
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: 24) {
                                column(tape, .a)
                                column(tape, .b)
                            }
                            VStack(alignment: .leading, spacing: 18) {
                                column(tape, .a)
                                column(tape, .b)
                            }
                        }
                    }
                    .padding(22)
                }
            } else {
                Text("Pick a tape from the shelf\nor drag one onto the deck.")
                    .font(InkStyle.pencil.font(20))
                    .foregroundStyle(InkStyle.pencil.color)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The paper is a background, so a photo larger than the panel can't widen it
        // (in 1.2.0 that pushed the song list off both sides).
        .background(paper)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.55), radius: 10, y: 6)
    }

    private var paper: some View {
        ZStack {
            if let skin = Skin.image("jcard_paper") {
                Color.clear.overlay(Image(uiImage: skin).resizable().scaledToFill()).clipped()
            } else {
                Color(red: 0.96, green: 0.94, blue: 0.88)
                Canvas { ctx, size in
                    var y: CGFloat = 64
                    while y < size.height {
                        ctx.stroke(Path { p in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)) },
                                   with: .color(Color(red: 0.55, green: 0.65, blue: 0.85).opacity(0.35)), lineWidth: 0.7)
                        y += 26
                    }
                    // Fold creases of a J-card.
                    for x in [size.width * 0.5] {
                        ctx.stroke(Path { p in p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height)) },
                                   with: .color(.black.opacity(0.06)), lineWidth: 2)
                    }
                }
                .grain(0.12, blend: .multiply)
            }
        }
    }

    private func header(_ tape: Tape) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 0) {
                Text(tape.title).font(tape.ink.font(28)).foregroundStyle(tape.ink.color)
                Text(tape.artist).font(tape.ink.font(16)).foregroundStyle(tape.ink.color.opacity(0.75))
            }
            Spacer()
            Text("\(tape.lengthName) · TYPE \(tape.tapeType.roman)")
                .font(.system(size: 10, weight: .heavy))
                .tracking(1)
                .foregroundStyle(.black.opacity(0.45))
        }
    }

    private func column(_ tape: Tape, _ side: Side) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("SIDE \(side.letter)")
                    .font(.system(size: 11, weight: .black))
                    .tracking(2)
                    .foregroundStyle(.black.opacity(0.6))
                if deck.playingSide == side {
                    Image(systemName: deck.isRunning ? "speaker.wave.2.fill" : "arrowtriangle.right.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.black.opacity(0.5))
                }
            }
            let tracks = tape.tracks(side)
            if tracks.isEmpty {
                Text("(blank)").font(tape.ink.font(15)).foregroundStyle(tape.ink.color.opacity(0.5))
            }
            ForEach(Array(tracks.enumerated()), id: \.element.id) { i, t in
                let current = deck.playingSide == side && deck.currentTrack == i
                Button { deck.select(side: side, track: i) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(i + 1).").font(tape.ink.font(14)).foregroundStyle(tape.ink.color.opacity(0.6))
                        Text(t.title).font(tape.ink.font(17)).foregroundStyle(tape.ink.color).lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        Text(t.duration.mmss).font(tape.ink.font(12)).foregroundStyle(tape.ink.color.opacity(0.55))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        // Highlighter stroke on the song that's playing.
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color(red: 1, green: 0.92, blue: 0.3).opacity(current ? 0.55 : 0))
                            .rotationEffect(.degrees(-0.6))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Side \(side.letter), song \(i + 1): \(t.title)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
