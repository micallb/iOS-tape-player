import SwiftUI
import UIKit

/// Your cases standing in a wooden crate, flicked through like records in a shop.
/// Drag down to tip the front case toward you and lift the next one out; drag up to
/// tip it back. Each case clicks past. Tap a case behind to jump to it, tap the lifted
/// one to put it in the deck, hold it for its menu (or drag it onto the player).
struct TapeCrate: View {
    let tapes: [Tape]
    @Binding var focused: UUID?
    let actions: TapeActions
    @Environment(DeckController.self) var deck
    @Environment(TapeLibrary.self) var library
    @Environment(MotionLight.self) var light
    /// How far the current drag has flicked, in cases (+ = toward the back of the crate).
    @State private var drag: CGFloat = 0
    @State private var tick = 0
    private let haptic = UISelectionFeedbackGenerator()

    /// Points of drag per case.
    private let step: CGFloat = 64

    private var index: Int {
        tapes.firstIndex { $0.id == focused } ?? 0
    }

    var body: some View {
        GeometryReader { geo in
            let detailsH: CGFloat = 108
            let areaH = max(200, geo.size.height - detailsH)
            let cardH = max(150, min(areaH * 0.7, 430, (geo.size.width - 48) / 0.64))
            let m = Metrics(cardW: cardH * 0.64, cardH: cardH)
            let i = index
            VStack(spacing: 4) {
                ZStack(alignment: .bottom) {
                    // The inside of the crate, in shadow.
                    CrateWell(width: m.crateW, height: m.cardH * 0.5)
                        .offset(y: -m.lip * 0.5)
                        .zIndex(-1000)
                    ForEach(window(around: i)) { tape in
                        let k = tapes.firstIndex { $0.id == tape.id } ?? 0
                        card(tape, pos: CGFloat(k - i) - drag, k: k, m: m)
                    }
                    CrateFront(width: m.crateW, height: m.lip)
                        .zIndex(1000)
                }
                .frame(width: geo.size.width, height: areaH, alignment: .bottom)
                .contentShape(Rectangle())
                .gesture(flick(count: tapes.count, index: i))
                .accessibilityElement(children: .contain)
                .accessibilityAdjustableAction { dir in
                    switch dir {
                    case .increment: go(to: i + 1)
                    case .decrement: go(to: i - 1)
                    @unknown default: break
                    }
                }
                if tapes.indices.contains(i) {
                    TapeDetails(tape: tapes[i], actions: actions)
                        .padding(.horizontal, 16)
                        .frame(height: detailsH - 4, alignment: .top)
                }
            }
        }
    }

    private struct Metrics {
        let cardW: CGFloat
        let cardH: CGFloat
        var lip: CGFloat { cardH * 0.2 }
        var peek: CGFloat { cardH * 0.065 }
        var lift: CGFloat { lip * 0.95 }
        var crateW: CGFloat { cardW * 1.28 }
    }

    /// Only the cases near the front are drawn: a few behind, two tipped forward.
    private func window(around i: Int) -> [Tape] {
        let centre = i + Int(drag.rounded())
        let lo = max(0, centre - 2), hi = min(tapes.count - 1, centre + 7)
        guard lo <= hi else { return [] }
        return Array(tapes[lo...hi])
    }

    @ViewBuilder
    private func card(_ tape: Tape, pos: CGFloat, k: Int, m: Metrics) -> some View {
        let behind = max(0, pos), front = max(0, -pos)
        // The case being looked at rises out of the crate.
        let raise = m.lift * max(0, 1 - abs(pos))
        let isTop = abs(pos) < 0.5
        TapeCaseView(tape: tape, loaded: deck.tape?.id == tape.id)
            .frame(width: m.cardW, height: m.cardH)
            .brightness(-0.075 * min(behind, 6) - 0.3 * min(front, 1))
            .scaleEffect(1 - 0.035 * min(behind, 7), anchor: .bottom)
            .rotation3DEffect(.degrees(-70 * Double(min(front, 1.15))), axis: (x: 1, y: 0, z: 0),
                              anchor: .bottom, perspective: 0.4)
            .offset(y: -m.lip * 0.3 - behind * m.peek - raise + front * m.lip * 0.35)
            .opacity(behind > 6 ? Double(max(0, 7 - behind)) : (front > 1 ? Double(max(0, 1.9 - front) / 0.9) : 1))
            .zIndex(pos < 0 ? 1500 + Double(front) : 500 - Double(behind) * 10)
            .onTapGesture {
                if isTop { actions.load(tape, false) } else { go(to: k) }
            }
            .contextMenu { if isTop { TapeMenu(tape: tape, actions: actions) } }
            .draggable(tape.id.uuidString) {
                TapeCaseView(tape: tape, loaded: false).frame(width: m.cardW * 0.6, height: m.cardH * 0.6)
                    .environment(library).environment(light)
            }
            .allowsHitTesting(pos > -0.5)
            .accessibilityHidden(!isTop)
    }

