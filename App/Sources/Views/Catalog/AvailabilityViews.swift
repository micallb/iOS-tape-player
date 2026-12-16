import SwiftUI
import UIKit

/// The few symbols that say what a tape needs to play, the same everywhere.
enum AvailabilitySymbol {
    /// On the phone: plays offline.
    static let downloaded = "arrow.down.circle"
    /// In your Apple Music library.
    static let library = "music.note.house"
    /// Needs a connection to stream.
    static let streams = "icloud"
    /// Can't play right now, for want of a connection.
    static let unavailable = "icloud.slash"
    /// The phone is offline.
    static let offline = "wifi.slash"
}

// MARK: - The phone is offline

/// A small, dim mark that the phone is offline, in the player's header and over the
/// tapes on the cover screen. It comes and goes with the connection, without a sound
/// or a banner.
struct OfflineIndicator: View {
    var body: some View {
        let offline = !Availability.shared.online
        Group {
            if offline {
                HStack(spacing: 4) {
                    Image(systemName: AvailabilitySymbol.offline)
                        .font(.system(size: 9, weight: .bold))
                    Text("OFFLINE")
                        .font(.system(size: 8, weight: .heavy, design: .monospaced))
                        .tracking(1.4)
                        .fixedSize()
                }
                .foregroundStyle(.white.opacity(0.62))
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(.black.opacity(0.35)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.6))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Offline")
                .accessibilityHint("Tapes that need a connection are dimmed")
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: offline)
    }
}

// MARK: - A tape that can't play right now

/// The cloud-off mark on a tape that needs a connection while the phone is offline.
struct OfflineMark: View {
    let size: CGFloat
    var body: some View {
        Image(systemName: AvailabilitySymbol.unavailable)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.white.opacity(0.95))
            .padding(size * 0.38)
            .background(Circle().fill(.black.opacity(0.6)))
            .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 0.6))
            .accessibilityHidden(true)
    }

    /// The same mark as a picture, for the 3D crate.
    static let image: UIImage = {
        let side: CGFloat = 96
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
            let disc = CGRect(x: 2, y: 2, width: side - 4, height: side - 4)
            UIColor.black.withAlphaComponent(0.6).setFill()
            UIBezierPath(ovalIn: disc).fill()
            UIColor.white.withAlphaComponent(0.18).setStroke()
            let ring = UIBezierPath(ovalIn: disc.insetBy(dx: 1, dy: 1))
            ring.lineWidth = 2
            ring.stroke()
            let config = UIImage.SymbolConfiguration(pointSize: side * 0.42, weight: .semibold)
            if let symbol = UIImage(systemName: AvailabilitySymbol.unavailable, withConfiguration: config)?
                .withTintColor(.white.withAlphaComponent(0.95), renderingMode: .alwaysOriginal) {
                let s = symbol.size
                symbol.draw(in: CGRect(x: (side - s.width) / 2, y: (side - s.height) / 2, width: s.width, height: s.height))
            }
        }
    }()
}

extension View {
    /// Dimmed to half, under a faint charcoal veil, with the cloud-off mark: the tape
    /// can't play until the connection is back. Its artwork is left as it is, and it can
    /// still be picked, to see why.
    func unavailableTape(_ unavailable: Bool, cornerRadius: CGFloat = 4, mark: CGFloat = 13,
                         alignment: Alignment = .topTrailing, inset: EdgeInsets = EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)) -> some View {
        modifier(UnavailableTape(unavailable: unavailable, cornerRadius: cornerRadius, mark: mark, alignment: alignment, inset: inset))
    }
}

private struct UnavailableTape: ViewModifier {
    let unavailable: Bool
    let cornerRadius: CGFloat
    let mark: CGFloat
    let alignment: Alignment
    let inset: EdgeInsets

    /// Charcoal, a touch warm, like the shadow in the crate.
    static let veil = Color(red: 0.12, green: 0.12, blue: 0.125)

