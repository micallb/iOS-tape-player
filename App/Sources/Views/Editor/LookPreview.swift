import SwiftUI

/// The part of a tape the editor's preview shows.
enum LookPart: String, CaseIterable, Identifiable {
    case cassette, label, window, cover, inside, back, spine, caseTray
    var id: String { rawValue }

    var name: String {
        switch self {
        case .cassette: "Cassette"
        case .label: "Label"
        case .window: "Window"
        case .cover: "Cover"
        case .inside: "J-card inside"
        case .back: "Back panel"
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
        case .back: "list.bullet.indent"
        case .spine: "rectangle.portrait.split.2x1"
        case .caseTray: "shippingbox"
        }
    }

    /// The part that best shows a change from `old` to `new`, and what changed, in words.
    static func changed(from old: Tape, to new: Tape) -> (LookPart, String)? {
        let a = old.studioLook, b = new.studioLook
        if a.labelPaper != b.labelPaper { return (.label, "Label paper") }
        if a.lettering != b.lettering { return (.label, "Lettering colour") }
        if a.textBacking != b.textBacking { return (.label, "Backing") }
        if a.sideB != b.sideB { return (.label, "Side B label") }
        if a.sideTitleA != b.sideTitleA || a.sideTitleB != b.sideTitleB { return (.label, "Side name") }
        if old.title != new.title || old.artist != new.artist { return (.label, "Label") }
        if old.ink != new.ink { return (.label, "Lettering") }
        if old.label != new.label { return (.label, "Label design") }
        if old.hubs != new.hubs { return (.window, "Hubs") }
        if a.ribbon != b.ribbon { return (.window, "Tape colour") }
        if a.windowFrame != b.windowFrame { return (.window, "Window frame") }
        if a.screws != b.screws { return (.cassette, "Screws") }
        if old.shell != new.shell { return (.cassette, "Shell") }
        if a.finish != b.finish { return (.cassette, "Finish") }
        if a.condition != b.condition { return (.cassette, "Condition") }
        if a.typeName != b.typeName { return (.cassette, "Formulation name") }
        if old.artworkFile != new.artworkFile { return (.cover, "Cover") }
        if a.jcardAccent != b.jcardAccent { return (.inside, "J-card accent") }
        if a.inside != b.inside { return (.inside, "J-card layout") }
        if a.dedication != b.dedication { return (.inside, "Dedication") }
        if a.sideNoteA != b.sideNoteA || a.sideNoteB != b.sideNoteB { return (.inside, "Side line") }
        if a.jcardFormat != b.jcardFormat { return (.inside, "J-card format") }
        if old.jcard != new.jcard { return (.cover, "J-card") }
        if a.backLayout != b.backLayout || a.recorded != b.recorded || a.releaseYear != b.releaseYear
            || a.imprint != b.imprint || a.catalogNumber != b.catalogNumber { return (.back, "Back panel") }
        if a.spineText != b.spineText || a.spineColor != b.spineColor { return (.spine, "Spine") }
        if a.tray != b.tray || a.trayColor != b.trayColor { return (.caseTray, "Case tray") }
        if a.casePlastic != b.casePlastic || a.caseTint != b.caseTint { return (.caseTray, "Case plastic") }
        return nil
    }
}

