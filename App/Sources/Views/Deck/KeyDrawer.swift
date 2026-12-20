import SwiftUI

/// The keys of a machine that has them on its edge, kept in a drawer at the right edge of
/// the player so the machine itself can fill the screen (on the folded Duo that is what
/// makes the phone feel like the player).
///
/// Swipe in from the right edge to bring the keys in. Only the player's own edge does it:
/// on the opened Duo the drawer lives inside the player's half, so the tapes' side of the
/// screen never opens it. Swipe the keys back out, or tap anywhere else on the player, to
/// put them away.
///
/// The drawer starts shut whenever the player is shown afresh: at launch, when another
/// machine is chosen, and when the Duo is folded or opened (those build the face anew).
/// A trip to the background keeps the view, so it comes back exactly as it was left.
struct KeyDrawer: View {
    let image: UIImage
    let layout: KeyStripLayout
    /// Height of the five keys stacked in their column.
    let height: CGFloat
    /// The edge zone starts below the header row, so its buttons stay easy to press.
    let topInset: CGFloat
    /// How far the player's own edge is from the screen's: the strip reaches out over it,
    /// so a thumb coming in from the very edge of the screen catches it.
    var edgeOutset: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false
    /// How far open while a finger is moving the drawer: 0 shut, 1 open.
    @State private var dragProgress: CGFloat?

    /// How wide the strip along the edge is that a swipe has to start in. Narrow, so it
    /// barely overlaps the machine and never gets in the way of a tap on it.
    private static let edgeZone: CGFloat = 20
    private static let pad: CGFloat = 12
    private var travel: CGFloat { FaceMetrics.column + Self.pad * 2 + 10 }

    var body: some View {
        let progress = dragProgress ?? (isOpen ? 1 : 0)
        ZStack(alignment: .trailing) {
            // While the keys are out, the rest of the player puts them away when touched.
            if isOpen || progress > 0 {
                Color.black.opacity(0.22 * progress)
                    .contentShape(Rectangle())
                    .onTapGesture { settle(open: false) }
                    .gesture(closeDrag)
                    .allowsHitTesting(isOpen)
                    .accessibilityHidden(true)
            }
            panel
                .offset(x: (1 - progress) * travel)
                .opacity(progress > 0 ? 1 : 0)
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
            // Kept for the whole of a swipe in: taking it away mid-swipe would end it.
            if !isOpen {
                edge
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
    }

    /// The strip along the right edge that a swipe in starts from, with a small grip so
    /// you can see the keys are there.
    private var edge: some View {
        ZStack(alignment: .trailing) {
            Color.clear
            Capsule()
                .fill(.white.opacity(0.32))
                .frame(width: 4, height: 46)
                .padding(.trailing, 4)
                .opacity(1 - (dragProgress ?? 0))
        }
        .frame(width: Self.edgeZone + edgeOutset)
        .contentShape(Rectangle())
        .padding(.trailing, -edgeOutset)
        .padding(.top, topInset)
        .onTapGesture { settle(open: true) }
        .gesture(openDrag)
        .accessibilityElement()
        .accessibilityLabel("Transport keys")
        .accessibilityHint("Swipe in from the right edge, or double-tap, to show the play, stop and wind keys")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { settle(open: true) }
    }

    private var panel: some View {
        PhotoKeyColumn(image: image, layout: layout)
            .frame(width: FaceMetrics.column, height: height)
            .padding(Self.pad)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.black.opacity(0.35)))
            }
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.12)))
            .environment(\.colorScheme, .dark)
            .shadow(color: .black.opacity(0.5), radius: 14, x: -4, y: 6)
            .contentShape(Rectangle())
            // The keys take their own touches first, so this swipe starts on the panel's rim.
            .gesture(closeDrag)
            .padding(.trailing, 6)
            .accessibilityElement(children: .contain)
            .accessibilityAction(.escape) { settle(open: false) }
    }

    private var openDrag: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { g in dragProgress = clamp(-g.translation.width / travel) }
            .onEnded { g in settle(open: -g.predictedEndTranslation.width / travel > 0.5) }
    }

    private var closeDrag: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { g in dragProgress = clamp(1 - g.translation.width / travel) }
            .onEnded { g in settle(open: g.predictedEndTranslation.width / travel < 0.5) }
    }

    private func clamp(_ x: CGFloat) -> CGFloat { min(1, max(0, x)) }

    private func settle(open: Bool) {
        let animation: Animation = reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.86)
        withAnimation(animation) {
            isOpen = open
            dragProgress = nil
        }
    }
}
