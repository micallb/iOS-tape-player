import SwiftUI
import UIKit

/// The few symbols that say what a tape needs to play, the same everywhere.
enum AvailabilitySymbol {
    /// Audio files Spindle keeps on the phone.
    static let local = "internaldrive"
    /// Apple Music songs downloaded to the phone: they play offline.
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
    /// The small marks for a tape, in order: what's on the phone, then what streams.
    func symbols(offline: Bool) -> [String] {
        var out: [String] = []
        if offline && !playsOffline { out.append(AvailabilitySymbol.unavailable) }
        if hasLocalAudio { out.append(AvailabilitySymbol.local) }
        if inLibrary { out.append(AvailabilitySymbol.library) }
        if hasMusic && !unknown {
            if playsOffline {
                out.append(AvailabilitySymbol.downloaded)
            } else if !(offline && out.first == AvailabilitySymbol.unavailable) {
                out.append(AvailabilitySymbol.streams)
            }
        }
        return out
    }

    /// One short line for a tape's details: where its audio is, and whether it plays offline.
    func summary(podcast: Bool, offline: Bool) -> String {
        var parts: [String] = []
        if files > 0 {
            if filesMissing == files {
                parts.append(files == 1 ? "Its audio file is missing" : "Its audio files are missing")
            } else if filesMissing > 0 {
                parts.append("\(filesMissing) of \(files) files are missing")
            } else if !hasMusic {
                parts.append(podcast ? "Episode saved on this iPhone" : "Audio files on this iPhone")
            } else {
                parts.append("\(files) file\(files == 1 ? "" : "s") on this iPhone")
            }
        }
        if hasMusic {
            if unknown {
                parts.append("Apple Music · allow library access to check it plays offline")
            } else {
                if inLibrary {
                    parts.append("In your library")
                } else if music.inLibrary > 0 {
                    parts.append("\(music.inLibrary) of \(music.total) songs in your library")
                } else {
                    parts.append("Not in your library")
                }
                if playsOffline {
                    parts.append("downloaded")
                } else if music.downloaded > 0 {
                    parts.append("\(needsConnection) of \(music.total) songs need a connection")
                } else {
                    parts.append(offline ? "streams only" : "streams · needs a connection")
                }
            }
        }
        if playsOffline && filesMissing == 0 && (files > 0 || hasMusic) { parts.append("plays offline") }
        var line = parts.joined(separator: " · ")
        if offline && !playsOffline {
            line = "Offline · " + (line.isEmpty ? "needs a connection" : line)
        }
        return line
    }
}

/// Small monochrome marks beside a tape in the list.
struct AvailabilityGlyphs: View {
    let tape: Tape

    var body: some View {
        let store = Availability.shared
        let offline = !store.online
        if let a = store.status(of: tape) {
            let symbols = a.symbols(offline: offline)
            if !symbols.isEmpty {
                HStack(spacing: 5) {
                    ForEach(symbols, id: \.self) { s in
                        Image(systemName: s)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(s == AvailabilitySymbol.unavailable ? 0.9 : 0.45))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(a.summary(podcast: tape.podcast != nil, offline: offline))
            }
        } else if offline && OfflineMusic.applies(to: tape) {
            Image(systemName: AvailabilitySymbol.unavailable)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .accessibilityLabel("Offline · needs a connection")
        }
    }
}

/// On the selected tape's details: what it needs to play, in a line, with what to do
/// about it when its Apple Music songs aren't on the phone yet. (This grew out of the
/// Apple Music offline badge, and keeps its two buttons.)
struct AvailabilityDetails: View {
    let tape: Tape
    @Environment(\.scenePhase) private var phase
    @State private var working = false

    var body: some View {
        let store = Availability.shared
        let offline = !store.online
        Group {
            if let a = store.status(of: tape), a.files > 0 || a.hasMusic {
                HStack(spacing: 7) {
                    HStack(spacing: 4) {
                        ForEach(a.symbols(offline: offline), id: \.self) { s in
                            Image(systemName: s)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white.opacity(s == AvailabilitySymbol.unavailable ? 0.9 : 0.6))
                        }
                    }
                    .accessibilityHidden(true)
                    Text(a.summary(podcast: tape.podcast != nil, offline: offline))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .multilineTextAlignment(.leading)
                    // Both need the internet: offered only while online.
                    if a.hasMusic && !a.playsOffline && !offline {
                        if a.music.notInLibrary > 0 && tape.allTracks.contains(where: { $0.storeID != nil }) {
                            Button {
                                act { _ = await OfflineMusic.keep(tape) }
                            } label: { Text("Add to library") }
                        } else {
                            Button {
                                act { await OfflineMusic.openInMusic(tape) }
                            } label: { Text("Download in Music") }
                        }
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .tint(.white)
                .disabled(working)
                .accessibilityElement(children: .combine)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: store.status(of: tape))
        .animation(.easeInOut(duration: 0.25), value: offline)
        .onAppear { if store.status(of: tape) == nil { store.refresh() } }
        .onChange(of: phase) { _, p in if p == .active { store.refresh() } }
        // While songs are coming down, keep the count moving.
        .task(id: store.status(of: tape).map { $0.hasMusic && !$0.playsOffline && !offline } == true ? tape.id : nil) {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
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
