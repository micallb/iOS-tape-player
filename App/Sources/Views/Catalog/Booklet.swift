import SwiftUI
import UIKit

/// One page of a tape's booklet (the J-card's front and inside are handled as a card
/// you flip, not as pages).
enum BookletPage: Hashable {
    case image(OriginalImage)
    case tracklist
    case recording(RecordingNotes)
    case song(Side, Int, TrackRef)
    case credits(String)
    case card(ReleaseCard)
    /// Notes of your own, written in the tape editor (Studio): a page of them, and which.
    case notes(String, page: Int, of: Int)

    /// The band, the recording, the studio, the tracklist, a page for each song with
    /// something to read, credits, the notes, then inserts, the label and anything else.
    static func pages(for tape: Tape, lyrics: Set<UUID>) -> [BookletPage] {
        let o = tape.original
        // An imagined release shows only its printed card, never made-up photographs.
        let invented: Set<String> = ["Photo", "Studio"]
        let imgs = (o?.images ?? []).filter { o?.imagined != true || Set($0.types).isDisjoint(with: invented) }
        let jcard: Set<String> = ["Front", "Liner", "Back", "Spine", "Tray"]
        var used = Set(imgs.filter { !Set($0.types).isDisjoint(with: jcard) }.map(\.file))
        var out: [BookletPage] = []
        func add(_ types: [String]?) {
            for i in imgs where !used.contains(i.file) && (types.map { !Set(i.types).isDisjoint(with: $0) } ?? true) {
                used.insert(i.file)
                out.append(.image(i))
            }
        }
        add(["Photo"])
        if let r = o?.recording { out.append(.recording(r)) }
        add(["Studio"])
        out.append(.tracklist)
        if let n = tape.linerNotes?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty {
            // Long notes run on over as many pages as they need, broken between paragraphs
            // or sentences, never mid-word.
            let parts = NotesPaginator.pages(n, perPage: 1100)
            for (i, part) in parts.enumerated() { out.append(.notes(part, page: i + 1, of: parts.count)) }
        }
        for side in [Side.a, .b] {
            for (i, t) in tape.tracks(side).enumerated() where o?.note(for: t.title) != nil || lyrics.contains(t.id) {
                out.append(.song(side, i + 1, t))
            }
        }
        if let c = o?.credits, !c.isEmpty { out.append(.credits(c)) }
        for c in o?.cards ?? [] { out.append(.card(c)) }
        add(["Booklet"])
        add(["Label"])
        add(nil)
        return out
    }
}

/// The tape's booklet, turned page by page like paper.
struct Booklet: View {
    let tape: Tape
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @Environment(MotionLight.self) var light
    @State private var index = 0
    @State private var withLyrics: Set<UUID> = []

    var body: some View {
        let pages = BookletPage.pages(for: tape, lyrics: withLyrics)
        GeometryReader { geo in
            let w = max(220, min(geo.size.width - 28, 640))
            let h = max(300, geo.size.height - 16 - ChromeMetrics.hit)
            VStack(spacing: ChromeSpace.s) {
                PageCurlBook(count: pages.count, index: $index) { n in
                    AnyView(
                        BookletPageView(page: pages[min(n, pages.count - 1)], tape: tape)
                            .environment(library)
                            .environment(deck)
                            .environment(light)
                    )
                }
                .frame(width: w, height: h)
                .shadow(color: .black.opacity(0.55), radius: 16, y: 10)
                .id(tape.id)
                .accessibilityElement(children: .contain)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: turn(1, of: pages.count)
                    case .decrement: turn(-1, of: pages.count)
                    @unknown default: break
                    }
                }
                pageControls(count: pages.count)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task(id: tape.id) {
            var found = Set<UUID>()
            for t in tape.allTracks {
                if await Lyrics.text(for: t, library: library) != nil { found.insert(t.id) }
            }
            withLyrics = found
        }
    }

