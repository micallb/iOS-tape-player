import SwiftUI

/// The tape designer's four workspaces: what you're dressing, not where the camera is.
/// Each shows its own controls in the inspector and its own views of the object on the
/// canvas. The draft is one and the same in all of them.
enum EditorWorkspace: String, CaseIterable, Identifiable {
    case cassette, tapeCase, jcard, contents

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cassette: "Cassette"
        case .tapeCase: "Case"
        case .jcard: "J-card"
        case .contents: "Contents"
        }
    }

    var symbol: String {
        switch self {
        case .cassette: ChromeSymbol.cassette
        case .tapeCase: ChromeSymbol.tapeCase
        case .jcard: ChromeSymbol.jcard
        case .contents: ChromeSymbol.contents
        }
    }

    /// The editor groups this workspace holds.
    var groups: Set<EditorGroup> {
        switch self {
        case .cassette: [.label, .shell]
        case .tapeCase, .jcard: [.packaging]
        case .contents: [.details, .sound]
        }
    }

    /// The views of the object this workspace offers, the first being its whole object.
    var views: [LookPart] {
        switch self {
        case .cassette: [.cassette, .label, .window]
        case .tapeCase: [.caseTray, .cover, .spine]
        case .jcard: [.cover, .inside, .back]
        // The songs as the J-card's inside lists them (not the tall back panel again,
        // which read as a stretched strip under Contents too; MB's review).
        case .contents: [.inside, .cassette]
        }
    }

    /// A view's name here (the same picture can mean the case's front or the J-card's).
    func name(_ part: LookPart) -> String {
        switch (self, part) {
        case (.cassette, .cassette): "Whole"
        case (.cassette, .label): "Label"
        case (.cassette, .window): "Window"
        case (.tapeCase, .caseTray): "Case"
        case (.tapeCase, .cover): "Front"
        case (.tapeCase, .spine): "Spine"
        case (.jcard, .cover): "Front"
        case (.jcard, .inside): "Inside"
        case (.jcard, .back): "Back"
        case (.contents, .inside): "Songs"
        case (.contents, .cassette): "Cassette"
        default: part.name
        }
    }
}

/// The designer's canvas: the real tape, drawn live by its own renderers, as big as the
/// space allows and kept to its true proportions. It shows what you pick and nothing
/// else: editing a field never moves it. Under it, the views of this workspace, the side
/// (where it matters) and a way to give the canvas more room.
struct TapeCanvas: View {
    let tape: Tape
    let workspace: EditorWorkspace
    @Binding var view: LookPart
    @Binding var side: Side
    /// Stacked layouts only: the canvas taking more of the height.
    var canExpand = false
    @Binding var large: Bool
    @Environment(\.roomAppearance) private var room
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Looking closely, by choice: pinch to zoom (up to 3×) and drag to move while zoomed.
    /// Only the listener's gestures change it; picking another view or Fit puts it back.
    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var pinchFrom: CGFloat?
    @State private var panFrom: CGSize?

