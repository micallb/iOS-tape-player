import SwiftUI

/// The part of a tape the editor's preview shows.
enum LookPart: String, CaseIterable, Identifiable {
    case cassette, label, window, cover, inside, spine, caseTray
    var id: String { rawValue }

    var name: String {
        switch self {
        case .cassette: "Cassette"
        case .label: "Label"
        case .window: "Window"
        case .cover: "Cover"
        case .inside: "J-card inside"
        case .spine: "Spine"
        case .caseTray: "Case"
        }
    }

    var symbol: String {
        switch self {
        case .cassette: "recordingtape"
        case .label: "tag"
        case .window: "circle.dotted.circle"
        case .cover: "photo"
        case .inside: "list.bullet.rectangle"
        case .spine: "rectangle.portrait.split.2x1"
        case .caseTray: "shippingbox"
        }
    }

    /// The part that best shows a change from `old` to `new`, and what changed, in words.
    static func changed(from old: Tape, to new: Tape) -> (LookPart, String)? {
        let a = old.studioLook, b = new.studioLook
        if a.labelPaper != b.labelPaper { return (.label, "Label paper") }
        if a.lettering != b.lettering { return (.label, "Lettering colour") }
        if old.title != new.title || old.artist != new.artist { return (.label, "Label") }
        if old.ink != new.ink { return (.label, "Lettering") }
        if old.label != new.label { return (.label, "Label design") }
        if old.hubs != new.hubs { return (.window, "Hubs") }
        if a.ribbon != b.ribbon { return (.window, "Tape colour") }
        if a.windowFrame != b.windowFrame { return (.window, "Window frame") }
        if a.screws != b.screws { return (.cassette, "Screws") }
        if old.shell != new.shell { return (.cassette, "Shell") }
        if a.typeName != b.typeName { return (.cassette, "Formulation name") }
        if old.artworkFile != new.artworkFile { return (.cover, "Cover") }
        if a.jcardAccent != b.jcardAccent { return (.inside, "J-card accent") }
        if a.inside != b.inside { return (.inside, "J-card layout") }
        if a.dedication != b.dedication { return (.inside, "Dedication") }
        if old.jcard != new.jcard { return (.cover, "J-card") }
        if a.spineText != b.spineText || a.spineColor != b.spineColor { return (.spine, "Spine") }
        if a.tray != b.tray || a.trayColor != b.trayColor { return (.caseTray, "Case tray") }
        return nil
    }
}

/// The tape as it's being dressed, pinned above the editor: whichever part you're
/// changing, shown big, with what just changed outlined and named. Pick a part from the
/// strip to look at it; changing something brings its part up by itself.
struct LookPreview: View {
    let tape: Tape
    @Binding var part: LookPart
    /// What just changed, shown for a moment; nil when nothing has.
    let changed: String?
    @State private var side: Side = .a
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                stage
                    .id(part)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                // What just changed: the stage outlined, and its name.
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 2.5)
                    .opacity(changed == nil ? 0 : 1)
                    .allowsHitTesting(false)
                if let changed {
                    Text(changed)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color.accentColor))
                        .foregroundStyle(.white)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, 8)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            .frame(height: 210)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: part)
            .animation(.easeInOut(duration: 0.2), value: changed)
            parts
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background {
            Color(white: 0.1)
                .overlay(alignment: .bottom) { Divider() }
                .ignoresSafeArea(edges: .top)
        }
    }

    /// The parts to look at, as a strip of chips.
    private var parts: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(LookPart.allCases) { p in
                        Button {
                            withAnimation { part = p }
                        } label: {
                            Label(p.name, systemImage: p.symbol)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Capsule().fill(p == part ? Color.white : Color.white.opacity(0.1)))
                                .foregroundStyle(p == part ? Color.black : Color.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                        .id(p)
                        .accessibilityAddTraits(p == part ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 4)
            }
            .onChange(of: part) { _, p in withAnimation { proxy.scrollTo(p, anchor: .center) } }
        }
    }

    @ViewBuilder private var stage: some View {
        switch part {
        case .cassette:
            cassette(zoom: 1, at: .center)
                .onTapGesture { withAnimation { side = side.flipped } }
                .overlay(alignment: .bottom) {
                    Text("Side \(side.letter) · tap to turn it over").font(.caption2).foregroundStyle(.secondary)
                }
                .accessibilityHint("Double-tap to turn the cassette over.")
        case .label:
            // Close up on the label: the top of the cassette, bigger.
            cassette(zoom: 1.7, at: UnitPoint(x: 0.5, y: 0.3))
        case .window:
            // Closer still, on the window: the hubs, the tape and the frame.
            cassette(zoom: 2.6, at: UnitPoint(x: 0.5, y: 0.43))
        case .cover:
            TapeCaseView(tape: tape, loaded: false)
                .aspectRatio(0.64, contentMode: .fit)
                .allowsHitTesting(false)
        case .inside:
            // The inside at its own size, scrolled within its own length: no scaling,
            // which left the scroll the card's full height and the card drawn short.
            ScrollView {
                JCardInside(tape: tape, twoColumns: false)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 14)
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                    .allowsHitTesting(false)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        case .spine:
            SpineCard(tape: tape, width: 320, height: 40)
                .frame(width: 320, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .shadow(color: .black.opacity(0.5), radius: 6, y: 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .caseTray:
            TapeObjectViewer(tape: tape, bare: true)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func cassette(zoom: CGFloat, at anchor: UnitPoint) -> some View {
        CassetteView(tape: tape, side: side)
            .aspectRatio(CassetteGeometry.width / CassetteGeometry.height, contentMode: .fit)
            .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
            .scaleEffect(zoom, anchor: anchor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .accessibilityLabel("Cassette preview: \(tape.title.isEmpty ? "untitled" : tape.title), side \(side.letter)")
    }
}
