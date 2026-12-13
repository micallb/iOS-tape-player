import SwiftUI

// A machine drawn from a photograph of the real thing (Skin/face_<id>.webp plus the
// layout scripts/import_skin.py measured from it). The plate's cassette window and,
// on decks and boomboxes, its key slot are cut out; the live cassette and working keys
// sit behind the holes, so the real bezel overlaps them the way it does on the machine.

struct PlateLayout: Decodable {
    let size: [Double]
    /// x, y, width, height as fractions of the plate.
    let window: [Double]
    let keys: [Double]?
    var aspect: CGFloat { CGFloat(size[0] / max(size[1], 1)) }
}

struct KeyStripLayout: Decodable {
    let size: [Double]
    /// Five keys left to right: STOP/EJECT, REW, PLAY, FF, PAUSE.
    let keys: [[Double]]
    var aspect: CGFloat { CGFloat(size[0] / max(size[1], 1)) }
}

struct PlateAssets {
    let plate: UIImage
    let layout: PlateLayout
    let keys: UIImage?
    let keyLayout: KeyStripLayout?

    static func find(_ m: PlayerModel) -> PlateAssets? {
        guard let img = Skin.image("face_\(m.id)"),
              let layout = Skin.decode(PlateLayout.self, "face_\(m.id)"),
              layout.size.count == 2, layout.window.count == 4 else { return nil }
        var keys = Skin.image("keys_\(m.id)")
        var keyLayout = Skin.decode(KeyStripLayout.self, "keys_\(m.id)")
        let usable = keyLayout.map { l in l.keys.count >= 5 && l.keys.allSatisfy { r in r.count == 4 } } ?? false
        if !usable {
            keys = nil
            keyLayout = nil
        }
        return PlateAssets(plate: img, layout: layout, keys: keys, keyLayout: keyLayout)
    }
}

private func frac(_ r: [Double], in size: CGSize) -> CGRect {
    guard r.count == 4 else { return .zero }
    return CGRect(x: r[0] * size.width, y: r[1] * size.height, width: r[2] * size.width, height: r[3] * size.height)
}

/// The whole face when the chosen player has a photographed plate.
struct PhotoFace: View {
    let assets: PlateAssets
    let fullBleed: Bool
    let showTapes: (() -> Void)?
    let showSettings: () -> Void
    @Environment(AppSettings.self) var settings

