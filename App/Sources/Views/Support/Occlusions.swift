import SwiftUI
import UIKit

extension View {
    /// Keeps a row of controls out from under hardware that covers the screen, such as
    /// the front camera on the iPhone Duo's cover screen. The player is drawn edge to
    /// edge, so its header would otherwise put Settings right under the camera.
    ///
    /// Uses the system's reserved regions (iOS 27.1): wherever an occlusion crosses the
    /// row, or comes close to it, the row is inset from that side, past the region and
    /// its system margin, plus room of our own. A safe area that is cut in on one side
    /// only (the cover screen's camera and status column) counts as such a region too.
    /// And on the Duo's cover screen the camera's place is known, so the row clears it
    /// from its first layout whatever the system reports. Everywhere else nothing moves.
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

    /// From region frames in the space of a reader laid out `reach` points bigger than
    /// the row on every side (the system reports only regions that overlap the view it
    /// is asked about, so this catches ones just outside the row too).
    init(regions: [CGRect], readerSize size: CGSize, rightToLeft: Bool) {
        let r = Self.reach
        let row = CGRect(x: r, y: r, width: max(0, size.width - 2 * r), height: max(0, size.height - 2 * r))
        self.init(regions: regions, row: row, rightToLeft: rightToLeft)
    }

    /// From region frames and the row's frame, in the same (unmirrored) space.
    init(regions: [CGRect], row: CGRect, rightToLeft: Bool) {
        let near = row.insetBy(dx: 0, dy: -Self.reach)
        var left: CGFloat = 0, right: CGFloat = 0
        for f in regions where f.intersects(near) {
            if f.midX >= row.midX {
                right = max(right, row.maxX - f.minX + Self.extra)
            } else {
                left = max(left, f.maxX - row.minX + Self.extra)
            }
        }
        // Never squeeze the row to nothing, whatever a region reports.
        let cap = row.width * 0.45
        left = min(max(left, 0), cap)
        right = min(max(right, 0), cap)
        leading = rightToLeft ? right : left
        trailing = rightToLeft ? left : right
    }

    /// The bigger inset on each side.
    func union(_ o: OcclusionClearance) -> OcclusionClearance {
        var c = OcclusionClearance()
        c.leading = max(leading, o.leading)
        c.trailing = max(trailing, o.trailing)
        return c
    }

    /// For a row at `row` in its window's space (as SwiftUI's global frame gives it).
    @MainActor static func known(row: CGRect, rightToLeft: Bool) -> OcclusionClearance {
        guard let size = KnownOcclusions.windowSize() else { return OcclusionClearance() }
        return OcclusionClearance(regions: KnownOcclusions.regions(window: size), row: row, rightToLeft: rightToLeft)
    }
}

/// Hardware whose place on the screen is known in advance, for when the system's report
/// of it is late, missing or wrong: the iPhone Duo's cover screen, 466 x 678 points
/// upright, has its front camera near the top right. This is the camera with the
/// system's margin round it, as the iPhone Duo simulator reports it (the hole itself is
/// 37 points across, at x 400, y 29).
enum KnownOcclusions {
    static func regions(window size: CGSize) -> [CGRect] {
        if abs(size.width - 466) < 1, abs(size.height - 678) < 1 {
            return [CGRect(x: 382, y: 0, width: 84, height: 82)]
        }
        return []
    }

    /// The size of the window the app is in: SwiftUI's global space.
    @MainActor static func windowSize() -> CGSize? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        return (windows.first(where: \.isKeyWindow) ?? windows.first)?.bounds.size
    }
}

