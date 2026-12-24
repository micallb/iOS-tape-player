import SwiftUI

/// A cassette held in your fingers, above everything on screen: lifted out of the deck
/// and carried anywhere, back in or away to the shelf.
@Observable
final class TapeHand {
    private(set) var tape: Tape?
    private(set) var side: Side = .a
    /// Centre of the cassette, in global (window) coordinates.
    var location: CGPoint = .zero
    private(set) var size: CGSize = .zero
    /// Its turn on screen, in degrees (an upright tape lies down as it's lifted).
    var angle: Double = 0
    var lifted = false
    var leaving = false
    /// The deck still holds this tape (the finger hasn't pulled it past the door yet).
    var stillInDeck = false

    func pick(_ tape: Tape, side: Side, at location: CGPoint, size: CGSize, angle: Double) {
        self.tape = tape
        self.side = side
        self.location = location
        self.size = size
        self.angle = angle
        leaving = false
        lifted = false
        stillInDeck = true
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            lifted = true
            self.angle = angle + (angle.truncatingRemainder(dividingBy: 180) == 0 ? -4 : 4)
        }
    }

    /// Back to the shelf: it shrinks away.
    func putAway() {
        withAnimation(.easeIn(duration: 0.32)) { leaving = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.34) { [weak self] in self?.clear() }
    }

    /// Back into the deck at `point`: it settles there and the bay takes over.
    func settle(at point: CGPoint, angle: Double, then: @escaping () -> Void) {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
            location = point
            self.angle = angle
            lifted = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            then()
            self?.clear()
        }
    }

    func clear() {
        tape = nil
        lifted = false
        leaving = false
        stillInDeck = false
    }
}

/// Draws the held cassette over the whole window.
struct TapeInHand: View {
    @Environment(TapeHand.self) private var hand

    var body: some View {
        GeometryReader { g in
            if let tape = hand.tape {
                let origin = g.frame(in: .global).origin
                CassetteView(tape: tape, side: hand.side)
                    .frame(width: hand.size.width, height: hand.size.height)
                    .rotationEffect(.degrees(hand.angle))
                    .scaleEffect(hand.leaving ? 0.35 : (hand.lifted ? 1.05 : 1))
                    .opacity(hand.leaving ? 0 : 1)
                    .shadow(color: .black.opacity(hand.lifted ? 0.55 : 0.3), radius: hand.lifted ? 20 : 4, y: hand.lifted ? 16 : 2)
                    .position(x: hand.location.x - origin.x, y: hand.location.y - origin.y)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

extension View {
    /// Pick a tape up to carry it to the player (system drag and drop): the player's
    /// door springs open as it comes over, and on the cover screen the shelf steps aside.
    func tapeDrag<P: View>(_ id: UUID?, @ViewBuilder preview: @escaping () -> P) -> some View {
        onDrag({
            NotificationCenter.default.post(name: .tapeDragBegan, object: nil)
            return NSItemProvider(object: (id?.uuidString ?? "") as NSString)
        }, preview: preview)
    }

    func tapeDrag(_ id: UUID?) -> some View {
        onDrag {
            NotificationCenter.default.post(name: .tapeDragBegan, object: nil)
            return NSItemProvider(object: (id?.uuidString ?? "") as NSString)
        }
    }
}

extension Notification.Name {
    static let tapeDragBegan = Notification.Name("tapeDragBegan")
    /// A tape carried to the foot of the cover screen's shelf, toward the player.
    static let tapeDragNearPlayer = Notification.Name("tapeDragNearPlayer")
}
