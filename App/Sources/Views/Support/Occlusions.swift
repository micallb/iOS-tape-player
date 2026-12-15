import SwiftUI

extension View {
    /// Keeps a row of controls out from under hardware that covers the screen, such as
    /// the front camera on the iPhone Duo's cover screen. The player is drawn edge to
    /// edge, so its header would otherwise put Settings right under the camera.
    ///
    /// Uses the system's reserved regions (iOS 27.1): wherever an occlusion crosses the
    /// row, the row is inset from that side. Everywhere else nothing moves.
    func clearOfOcclusions() -> some View { modifier(ClearOfOcclusions()) }
}

private struct ClearOfOcclusions: ViewModifier {
    @State private var insets = EdgeInsets()

    func body(content: Content) -> some View {
        content
            .padding(.leading, insets.leading)
            .padding(.trailing, insets.trailing)
            // Measured outside the padding: the row's own width doesn't change with it.
            .onGeometryChange(for: EdgeInsets.self) { proxy in
                Self.insets(in: proxy)
            } action: { insets = $0 }
    }

    private static func insets(in proxy: GeometryProxy) -> EdgeInsets {
        guard #available(iOS 27.1, *) else { return EdgeInsets() }
        let row = CGRect(origin: .zero, size: proxy.size)
        var leading: CGFloat = 0, trailing: CGFloat = 0
        // Inactive regions too, so the row doesn't jump when the camera turns on or off.
        for region in proxy.reservedRegions(kind: .occlusion, options: .includeInactive) {
            let r = region.frame // in this view's space, margins included
            guard r.intersects(row) else { continue }
            if r.midX >= row.midX {
                trailing = max(trailing, row.maxX - r.minX)
            } else {
                leading = max(leading, r.maxX)
            }
        }
        // Never squeeze the row to nothing, whatever a region reports.
        let cap = row.width * 0.4
        return EdgeInsets(top: 0, leading: min(leading, cap), bottom: 0, trailing: min(trailing, cap))
    }
}