private struct ClearOfOcclusions: ViewModifier {
    /// What the system reports (through the reader below).
    @State private var clearance = OcclusionClearance()
    /// What is known about the screen, worked out from the row's own place on it.
    @State private var known = OcclusionClearance()
    @State private var row: CGRect?
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        let c = clearance.union(known)
        content
            .padding(.leading, c.leading)
            .padding(.trailing, c.trailing)
            // Both measured round the outside of the padding, so the measurement doesn't
            // move with it.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                row = frame
                updateKnown()
            }
            // Again shortly after, in case the window wasn't there to measure at first.
            .task {
                for delay in [0.3, 1.0, 3.0] {
                    try? await Task.sleep(for: .seconds(delay))
                    updateKnown()
                }
            }
            .background {
                OcclusionReader { new in
                    #if DEBUG
                    OcclusionProbe.log("clearance leading=\(new.leading) trailing=\(new.trailing)")
                    #endif
                    withAnimation(.easeOut(duration: 0.2)) { clearance = new }
                }
                .padding(-OcclusionClearance.reach)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }

    private func updateKnown() {
        guard let row else { return }
        let new = OcclusionClearance.known(row: row, rightToLeft: direction == .rightToLeft)
        if new != known { withAnimation(.easeOut(duration: 0.2)) { known = new } }
    }
}

/// Reads the reserved regions through UIKit, the one place Apple documents being told
/// when they change: UIKit notes the regions read in `updateConstraints()` and runs it
/// again when they change. That matters because the regions arrive a moment after the
/// first layout, and nothing about the row's own size or position changes when they do,
/// so a value worked out once during layout stays at "nothing in the way".
private struct OcclusionReader: UIViewRepresentable {
    let onChange: (OcclusionClearance) -> Void

    func makeUIView(context: Context) -> ReaderView {
        let v = ReaderView()
        v.isUserInteractionEnabled = false
        v.isAccessibilityElement = false
        v.backgroundColor = .clear
        v.onChange = onChange
        return v
    }

    func updateUIView(_ v: ReaderView, context: Context) {
        v.onChange = onChange
        v.recheck()
    }

    final class ReaderView: UIView {
        var onChange: ((OcclusionClearance) -> Void)?
        private var reported: OcclusionClearance?
        private var followUps: [DispatchWorkItem] = []

        override class var requiresConstraintBasedLayout: Bool { true }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            followUps.forEach { $0.cancel() }
            followUps = []
            guard window != nil else { return }
            recheck()
            // A safety net in case the regions come in without UIKit asking again.
            for delay in [0.5, 1.5, 3.0, 6.0] {
                let item = DispatchWorkItem { [weak self] in self?.recheck() }
                followUps.append(item)
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            recheck()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            recheck()
        }

        func recheck() {
            setNeedsUpdateConstraints()
            updateConstraintsIfNeeded()
        }

        override func updateConstraints() {
            read()
            super.updateConstraints()
        }

        private func read() {
            guard let w = window, bounds.width > 0 else { return }
            var frames: [CGRect] = []
            if #available(iOS 27.1, *) {
                // Inactive ones too, so the row doesn't jump when the camera turns on or off.
                frames = reservedRegions(kind: .occlusion, options: .includeInactive).map(\.frame) // margins included
            }
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "occlusionSafeAreaOnly") { frames = [] }
            #endif
            // Where the camera is known to be (the Duo's cover screen).
            frames += KnownOcclusions.regions(window: w.bounds.size).map { w.convert($0, to: self) }
            // Belt and braces, and for systems without reserved regions: a window whose
            // safe area is cut in on one side only has something over that side (on the
            // Duo's cover screen, the camera and the status column). Phones in landscape
            // are cut in on both sides alike and are left as they are.
            let s = w.safeAreaInsets
            if abs(s.left - s.right) > 1 {
                let b = w.bounds
                let strip = s.right > s.left
                    ? CGRect(x: b.maxX - s.right, y: b.minY, width: s.right, height: b.height)
                    : CGRect(x: b.minX, y: b.minY, width: s.left, height: b.height)
                frames.append(w.convert(strip, to: self))
            }
            let new = OcclusionClearance(regions: frames, readerSize: bounds.size,
                                         rightToLeft: effectiveUserInterfaceLayoutDirection == .rightToLeft)
            #if RC_DIAGNOSTICS
            OcclusionReport.note(reader: self, window: w, regions: frames, clearance: new)
            #endif
            guard new != reported else { return }
            reported = new
            // Not during this layout pass: SwiftUI picks it up on the next one.
            DispatchQueue.main.async { [weak self] in self?.onChange?(new) }
        }
    }
}
