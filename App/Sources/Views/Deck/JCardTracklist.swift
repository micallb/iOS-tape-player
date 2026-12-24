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

struct JCardInside: View {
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

    /// The card's paper, ink and one accent colour, with the tape's own lettering and
    /// accent colours (Studio) in place of the card's where it has them.
    private func colours() -> (paper: Color, ink: Color, accent: Color) {
        let base = baseColours()
        return (base.paper,
                Color(hexString: tape.look?.lettering) ?? base.ink,
                Color(hexString: tape.look?.jcardAccent) ?? base.accent)
    }

    private func baseColours() -> (paper: Color, ink: Color, accent: Color) {
        if let family { return (family.paper, family.ink, family.accent) }
        if printed {
            let pal = library.palette(for: tape)
            return (pal.background, pal.ink, pal.accent)
        }
        let accent = tape.shell.isLight || tape.shell == .black || tape.shell == .smoke
            ? Color(hex: 0xC8452B) : tape.shell.color
        return (Color(hex: 0xF4F1EA), Color(hex: 0x23262D), accent)
    }

    private var layout: InsideLayout { tape.look?.inside ?? .stacked }
    private var dedication: String? {
        guard let d = tape.look?.dedication?.trimmingCharacters(in: .whitespacesAndNewlines), !d.isEmpty else { return nil }
        return d
    }

    var body: some View {
        let c = colours()
        // Side by side where there's room, or always when the tape asks for it.
        let columns = layout == .sideBySide || twoColumns
        VStack(alignment: .leading, spacing: 16) {
            header(c)
            if layout == .dedicationFirst, let dedication { message(dedication, c, large: true) }
            if columns {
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
            if layout != .dedicationFirst, let dedication { message(dedication, c, large: false) }
            footer(c.ink)
        }
        .environment(\.letteringColour, Color(hexString: tape.look?.lettering))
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

    /// The tape's dedication, written on the card: in the tape's lettering where it's
    /// handwritten, set in print otherwise.
    @ViewBuilder private func message(_ text: String, _ c: (paper: Color, ink: Color, accent: Color), large: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(c.accent.opacity(0.6)).frame(width: 36, height: 2)
            if written {
                Lettering(text: text, style: tape.ink, size: large ? 22 : 17)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(text)
                    .font(JCardType.note(large ? 20 : 15))
                    .foregroundStyle(c.ink.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, large ? 4 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Dedication: \(text)")
    }

    @ViewBuilder private func header(_ c: (paper: Color, ink: Color, accent: Color)) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                if written {
                    Lettering(text: tape.title, style: tape.ink, size: 26).lineLimit(2)
                    if !tape.artist.isEmpty {
                        Lettering(text: tape.artist, style: tape.ink, size: 17, opacity: 0.75).lineLimit(1)
                    }
                } else {
                    // In the app's own type (JCardType).
                    Text(tape.title)
                        .font(JCardType.title(26))
                        .tracking(JCardType.titleTracking(26))
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(c.ink)
                    if !tape.artist.isEmpty {
                        Text(tape.artist.uppercased())
                            .font(JCardType.artist(12))
                            .tracking(JCardType.artistTracking(12))
                            .lineLimit(1)
                            .foregroundStyle(c.ink.opacity(0.65))
                    }
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(tape.lengthName)
                    .font(JCardType.figure(20))
                    .foregroundStyle(c.ink)
                Text(tape.typeLabel.uppercased())
                    .font(JCardType.label(8.5))
                    .tracking(JCardType.labelTracking(8.5))
                    .foregroundStyle(c.paper)
                    .padding(.horizontal, 6).padding(.vertical, 2.5)
                    .background(Capsule().fill(c.accent))
            }
        }
        .padding(.bottom, 2)
        .overlay(alignment: .bottom) {
            // A hairline under the title block, the accent's short rule at its start.
            ZStack(alignment: .leading) {
                JCardRule(ink: c.ink)
                JCardAccentRule(accent: c.accent, width: 32)
            }
            .offset(y: 10)
        }
        .padding(.bottom, 10)
    }

    private func column(_ side: Side, _ c: (paper: Color, ink: Color, accent: Color)) -> some View {
        let tracks = tape.tracks(side)
        let playingHere = deck.playingSide == side
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(side.letter)
                    .font(JCardType.label(12))
                    .foregroundStyle(c.paper)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(playingHere ? c.accent : c.ink.opacity(0.75)))
                Text("SIDE \(side.letter)")
                    .font(JCardType.label(10))
                    .tracking(JCardType.labelTracking(10))
                    .foregroundStyle(c.ink.opacity(0.6))
                Spacer(minLength: 4)
                Text(tape.musicLength(side).mmss)
                    .font(JCardType.figure(10))
                    .fixedSize()
                    .foregroundStyle(c.ink.opacity(0.45))
            }
            .padding(.bottom, 6)
            // The side's own name and line (Studio).
            if let name = tape.look?.sideTitle(side) {
                Text(name)
                    .font(JCardType.title(15))
                    .foregroundStyle(c.ink)
                    .lineLimit(2)
                    .padding(.bottom, 1)
            }
            if let note = tape.look?.sideNote(side) {
                Text(note)
                    .font(JCardType.note(12))
                    .foregroundStyle(c.ink.opacity(0.62))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 5)
            }
            if tracks.isEmpty {
                Text("Blank")
                    .font(JCardType.song(15))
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
                .buttonStyle(PressDim())
                .accessibilityLabel("Side \(side.letter), song \(i + 1): \(t.title)\(current ? ", playing" : "")")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ i: Int, _ t: TrackRef, current: Bool, _ c: (paper: Color, ink: Color, accent: Color)) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(String(format: "%02d", i + 1))
                .font(JCardType.figure(10.5))
                .foregroundStyle(current ? c.accent : c.ink.opacity(0.4))
                .frame(width: 20, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                if written {
                    Lettering(text: t.title, style: tape.ink, size: 17).lineLimit(1)
                } else {
                    Text(t.title)
                        .font(JCardType.song(15, current: current))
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
            // Whole, always: a long title gives way to it (it used to be squeezed to a
            // column of single figures).
            Text(t.duration.mmss)
                .font(JCardType.figure(10.5))
                .fixedSize()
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
            // The original's summary, else the tape's own details (Studio's back panel).
            Text((tape.original?.summary ?? (tape.look?.backDetails ?? []).joined(separator: " · ")).uppercased())
                .lineLimit(1)
        }
        .font(JCardType.label(8))
        .tracking(JCardType.labelTracking(8))
        .foregroundStyle(ink.opacity(0.45))
        .padding(.top, 6)
        .overlay(alignment: .top) { JCardRule(ink: ink).offset(y: -2) }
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
