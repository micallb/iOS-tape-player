import UIKit

/// Folding or unfolding the iPhone Duo moves the app's window to the other screen. On
/// the phone, the app could then stay drawn at the old screen's size (the new screen
/// half black, or the player running off its edge) while its views had been measured
/// at the new size: the move's resizing was left part way through. After every change
/// of screen, anything still moving is put straight into its final place, and the
/// window's content is fitted and laid out again.
enum FoldSettle {
    @MainActor static func settle() {
        guard let window = KnownOcclusions.window() else { return }
        func still(_ layer: CALayer) {
            layer.removeAllAnimations()
            layer.sublayers?.forEach(still)
        }
        still(window.layer)
        if let root = window.rootViewController?.view {
            if root.frame != window.bounds { root.frame = window.bounds }
            root.setNeedsLayout()
            root.layoutIfNeeded()
        }
    }

    /// Settle now, and again as the new screen finishes waking.
    @MainActor static func afterScreenChange() {
        for delay in [0.0, 0.35, 1.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { settle() }
        }
    }
}
