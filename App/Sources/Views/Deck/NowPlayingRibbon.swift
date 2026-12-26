import SwiftUI
import UIKit
import AVFoundation
import MediaPlayer

/// The expanded now playing bar (Settings › 2D player › Expanded): the album art, the
/// song and who it's by across the full width, and under them the song's waveform to
/// drag through, with skip either side of it and the times below. The TAPE / RADIO switch
/// sits small in the corner, so no control squeezes the song's name.
struct ExpandedNowPlaying: View {
    var style: DisplayKind = .maskingTape
    @Environment(DeckController.self) var deck
    @Environment(AppSettings.self) var settings
    /// The room's type and colours (Match room appearance), on the dark metal plate: its
    /// parchment and sage companions, the song in its bold sans, the times in its mono.
    @Environment(\.roomAppearance) var room
    @State private var showTape = false

    /// Below this width the art moves up beside the song and the waveform takes the
    /// whole width under them; above it the art stands the bar's full height at the left.
    static let stackBelow: CGFloat = 440

    var body: some View {
        GeometryReader { geo in
            if geo.size.width < Self.stackBelow {
                stacked(geo.size)
            } else {
                wide(geo.size)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: deck.radio.isOn)
        .fullScreenCover(isPresented: $showTape) { TapeInHandSheet() }
    }

    /// Narrow: art and song in the top row, then the waveform with skip either side
    /// across the whole width, then the times.
    private func stacked(_ size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                artButton(56)
                if deck.radio.isOn {
                    TunerDial(style: style).frame(maxWidth: .infinity)
                } else {
                    words.frame(maxWidth: .infinity, alignment: .leading)
                }
                FunctionSwitch(style: style)
                    .scaleEffect(0.85)
            }
            if !deck.radio.isOn {
                Spacer(minLength: 0)
                transport
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    /// Wide: the art the bar's full height at the left, the song and the waveform beside it.
    private func wide(_ size: CGSize) -> some View {
        HStack(spacing: 14) {
            artButton(max(44, size.height))
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    if deck.radio.isOn {
                        TunerDial(style: style).frame(maxWidth: .infinity)
                    } else {
                        words.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    FunctionSwitch(style: style)
                        .scaleEffect(0.85, anchor: .topTrailing)
                }
                Spacer(minLength: 4)
                if !deck.radio.isOn { transport }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(width: size.width, height: size.height)
    }

    /// Skip, the waveform and skip, with the times under the waveform's ends.
    private var transport: some View {
        VStack(spacing: 3) {
            HStack(spacing: 8) {
                SkipButton(delta: -1)
                WaveformScrubber(played: room?.onDarkSage)
                SkipButton(delta: 1)
            }
            .frame(height: 34)
            times
                .padding(.horizontal, 38)
        }
    }

    private func artButton(_ side: CGFloat) -> some View {
        Button {
            guard deck.tape != nil else { return }
            deck.fx.play(.click, gain: 0.6)
            showTape = true
        } label: {
            NowPlayingArt(side: side, corner: 8)
        }
        .buttonStyle(PressDim())
        .accessibilityLabel(deck.tape == nil ? "No tape" : "The tape in hand")
        .accessibilityHint(deck.tape == nil ? "" : "Shows the tape's songs, case and booklet")
    }

    private var words: some View {
        let ref = deck.currentTrackRef
        let title: String = {
            guard let tape = deck.tape else { return "No tape" }
            if let ref { return ref.title }
            return deck.isRunning ? "Blank tape" : "\(tape.title) · side \(deck.playingSide.letter)"
        }()
        let detail: String = {
            guard let tape = deck.tape else { return "Tap the art to pick one" }
            guard let ref else { return tape.artist }
            let who = ref.artist.isEmpty ? tape.artist : ref.artist
            return [who, "\(tape.title) · side \(deck.playingSide.letter)"].filter { !$0.isEmpty }.joined(separator: "  ·  ")
        }()
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if let i = deck.currentTrack {
                    Text("\(i + 1).")
                        .font(room?.numbers(14) ?? .custom(LabelFont.printBold, size: 16))
                        .foregroundStyle(room?.onDarkSage ?? Color(red: 1, green: 0.55, blue: 0.3))
                }
                Text(title)
                    .font(room?.windowText(17, bold: true) ?? .custom(LabelFont.printBold, size: 21))
                    .foregroundStyle(room?.onDark ?? .white.opacity(0.95))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text(detail)
                .font(room?.windowText(12.5) ?? .system(size: 12, weight: .medium))
                .foregroundStyle(room?.onDarkSecondary ?? .white.opacity(0.6))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var times: some View {
        if let i = deck.currentTrack, i < deck.sideDurations.count {
            let total = deck.sideDurations[i]
            let done = total * (deck.trackProgress ?? 0)
            HStack {
                Text(done.mmss).fixedSize()
                Spacer(minLength: 4)
                Text("-" + max(0, total - done).mmss).fixedSize()
            }
            .lineLimit(1)
            .font(room?.numbers(11) ?? .system(size: 11, weight: .semibold).monospacedDigit())
            .foregroundStyle(room?.onDarkSecondary ?? .white.opacity(0.5))
        } else {
            Color.clear.frame(height: 12)
        }
    }
}

/// A round skip key beside the waveform: back to the start of the song (or the one
/// before), or on to the next.
private struct SkipButton: View {
    let delta: Int
    @Environment(DeckController.self) var deck
    @State private var pressed = false

    var body: some View {
        Image(systemName: delta < 0 ? "backward.end.fill" : "forward.end.fill")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.white.opacity(0.85))
            .frame(width: 30, height: 30)
            .background(Circle().fill(Color.white.opacity(pressed ? 0.24 : 0.1)))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.14)))
            .scaleEffect(pressed ? 0.9 : 1)
            // The key stays 30 points; the place to press reaches the full 44.
            .contentShape(Circle().inset(by: -7))
            .onPress(down: {
                guard !pressed else { return }
                pressed = true
                deck.fx.play(.click)
                deck.skip(delta)
            }, up: { pressed = false })
            .animation(.spring(response: 0.12, dampingFraction: 0.6), value: pressed)
            .accessibilityElement()
            .accessibilityLabel(delta < 0 ? "Previous song" : "Next song")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { deck.skip(delta) }
    }
}

