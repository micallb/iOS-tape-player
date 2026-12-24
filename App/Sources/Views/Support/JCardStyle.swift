import SwiftUI

/// The J-card's type, in the app's own visual language (MB: the J-cards were designed
/// before the redesign; bring their type, layout, colour and finish in line). SF Pro set
/// with care: a semibold title with tight tracking, the artist as a tracked capitals line,
/// side labels tracked in the card's accent, figures in a monospaced face, hairline rules
/// and even margins on the app's spacing grid. The tape's own lettering (pen, typewriter
/// and the rest) still writes the words wherever the tape asks for it.
enum JCardType {
    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }
    static func titleTracking(_ size: CGFloat) -> CGFloat { -size * 0.012 }

    static func artist(_ size: CGFloat) -> Font { .system(size: size, weight: .medium) }
    static func artistTracking(_ size: CGFloat) -> CGFloat { size * 0.14 }

    /// "SIDE A", "TYPE IV": short capitals, tracked wide.
    static func label(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }
    static func labelTracking(_ size: CGFloat) -> CGFloat { size * 0.22 }

    static func song(_ size: CGFloat, current: Bool = false) -> Font { .system(size: size, weight: current ? .semibold : .regular) }
    static func note(_ size: CGFloat) -> Font { .system(size: size).italic() }

    /// Times, song numbers and lengths.
    static func figure(_ size: CGFloat) -> Font { .system(size: size, weight: .medium, design: .monospaced) }

    /// The card's margins: one unit of the app's spacing grid, scaled to the card.
    static func margin(_ width: CGFloat) -> CGFloat { max(ChromeSpace.m, (width * 0.06 / 4).rounded() * 4) }
}

/// A hairline across a J-card, in its ink.
struct JCardRule: View {
    let ink: Color
    var weight: CGFloat = 0.75
    var body: some View {
        Rectangle().fill(ink.opacity(0.22)).frame(height: weight)
    }
}

/// A short accent rule under a J-card's title block.
struct JCardAccentRule: View {
    let accent: Color
    var width: CGFloat = 28
    var body: some View {
        Capsule().fill(accent).frame(width: width, height: 2.5)
    }
}
