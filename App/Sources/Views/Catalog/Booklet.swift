import SwiftUI
import UIKit

/// One page of a tape's booklet.
enum BookletPage: Hashable {
    case image(OriginalImage)
    case drawnJCard
    case recording(RecordingNotes)
    case song(Side, Int, TrackRef)
    case credits(String)
    case card(ReleaseCard)

    var caption: String {
        switch self {
        case .image(let i):
            let t = Set(i.types)
            if t.contains("Front") { return "Front" }
            if t.contains("Photo") { return "The band" }
            if t.contains("Studio") { return "In the studio" }
            if t.contains("Label") { return "Shell label" }
            if t.contains("Booklet") { return "Insert" }
            if !t.isDisjoint(with: ["Liner", "Back", "Spine", "Tray"]) { return "Inside" }
            return i.types.first ?? "Scan"
        case .drawnJCard: return "J-card"
        case .recording: return "The recording"
        case .song(let side, let n, let t): return "\(side.letter)\(n) · \(t.title)"
        case .credits: return "Credits"
        case .card(let c): return c.title
        }
    }

    /// Front, inside, the band, the recording, the studio, every song in order, credits,
    /// the notes, then the label, inserts and anything else.
    static func pages(for tape: Tape) -> [BookletPage] {
        let o = tape.original
        let imgs = o?.images ?? []
        var used = Set<String>()
        var out: [BookletPage] = []
        func add(_ types: [String]?) {
            for i in imgs where !used.contains(i.file) && (types.map { !Set(i.types).isDisjoint(with: $0) } ?? true) {
                used.insert(i.file)
                out.append(.image(i))
            }
        }
        add(["Front"])
        if out.isEmpty { out.append(.drawnJCard) }
        add(["Liner", "Back", "Spine", "Tray"])
        add(["Photo"])
        if let r = o?.recording { out.append(.recording(r)) }
        add(["Studio"])
        for side in [Side.a, .b] {
            for (i, t) in tape.tracks(side).enumerated() { out.append(.song(side, i + 1, t)) }
        }
        if let c = o?.credits, !c.isEmpty { out.append(.credits(c)) }
        for c in o?.cards ?? [] { out.append(.card(c)) }
        add(["Booklet"])
        add(["Label"])
        add(nil)
        if !out.contains(.drawnJCard) && o?.imagined != true { out.append(.drawnJCard) }
        return out
    }
}

/// The tape's booklet, turned page by page like paper. Lives in the liner-notes sheet
/// and, on the opened Duo, beside the player so it can be read while the tape plays.
struct Booklet: View {
    let tape: Tape
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @Environment(MotionLight.self) var light
    @State private var index = 0

    var body: some View {
        let pages = BookletPage.pages(for: tape)
        let i = min(index, max(0, pages.count - 1))
        let playingPage = nowPlayingPage(in: pages)
        VStack(spacing: 10) {
            GeometryReader { geo in
                let w = max(220, min(geo.size.width - 28, 640))
                let h = max(300, geo.size.height - 6)
                PageCurlBook(count: pages.count, index: $index) { n in
                    AnyView(
                        BookletPageView(page: pages[n], tape: tape)
                            .environment(library)
                            .environment(deck)
                            .environment(light)
                    )
                }
                .frame(width: w, height: h)
                .shadow(color: .black.opacity(0.55), radius: 16, y: 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(tape.id)
            }
            HStack(spacing: 14) {
                Button { turn(to: i - 1) } label: { Image(systemName: "chevron.left") }
                    .disabled(i == 0)
                    .accessibilityLabel("Previous page")
                Spacer(minLength: 0)
                VStack(spacing: 1) {
                    Text(pages.indices.contains(i) ? pages[i].caption : "")
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                    Text("\(i + 1) of \(pages.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if let p = playingPage, p != i {
                    Button { turn(to: p) } label: {
                        Label("Now playing", systemImage: "waveform").font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(Color(red: 0.91, green: 0.42, blue: 0.18))
                }
                Button { turn(to: i + 1) } label: { Image(systemName: "chevron.right") }
                    .disabled(i >= pages.count - 1)
                    .accessibilityLabel("Next page")
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 22)
            .padding(.bottom, 6)
        }
    }

    private func turn(to n: Int) {
        let pages = BookletPage.pages(for: tape)
        guard pages.indices.contains(n) else { return }
        deck.fx.play(.click)
        index = n
    }

    private func nowPlayingPage(in pages: [BookletPage]) -> Int? {
        guard deck.tape?.id == tape.id, let track = deck.currentTrack else { return nil }
        return pages.firstIndex { p in
            if case .song(let side, let n, _) = p { return side == deck.playingSide && n == track + 1 }
            return false
        }
    }
}

// MARK: - Pages

/// Booklet stock: warm white paper with a fold at the staple side and the release's
/// colour along the top edge.
private struct BookletPaper: View {
    let pal: TapePalette

    var body: some View {
        ZStack {
            Color(red: 0.965, green: 0.955, blue: 0.93)
            VStack(spacing: 0) {
                pal.background.frame(height: 5)
                Spacer()
            }
            HStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.14), .black.opacity(0)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 16)
                Spacer()
                LinearGradient(colors: [.black.opacity(0), .black.opacity(0.05)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 30)
            }
        }
        .grain(0.12, blend: .multiply)
    }
}

struct BookletPageView: View {
    let page: BookletPage
    let tape: Tape
    @Environment(TapeLibrary.self) var library

