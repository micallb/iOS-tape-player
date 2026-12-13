import SwiftUI

/// The face of the player. It fills whatever it is given: the whole cover screen when
/// the Duo is folded (the phone *is* the Walkman), or one half of the inner screen.
/// The cassette window turns the tape upright when the space is tall, like a real
/// vertical-loading portable.
struct WalkmanFace: View {
    /// Full-bleed (cover screen) or a free-standing device (inner screen).
    var fullBleed: Bool
    var showTapes: (() -> Void)? = nil
    var showSettings: () -> Void = {}

    var body: some View {
        ZStack {
            DeckHousing(cornerRadius: fullBleed ? 0 : 30)
                .ignoresSafeArea()
            if !fullBleed { corners }
            VStack(spacing: 12) {
                FaceHeader(showTapes: showTapes, showSettings: showSettings)
                HStack(spacing: 10) {
                    CassetteWindow(onEmptyTap: showTapes ?? {})
                    VStack(spacing: 6) {
                        Engraved(text: "VOL", size: 7, tracking: 1)
                        VolumeWheel().frame(width: 18)
                        Engraved(text: "MAX", size: 6, tracking: 0.8)
                    }
                    .frame(maxHeight: 190)
                }
                TrackStrip()
                TransportKeys()
                    .frame(height: 76)
            }
            .padding(.horizontal, fullBleed ? 16 : 22)
            .padding(.top, fullBleed ? 6 : 22)
            .padding(.bottom, fullBleed ? 6 : 20)
        }
    }

    private var corners: some View {
        VStack {
            HStack { Screw(angle: 12); Spacer(); Screw(angle: 70) }
            Spacer()
            HStack { Screw(angle: 40); Spacer(); Screw(angle: 101) }
        }
        .padding(11)
        .allowsHitTesting(false)
    }
}

private struct FaceHeader: View {
    let showTapes: (() -> Void)?
    let showSettings: () -> Void
    @Environment(DeckController.self) var deck
    @Environment(AppSettings.self) var settings

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Engraved(text: "SPINDLE", size: 18, weight: .black, tracking: 5)
                HStack(spacing: 6) {
                    Engraved(text: "STEREO CASSETTE PLAYER", size: 6.5, weight: .semibold, tracking: 1.2)
                    LED(on: deck.isRunning, color: Color(red: 1, green: 0.28, blue: 0.18), size: 5)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Engraved(text: "AUTO REVERSE", size: 6, weight: .heavy, tracking: 1)
                HStack(spacing: 5) {
                    Image(systemName: "arrowtriangle.left.fill")
                        .foregroundStyle(deck.hasTape && deck.direction == .reverse ? Color(red: 1, green: 0.35, blue: 0.2) : settings.finish.engraving.opacity(0.35))
                    Image(systemName: "arrowtriangle.right.fill")
                        .foregroundStyle(deck.hasTape && deck.direction == .forward ? Color(red: 1, green: 0.35, blue: 0.2) : settings.finish.engraving.opacity(0.35))
                }
                .font(.system(size: 8))
            }
            if let showTapes {
                EngravedButton(symbol: "square.stack.3d.down.right", label: "Tapes", action: showTapes)
            }
            EngravedButton(symbol: "slider.horizontal.3", label: "Settings", action: showSettings)
        }
        .padding(.horizontal, 6)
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
            return deck.isRunning ? "· · · blank tape · · ·" : "\(tape.title) · side \(deck.playingSide.letter)"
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