    /// The flat views can be inspected; the inside and back scroll, and the case turns
    /// with its own gestures.
    private var inspectable: Bool { [.cassette, .label, .window, .cover, .spine].contains(view) }
    private var inspecting: Bool { zoom > 1.001 || pan != .zero }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                // The object at about four fifths of the canvas, never clipped by it; the
                // J-card's inside and back use the whole canvas to stay readable.
                let k: CGFloat = view == .inside || view == .back ? 1 : 0.86
                stage
                    .frame(width: geo.size.width * k, height: geo.size.height * k)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(inspectable ? zoom : 1)
                    .offset(inspectable ? pan : .zero)
                    .simultaneousGesture(magnify, including: inspectable ? .all : .subviews)
                    .gesture(drag(in: geo.size), including: inspectable && zoom > 1.001 ? .all : .subviews)
                    .clipped()
            }
            .padding(ChromeSpace.l)
            .animation(reduceMotion ? nil : ChromeMetrics.transition, value: view)
            .accessibilityZoomAction { action in
                guard inspectable else { return }
                zoom = action.direction == .zoomIn ? min(3, zoom + 0.5) : max(1, zoom - 0.5)
                if zoom <= 1.001 { fit() }
            }
            .onChange(of: view) { _, _ in fit() }
            .onChange(of: workspace) { _, _ in fit() }
            Divider().opacity(0.6)
            controls
                .padding(.horizontal, ChromeSpace.m)
                .padding(.vertical, ChromeSpace.s)
        }
        .background(room?.linen ?? Color(white: 0.1))
    }

    // MARK: Controls

    private var showsSide: Bool { view == .cassette || view == .label || view == .window }

    private var controls: some View {
        HStack(spacing: ChromeSpace.s) {
            Picker("View", selection: $view) {
                ForEach(workspace.views) { p in
                    Text(workspace.name(p)).tag(p)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 300)
            .accessibilityLabel("View of the \(workspace.title.lowercased())")
            if showsSide {
                Picker("Side", selection: $side) {
                    Text("A").tag(Side.a)
                    Text("B").tag(Side.b)
                }
                .pickerStyle(.segmented)
                .frame(width: 92)
                .accessibilityLabel("Side shown")
            }
            Spacer(minLength: 0)
            if inspectable, inspecting {
                IconButton(symbol: ChromeSymbol.fit, label: "Fit", showsLabel: true) {
                    withAnimation(reduceMotion ? nil : ChromeMetrics.transition) { fit() }
                }
            }
            if canExpand {
                IconButton(symbol: large ? "rectangle.compress.vertical" : "rectangle.expand.vertical",
                           label: large ? "Smaller preview" : "Larger preview") {
                    withAnimation(reduceMotion ? nil : ChromeMetrics.transition) { large.toggle() }
                }
            }
        }
    }

    // MARK: Inspecting

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { v in
                if pinchFrom == nil { pinchFrom = zoom }
                zoom = min(3, max(1, (pinchFrom ?? 1) * v.magnification))
            }
            .onEnded { _ in
                pinchFrom = nil
                if zoom <= 1.02 { fit() }
            }
    }

    private func drag(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { v in
                if panFrom == nil { panFrom = pan }
                let from = panFrom ?? .zero
                // Never further than the zoomed object's own edge.
                let maxX = size.width * (zoom - 1) / 2, maxY = size.height * (zoom - 1) / 2
                pan = CGSize(width: min(maxX, max(-maxX, from.width + v.translation.width)),
                             height: min(maxY, max(-maxY, from.height + v.translation.height)))
            }
            .onEnded { _ in panFrom = nil }
    }

    private func fit() {
        zoom = 1
        pan = .zero
    }

    // MARK: The object

    @ViewBuilder private var stage: some View {
        switch view {
        case .cassette:
            cassette(zoom: 1, at: .center)
                .onTapGesture { side = side.flipped }
                .accessibilityHint("Double-tap to turn the cassette over.")
        case .label:
            // Looking closely at the label, by choice.
            cassette(zoom: 1.7, at: UnitPoint(x: 0.5, y: 0.3))
        case .window:
            cassette(zoom: 2.6, at: UnitPoint(x: 0.5, y: 0.43))
        case .cover:
            TapeCaseView(tape: tape, loaded: false)
                .aspectRatio(0.64, contentMode: .fit)
                .allowsHitTesting(false)
                .accessibilityLabel("The case's front")
        case .inside:
            // The inside panel as it prints, fitted whole to the canvas: no scrolling of its
            // own inside the editor's scrolling, and never taller than the canvas (MB's
            // review: the Songs preview ran far past the screen).
            GeometryReader { geo in
                let k: CGFloat = min(1, geo.size.height / 1016, geo.size.width / 635)
                JCardInsidePrint(tape: tape)
                    .frame(width: 635, height: 1016)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .scaleEffect(k)
                    .frame(width: 635 * k, height: 1016 * k)
                    .shadow(color: .black.opacity(0.4), radius: 6, y: 4)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .allowsHitTesting(false)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("The J-card's inside: the songs")
        case .back:
            // The back panel as it's printed: on the J-card's outside, unfolded, beside the
            // spine and the front. Alone it's a strip four times taller than it's wide,
            // which read as a stretched mistake (MB's review); together they make a card
            // about as wide as it's tall, fitted whole to the canvas.
            GeometryReader { geo in
                let k: CGFloat = min(1, geo.size.height / 1016, geo.size.width / 1016)
                HStack(spacing: 0) {
                    JCardFlapPrint(tape: tape)
                        .frame(width: 254, height: 1016)
                    SpineCard(tape: tape, width: 1016, height: 127)
                        .frame(width: 1016, height: 127)
                        .rotationEffect(.degrees(-90))
                        .frame(width: 127, height: 1016)
                    JCardFrontPrint(tape: tape)
                        .frame(width: 635, height: 1016)
                }
                .frame(width: 1016, height: 1016)
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .scaleEffect(k)
                .frame(width: 1016 * k, height: 1016 * k)
                .shadow(color: .black.opacity(0.4), radius: 6, y: 4)
                .frame(width: geo.size.width, height: geo.size.height)
                .allowsHitTesting(false)
            }
            .accessibilityLabel("The J-card's outside, unfolded: back panel, spine and front")
        case .spine:
            GeometryReader { geo in
                let w: CGFloat = min(geo.size.width, 420)
                SpineCard(tape: tape, width: w, height: w / 8)
                    .frame(width: w, height: w / 8)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .shadow(color: .black.opacity(0.4), radius: 6, y: 4)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
            .accessibilityLabel("The spine")
        case .caseTray:
            // The 3D case frames itself across the view's width, so a wide, short canvas
            // cut its top and bottom off (MB, 1.29.91). Give it an upright box, centred,
            // as tall as the canvas: the whole case shows, whatever the canvas's shape.
            GeometryReader { geo in
                let w = min(geo.size.width, geo.size.height * 0.72)
                TapeObjectViewer(tape: tape, bare: true)
                    .frame(width: w, height: geo.size.height)
                    .clipShape(RoundedRectangle(cornerRadius: ChromeMetrics.groupRadius, style: .continuous))
                    .frame(width: geo.size.width, height: geo.size.height)
            }
            .accessibilityLabel("The case")
        }
    }

    private func cassette(zoom: CGFloat, at anchor: UnitPoint) -> some View {
        CassetteView(tape: tape, side: side)
            .aspectRatio(CassetteGeometry.width / CassetteGeometry.height, contentMode: .fit)
            .shadow(color: .black.opacity(0.45), radius: 10, y: 6)
            .scaleEffect(zoom, anchor: anchor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .accessibilityLabel("Cassette: \(tape.title.isEmpty ? "untitled" : tape.title), side \(side.letter)")
    }
}
