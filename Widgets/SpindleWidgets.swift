import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct SpindleWidgets: WidgetBundle {
    var body: some Widget {
        TapeLiveActivity()
    }
}

struct TapeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TapeActivityAttributes.self) { context in
            LockScreenDeck(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(Color(hex: context.attributes.bodyHex))
                .activitySystemActionForegroundColor(context.attributes.darkBody ? .white : .black)
        } dynamicIsland: { context in
            let a = context.attributes, s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    MiniCassette(state: s, accent: Color(hex: a.accentHex))
                        .frame(width: 92, height: 58)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("SIDE \(s.side)").font(.system(size: 11, weight: .heavy)).foregroundStyle(Color(hex: a.accentHex))
                        if s.playing, let end = s.songEnd {
                            Text(timerInterval: Date.now...max(Date.now, end), countsDown: true)
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.7))
                                .multilineTextAlignment(.trailing)
                                .frame(width: 52)
                        }
                    }
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 1) {
                        Text(s.song).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Text(s.tapeTitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        SongProgress(state: s, tint: Color(hex: a.accentHex), track: .white.opacity(0.2))
                        KeyRow(state: s, keyColor: Color(hex: a.keyHex), compact: true)
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                MiniReels(playing: s.playing)
                    .frame(width: 30, height: 14)
            } compactTrailing: {
                Image(systemName: s.playing ? "speaker.wave.2.fill" : "pause.fill")
                    .foregroundStyle(Color(hex: a.accentHex))
            } minimal: {
                MiniReels(playing: s.playing).frame(width: 20, height: 10)
            }
            .keylineTint(Color(hex: a.accentHex))
        }
    }
}

// MARK: - Lock Screen

/// A slice of the player's face: the cassette in its window, the song, and real keys.
private struct LockScreenDeck: View {
    let attributes: TapeActivityAttributes
    let state: TapeActivityAttributes.ContentState

    var body: some View {
        let ink: Color = attributes.darkBody ? .white : .black
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.85))
                MiniCassette(state: state, accent: Color(hex: attributes.accentHex))
                    .padding(7)
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [.white.opacity(0.14), .clear, .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .frame(width: 128, height: 88)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text("SPINDLE").font(.system(size: 10, weight: .black)).tracking(3)
                    Text(attributes.playerName.uppercased()).font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(Color(hex: attributes.accentHex))
                    Spacer()
                    Text("SIDE \(state.side)").font(.system(size: 9, weight: .heavy)).tracking(1)
                }
                .foregroundStyle(ink.opacity(0.7))
                Text(state.song).font(.system(size: 15, weight: .semibold)).lineLimit(1).foregroundStyle(ink)
                Text([state.artist, state.tapeTitle].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 11)).lineLimit(1).foregroundStyle(ink.opacity(0.65))
                SongProgress(state: state, tint: Color(hex: attributes.accentHex), track: ink.opacity(0.15))
                KeyRow(state: state, keyColor: Color(hex: attributes.keyHex), compact: false)
            }
        }
        .padding(14)
        .background(
            ZStack {
                Color(hex: attributes.bodyHex)
                LinearGradient(colors: [.white.opacity(0.16), .clear, .black.opacity(0.18)], startPoint: .top, endPoint: .bottom)
                BrushLines().opacity(0.35)
            }
        )
    }
}

private struct SongProgress: View {
    let state: TapeActivityAttributes.ContentState
    let tint: Color
    let track: Color

    var body: some View {
        Group {
            if state.playing, let start = state.songStart, let end = state.songEnd, end > start {
                ProgressView(timerInterval: start...end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
            } else {
                ProgressView(value: min(1, max(0, state.progress)))
            }
        }
        .progressViewStyle(.linear)
        .tint(tint)
        .background(Capsule().fill(track).frame(height: 3))
    }
}

/// Transport keys that work from the Lock Screen.
private struct KeyRow: View {
    let state: TapeActivityAttributes.ContentState
    let keyColor: Color
    let compact: Bool