    /// Where you are in the booklet, with keys to turn back and on: the same as swiping
    /// the page, for anyone who'd rather tap or can't swipe.
    private func pageControls(count: Int) -> some View {
        HStack(spacing: ChromeSpace.l) {
            Button { turn(-1, of: count) } label: {
                Image(systemName: "chevron.left").frame(width: ChromeMetrics.hit, height: ChromeMetrics.hit)
            }
            .disabled(index == 0)
            .accessibilityLabel("Previous page")
            Text("Page \(min(index, max(count - 1, 0)) + 1) of \(max(count, 1))")
                .font(ChromeType.numeric)
                .foregroundStyle(.white.opacity(0.75))
                .accessibilityHidden(true)
            Button { turn(1, of: count) } label: {
                Image(systemName: "chevron.right").frame(width: ChromeMetrics.hit, height: ChromeMetrics.hit)
            }
            .disabled(index >= count - 1)
            .accessibilityLabel("Next page")
        }
        .foregroundStyle(.white.opacity(0.85))
        .buttonStyle(PressDim())
        .frame(height: ChromeMetrics.hit)
    }

    private func turn(_ by: Int, of count: Int) {
        guard count > 0 else { return }
        index = min(max(index + by, 0), count - 1)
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
            ImagePage(img: img)
        case .tracklist:
            TracklistPage(tape: tape, pal: pal)
        case .recording(let r):
            TextPage(kicker: "THE RECORDING", title: tape.original?.title ?? tape.title, pal: pal) {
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
            TextPage(kicker: "CREDITS", title: tape.artist, pal: pal) {
                Text(text)
                    .font(.system(size: 14, design: .serif))
                    .lineSpacing(5)
            }
        case .notes(let text, let page, let count):
            TextPage(kicker: count > 1 ? "LINER NOTES \u{00B7} \(page) OF \(count)" : "LINER NOTES",
                     title: page == 1 ? tape.title : "\(tape.title), continued", pal: pal) {
                Text(text)
                    .font(.system(size: 16, design: .serif))
                    .lineSpacing(5)
            }
        case .card(let c):
            TextPage(kicker: tape.artist.uppercased(), title: c.title, pal: pal) {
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
    @Environment(TapeLibrary.self) var library

    var body: some View {
        if let ui = library.image(named: img.file) {
            Image(uiImage: ui).resizable().scaledToFit()
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Both sides' songs, typeset as on the inside of the J-card.
private struct TracklistPage: View {
    let tape: Tape
    let pal: TapePalette

    var body: some View {
        TextPage(kicker: tape.artist.uppercased(), title: tape.original?.title ?? tape.title, pal: pal) {
            ForEach([Side.a, .b], id: \.self) { side in
                let tracks = tape.tracks(side)
                if !tracks.isEmpty {
                    Text("SIDE \(side.letter)")
                        .font(.system(size: 11, weight: .black))
                        .tracking(2.2)
                        .padding(.top, side == .a ? 0 : 12)
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { i, t in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(i + 1)").font(.system(size: 12, weight: .bold).monospacedDigit())
                                .frame(width: 18, alignment: .trailing).opacity(0.55)
                            Text(t.title).font(.system(size: 16, design: .serif))
                            Spacer(minLength: 6)
                            Text(t.duration.mmss).font(.system(size: 12).monospacedDigit()).fixedSize().opacity(0.55)
                        }
                    }
                }
            }
            if let o = tape.original, !o.summary.isEmpty {
                Text(o.summary.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.2)
                    .opacity(0.5)
                    .padding(.top, 16)
            }
        }
    }
}

/// A typeset page: small capitals kicker, a heading, then the body.
private struct TextPage<Content: View>: View {
    let kicker: String
    let title: String
    let pal: TapePalette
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

    /// An episode's file carries its show notes where a song's carries lyrics.
    private var isEpisode: Bool { tape.podcast != nil }

    var body: some View {
        let accent = pal.background.luminance > 0.6 ? Color(red: 0.75, green: 0.3, blue: 0.1) : pal.background
        TextPage(kicker: isEpisode ? "SHOW NOTES" : "\(side.letter)\(number)", title: track.title, pal: pal) {
            HStack(spacing: 8) {
                if !track.artist.isEmpty && track.artist != tape.artist {
                    Text(track.artist).font(.system(size: 14, weight: .semibold, design: .serif))
                }
                Text(track.duration.mmss).font(.system(size: 13).monospacedDigit()).fixedSize().foregroundStyle(Color(white: 0.4))
            }
            if let note = tape.original?.note(for: track.title) {
                Text(note)
                    .font(.system(size: 15, design: .serif))
                    .italic()
                    .lineSpacing(4)
                    .padding(.top, 4)
            }
            if let lyrics {
                Text(ShowNotes.render(lyrics, timestamps: isEpisode, linkColor: accent))
                    .font(.system(size: 15, design: .serif))
                    .lineSpacing(5)
                    .tint(accent)
                    .padding(.top, 10)
            }
        }
        .environment(\.openURL, OpenURLAction { url in
            guard let t = ShowNotes.seconds(in: url) else { return .systemAction }
            deck.cue(library.tape(tape.id) ?? tape, side: side, track: number - 1, at: t)
            return .handled
        })
        .task(id: track.id) { lyrics = await Lyrics.text(for: track, library: library) }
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
        // The curl's tap-to-turn recognisers fire mid-turn and crash UIKit; drag to turn.
        for g in pvc.gestureRecognizers where g is UITapGestureRecognizer { g.isEnabled = false }
        if count > 0 {
            pvc.setViewControllers([context.coordinator.host(min(index, count - 1))], direction: .forward, animated: false)
        }
        return pvc
    }

    func updateUIViewController(_ pvc: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        // Never swap pages under a turn that's still in progress.
        guard count > 0, !context.coordinator.turning else { return }
        let target = min(max(index, 0), count - 1)
        if let current = pvc.viewControllers?.first as? PageHost {
            if current.index != target {
                pvc.setViewControllers([context.coordinator.host(target)], direction: target > current.index ? .forward : .reverse,
                                       animated: false)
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
        var turning = false
        private var turnID = 0

        init(_ parent: PageCurlBook) { self.parent = parent }

        func host(_ i: Int) -> UIViewController {
            let i = min(max(i, 0), max(0, parent.count - 1))
            let h = PageHost(rootView: parent.page(i))
            h.index = i
            h.view.backgroundColor = UIColor(red: 0.965, green: 0.955, blue: 0.93, alpha: 1)
            return h
        }

        func pageViewController(_ pvc: UIPageViewController, viewControllerBefore vc: UIViewController) -> UIViewController? {
            guard !turning, let h = vc as? PageHost, h.index > 0 else { return nil }
            return host(h.index - 1)
        }

        func pageViewController(_ pvc: UIPageViewController, viewControllerAfter vc: UIViewController) -> UIViewController? {
            guard !turning, let h = vc as? PageHost, h.index < parent.count - 1 else { return nil }
            return host(h.index + 1)
        }

        func pageViewController(_ pvc: UIPageViewController, willTransitionTo pending: [UIViewController]) {
            turning = true
            turnID += 1
            let id = turnID
            // UIKit occasionally skips the "finished" callback; don't stay locked if it does.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                if let self, self.turnID == id { self.turning = false }
            }
        }

        func pageViewController(_ pvc: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            turning = false
            guard completed, let h = pvc.viewControllers?.first as? PageHost, parent.index != h.index else { return }
            let i = h.index
            // Report the new page after this UIKit callback, not during it.
            DispatchQueue.main.async { [weak self] in self?.parent.index = i }
        }
    }
}

/// Long text split into pages: whole paragraphs where they fit, else whole sentences, else
/// whole words, each page at most about `perPage` characters.
enum NotesPaginator {
    static func pages(_ text: String, perPage: Int) -> [String] {
        let limit = max(200, perPage)
        var pages: [String] = []
        var current = ""
        func flush() {
            let t = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { pages.append(t) }
            current = ""
        }
        func add(_ piece: String, joiner: String) {
            if current.isEmpty {
                current = piece
            } else if current.count + joiner.count + piece.count <= limit {
                current += joiner + piece
            } else {
                flush()
                current = piece
            }
        }
        for paragraph in text.components(separatedBy: "\n\n") {
            let p = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !p.isEmpty else { continue }
            if p.count <= limit {
                add(p, joiner: "\n\n")
                continue
            }
            // A paragraph longer than a page: by sentences, then by words.
            var first = true
            for sentence in sentences(p) {
                if sentence.count <= limit {
                    add(sentence, joiner: first ? "\n\n" : " ")
                } else {
                    for word in sentence.split(separator: " ") { add(String(word), joiner: " ") }
                }
                first = false
            }
        }
        flush()
        return pages.isEmpty ? [text] : pages
    }

    private static func sentences(_ p: String) -> [String] {
        var out: [String] = []
        p.enumerateSubstrings(in: p.startIndex..<p.endIndex, options: .bySentences) { sub, _, _, _ in
            if let t = sub?.trimmingCharacters(in: .whitespaces), !t.isEmpty { out.append(t) }
        }
        return out.isEmpty ? [p] : out
    }
}