    func body(content: Content) -> some View {
        content
            .opacity(unavailable ? 0.5 : 1)
            .overlay {
                if unavailable {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Self.veil.opacity(0.4))
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .overlay(alignment: alignment) {
                if unavailable {
                    OfflineMark(size: mark)
                        .padding(inset)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: unavailable)
    }
}

// MARK: - What a tape needs

extension TapeAvailability {
    /// Every song on it is on the phone and plays with no connection: files Spindle
    /// keeps, or Apple Music songs downloaded.
    var availableOffline: Bool { playsOffline && filesMissing == 0 && (files > 0 || hasMusic) }

    /// The small marks for a tape, only for what could be checked: in the library,
    /// on the phone, streams, or can't play while offline.
    func symbols(offline: Bool) -> [String] {
        var out: [String] = []
        if inLibrary { out.append(AvailabilitySymbol.library) }
        if availableOffline { out.append(AvailabilitySymbol.downloaded) }
        if hasMusic && !playsOffline {
            if offline {
                out.append(AvailabilitySymbol.unavailable)
            } else if !unknown {
                out.append(AvailabilitySymbol.streams)
            }
        }
        return out
    }

    /// What a mark means for this tape, in a few words.
    func meaning(of symbol: String, podcast: Bool) -> String {
        switch symbol {
        case AvailabilitySymbol.library:
            return "In your Apple Music library"
        case AvailabilitySymbol.downloaded:
            if hasMusic && files == 0 { return "Downloaded to this iPhone · plays offline" }
            return podcast ? "Episode saved on this iPhone · plays offline" : "Saved on this iPhone · plays offline"
        case AvailabilitySymbol.streams:
            if music.downloaded > 0 {
                return "\(needsConnection) of \(music.total) songs aren't downloaded · they stream, so they need a connection"
            }
            return "Streams from Apple Music · needs a connection"
        case AvailabilitySymbol.unavailable:
            return "Offline · won't play until you're connected"
        default:
            return ""
        }
    }

    /// Why it can't play now, for the Offline button.
    var offlineReason: String {
        if unknown {
            return "Spindle can't check whether this tape's songs are downloaded, so it needs a connection to play. Allowing Spindle into Media & Apple Music in Settings lets it check."
        }
        if music.downloaded > 0 {
            return "\(needsConnection) of \(music.total) songs on this tape aren't downloaded to this iPhone, so it needs a connection to play. Download them in Apple Music to play it offline."
        }
        return "This tape streams from Apple Music, so it needs a connection to play. Add its songs to your library and download them in Apple Music to play it offline."
    }
}

/// The tape's marks, small and monochrome, in line with its details. Tapping them
/// says what they mean, with what can be done about it.
struct AvailabilityIcons: View {
    let tape: Tape
    var size: CGFloat = 11
    @State private var showing = false

    var body: some View {
        let store = Availability.shared
        let offline = !store.online
        let status = store.status(of: tape)
        let symbols = status?.symbols(offline: offline)
            ?? (store.isUnavailable(tape) ? [AvailabilitySymbol.unavailable] : [])
        if !symbols.isEmpty {
            Button { showing = true } label: {
                HStack(spacing: size * 0.4) {
                    ForEach(symbols, id: \.self) { s in
                        Image(systemName: s).font(.system(size: size, weight: .semibold))
                    }
                }
                // A comfortable target, though the marks are small.
                .padding(.vertical, 6)
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.white.opacity(0.6))
            .fixedSize()
            .accessibilityLabel(symbols.compactMap { s in status?.meaning(of: s, podcast: tape.podcast != nil) }
                .joined(separator: ". ").ifEmpty("Offline · won't play until you're connected"))
            .accessibilityHint("Shows what these mean")
            .popover(isPresented: $showing) {
                AvailabilityExplainer(tape: tape)
                    .presentationCompactAdaptation(.popover)
            }
        }
    }
}

private extension String {
    func ifEmpty(_ other: String) -> String { isEmpty ? other : self }
}

/// What each of a tape's marks means, and what can be done: add its songs to your
/// library, or download them in the Music app.
private struct AvailabilityExplainer: View {
    let tape: Tape
    @State private var working = false

    var body: some View {
        let store = Availability.shared
        let offline = !store.online
        VStack(alignment: .leading, spacing: 10) {
            if let a = store.status(of: tape) {
                ForEach(a.symbols(offline: offline), id: \.self) { s in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: s)
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 20)
                            .accessibilityHidden(true)
                        Text(a.meaning(of: s, podcast: tape.podcast != nil))
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                // Both need the internet: offered only while online.
                if a.hasMusic && !a.playsOffline && !a.unknown && !offline {
                    if a.music.notInLibrary > 0 && tape.allTracks.contains(where: { $0.storeID != nil }) {
                        Button {
                            act { _ = await OfflineMusic.keep(tape) }
                        } label: { Label("Add to library", systemImage: "plus.circle") }
                    } else {
                        Button {
                            act { await OfflineMusic.openInMusic(tape) }
                        } label: { Label("Download in Music", systemImage: AvailabilitySymbol.downloaded) }
                    }
                }
            } else {
                Text("Offline · won't play until you're connected").font(.subheadline)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .disabled(working)
        .padding(16)
        .frame(maxWidth: 300, alignment: .leading)
        // While songs are coming down, keep the marks up to date.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                if Task.isCancelled { break }
                store.refresh()
            }
        }
    }

    private func act(_ work: @escaping () async -> Void) {
        working = true
        Task { @MainActor in
            await work()
            Availability.shared.refresh()
            working = false
        }
    }
}

/// In place of the orange Play button while the tape can't play offline: muted, and
/// tapping it says why.
struct OfflinePlayButton: View {
    let tape: Tape
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label("Offline", systemImage: AvailabilitySymbol.unavailable)
        }
        .buttonStyle(.bordered)
        .tint(.gray)
        .accessibilityHint("Explains why this tape can't play right now")
        .popover(isPresented: $showing) {
            let a = Availability.shared.status(of: tape)
            VStack(alignment: .leading, spacing: 8) {
                Label("Can't play offline", systemImage: AvailabilitySymbol.unavailable)
                    .font(.headline)
                Text(a?.offlineReason ?? "This tape needs a connection to play.")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: 300, alignment: .leading)
            .presentationCompactAdaptation(.popover)
        }
    }
}
