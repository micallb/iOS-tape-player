import SwiftUI

/// The whole player. `.portrait` is the pocket player for the Duo's cover screen
/// (or any iPhone); `.landscape` is the wide face used in the studio layout.
struct DeckFace: View {
    enum Layout { case portrait, landscape }
    let layout: Layout
    var showShelf: () -> Void = {}
    var showSettings: () -> Void = {}

    var body: some View {
        ZStack {
            DeckHousing(cornerRadius: layout == .portrait ? 38 : 30)
            corners
            switch layout {
            case .portrait: portrait
            case .landscape: landscape
            }
        }
    }

    private var corners: some View {
        VStack {
            HStack { Screw(angle: 12); Spacer(); Screw(angle: 70) }
            Spacer()
            HStack { Screw(angle: 40); Spacer(); Screw(angle: 101) }
        }
        .padding(13)
        .allowsHitTesting(false)
    }

    private var portrait: some View {
        VStack(spacing: 12) {
            DeckHeader(showShelf: showShelf, showSettings: showSettings)
            HStack(alignment: .center, spacing: 10) {
                CassetteBay(onEmptyTap: showShelf)
                VolumeWheel()
                    .frame(width: 20)
                    .padding(.vertical, 30)
            }
            .layoutPriority(1)
            HStack(spacing: 10) {
                VUMeter(channel: "L")
                VStack(spacing: 6) {
                    TapeCounter()
                    StatusLights()
                }
                VUMeter(channel: "R")
            }
            .frame(height: 66)
            TrackStrip()
            TransportKeys()
                .frame(height: 82)
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 24)
    }

    private var landscape: some View {
        VStack(spacing: 12) {
            DeckHeader(showShelf: showShelf, showSettings: showSettings)
            HStack(spacing: 16) {
                CassetteBay(onEmptyTap: showShelf)
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        VUMeter(channel: "L")
                        VUMeter(channel: "R")
                    }
                    .frame(height: 74)
                    HStack {
                        TapeCounter()
                        Spacer()
                        StatusLights()
                    }
                    TrackStrip()
                    Spacer(minLength: 0)
                    HStack(spacing: 10) {
                        Engraved(text: "VOLUME", size: 8)
                            .rotationEffect(.degrees(-90))
                            .fixedSize()
                            .frame(width: 12)
                        VolumeWheel().frame(width: 20, height: 70)
                        Spacer()
                    }
                }
                .frame(maxWidth: 300)
            }
            TransportKeys()
                .frame(height: 78)
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 22)
    }
}

private struct DeckHeader: View {
    let showShelf: () -> Void
    let showSettings: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Engraved(text: "SPINDLE", size: 17, weight: .black, tracking: 5)
                Engraved(text: "SP-1  STEREO CASSETTE PLAYER", size: 6.5, weight: .semibold, tracking: 1.2)
            }
            Spacer()
            EngravedButton(symbol: "square.stack.3d.down.right", label: "Tape shelf", action: showShelf)
            EngravedButton(symbol: "slider.horizontal.3", label: "Settings", action: showSettings)
        }
        .padding(.horizontal, 14)
    }
}

struct EngravedButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    @Environment(AppSettings.self) var settings

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(settings.finish.engraving)
                .frame(width: 34, height: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.12)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(LinearGradient(colors: [.black.opacity(0.35), .white.opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct StatusLights: View {
    @Environment(DeckController.self) var deck

    var body: some View {
        HStack(spacing: 8) {
            VStack(spacing: 2) {
                LED(on: deck.isRunning, color: Color(red: 0.25, green: 1, blue: 0.4), size: 6)
                Engraved(text: "RUN", size: 5.5, tracking: 0.6)
            }
            VStack(spacing: 2) {
                LED(on: deck.hasTape && deck.tape?.tapeType != .normal, color: Color(red: 1, green: 0.7, blue: 0.2), size: 6)
                Engraved(text: deck.tape?.tapeType == .metal ? "METAL" : "CrO₂", size: 5.5, tracking: 0.6)
            }
            VStack(spacing: 2) {
                LED(on: deck.hasTape && deck.direction == .reverse, color: Color(red: 1, green: 0.3, blue: 0.2), size: 6)
                Engraved(text: "REV", size: 5.5, tracking: 0.6)
            }
        }
    }
}

/// A strip of masking tape on the deck where the current song is pencilled in.
struct TrackStrip: View {
    var onTap: (() -> Void)? = nil
    @Environment(DeckController.self) var deck

    var body: some View {
        let ink = deck.tape?.ink ?? .ballpoint
        let text: String = {
            guard let tape = deck.tape else { return "no tape — tap the shelf" }
            if let t = deck.currentTrackRef {
                return "\(t.title)" + (t.artist.isEmpty || t.artist == tape.artist ? "" : " — \(t.artist)")
            }
            return deck.positionInSide < 1 ? "\(tape.title) · side \(deck.playingSide.letter)" : "· · · blank tape · · ·"
        }()
        HStack(spacing: 8) {
            Text(deck.currentTrack.map { "\($0 + 1)." } ?? "")
                .font(ink.font(14))
                .foregroundStyle(ink.color.opacity(0.7))
            Text(text)
                .font(ink.font(16))
                .foregroundStyle(ink.color.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            Button { deck.skip(-1) } label: {
                Image(systemName: "backward.end.fill").font(.system(size: 12, weight: .bold))
            }
            .accessibilityLabel("Previous song")
            Button { deck.skip(1) } label: {
                Image(systemName: "forward.end.fill").font(.system(size: 12, weight: .bold))
            }
            .accessibilityLabel("Next song")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.black.opacity(0.55))
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(
            Rectangle()
                .fill(Color(red: 0.93, green: 0.88, blue: 0.74))
                .grain(0.18, blend: .multiply)
                .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
        )
        .rotationEffect(.degrees(-0.4))
        .contentShape(Rectangle())
        .onTapGesture { onTap?() }
    }
}