/// The song's waveform, played part lit, to drag or tap through like any music app's
/// scrubber. Songs read from a file show their own shape; a song streamed from the music
/// library shows an even, made-up one (its audio can't be read), so it still reads as
/// something to drag.
struct WaveformScrubber: View {
    /// The played part's colour where the room sets one; Spindle's orange otherwise.
    var played: Color? = nil
    @Environment(DeckController.self) var deck
    @Environment(AppSettings.self) var settings
    @State private var peaks: [Float] = []
    @State private var dragTo: Double?

    private static let bars = 72

    var body: some View {
        let ref = deck.currentTrackRef
        let canScrub = settings.scrubNowPlaying && deck.currentTrack != nil && !deck.radio.isOn
        let progress = dragTo ?? deck.trackProgress ?? 0
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let n = max(8, min(Self.bars, Int(w / 4)))
            let shape = Self.resample(peaks, to: n)
            let accent = played ?? Color(red: 1, green: 0.55, blue: 0.25)
            ZStack(alignment: .leading) {
                Canvas { ctx, size in
                    let step = size.width / CGFloat(n)
                    let bar = max(1.5, step * 0.58)
                    for i in 0..<n {
                        let v = CGFloat(shape[i])
                        let bh = max(2, v * size.height)
                        let r = CGRect(x: CGFloat(i) * step + (step - bar) / 2, y: (size.height - bh) / 2, width: bar, height: bh)
                        let played = (CGFloat(i) + 0.5) / CGFloat(n) <= CGFloat(progress)
                        ctx.fill(Path(roundedRect: r, cornerRadius: bar / 2),
                                 with: .color(played ? accent : Color.white.opacity(0.28)))
                    }
                }
                // Where the tape is in the song.
                Capsule()
                    .fill(Color.white)
                    .frame(width: 2, height: h)
                    .shadow(color: .black.opacity(0.5), radius: 1)
                    .offset(x: max(0, min(w - 2, CGFloat(progress) * w - 1)))
                    .opacity(deck.currentTrack == nil ? 0 : 1)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    guard canScrub else { return }
                    dragTo = min(1, max(0, Double(g.location.x / max(w, 1))))
                }
                .onEnded { _ in
                    guard canScrub, let f = dragTo else { dragTo = nil; return }
                    deck.fx.play(.click, gain: 0.5)
                    deck.scrub(to: f)
                    dragTo = nil
                })
        }
        .task(id: ref?.id) {
            peaks = []
            guard let ref else { return }
            if let name = ref.fileName {
                let url = deck.library.musicDir.appendingPathComponent(name)
                peaks = await Waveforms.shared.peaks(for: url)
            }
            if peaks.isEmpty { peaks = Waveforms.madeUp(seed: ref.id.uuidString) }
        }
        .accessibilityElement()
        .accessibilityLabel("Song position")
        .accessibilityValue("\(Int(progress * 100)) percent")
        .accessibilityAdjustableAction { dir in
            guard canScrub, let p = deck.trackProgress else { return }
            deck.scrub(to: p + (dir == .increment ? 0.1 : -0.1))
        }
    }

    /// Bins the peaks down (or across) to `n` bars, 0 to 1.
    static func resample(_ peaks: [Float], to n: Int) -> [Float] {
        guard !peaks.isEmpty else { return Array(repeating: 0.12, count: n) }
        return (0..<n).map { i in
            let a = i * peaks.count / n, b = max(a + 1, (i + 1) * peaks.count / n)
            return peaks[a..<min(b, peaks.count)].max() ?? 0
        }
    }
}

