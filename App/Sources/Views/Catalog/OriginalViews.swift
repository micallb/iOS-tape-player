import SwiftUI

/// The J-card and inserts of a tape: scans of the original when there are some,
/// otherwise the printed card unfolded.
struct LinerNotesView: View {
    let tape: Tape
    @Environment(TapeLibrary.self) var library
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            TapeObjectViewer(tape: library.tape(tape.id) ?? tape)
                .padding(.top, 8)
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
                    Color.clear.overlay(Image(uiImage: scan).resizable().scaledToFill().allowsHitTesting(false)).clipped()
                } else if let art = library.artwork(for: tape) {
                    Image(uiImage: art).resizable().scaledToFill()
                        .frame(maxHeight: .infinity)
                        .clipped()
                        .allowsHitTesting(false)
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
                Text(tape.original?.label?.uppercased() ?? tape.lengthName)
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
