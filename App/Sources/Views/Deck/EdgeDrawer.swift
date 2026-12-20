import SwiftUI

/// A part of the 2D player kept in a drawer at an edge of the player, so the machine
/// itself can fill the screen (on the folded Duo that is what makes the phone feel like
/// the player): the side keys at the right edge, the now playing bar at the bottom.
///
/// Swipe in from the edge, or tap the small grip there, to bring the drawer in. Only the
/// player's own edge does it: on the opened Duo the drawer lives inside the player's
/// part of the screen, so the tapes' side never opens it. Swipe the drawer back out, or
/// tap anywhere else on the player, to put it away.
///
/// A drawer starts shut whenever the player is shown afresh: at launch, when another
/// machine is chosen, and when the Duo is folded or opened (those build the face anew).
/// A trip to the background keeps the view, so it comes back exactly as it was left.
struct EdgeDrawer<Content: View>: View {
    enum Side { case trailing, bottom }

    let side: Side
    /// How far the panel reaches in from the edge when open.
    let depth: CGFloat
    /// What VoiceOver calls the grip, and what it says it does.
    let label: String
    let hint: String
    /// Keep the edge zone clear of the header row (right edge only), so its buttons stay
    /// easy to press.
    var topInset: CGFloat = 0
    /// How far the player's own edge is from the screen's: the strip reaches out over it,
    /// so a thumb coming in from the very edge of the screen catches it.
    var edgeOutset: CGFloat = 0
    /// Something that slides out beside the open panel on request (the now playing bar,
    /// from its button in the side drawer), and whether it is out.
    var accessory: AnyView? = nil
    var accessoryOpen: Binding<Bool> = .constant(false)
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false
    /// How far open while a finger is moving the drawer: 0 shut, 1 open.
    @State private var dragProgress: CGFloat?

    /// How wide the strip along the edge is that a swipe has to start in. Narrow, so it
    /// barely overlaps the machine and never gets in the way of a tap on it.
    private static var edgeZone: CGFloat { 20 }
    private var travel: CGFloat { depth + 10 }

    var body: some View {
        let progress = dragProgress ?? (isOpen ? 1 : 0)
        ZStack(alignment: side == .trailing ? .trailing : .bottom) {
            // While the drawer is out, the rest of the player puts it away when touched. It
            // isn't dimmed: a shade over only part of the screen looked like a mistake.
            if isOpen || progress > 0 {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { settle(open: false) }
                    .gesture(closeDrag)
                    .allowsHitTesting(isOpen)
                    .accessibilityHidden(true)
            }
            HStack(alignment: .center, spacing: 10) {
                if let accessory, isOpen, accessoryOpen.wrappedValue {
                    accessory
                        .shadow(color: .black.opacity(0.45), radius: 12, x: -3, y: 6)
                        .gesture(accessoryDrag)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                        .accessibilityAction(.escape) { closeAccessory() }
                }
                panel
            }
                .offset(x: side == .trailing ? (1 - progress) * travel : 0,
                        y: side == .bottom ? (1 - progress) * travel : 0)
                .opacity(progress > 0 ? 1 : 0)
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
            // Kept for the whole of a swipe in: taking it away mid-swipe would end it.
            if !isOpen {
                edge
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: side == .trailing ? .trailing : .bottom)
    }

    /// The strip along the edge that a swipe in starts from, with a small grip so you can
    /// see something is there.
    @ViewBuilder private var edge: some View {
        let grip = Capsule()
            .fill(.white.opacity(0.32))
            .opacity(1 - (dragProgress ?? 0))
        Group {
            switch side {
            case .trailing:
                ZStack(alignment: .trailing) {
                    Color.clear
                    grip.frame(width: 4, height: 46).padding(.trailing, 4)
                }
                .frame(width: Self.edgeZone + edgeOutset)
                .contentShape(Rectangle())
                .padding(.trailing, -edgeOutset)
                .padding(.top, topInset)
            case .bottom:
                ZStack(alignment: .bottom) {
                    Color.clear
                    grip.frame(width: 46, height: 4).padding(.bottom, 4)
                }
                .frame(height: Self.edgeZone + edgeOutset)
                .contentShape(Rectangle())
                .padding(.bottom, -edgeOutset)
                // On the cover screen, reach down over the home indicator too, and ask the
                // system to let the first swipe there come to the player.
                .ignoresSafeArea(.container, edges: .bottom)
                .defersSystemGestures(on: .bottom)
            }
        }
        .onTapGesture { settle(open: true) }
        .gesture(openDrag)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityHint(hint)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { settle(open: true) }
    }

    private var panel: some View {
        content()
            .padding(10)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.black.opacity(0.35)))
            }
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.12)))
            .environment(\.colorScheme, .dark)
            .shadow(color: .black.opacity(0.5), radius: 14, x: side == .trailing ? -4 : 0, y: side == .trailing ? 6 : -4)
            .contentShape(Rectangle())
            // The controls inside take their own touches first, so this swipe starts on
            // the panel's rim.
            .gesture(closeDrag)
            .padding(side == .trailing ? Edge.Set.trailing : Edge.Set.bottom, 6)
            .accessibilityElement(children: .contain)
            .accessibilityAction(.escape) { settle(open: false) }
    }

    /// Movement toward the drawer's edge (positive) or away from it, into the player.
    private func outward(_ t: CGSize) -> CGFloat { side == .trailing ? t.width : t.height }

    private var openDrag: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { g in dragProgress = clamp(-outward(g.translation) / travel) }
            .onEnded { g in settle(open: -outward(g.predictedEndTranslation) / travel > 0.5) }
    }

    private var closeDrag: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { g in dragProgress = clamp(1 - outward(g.translation) / travel) }
            .onEnded { g in settle(open: outward(g.predictedEndTranslation) / travel < 0.5) }
    }

    /// Slide the bar back toward the drawer to put just the bar away.
    private var accessoryDrag: some Gesture {
        DragGesture(minimumDistance: 10)
            .onEnded { g in
                if g.predictedEndTranslation.width > 60 { closeAccessory() }
            }
    }

    private func closeAccessory() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.86)) {
            accessoryOpen.wrappedValue = false
        }
    }

    private func clamp(_ x: CGFloat) -> CGFloat { min(1, max(0, x)) }

    private func settle(open: Bool) {
        let animation: Animation = reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.86)
        withAnimation(animation) {
            isOpen = open
            dragProgress = nil
            if !open { accessoryOpen.wrappedValue = false }
        }
    }
}
