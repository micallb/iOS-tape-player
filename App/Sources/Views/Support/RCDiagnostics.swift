#if RC_DIAGNOSTICS
import SwiftUI
import UIKit

// Release-candidate builds only (the App Store workflow sets RC_DIAGNOSTICS on branches
// other than production; production builds are checked to be without it). A few lines
// at the foot of the screen saying what this device reports about what covers the
// screen, so a screenshot from a real iPhone Duo shows why the header sits where it does.

/// What the header's occlusion reader last saw.
enum OcclusionReport {
    static var reader = "reader: not run yet"
    static var reads = 0

    @MainActor static func note(reader v: UIView, window w: UIWindow, regions: [CGRect], clearance: OcclusionClearance) {
        reads += 1
        var system = "n/a (iOS < 27.1)"
        if #available(iOS 27.1, *) {
            let all = w.reservedRegions(kind: .occlusion, options: .includeInactive)
            system = all.isEmpty ? "none" : all.map { "\(r($0.frame))\($0.isActive ? "" : " off")" }.joined(separator: " ")
        }
        let me = v.convert(v.bounds, to: w)
        reader = """
        regions (window): \(system)
        header reader \(r(me)) inputs \(regions.count) -> trailing \(Int(clearance.trailing)) leading \(Int(clearance.leading)) · reads \(reads)
        """
    }

    static func r(_ c: CGRect) -> String { "\(Int(c.minX)),\(Int(c.minY)) \(Int(c.width))x\(Int(c.height))" }
}

struct RCDiagnostics: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack {
                Spacer()
                Text(Self.text())
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.leading)
                    .padding(6)
                    .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 6))
                    .padding(.bottom, 22)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @MainActor static func text() -> String {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        var u = utsname(); uname(&u)
        let model = withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let w = scenes.flatMap(\.windows).first(where: \.isKeyWindow)
        var lines = ["Spindle RC diagnostics · \(version) · iOS \(UIDevice.current.systemVersion) · \(model)"]
        if let w {
            let s = w.safeAreaInsets
            lines.append("window \(Int(w.bounds.width))x\(Int(w.bounds.height)) @\(Int(w.screen.scale))x · safe t\(Int(s.top)) l\(Int(s.left)) b\(Int(s.bottom)) r\(Int(s.right)) · known \(KnownOcclusions.regions(window: w.bounds.size).map(OcclusionReport.r))")
        } else {
            lines.append("no key window")
        }
        lines.append(OcclusionReport.reader)
        return lines.joined(separator: "\n")
    }
}
#endif