    var body: some View {
        let pal = library.palette(for: tape)
        ZStack {
            BookletPaper(pal: pal)
            content(pal)
        }
        .clipped()
    }

    @ViewBuilder private func content(_ pal: TapePalette) -> some View {
        switch page {
        case .image(let img):
            ImagePage(img: img, isFront: img.types.contains("Front"))
        case .drawnJCard:
            JCardUnfolded(tape: tape).padding(18)
        case .recording(let r):
            TextPage(kicker: "THE RECORDING", title: tape.original?.title ?? tape.title, pal: pal, imagined: tape.original?.imagined == true) {
                VStack(alignment: .leading, spacing: 6) {
                    fact("Studio", r.studio)
                    fact("Recorded", r.dates)
                    fact("Producer", r.producer)
                    fact("Engineer", r.engineer)
                    fact("Gear", r.gear)
                }
                if let story = r.story {
                    Text(story)
                        .font(.system(size: 16, design: .serif))
                        .lineSpacing(5)
                        .padding(.top, 8)
                }
            }
        case .song(let side, let n, let track):
            SongPage(tape: tape, side: side, number: n, track: track, pal: pal)
        case .credits(let text):
            TextPage(kicker: "CREDITS", title: tape.artist, pal: pal, imagined: tape.original?.imagined == true) {
                Text(text)
                    .font(.system(size: 14, design: .serif))
                    .lineSpacing(5)
            }
        case .card(let c):
            TextPage(kicker: "NOTES", title: c.title, pal: pal, imagined: tape.original?.imagined == true) {
                Text(c.body)
                    .font(.system(size: 16, design: .serif))
                    .lineSpacing(5)
            }
        }
    }

    @ViewBuilder private func fact(_ name: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(name.uppercased())
                    .font(.system(size: 10, weight: .heavy))
                    .tracking(1.4)
                    .foregroundStyle(Color(white: 0.4))
                    .frame(width: 76, alignment: .leading)
                Text(value).font(.system(size: 14, design: .serif))
            }
        }
    }
}

private struct ImagePage: View {
    let img: OriginalImage
    let isFront: Bool
    @Environment(TapeLibrary.self) var library

    var body: some View {
        if let ui = library.image(named: img.file) {
            VStack(spacing: 10) {
                Image(uiImage: ui).resizable().scaledToFit()
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                if let c = img.comment, !isFront {
                    Text(c)
                        .font(.system(size: 12, design: .serif))
                        .italic()
                        .foregroundStyle(Color(white: 0.35))
                }
            }
            .padding(isFront ? 14 : 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Text("Picture missing").foregroundStyle(.secondary)
        }
    }
}

/// A typeset page: small capitals kicker, a heading, then the body.
private struct TextPage<Content: View>: View {
    let kicker: String
    let title: String
    let pal: TapePalette
    let imagined: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                Text(kicker)
                    .font(.system(size: 11, weight: .black))
                    .tracking(2.4)
                    .foregroundStyle(pal.background.luminance > 0.85 ? Color(white: 0.35) : pal.background)
                Text(title)
                    .font(.system(size: 26, weight: .heavy, design: .serif))
                    .fixedSize(horizontal: false, vertical: true)
                Rectangle().fill(Color.black.opacity(0.25)).frame(height: 0.8).padding(.vertical, 4)
                content()
                if imagined {
                    Text("Imagined for this tape: written by ChatGPT from what's known about the record.")
                        .font(.caption2)
                        .foregroundStyle(Color(white: 0.45))
                        .padding(.top, 10)
                }
            }
            .foregroundStyle(Color(white: 0.1))
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, 34)
            .padding(.vertical, 30)
            .frame(maxWidth: .infinity)
        }
    }
}

