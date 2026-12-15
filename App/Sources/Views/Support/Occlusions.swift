import SwiftUI

extension View {
    /// Keeps a row of controls out from under hardware that covers the screen, such as
    /// the front camera on the iPhone Duo's cover screen. The player is drawn edge to
    /// edge, so its header would otherwise put Settings right under the camera.
    ///
    /// Uses the system's reserved regions (iOS 27.1): wherever an occlusion crosses the
    /// row, or comes close to it, the row is inset from that side, past the region and
    /// its system margin, plus some room of our own. Everywhere else nothing moves.
    func clearOfOcclusions() -> some View { modifier(ClearOfOcclusions()) }
}

/// How far a row steps in from each side to clear whatever covers the screen.
struct OcclusionClearance: Equatable {
    var leading: CGFloat = 0
    var trailing: CGFloat = 0

    /// Room beyond the region's own margin: the camera's ring and lens glare reach past
    /// the hole, and a button flush against it still looks covered.
    static let extra: CGFloat = 12
    /// A region this close above or below the row counts as crossing it.
    static let reach: CGFloat = 12

    init() {}

    /// Read from a proxy laid out `reach` points bigger than the row on every side, so
    /// regions just outside the row are reported too (the system reports only regions
    /// that overlap the view asked).
    init(_ proxy: GeometryProxy) {
        guard #available(iOS 27.1, *) else { return }
        let r = Self.reach
        let row = CGRect(x: r, y: r, width: max(0, proxy.size.width - 2 * r), height: max(0, proxy.size.height - 2 * r))
        let near = row.insetBy(dx: 0, dy: -r)
        // Inactive regions too, so the row doesn't jump when the camera turns on or off.
        for region in proxy.reservedRegions(kind: .occlusion, options: .includeInactive) {
            let f = region.frame // in this view's space, the system's margins included
            guard f.intersects(near) else { continue }
            if f.midX >= row.midX {
                trailing = max(trailing, row.maxX - f.minX + Self.extra)
            } else {
                leading = max(leading, f.maxX - row.minX + Self.extra)
            }
        }
        // Never squeeze the row to nothing, whatever a region reports.
        let cap = row.width * 0.45
        leading = min(max(leading, 0), cap)
        trailing = min(max(trailing, 0), cap)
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

    func body(content: Content) -> some View {
        content
            .padding(.leading, clearance.leading)
            .padding(.trailing, clearance.trailing)
            // Measured round the outside of the padding, so the measurement doesn't move
            // with it, and in a GeometryReader's body, as in Apple's examples.
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: ClearanceKey.self, value: OcclusionClearance(proxy))
                }
                .padding(-OcclusionClearance.reach)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .onPreferenceChange(ClearanceKey.self) { value in
                #if DEBUG
                OcclusionProbe.log("clearance leading=\(value.leading) trailing=\(value.trailing)")
                #endif
                Task { @MainActor in clearance = value }
            }
    }
}
