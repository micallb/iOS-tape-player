#if DEBUG
import SwiftUI
import UIKit

/// Diagnostics for the cover-screen camera (marketing branch only, never shipped):
/// with -occlusionProbe YES, logs what each way of reading the reserved regions sees
/// to Documents/occlusion.txt and outlines the regions on screen.
enum OcclusionProbe {
    static var on: Bool { UserDefaults.standard.bool(forKey: "occlusionProbe") || UserDefaults.standard.bool(forKey: "deckProbe") }
    static let start = Date()
    static var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("occlusion.txt")
    }

    static func log(_ s: String) {
        guard on else { return }
        let line = String(format: "%6.2f ", Date().timeIntervalSince(start)) + s + "\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    static func r(_ c: CGRect) -> String {
        String(format: "(%.1f,%.1f %.1fx%.1f)", c.minX, c.minY, c.width, c.height)
    }

    static func describe(_ p: GeometryProxy) -> String {
        var s = "size=\(String(format: "%.1fx%.1f", p.size.width, p.size.height)) global=\(r(p.frame(in: .global))) safe=(t\(p.safeAreaInsets.top) l\(p.safeAreaInsets.leading) b\(p.safeAreaInsets.bottom) r\(p.safeAreaInsets.trailing))"
        if #available(iOS 27.1, *) {
            let all = p.reservedRegions(kind: .occlusion, options: .includeInactive)
            s += " occlusion=[" + all.map { "\(r($0.frame)) margins=(t\($0.margins.top) l\($0.margins.leading) b\($0.margins.bottom) r\($0.margins.trailing)) active=\($0.isActive)" }.joined(separator: "; ") + "]"
            s += " active=\(p.reservedRegions(kind: .occlusion).count) division=\(p.reservedRegions(kind: .division, options: .includeInactive).count)"
        } else {
            s += " (before iOS 27.1)"
        }
        return s
    }

    /// The UIKit view of the same thing, from the window.
    static func logWindow(_ tag: String) {
        guard on else { return }
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for w in scene.windows {
                var s = "\(tag) window=\(r(w.bounds)) screen=\(r(scene.screen.bounds)) scale=\(scene.screen.scale) safe=\(w.safeAreaInsets) key=\(w.isKeyWindow)"
                if #available(iOS 27.1, *) {
                    let all = w.reservedRegions(kind: .occlusion, options: .includeInactive)
                    s += " uikit-occlusion=[" + all.map { "\(r($0.frame)) margins=\($0.margins) active=\($0.isActive)" }.joined(separator: "; ") + "]"
                }
                log(s)
            }
        }
    }
}

extension View {
    /// Logs the reserved regions this view sees, read two ways.
    @ViewBuilder func occlusionProbe(_ name: String) -> some View {
        if OcclusionProbe.on {
            self
                .onGeometryChange(for: String.self) { OcclusionProbe.describe($0) } action: {
                    OcclusionProbe.log("\(name) onGeometryChange: \($0)")
                }
                .background {
                    GeometryReader { p in
                        let _ = OcclusionProbe.log("\(name) GeometryReader body: \(OcclusionProbe.describe(p))")
                        Color.clear
                    }
                }
        } else {
            self
        }
    }
}

/// Outlines every occlusion region over the whole screen, red, with its frame written in.
struct OcclusionOverlay: View {
    @State private var tick = 0
    var body: some View {
        GeometryReader { p in
            let _ = OcclusionProbe.log("root(\(tick)) GeometryReader body: \(OcclusionProbe.describe(p))")
            if #available(iOS 27.1, *) {
                ForEach(Array(p.reservedRegions(kind: .occlusion, options: .includeInactive).enumerated()), id: \.offset) { _, reg in
                    Rectangle().stroke(.red, lineWidth: 1)
                        .frame(width: reg.frame.width, height: reg.frame.height)
                        .position(x: reg.frame.midX, y: reg.frame.midY)
                    Text(OcclusionProbe.r(reg.frame)).font(.system(size: 9, weight: .bold)).foregroundStyle(.red)
                        .position(x: min(max(reg.frame.midX, 70), p.size.width - 70), y: reg.frame.maxY + 8)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .task {
            for s in [0.5, 2.0, 5.0, 9.0] {
                try? await Task.sleep(for: .seconds(s))
                OcclusionProbe.logWindow("t+\(s)")
                tick += 1
            }
        }
    }
}

/// The first fix (onGeometryChange), kept on this branch only to compare against.
private struct FirstFixClearance: ViewModifier {
    @State private var insets = EdgeInsets()
    func body(content: Content) -> some View {
        content
            .padding(.leading, insets.leading)
            .padding(.trailing, insets.trailing)
            .onGeometryChange(for: EdgeInsets.self) { proxy in
                guard #available(iOS 27.1, *) else { return EdgeInsets() }
                let row = CGRect(origin: .zero, size: proxy.size)
                var leading: CGFloat = 0, trailing: CGFloat = 0
                for region in proxy.reservedRegions(kind: .occlusion, options: .includeInactive) {
                    let r = region.frame
                    guard r.intersects(row) else { continue }
                    if r.midX >= row.midX { trailing = max(trailing, row.maxX - r.minX) } else { leading = max(leading, r.maxX) }
                }
                let cap = row.width * 0.4
                return EdgeInsets(top: 0, leading: min(leading, cap), bottom: 0, trailing: min(trailing, cap))
            } action: { insets = $0; OcclusionProbe.log("first-fix insets trailing=\($0.trailing)") }
    }
}

extension View {
    /// -occlusionFirstFix YES swaps in the first fix, to compare.
    @ViewBuilder func probeClearance() -> some View {
        if UserDefaults.standard.bool(forKey: "occlusionFirstFix") {
            modifier(FirstFixClearance())
        } else {
            clearOfOcclusions()
        }
    }
}
#endif

#if DEBUG
/// With -deckProbe YES: logs the deck and its audio every second (to occlusion.txt).
struct DeckProbe: View {
    @Environment(DeckController.self) var deck
    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .onReceive(NotificationCenter.default.publisher(for: .appleMusicProblem)) { note in
                OcclusionProbe.log("deck problem: \(note.object as? String ?? "?")")
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                OcclusionProbe.log("deck app: background")
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                OcclusionProbe.log("deck app: foreground")
            }
            .task {
                for i in 0..<400 {
                    try? await Task.sleep(for: .seconds(1))
                    OcclusionProbe.log("deck t\(i): \(deck.debugState)")
                }
            }
    }
}
#endif