/// A song's page: where it sits on the tape, a note on how it was made, and its lyrics
/// if the song's own file carries them.
private struct SongPage: View {
    let tape: Tape
    let side: Side
    let number: Int
    let track: TrackRef
    let pal: TapePalette
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @State private var lyrics: String?
    @State private var looked = false

    var body: some View {
        let loaded = deck.tape?.id == tape.id
        let playing = loaded && deck.playingSide == side && deck.currentTrack == number - 1
        TextPage(kicker: "SIDE \(side.letter) · \(number)", title: track.title, pal: pal, imagined: false) {
            HStack(spacing: 8) {
                if !track.artist.isEmpty && track.artist != tape.artist {
                    Text(track.artist).font(.system(size: 14, weight: .semibold, design: .serif))
                }
                Text(track.duration.mmss).font(.system(size: 13).monospacedDigit()).foregroundStyle(Color(white: 0.4))
                Spacer()
                if playing {
                    HStack(spacing: 6) {
                        Circle().fill(Color(red: 1, green: 0.38, blue: 0.14)).frame(width: 7, height: 7)
                            .shadow(color: .orange, radius: deck.isRunning ? 4 : 1)
                        Text("PLAYING").font(.system(size: 10, weight: .heavy)).tracking(1.4)
                    }
                } else if loaded {
                    Button {
                        deck.select(side: side, track: number - 1)
                    } label: {
                        Label("Play this song", systemImage: "play.fill").font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(Color(white: 0.25))
                }
            }
            if let note = tape.original?.note(for: track.title) {
                Text(note)
                    .font(.system(size: 15, design: .serif))
                    .italic()
                    .lineSpacing(4)
                    .padding(.top, 4)
            }
            if let lyrics {
                Text(lyrics)
                    .font(.system(size: 15, design: .serif))
                    .lineSpacing(5)
                    .padding(.top, 10)
                    .textSelection(.enabled)
            } else if looked {
                Text("No lyrics in this song's file. Lyrics embedded in your own song files, or stored with songs synced to your music library, are printed here.")
                    .font(.footnote)
                    .foregroundStyle(Color(white: 0.45))
                    .padding(.top, 10)
            }
        }
        .task(id: track.id) {
            lyrics = await Lyrics.text(for: track, library: library)
            looked = true
        }
    }
}

// MARK: - Page turning

/// UIKit's page curl, hosting a SwiftUI view per page.
struct PageCurlBook: UIViewControllerRepresentable {
    let count: Int
    @Binding var index: Int
    let page: (Int) -> AnyView

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let pvc = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal,
                                       options: [.spineLocation: NSNumber(value: UIPageViewController.SpineLocation.min.rawValue)])
        pvc.dataSource = context.coordinator
        pvc.delegate = context.coordinator
        pvc.view.backgroundColor = .clear
        pvc.isDoubleSided = false
        if count > 0 {
            pvc.setViewControllers([context.coordinator.host(min(index, count - 1))], direction: .forward, animated: false)
        }
        return pvc
    }

    func updateUIViewController(_ pvc: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        guard count > 0 else { return }
        let target = min(max(index, 0), count - 1)
        if let current = pvc.viewControllers?.first as? PageHost {
            if current.index != target {
                pvc.setViewControllers([context.coordinator.host(target)], direction: target > current.index ? .forward : .reverse,
                                       animated: true)
            } else {
                current.rootView = page(target)
            }
        } else {
            pvc.setViewControllers([context.coordinator.host(target)], direction: .forward, animated: false)
        }
    }

    final class PageHost: UIHostingController<AnyView> {
        var index = 0
    }

    @MainActor
    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: PageCurlBook

        init(_ parent: PageCurlBook) { self.parent = parent }

        func host(_ i: Int) -> UIViewController {
            let h = PageHost(rootView: parent.page(i))
            h.index = i
            h.view.backgroundColor = UIColor(red: 0.965, green: 0.955, blue: 0.93, alpha: 1)
            return h
        }

        func pageViewController(_ pvc: UIPageViewController, viewControllerBefore vc: UIViewController) -> UIViewController? {
            guard let h = vc as? PageHost, h.index > 0 else { return nil }
            return host(h.index - 1)
        }

        func pageViewController(_ pvc: UIPageViewController, viewControllerAfter vc: UIViewController) -> UIViewController? {
            guard let h = vc as? PageHost, h.index < parent.count - 1 else { return nil }
            return host(h.index + 1)
        }

        func pageViewController(_ pvc: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            guard completed, let h = pvc.viewControllers?.first as? PageHost else { return }
            parent.index = h.index
        }
    }
}
