import SwiftUI

/// The insert from the tape's case, taken out and opened flat on the table: a printed
/// J-card for shop-bought tapes, blank card stock typed or labelled for home-made ones.
/// Tap any song and the deck winds straight to it (flipping heads if needed).
struct JCardTracklist: View {
    @Environment(DeckController.self) var deck

    var body: some View {
        if let tape = deck.tape {
            GeometryReader { geo in
                let cardW = min(geo.size.width - 28, 640)
                ScrollView(showsIndicators: false) {
                    JCardInside(tape: tape, twoColumns: cardW >= 470)
                        .frame(width: max(200, cardW))
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                }
            }
        } else {
            VStack(spacing: 10) {
                Image(systemName: "recordingtape").font(.system(size: 34, weight: .light))
                Text("No tape in the deck").font(.headline)
                Text("Pick one from the rack, or drag it onto the player.").font(.subheadline)
            }
            .foregroundStyle(.tableInk(0.55))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct JCardInside: View {
    let tape: Tape
    let twoColumns: Bool
    @Environment(DeckController.self) var deck
    @Environment(TapeLibrary.self) var library

    /// A Studio J-card prints the inside in its own paper and ink, like a shop-bought card.
    private var family: StudioFamily? { tape.jcard }
    private var printed: Bool { tape.label.isPrinted || family != nil }

    var body: some View {
        let pal = family.map { TapePalette(background: $0.paper, accent: $0.accent) } ?? library.palette(for: tape)
        let ink: Color = printed ? pal.ink : tape.ink.color
        VStack(alignment: .leading, spacing: 14) {
            header(pal)
            Rectangle().fill(ink.opacity(0.3)).frame(height: 0.8)
            if twoColumns {
                HStack(alignment: .top, spacing: 26) {
                    column(.a, pal)
                    column(.b, pal)
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    column(.a, pal)
                    column(.b, pal)
                }
            }
            footer(ink)
        }
        .padding(.leading, 30)
        .padding(.trailing, 20)
        .padding(.vertical, 18)
        .background(card(pal))
        .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 2, style: .continuous).strokeBorder(.black.opacity(0.18), lineWidth: 0.6))
        // Card lying on the felt: a tight contact shadow and a wide soft one.
        .shadow(color: .black.opacity(0.45), radius: 1.5, y: 1)
        .shadow(color: .black.opacity(0.45), radius: 14, y: 10)
    }

    // MARK: parts

    @ViewBuilder private func header(_ pal: TapePalette) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                if printed {
                    Text(tape.artist.uppercased())
                        .font(.system(size: 24, weight: .black).width(.condensed))
                        .lineLimit(2)
                    Text(tape.title)
                        .font(.system(size: 17, weight: .semibold))
                        .lineLimit(2)
                        .opacity(0.85)
                } else {
                    Lettering(text: tape.title, style: tape.ink, size: 24).lineLimit(2)
                    if !tape.artist.isEmpty {
                        Lettering(text: tape.artist, style: tape.ink, size: 16, opacity: 0.8).lineLimit(1)
                            .padding(.top, tape.ink.isLabelTape ? 4 : 0)
                    }
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                Text(tape.lengthName)
                    .font(.system(size: 22, weight: .black, design: .rounded))
                Text("TYPE \(tape.tapeType.roman)")
                    .font(.system(size: 9, weight: .heavy))
                    .tracking(1.4)
                    .opacity(0.7)
            }
        }
        .foregroundStyle(printed ? pal.ink : tape.ink.color)
    }

    private func column(_ side: Side, _ pal: TapePalette) -> some View {
        let tracks = tape.tracks(side)
        let ink: Color = printed ? pal.ink : tape.ink.color
        return VStack(alignment: .leading, spacing: tape.ink.isLabelTape && !printed ? 8 : 5) {
            Text("SIDE \(side.letter)")
                .font(.system(size: 10, weight: .black))
                .tracking(2.2)
                .foregroundStyle(ink.opacity(0.65))
                .padding(.bottom, 2)
            if tracks.isEmpty {
                Text("(blank)")
                    .font(printed ? .system(size: 13, weight: .medium) : InkStyle.typewriter.font(14))
                    .foregroundStyle(ink.opacity(0.45))
            }
            ForEach(Array(tracks.enumerated()), id: \.element.id) { i, t in
                let current = deck.playingSide == side && deck.currentTrack == i
                Button {
                    deck.fx.play(.click)
                    deck.select(side: side, track: i)
                } label: {
                    row(i, t, current: current, ink: ink)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Side \(side.letter), song \(i + 1): \(t.title)\(current ? ", playing" : "")")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ i: Int, _ t: TrackRef, current: Bool, ink: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            if printed {
                Text("\(i + 1)")
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .frame(width: 16, alignment: .trailing)
                    .opacity(0.55)
                Text(t.title)
                    .font(.system(size: 15, weight: current ? .bold : .medium))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                Text(t.duration.mmss)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .opacity(0.55)
            } else if tape.ink.isLabelTape {
                Lettering(text: "\(i + 1) \(t.title)", style: tape.ink, size: 13)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(t.duration.mmss)
                    .font(InkStyle.typewriter.font(12))
                    .opacity(0.6)
            } else {
                Lettering(text: "\(i + 1).", style: tape.ink, size: 13, opacity: 0.65)
                    .frame(width: 22, alignment: .trailing)
                Lettering(text: t.title, style: tape.ink, size: 16)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                Lettering(text: t.duration.mmss, style: tape.ink, size: 12, opacity: 0.6)
            }
        }
        .foregroundStyle(ink)
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        // The song under the heads: a lit LED in the margin, like the deck's own.
        .overlay(alignment: .leading) {
            Circle()
                .fill(Color(red: 1, green: 0.38, blue: 0.14))
                .frame(width: 6, height: 6)
                .shadow(color: .orange.opacity(0.9), radius: deck.isRunning ? 4 : 1.5)
                .offset(x: -16)
                .opacity(current ? 1 : 0)
        }
    }

    private func footer(_ ink: Color) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(tape.tapeType.bias)
            Spacer(minLength: 8)
            Text((tape.original?.summary ?? "").uppercased())
                .lineLimit(1)
        }
        .font(.system(size: 8, weight: .bold))
        .tracking(0.8)
        .foregroundStyle(ink.opacity(0.5))
        .padding(.top, 4)
    }

    /// The board, with the crease where the flap folds and the light falling across it.
    @ViewBuilder private func card(_ pal: TapePalette) -> some View {
        ZStack {
            if let family {
                // The family's paper, with its accent down the spine edge.
                family.paper.grain(0.1)
                HStack(spacing: 0) {
                    family.accent.frame(width: 8)
                    Spacer(minLength: 0)
                }
            } else if printed {
                pal.background.grain(0.1)
            } else {
                BlankCardStock()
            }
            GeometryReader { geo in
                let crease = 18.0
                // The flap never quite lies flat: a soft fold line and a slight shade beyond it.
                HStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.03)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: crease)
                    Rectangle().fill(.black.opacity(0.16)).frame(width: 0.8)
                    Rectangle().fill(.white.opacity(0.35)).frame(width: 0.8)
                    Spacer(minLength: 0)
                }
                RadialGradient(colors: [.white.opacity(0.12), .clear], center: UnitPoint(x: 0.3, y: 0), startRadius: 0,
                               endRadius: max(geo.size.width, geo.size.height))
                    .blendMode(.screen)
                LinearGradient(colors: [.clear, .black.opacity(0.08)], startPoint: .top, endPoint: .bottom)
            }
            .allowsHitTesting(false)
        }
    }
}