    var body: some View {
        HStack(spacing: compact ? 10 : 6) {
            key("backward.end.fill", "prev", "Previous song")
            key(state.playing ? "pause.fill" : "play.fill", "toggle", state.playing ? "Pause" : "Play")
            key("forward.end.fill", "next", "Next song")
            key("arrow.triangle.2.circlepath", "flip", "Turn the tape over")
        }
    }

    private func key(_ symbol: String, _ action: String, _ label: String) -> some View {
        Button(intent: TapeControlIntent(action)) {
            Image(systemName: symbol)
                .font(.system(size: compact ? 15 : 14, weight: .black))
                .foregroundStyle(keyColor.luminanceIsDark ? Color.white.opacity(0.9) : Color.black.opacity(0.75))
                .frame(maxWidth: .infinity)
                .frame(height: compact ? 34 : 30)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(LinearGradient(colors: [keyColor.opacity(1), keyColor.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .black.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                        .shadow(color: .black.opacity(0.4), radius: 2, y: 2)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A small drawn cassette: shell, label, window and packs sized by progress.
private struct MiniCassette: View {
    let state: TapeActivityAttributes.ContentState
    let accent: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let k = w / 100.4
            let p = min(1, max(0, state.progress))
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 3 * k).fill(Color(hex: state.shellHex))
                RoundedRectangle(cornerRadius: 2 * k).fill(Color(hex: state.labelHex))
                    .frame(width: 82 * k, height: 41 * k).offset(x: 9 * k, y: 4.4 * k)
                Text(state.tapeTitle)
                    .font(.system(size: max(6, 5 * k), weight: .bold))
                    .foregroundStyle(Color(hex: state.inkHex))
                    .lineLimit(1)
                    .frame(width: 70 * k)
                    .offset(x: 15 * k, y: 7 * k)
                RoundedRectangle(cornerRadius: 7 * k).fill(Color(white: 0.06))
                    .frame(width: 50 * k, height: 14 * k).offset(x: 25 * k, y: 20.6 * k)
                reel(center: CGPoint(x: 28.95 * k, y: 27.6 * k), radius: (11 + 6 * (1 - p)) * k * 0.62, k: k)
                reel(center: CGPoint(x: 71.45 * k, y: 27.6 * k), radius: (11 + 6 * p) * k * 0.62, k: k)
                Text(state.side).font(.system(size: max(7, 7 * k), weight: .black))
                    .foregroundStyle(accent)
                    .offset(x: 13 * k, y: 23 * k)
            }
            .frame(width: w, height: h)
        }
    }

    private func reel(center: CGPoint, radius: CGFloat, k: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color(red: 0.16, green: 0.12, blue: 0.1)).frame(width: radius * 2, height: radius * 2)
            Circle().fill(Color(white: 0.92)).frame(width: 9 * k, height: 9 * k)
            Circle().fill(Color(white: 0.12)).frame(width: 4.4 * k, height: 4.4 * k)
        }
        .position(center)
    }
}

/// Two little reels for the compact Dynamic Island.
private struct MiniReels: View {
    let playing: Bool
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<2, id: \.self) { _ in
                ZStack {
                    Circle().fill(Color(white: 0.9))
                    Circle().fill(Color(white: 0.15)).padding(3)
                    Image(systemName: "asterisk").font(.system(size: 6, weight: .black)).foregroundStyle(Color(white: 0.9))
                }
            }
        }
        .opacity(playing ? 1 : 0.6)
    }
}

private struct BrushLines: View {
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            var i = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.5)),
                         with: .color(i % 3 == 0 ? .white.opacity(0.12) : .black.opacity(0.06)))
                y += 1.6
                i += 1
            }
        }
    }
}

private extension Color {
    var luminanceIsDark: Bool {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.5
    }
}