/// The tape as it's being dressed, pinned above the editor: whichever part you're
/// changing, shown big, with what just changed outlined and named. Pick a part from the
/// strip to look at it; while the preview follows your edits, changing something brings
/// its part up by itself, and locked it stays on the part you picked. Undo and redo sit
/// at the end of the strip.
struct LookPreview: View {
    let tape: Tape
    @Binding var part: LookPart
    /// The side shown, which is also the side the label settings change.
    @Binding var side: Side
    /// What just changed, shown for a moment; nil when nothing has.
    let changed: String?
    /// Turn to the part each change is about (on), or stay put (off).
    @Binding var follows: Bool
    let canUndo: Bool
    let canRedo: Bool
    let undo: () -> Void
    let redo: () -> Void
    /// A shorter stage, so the settings keep room on a small screen (the folded Duo).
    var compact = false
    /// The room's look (Match room appearance): the preview on cream paper, the part chips
    /// and keys in its ink and olive. The tape itself is drawn exactly as always.
    @Environment(\.roomAppearance) private var room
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
            .frame(height: compact ? 150 : 210)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: part)
            .animation(.easeInOut(duration: 0.2), value: changed)
            HStack(spacing: 6) {
                parts
                controls
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, compact ? 6 : 10)
        .padding(.bottom, compact ? 6 : 8)
        .frame(maxWidth: .infinity)
        .background {
            Group {
                if let room {
                    room.cream.overlay(alignment: .bottom) { Rectangle().fill(room.rule).frame(height: 1) }
                } else {
                    Color(white: 0.1).overlay(alignment: .bottom) { Divider() }
                }
            }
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
                                .background(Capsule().fill(chipFill(p == part)))
                                .foregroundStyle(chipInk(p == part))
                        }
                        .buttonStyle(PressDim())
                        .id(p)
                        .accessibilityAddTraits(p == part ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 4)
            }
            .onChange(of: part) { _, p in withAnimation { proxy.scrollTo(p, anchor: .center) } }
        }
    }

    /// Follow or lock, then undo and redo.
    private var controls: some View {
        HStack(spacing: 2) {
            Button {
                follows.toggle()
            } label: {
                Image(systemName: follows ? "scope" : "lock.fill")
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(controlInk.opacity(follows ? 0.1 : 0.22)))
            }
            .accessibilityLabel(follows ? "Preview follows your edits" : "Preview locked")
            .accessibilityHint(follows ? "Double-tap to keep the preview on this part." : "Double-tap to let the preview follow your edits.")
            Button(action: undo) {
                Image(systemName: "arrow.uturn.backward").frame(width: 30, height: 30)
            }
            .disabled(!canUndo)
            .accessibilityLabel("Undo")
            Button(action: redo) {
                Image(systemName: "arrow.uturn.forward").frame(width: 30, height: 30)
            }
            .disabled(!canRedo)
            .accessibilityLabel("Redo")
        }
        .buttonStyle(PressDim())
        .font(.footnote.weight(.semibold))
        .foregroundStyle(controlInk)
    }

    /// The keys' ink: the room's ink on its cream, or white on the dark strip.
    private var controlInk: Color { room?.ink ?? .white }

    private func chipFill(_ on: Bool) -> Color {
        guard let room else { return on ? .white : .white.opacity(0.1) }
        return on ? room.olive : room.ink.opacity(0.07)
    }

    private func chipInk(_ on: Bool) -> Color {
        guard let room else { return on ? .black : .white.opacity(0.85) }
        return on ? room.cream : room.ink
    }

    @ViewBuilder private var stage: some View {
        switch part {
        case .cassette:
            cassette(zoom: 1, at: .center)
                .onTapGesture { withAnimation { side = side.flipped } }
                .overlay(alignment: .bottom) {
                    VStack(spacing: 0) {
                        Text("Side \(side.letter)").font(.caption2).foregroundStyle(.secondary)
                        Text("Tap to turn it over").font(.caption2).foregroundStyle(.secondary).onceHint(.turnCassette)
                    }
                }
                .accessibilityHint("Double-tap to turn the cassette over.")
        case .label:
            // Close up on the label: the top of the cassette, bigger.
            cassette(zoom: 1.7, at: UnitPoint(x: 0.5, y: 0.3))
                .onTapGesture { withAnimation { side = side.flipped } }
                .overlay(alignment: .bottom) {
                    Text("Side \(side.letter)").font(.caption2).foregroundStyle(.secondary)
                }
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
        case .back:
            // The back panel is tall and narrow, as on the card: drawn at its own size
            // (no scaling) and scrolled.
            ScrollView {
                JCardFlapPrint(tape: tape)
                    .frame(width: 254, height: 1016)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .shadow(color: .black.opacity(0.5), radius: 6, y: 4)
                    .padding(.vertical, 12)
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