/// Song waveforms, read once from the file and kept while the app runs.
actor Waveforms {
    static let shared = Waveforms()
    private var cache: [String: [Float]] = [:]

    /// 160 peaks across the song, scaled so the loudest is 1. Empty if it can't be read.
    func peaks(for url: URL) async -> [Float] {
        if let hit = cache[url.path] { return hit }
        let result = await Task.detached(priority: .utility) { Self.read(url) }.value
        // A few hundred bytes a song; forget them all if a long session piles them up.
        if cache.count > 300 { cache.removeAll() }
        cache[url.path] = result
        return result
    }

    private static func read(_ url: URL, bins: Int = 160) -> [Float] {
        guard let file = try? AVAudioFile(forReading: url) else { return [] }
        let frames = file.length
        guard frames > 0 else { return [] }
        let format = file.processingFormat
        let chunk: AVAudioFrameCount = 32_768
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { return [] }
        var out = [Float](repeating: 0, count: bins)
        var at: AVAudioFramePosition = 0
        while at < frames {
            buffer.frameLength = 0
            do { try file.read(into: buffer, frameCount: chunk) } catch { break }
            let n = Int(buffer.frameLength)
            if n == 0 { break }
            if let ch = buffer.floatChannelData {
                let channels = Int(format.channelCount)
                // Every fourth sample is plenty for a picture of the song.
                var i = 0
                while i < n {
                    var v: Float = 0
                    for c in 0..<channels { v = max(v, abs(ch[c][i])) }
                    let bin = min(bins - 1, Int((at + AVAudioFramePosition(i)) * AVAudioFramePosition(bins) / frames))
                    if v > out[bin] { out[bin] = v }
                    i += 4
                }
            }
            at += AVAudioFramePosition(n)
        }
        let top = out.max() ?? 0
        guard top > 0 else { return [] }
        // A little floor so quiet passages still show, and a gentle curve so the shape reads.
        return out.map { 0.1 + 0.9 * sqrt($0 / top) }
    }

    /// An even, made-up shape for a song whose audio can't be read, the same every time.
    static func madeUp(seed: String) -> [Float] {
        var h: UInt64 = 1469598103934665603
        for b in seed.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return (0..<160).map { i in
            h = h &* 6364136223846793005 &+ 1442695040888963407
            let noise = Float(h >> 40) / Float(1 << 24)
            let swell = 0.55 + 0.25 * sin(Float(i) / 9)
            return min(1, max(0.12, swell + (noise - 0.5) * 0.5))
        }
    }
}

/// The album art for what's playing: the tape's cover, or the song's own art from the
/// music library, or a plain placeholder. Used on the expanded bar and on the Now
/// Playing key in the side drawer.
struct NowPlayingArt: View {
    let side: CGFloat
    var corner: CGFloat = 6
    @Environment(DeckController.self) var deck
    @State private var songArt: UIImage?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        Group {
            if let img = songArt ?? deck.library.artwork(for: deck.tape) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [Color(white: 0.3), Color(white: 0.16)], startPoint: .top, endPoint: .bottom)
                    Image(systemName: deck.radio.isOn ? "dot.radiowaves.left.and.right" : "music.note")
                        .font(.system(size: side * 0.38, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
        .task(id: deck.currentTrackRef?.id) {
            songArt = nil
            guard deck.library.artwork(for: deck.tape) == nil,
                  let pid = deck.currentTrackRef?.persistentID,
                  MPMediaLibrary.authorizationStatus() == .authorized else { return }
            let q = MPMediaQuery.songs()
            q.addFilterPredicate(MPMediaPropertyPredicate(value: NSNumber(value: pid), forProperty: MPMediaItemPropertyPersistentID))
            songArt = q.items?.first?.artwork?.image(at: CGSize(width: 300, height: 300))
        }
        .accessibilityHidden(true)
    }
}