    var body: some View {
        let m = settings.player
        let keysOnPlate = assets.layout.keys != nil
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("SPINDLE \(m.code)")
                        .font(.system(size: 12, weight: .black)).tracking(3)
                        .foregroundStyle(.white.opacity(0.75))
                    Text(m.name.uppercased() + " · \(String(m.year))")
                        .font(.system(size: 9, weight: .semibold)).tracking(1.5)
                        .foregroundStyle(.white.opacity(0.4))
                }
                Spacer()
                if let showTapes { RoundIcon(symbol: "square.stack.3d.down.right", label: "Tapes", action: showTapes) }
                RoundIcon(symbol: "slider.horizontal.3", label: "Settings", action: showSettings)
            }
            .padding(.horizontal, 4)
            Spacer(minLength: 0)
            // Walkmans whose keys are on their side edge (the blue TPS-L2, the gold WM-DD…)
            // get the keys in a column beside the machine, where your thumb would find them.
            let sideKeys = !keysOnPlate && assets.layout.aspect < 0.85 && assets.keyLayout != nil
            HStack(alignment: .center, spacing: 14) {
                PhotoPlate(assets: assets, onEmptyTap: showTapes ?? {})
                    .aspectRatio(assets.layout.aspect, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                if sideKeys, let img = assets.keys, let layout = assets.keyLayout {
                    PhotoKeyColumn(image: img, layout: layout)
                        .frame(width: 66)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            TrackStrip(style: m.display)
            if !keysOnPlate && !sideKeys {
                // A fixed height, so the plate can never squeeze the keys away.
                if let img = assets.keys, let layout = assets.keyLayout {
                    PhotoKeys(image: img, layout: layout)
                        .aspectRatio(layout.aspect, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .frame(height: 88)
                } else {
                    TransportKeys().frame(height: 70)
                }
            }
        }
        .padding(.horizontal, fullBleed ? 14 : 8)
        .padding(.top, fullBleed ? 8 : 4)
        .padding(.bottom, fullBleed ? 10 : 4)
    }
}

private struct RoundIcon: View {
    let symbol: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 38, height: 38)
                .background(Circle().fill(.black.opacity(0.35)))
                .overlay(Circle().strokeBorder(.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The plate itself with the tape (and keys) behind its cut-outs.
struct PhotoPlate: View {
    let assets: PlateAssets
    var onEmptyTap: () -> Void = {}

    var body: some View {
        GeometryReader { geo in
            let s = geo.size
            // Grow the openings a little so the plate's bezel always overlaps their edges.
            let win = frac(assets.layout.window, in: s).insetBy(dx: -3, dy: -3)
            ZStack(alignment: .topLeading) {
                Color.black
                    .frame(width: win.width, height: win.height)
                    .offset(x: win.minX, y: win.minY)
                CassetteBay(onEmptyTap: onEmptyTap, bare: true)
                    .frame(width: win.width, height: win.height)
                    .offset(x: win.minX, y: win.minY)
                if let k = assets.layout.keys {
                    let slot = frac(k, in: s).insetBy(dx: -3, dy: -3)
                    Color.black
                        .frame(width: slot.width, height: slot.height)
                        .offset(x: slot.minX, y: slot.minY)
                    Group {
                        if let img = assets.keys, let layout = assets.keyLayout {
                            PhotoKeys(image: img, layout: layout)
                        } else {
                            TransportKeys().padding(4)
                        }
                    }
                    .frame(width: slot.width, height: slot.height)
                    .offset(x: slot.minX, y: slot.minY)
                }
                Image(uiImage: assets.plate)
                    .resizable()
                    .frame(width: s.width, height: s.height)
                    .allowsHitTesting(false)
            }
            .frame(width: s.width, height: s.height, alignment: .topLeading)
        }
        .shadow(color: .black.opacity(0.6), radius: 18, y: 12)
    }
}

/// What each of the five photographed keys does, and whether the mechanism holds it down.
private struct KeyLogic {
    let deck: DeckController

    func label(_ i: Int) -> String {
        ["Stop / eject", "Rewind", "Play", "Fast forward", "Pause"][i]
    }

    func latched(_ i: Int) -> Bool {
        switch i {
        case 1: deck.transport == .rewind || deck.cue == -1
        case 2: deck.transport == .playing
        case 3: deck.transport == .fastForward || deck.cue == 1
        case 4: deck.isPaused
        default: false
        }
    }

    func down(_ i: Int) {
        switch i {
        case 0: deck.pressStop()
        case 1: deck.pressRewind(down: true)
        case 2: deck.pressPlay()
        case 3: deck.pressFastForward(down: true)
        default: deck.togglePause()
        }
    }

    func up(_ i: Int) {
        if i == 1 { deck.pressRewind(down: false) }
        if i == 3 { deck.pressFastForward(down: false) }
    }
}

/// Photographed transport keys laid out as photographed (in a row, or stretched into a
/// key slot cut in a plate). They go down when pressed and stay down when latched.
struct PhotoKeys: View {
    let image: UIImage
    let layout: KeyStripLayout
    @Environment(DeckController.self) var deck

    var body: some View {
        let logic = KeyLogic(deck: deck)
        GeometryReader { geo in
            let s = geo.size
            let kx = s.width / CGFloat(layout.size[0]), ky = s.height / CGFloat(layout.size[1])
            ZStack(alignment: .topLeading) {
                ForEach(0..<5, id: \.self) { i in
                    let r = frac(layout.keys[i], in: s)
                    PhotoKey(image: image, norm: layout.keys[i], strip: layout.size, kx: kx, ky: ky,
                             label: logic.label(i), latched: logic.latched(i),
                             down: { logic.down(i) }, up: { logic.up(i) })
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                }
            }
            .frame(width: s.width, height: s.height, alignment: .topLeading)
        }
    }
}

/// The same keys stacked in a column, for machines whose keys are on their edge.
struct PhotoKeyColumn: View {
    let image: UIImage
    let layout: KeyStripLayout
    @Environment(DeckController.self) var deck

    var body: some View {
        let logic = KeyLogic(deck: deck)
        GeometryReader { geo in
            let w = geo.size.width
            // Scale so the widest key fills the column.
            let widest = layout.keys.prefix(5).map { $0[2] * layout.size[0] }.max() ?? 1
            let k = w / CGFloat(widest)
            VStack(spacing: 10) {
                ForEach(0..<5, id: \.self) { i in
                    let r = layout.keys[i]
                    PhotoKey(image: image, norm: r, strip: layout.size, kx: k, ky: k,
                             label: logic.label(i), latched: logic.latched(i),
                             down: { logic.down(i) }, up: { logic.up(i) })
                        .frame(width: CGFloat(r[2] * layout.size[0]) * k, height: CGFloat(r[3] * layout.size[1]) * k)
                }
            }
            .frame(width: w, height: geo.size.height)
        }
    }
}

private struct PhotoKey: View {
    let image: UIImage
    /// The key's rectangle as fractions of the strip, and the strip's size in pixels.
    let norm: [Double]
    let strip: [Double]
    /// Points per strip pixel, horizontally and vertically.
    let kx: CGFloat
    let ky: CGFloat
    let label: String
    let latched: Bool
    let down: () -> Void
    let up: () -> Void
    @State private var pressed = false

    var body: some View {
        let isDown = pressed || latched
        let sw = CGFloat(strip[0]) * kx, sh = CGFloat(strip[1]) * ky
        let x = CGFloat(norm[0]) * sw, y = CGFloat(norm[1]) * sh
        let w = CGFloat(norm[2]) * sw, h = CGFloat(norm[3]) * sh
        Image(uiImage: image)
            .resizable()
            .frame(width: sw, height: sh)
            .offset(x: -x, y: -y)
            .frame(width: w, height: h, alignment: .topLeading)
            .clipped()
            .brightness(isDown ? -0.09 : 0)
            .scaleEffect(isDown ? 0.975 : 1, anchor: .bottom)
            .offset(y: isDown ? h * 0.06 : 0)
            .shadow(color: .black.opacity(isDown ? 0.25 : 0.55), radius: isDown ? 1 : 3, y: isDown ? 1 : 3)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !pressed { pressed = true; down() } }
                    .onEnded { _ in pressed = false; up() }
            )
            .animation(.spring(response: 0.11, dampingFraction: 0.55), value: isDown)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { down(); up() }
    }
}
