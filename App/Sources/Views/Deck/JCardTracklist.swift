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

    /// A Studio J-card prints the inside in its own paper and ink.
    private var family: StudioFamily? { tape.jcard ?? tape.label.studioFamily }
    private var printed: Bool { tape.label.isPrinted }
    /// Pen and typewriter read as writing on the card; everything else is set in print,
    /// never as strips of label-maker tape.
    private var written: Bool { !printed && family == nil && [.ballpoint, .feltTip, .typewriter].contains(tape.ink) }

    /// The card's paper, ink and one accent colour.
    private func colours() -> (paper: Color, ink: Color, accent: Color) {
        if let family { return (family.paper, family.ink, family.accent) }
        if printed {
            let pal = library.palette(for: tape)
            return (pal.background, pal.ink, pal.accent)
        }
        let accent = tape.shell.isLight || tape.shell == .black || tape.shell == .smoke
            ? Color(hex: 0xC8452B) : tape.shell.color
        return (Color(hex: 0xF4F1EA), Color(hex: 0x23262D), accent)
    }

    var body: some View {
        let c = colours()
        VStack(alignment: .leading, spacing: 16) {
            header(c)
            if twoColumns {
                HStack(alignment: .top, spacing: 28) {
                    column(.a, c)
                    column(.b, c)
                }
            } else {
                VStack(alignment: .leading, spacing: 20) {
                    column(.a, c)
                    column(.b, c)
                }
            }
            footer(c.ink)
        }
        .padding(.leading, 34)
        .padding(.trailing, 22)
        .padding(.vertical, 22)
        .background(card(c))
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(.black.opacity(0.16), lineWidth: 0.6))
        // Card lying on the felt: a tight contact shadow and a wide soft one.
        .shadow(color: .black.opacity(0.45), radius: 1.5, y: 1)
        .shadow(color: .black.opacity(0.45), radius: 14, y: 10)
    }

    // MARK: parts

    @ViewBuilder private func header(_ c: (paper: Color, ink: Color, accent: Color)) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                if written {
                    Lettering(text: tape.title, style: tape.ink, size: 26).lineLimit(2)
                    if !tape.artist.isEmpty {
                        Lettering(text: tape.artist, style: tape.ink, size: 17, opacity: 0.75).lineLimit(1)
                    }
                } else {
                    Text(tape.title.uppercased())
                        .font(.custom(LabelFont.printBold, size: 30))
                        .tracking(1.2)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(c.ink)
                    if !tape.artist.isEmpty {
                        Text(tape.artist)
                            .font(.custom(LabelFont.print, size: 19))
                            .lineLimit(1)
                            .foregroundStyle(c.ink.opacity(0.65))
                    }
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(tape.lengthName)
                    .font(.custom(LabelFont.printBold, size: 26))
                    .foregroundStyle(c.ink)
                Text("TYPE \(tape.tapeType.roman)")
                    .font(.system(size: 9, weight: .heavy))
                    .tracking(1.6)
                    .foregroundStyle(c.paper)
                    .padding(.horizontal, 6).padding(.vertical, 2.5)
                    .background(Capsule().fill(c.accent))
            }
        }
        .padding(.bottom, 2)
        .overlay(alignment: .bottom) {
            // A printed rule in the accent, under the title block.
            Rectangle().fill(c.accent).frame(height: 2).offset(y: 10)
        }
        .padding(.bottom, 10)
    }

    private func column(_ side: Side, _ c: (paper: Color, ink: Color, accent: Color)) -> some View {
        let tracks = tape.tracks(side)
        let playingHere = deck.playingSide == side
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(side.letter)
                    .font(.custom(LabelFont.printBold, size: 15))
                    .foregroundStyle(c.paper)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(playingHere ? c.accent : c.ink.opacity(0.75)))
                Text("SIDE \(side.letter)")
                    .font(.system(size: 10, weight: .black))
                    .tracking(2.4)
                    .foregroundStyle(c.ink.opacity(0.6))
                Spacer(minLength: 4)
                Text(tape.musicLength(side).mmss)
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(c.ink.opacity(0.45))
            }
            .padding(.bottom, 6)
            if tracks.isEmpty {
                Text("Blank")
                    .font(.custom(LabelFont.print, size: 15))
                    .foregroundStyle(c.ink.opacity(0.45))
            }
            ForEach(Array(tracks.enumerated()), id: \.element.id) { i, t in
                let current = playingHere && deck.currentTrack == i
                Button {
                    deck.fx.play(.click)
                    deck.select(side: side, track: i)
                } label: {
                    row(i, t, current: current, c)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Side \(side.letter), song \(i + 1): \(t.title)\(current ? ", playing" : "")")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ i: Int, _ t: TrackRef, current: Bool, _ c: (paper: Color, ink: Color, accent: Color)) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(String(format: "%02d", i + 1))
                .font(.system(size: 11, weight: .bold).monospacedDigit())
                .foregroundStyle(current ? c.accent : c.ink.opacity(0.4))
                .frame(width: 20, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                if written {
                    Lettering(text: t.title, style: tape.ink, size: 17).lineLimit(1)
                } else {
                    Text(t.title)
                        .font(.system(size: 15, weight: current ? .semibold : .regular))
                        .foregroundStyle(c.ink)
                        .lineLimit(1)
                }
                if !t.artist.isEmpty, t.artist != tape.artist {
                    Text(t.artist)
                        .font(.system(size: 11))
                        .foregroundStyle(c.ink.opacity(0.5))
                        .lineLimit(1)
                }
            }
            .layoutPriority(1)
            // Dotted leader to the time, as a printed track listing has.
            LeaderLine()
                .stroke(c.ink.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [1, 3]))
                .frame(height: 1)
                .frame(minWidth: 8)
            Text(t.duration.mmss)
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(c.ink.opacity(0.55))
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(current ? c.accent.opacity(0.14) : .clear))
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
        .foregroundStyle(ink.opacity(0.45))
        .padding(.top, 6)
    }

    /// The card: its paper, the accent down the spine edge, the crease where the flap folds
    /// and the light falling across it.
    private func card(_ c: (paper: Color, ink: Color, accent: Color)) -> some View {
        ZStack {
            c.paper.grain(0.1, blend: .multiply)
            HStack(spacing: 0) {
                c.accent.frame(width: 8)
                Spacer(minLength: 0)
            }
            GeometryReader { geo in
                let crease = 18.0
                HStack(spacing: 0) {
                    Color.clear.frame(width: 8)
                    LinearGradient(colors: [.black.opacity(0.08), .black.opacity(0.02)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: crease)
                    Rectangle().fill(.black.opacity(0.12)).frame(width: 0.8)
                    Rectangle().fill(.white.opacity(0.35)).frame(width: 0.8)
                    Spacer(minLength: 0)
                }
                RadialGradient(colors: [.white.opacity(0.12), .clear], center: UnitPoint(x: 0.3, y: 0), startRadius: 0,
                               endRadius: max(geo.size.width, geo.size.height))
                    .blendMode(.screen)
                LinearGradient(colors: [.clear, .black.opacity(0.06)], startPoint: .top, endPoint: .bottom)
            }
            .allowsHitTesting(false)
        }
    }
}

/// A straight line across its frame, for dotted leaders.
private struct LeaderLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}
