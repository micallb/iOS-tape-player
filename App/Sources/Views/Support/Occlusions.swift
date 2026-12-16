import SwiftUI
import UIKit

extension View {
    /// Keeps a row of controls out from under hardware that covers the screen, such as
    /// the front camera on the iPhone Duo's cover screen. The player is drawn edge to
    /// edge, so its header would otherwise put Settings right under the camera.
    ///
    /// Three things count as covering the row, whichever reaches further in:
    /// - the system's active occlusion regions (iOS 27.1);
    /// - a safe area cut in on one side only (the cover screen's camera and status column);
    /// - on the Duo's cover screen, the camera's known place, so the row is clear from its
    ///   first layout whatever the system reports and whenever it reports it.
    /// The row steps in from that side, past the region and its system margin, plus room
    /// of our own. A region in the middle of the row, which stepping in can't clear, is
    /// left alone. Everywhere else nothing moves.
    ///
    /// Pure measurement: nothing here takes part in UIKit's layout, so the scene moving
    /// between the Duo's two screens is laid out by SwiftUI as before.
    func clearOfOcclusions() -> some View { modifier(ClearOfOcclusions()) }
}

/// How far a row steps in from each side to clear whatever covers the screen.
struct OcclusionClearance: Equatable {
    var leading: CGFloat = 0
    var trailing: CGFloat = 0

    /// Room beyond the region and its system margin, so a button never sits flush
    /// against the camera's housing.
    static let extra: CGFloat = 16
    /// A region this close above or below the row counts as crossing it.
    static let reach: CGFloat = 12

    init() {}

    /// From region frames and the row's frame, all in the same (window) space.
    init(regions: [CGRect], row: CGRect, rightToLeft: Bool) {
        let near = row.insetBy(dx: 0, dy: -Self.reach)
        // Stepping in further than this would leave too little row, and means the region
        // sits in the middle of the row rather than at its edge: not ours to clear.
        let cap = row.width * 0.45
        var left: CGFloat = 0, right: CGFloat = 0
        for f in regions where f.intersects(near) {
            if f.midX >= row.midX {
                let need = row.maxX - f.minX + Self.extra
                if need <= cap { right = max(right, need) }
            } else {
                let need = f.maxX - row.minX + Self.extra
                if need <= cap { left = max(left, need) }
            }
        }
        leading = rightToLeft ? right : left
        trailing = rightToLeft ? left : right
    }

    /// Everything that covers a row whose frame in the window is `row` (SwiftUI's global
    /// space), with the system's regions read from `proxy`, a reader laid out round it.
    @MainActor init(proxy: GeometryProxy, row: CGRect, rightToLeft: Bool) {
        var regions: [CGRect] = []
        let origin = proxy.frame(in: .global).origin
        if #available(iOS 27.1, *) {
            // Active ones only: the Duo's inner screen reports its camera as inactive, and
            // its layout is not to move for it.
            regions += proxy.reservedRegions(kind: .occlusion, layoutDirectionBehavior: .fixed)
                .map { $0.frame.offsetBy(dx: origin.x, dy: origin.y) } // margins included
        }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "occlusionKnownOnly") { regions = [] }
        #endif
        if let w = KnownOcclusions.window() {
            let b = w.bounds
            regions += KnownOcclusions.regions(window: b.size)
            // A window cut in on one side only has something over that side. Phones in
            // landscape are cut in on both sides alike and are left as they are.
            let s = w.safeAreaInsets
            if abs(s.left - s.right) > 1 {
                regions.append(s.right > s.left
                    ? CGRect(x: b.maxX - s.right, y: b.minY, width: s.right, height: b.height)
                    : CGRect(x: b.minX, y: b.minY, width: s.left, height: b.height))
            }
        }
        self.init(regions: regions, row: row, rightToLeft: rightToLeft)
    }
}

/// Hardware whose place on the screen is known in advance, for when the system's report
/// of it is late or missing: the iPhone Duo's cover screen, 466 x 678 points upright, has
/// its front camera near the top right. This is the camera with the system's margin round
/// it, as both the iPhone Duo simulator and a real iPhone Duo (iOS 27.3) report it; the
/// hole itself is 37 points across, at x 400, y 29.
enum KnownOcclusions {
    static func regions(window size: CGSize) -> [CGRect] {
        if abs(size.width - 466) < 1, abs(size.height - 678) < 1 {
            return [CGRect(x: 382, y: 0, width: 84, height: 82)]
        }
        return []
    }

    /// The window the app is in (SwiftUI's global space is its space).
    @MainActor static func window() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }
}

private struct ClearanceKey: PreferenceKey {
    static let defaultValue = OcclusionClearance()
    static func reduce(value: inout OcclusionClearance, nextValue: () -> OcclusionClearance) {
        let next = nextValue()
        value.leading = max(value.leading, next.leading)
        value.trailing = max(value.trailing, next.trailing)
    }
}

private struct ClearOfOcclusions: ViewModifier {
    @State private var clearance = OcclusionClearance()
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        let rtl = direction == .rightToLeft
        content
            .padding(.leading, clearance.leading)
            .padding(.trailing, clearance.trailing)
            // Measured round the outside of the padding, so the measurement doesn't move
            // with it, by a reader a little bigger than the row (the system reports only
            // regions that overlap the view asked, so this catches ones just outside it).
            .background {
                GeometryReader { proxy in
                    let row = proxy.frame(in: .global)
                        .insetBy(dx: OcclusionClearance.reach, dy: OcclusionClearance.reach)
                    let value = MainActor.assumeIsolated {
                        OcclusionClearance(proxy: proxy, row: row, rightToLeft: rtl)
                    }
                    Color.clear.preference(key: ClearanceKey.self, value: value)
                }
                .padding(-OcclusionClearance.reach)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .onPreferenceChange(ClearanceKey.self) { new in
                MainActor.assumeIsolated {
                    #if RC_DIAGNOSTICS
                    OcclusionReport.clearance = new
                    #endif
                    if new != clearance { withAnimation(.easeOut(duration: 0.2)) { clearance = new } }
                }
            }
    }
}
