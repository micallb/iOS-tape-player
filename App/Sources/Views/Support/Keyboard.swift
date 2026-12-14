import SwiftUI
import UIKit

/// The keyboard goes away when you're done with it, everywhere in the app: tap anywhere
/// that isn't a text field (the tap still does whatever it was for), scroll, or move to
/// another screen.
enum Keyboard {
    @MainActor
    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    /// Watch every window of the app for taps outside text fields.
    @MainActor
    static func install() {
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows where !(window.gestureRecognizers ?? []).contains(where: { $0.name == Dismisser.name }) {
                let tap = UITapGestureRecognizer(target: Dismisser.shared, action: #selector(Dismisser.tapped(_:)))
                tap.name = Dismisser.name
                tap.cancelsTouchesInView = false
                tap.delaysTouchesBegan = false
                tap.delaysTouchesEnded = false
                tap.delegate = Dismisser.shared
                window.addGestureRecognizer(tap)
            }
        }
    }

    private final class Dismisser: NSObject, UIGestureRecognizerDelegate {
        static let shared = Dismisser()
        static let name = "spindle.keyboard.dismiss"

        @objc func tapped(_ g: UITapGestureRecognizer) {
            g.view?.endEditing(true)
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // A tap in a text field (or its clear button) is for typing.
            var v = touch.view
            while let view = v {
                if view is UITextField || view is UITextView || view is UISearchBar { return false }
                v = view.superview
            }
            return true
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
