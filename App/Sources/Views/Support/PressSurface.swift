import SwiftUI
import UIKit

/// A transport key's touch, reported the instant the finger lands and the instant it
/// lifts. SwiftUI's own gestures can hold back the first touch while they work out
/// what the finger is doing, which made a held FF or REW start late; UIKit's touches
/// arrive straight away.
struct PressSurface: UIViewRepresentable {
    var down: () -> Void
    var up: () -> Void

    func makeUIView(context: Context) -> PressView {
        let v = PressView()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = false
        v.isExclusiveTouch = false
        return v
    }

    func updateUIView(_ v: PressView, context: Context) {
        v.onDown = down
        v.onUp = up
    }

    static func dismantleUIView(_ v: PressView, coordinator: ()) {
        // A key never stays held after it's gone from the screen.
        v.release()
    }

    final class PressView: UIView {
        var onDown: () -> Void = {}
        var onUp: () -> Void = {}
        private var touching = false

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard !touching else { return }
            touching = true
            onDown()
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { release() }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { release() }

        func release() {
            guard touching else { return }
            touching = false
            onUp()
        }
    }
}

extension View {
    /// Down the moment a finger lands, up the moment it lifts (see `PressSurface`).
    func onPress(down: @escaping () -> Void, up: @escaping () -> Void) -> some View {
        overlay(PressSurface(down: down, up: up))
    }
}