    private func flick(count: Int, index i: Int) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in
                var p = v.translation.height / step
                // Rubber-band past either end of the crate.
                let lo = -CGFloat(i), hi = CGFloat(count - 1 - i)
                if p < lo { p = lo + (p - lo) * 0.25 }
                if p > hi { p = hi + (p - hi) * 0.25 }
                drag = p
                let t = Int(p.rounded())
                if t != tick {
                    tick = t
                    haptic.selectionChanged()
                    deck.fx.play(.click)
                }
            }
            .onEnded { v in
                let predicted = v.predictedEndTranslation.height / step
                let target = min(max(i + Int(predicted.rounded()), 0), count - 1)
                land(on: target, from: i)
            }
    }

    private func go(to k: Int) {
        let target = min(max(k, 0), tapes.count - 1)
        guard target != index else { return }
        haptic.selectionChanged()
        deck.fx.play(.click)
        land(on: target, from: index)
    }

    /// Make `target` the lifted case without a jump, then let it settle.
    private func land(on target: Int, from i: Int) {
        guard tapes.indices.contains(target) else { return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            focused = tapes[target].id
            drag -= CGFloat(target - i)
        }
        tick = 0
        withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) { drag = 0 }
    }
}

/// The front board of a wooden record crate, with its hand hole.
private struct CrateFront: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let wood = LinearGradient(colors: [Color(red: 0.5, green: 0.33, blue: 0.19), Color(red: 0.36, green: 0.22, blue: 0.12)],
                                  startPoint: .top, endPoint: .bottom)
        ZStack {
            if let photo = Skin.image("crate_front") {
                Color.clear.overlay(Image(uiImage: photo).resizable().scaledToFill().allowsHitTesting(false)).clipped()
            } else {
                drawn(wood)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .shadow(color: .black.opacity(0.55), radius: 10, y: 8)
    }

    private func drawn(_ wood: LinearGradient) -> some View {
        ZStack {
            Rectangle().fill(wood)
            Canvas { ctx, size in
                // Grain: long, slightly wavy lines of darker late-wood.
                for n in 0..<max(0, Int(size.height / 3)) {
                    let y = CGFloat(n) * 3 + 1.5
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: y))
                    var x: CGFloat = 0
                    while x < size.width {
                        x += 24
                        p.addLine(to: CGPoint(x: x, y: y + sin(x / 70 + CGFloat(n) * 1.7) * 1.2))
                    }
                    let a = 0.08 + 0.1 * abs(sin(Double(n) * 2.3))
                    ctx.stroke(p, with: .color(Color(red: 0.2, green: 0.11, blue: 0.05).opacity(a)), lineWidth: 0.8)
                }
            }
            Capsule()
                .fill(LinearGradient(colors: [.black.opacity(0.95), Color(red: 0.12, green: 0.07, blue: 0.04)], startPoint: .top, endPoint: .bottom))
                .overlay(Capsule().strokeBorder(LinearGradient(colors: [.black.opacity(0.5), .white.opacity(0.18)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
                .frame(width: width * 0.24, height: height * 0.32)
            VStack(spacing: 0) {
                // Sanded top edge catching the light.
                LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 3)
                Spacer()
            }
        }
        .grain(0.16)
    }
}

/// The dark inside of the crate the cases stand in.
private struct CrateWell: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        LinearGradient(colors: [.black.opacity(0), .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
            .frame(width: width * 0.96, height: height)
            .blur(radius: 6)
    }
}
