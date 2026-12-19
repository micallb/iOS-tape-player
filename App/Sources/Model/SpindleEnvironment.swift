import SwiftUI
import UIKit
import SceneKit

/// The room Spindle is set in: the surface the machines and the crate stand on, the
/// light over them, the wood of the crate, the ink of the words printed on the table,
/// and how a newly made mixtape is dressed. Chosen once in Settings › Look; everything
/// that draws the room reads it from here, so another room is one more case below.
enum SpindleEnvironment: String, CaseIterable, Identifiable {
    case analogStudio, midnightHiFi
    /// Photographed rooms: a real table seen from a chair, the room behind it.
    case sundayAfternoon, tokyoTapeWorkshop, bedroom96

    /// A new install, and any stored value this version doesn't know.
    static let standard: SpindleEnvironment = .analogStudio

    var id: String { rawValue }

    var name: String {
        switch self {
        case .analogStudio: "Analog Studio"
        case .midnightHiFi: "Midnight Hi-Fi"
        case .sundayAfternoon: "Sunday Afternoon"
        case .tokyoTapeWorkshop: "Tokyo Tape Workshop"
        case .bedroom96: "Bedroom ’96"
        }
    }

    // MARK: The table

    var surface: TableSurface {
        switch self {
        case .analogStudio:
            TableSurface(texture: "env_analog_studio",
                         base: Color(red: 0.9, green: 0.85, blue: 0.78),
                         ink: Color(red: 0.16, green: 0.13, blue: 0.11),
                         isLight: true,
                         chip: Color(red: 0.16, green: 0.13, blue: 0.11).opacity(0.07),
                         chipEdge: Color(red: 0.16, green: 0.13, blue: 0.11).opacity(0.16),
                         row: Color.black.opacity(0.72),
                         accent: Color(red: 0.73, green: 0.29, blue: 0.2),
                         shadow: 0.42,
                         inkFloor: 0.3, inkScale: 0.75)
        case .midnightHiFi:
            TableSurface(texture: "env_midnight_hifi",
                         base: Color(red: 0.14, green: 0.16, blue: 0.2),
                         ink: Color(red: 0.95, green: 0.93, blue: 0.89),
                         isLight: false,
                         chip: Color.black.opacity(0.35),
                         chipEdge: Color.white.opacity(0.12),
                         row: Color.black.opacity(0.3),
                         accent: Color(red: 0.84, green: 0.58, blue: 0.27),
                         shadow: 0.6,
                         inkFloor: 0.12, inkScale: 0.9)
        case .sundayAfternoon:
            // A walnut table by a window: ivory words, a dark wash behind the bright room.
            TableSurface(texture: nil,
                         base: Color(red: 0.4, green: 0.22, blue: 0.12),
                         ink: Color(hex: 0xF7F0E4),
                         isLight: false,
                         chip: Color.black.opacity(0.32),
                         chipEdge: Color(hex: 0xD8C6B4).opacity(0.22),
                         row: Color.black.opacity(0.32),
                         accent: Color(red: 0.9, green: 0.63, blue: 0.33),
                         shadow: 0.5,
                         inkFloor: 0.14, inkScale: 0.88,
                         plates: RoomPlates(name: "sunday_afternoon"),
                         topWash: .black, washStrength: 0.6, washEnd: 0.32)
        case .tokyoTapeWorkshop:
            // A sage cutting mat on a workbench: ivory words, a lighter wash (the mat is darker).
            TableSurface(texture: nil,
                         base: Color(red: 0.34, green: 0.41, blue: 0.29),
                         ink: Color(hex: 0xF6F1E7),
                         isLight: false,
                         chip: Color.black.opacity(0.3),
                         chipEdge: Color(hex: 0xD5DBCA).opacity(0.24),
                         row: Color.black.opacity(0.3),
                         accent: Color(red: 0.93, green: 0.6, blue: 0.32),
                         shadow: 0.45,
                         inkFloor: 0.14, inkScale: 0.88,
                         plates: RoomPlates(name: "tokyo_tape_workshop"),
                         topWash: .black, washStrength: 0.5, washEnd: 0.3)
        case .bedroom96:
            // A birch desk in daylight: charcoal words, a pale wash behind the bright room.
            TableSurface(texture: nil,
                         base: Color(red: 0.76, green: 0.51, blue: 0.32),
                         ink: Color(hex: 0x272727),
                         isLight: true,
                         chip: Color(hex: 0x272727).opacity(0.08),
                         chipEdge: Color(hex: 0x49403B).opacity(0.2),
                         row: Color.black.opacity(0.72),
                         accent: Color(red: 0.7, green: 0.27, blue: 0.18),
                         shadow: 0.42,
                         inkFloor: 0.32, inkScale: 0.72,
                         plates: RoomPlates(name: "bedroom_96"),
                         topWash: Color(hex: 0xF6EEE2), washStrength: 0.6, washEnd: 0.32)
        }
    }

    // MARK: The crate

    /// The crate's wood (Skin, flat grain running across); the drawn pine if it's missing.
    var crateWood: String {
        switch self {
        case .analogStudio: "crate_walnut"
        case .midnightHiFi, .tokyoTapeWorkshop: "crate_smoked_ash"
        case .sundayAfternoon, .bedroom96: "crate_walnut"
        }
    }

    // MARK: The light

    var lighting: StageLighting {
        switch self {
        case .analogStudio:
            // A big soft window up to the left on a bright room: a neutral-warm key, a
            // generous fill so nothing goes muddy, shadows that ground without staining.
            StageLighting(key: 830, keyColor: UIColor(red: 1, green: 0.97, blue: 0.93, alpha: 1),
                          shadow: 0.36,
                          rim: 220, rimColor: UIColor(red: 0.94, green: 0.95, blue: 1, alpha: 1),
                          fill: 140, fillColor: UIColor(red: 1, green: 0.98, blue: 0.95, alpha: 1),
                          room: 0.92, clearPlastic: 0.88)
        case .midnightHiFi:
            // A darker room: the same soft key, a stronger cool rim so black machines keep
            // their outline against the slate, and a little less fill.
            StageLighting(key: 800, keyColor: UIColor(red: 1, green: 0.95, blue: 0.88, alpha: 1),
                          shadow: 0.5,
                          rim: 340, rimColor: UIColor(red: 0.86, green: 0.9, blue: 1, alpha: 1),
                          fill: 115, fillColor: UIColor(red: 0.92, green: 0.94, blue: 1, alpha: 1),
                          room: 0.9)
        // The photographed rooms are lit from a window or lamp up to the right, so their
        // machines' shadows fall to the left like the room's own. Starting estimates from
        // the photographs (asset-manifest.json), not measurements: tune on the device.
        case .sundayAfternoon:
            // Soft window light around 4800 K, warm neutral fill about half the key.
            StageLighting(key: 820, keyColor: UIColor(red: 1, green: 0.93, blue: 0.85, alpha: 1),
                          shadow: 0.42,
                          rim: 200, rimColor: UIColor(red: 0.96, green: 0.95, blue: 0.98, alpha: 1),
                          fill: 150, fillColor: UIColor(red: 1, green: 0.96, blue: 0.9, alpha: 1),
                          room: 0.9, keyFromRight: true)
        case .tokyoTapeWorkshop:
            // A warm task lamp around 4600 K; cooler, stronger fill from the window to the left.
            StageLighting(key: 790, keyColor: UIColor(red: 1, green: 0.91, blue: 0.82, alpha: 1),
                          shadow: 0.38,
                          rim: 240, rimColor: UIColor(red: 0.88, green: 0.93, blue: 1, alpha: 1),
                          fill: 175, fillColor: UIColor(red: 0.94, green: 0.97, blue: 1, alpha: 1),
                          room: 0.9, keyFromRight: true)
        case .bedroom96:
            // Daylight around 5000 K on a pale desk: neutral fill, no purple cast.
            StageLighting(key: 830, keyColor: UIColor(red: 1, green: 0.95, blue: 0.89, alpha: 1),
                          shadow: 0.4,
                          rim: 200, rimColor: UIColor(red: 0.97, green: 0.97, blue: 1, alpha: 1),
                          fill: 150, fillColor: UIColor(red: 1, green: 0.98, blue: 0.95, alpha: 1),
                          room: 0.92, clearPlastic: 0.88, keyFromRight: true)
        }
    }

    // MARK: New mixtapes

    /// How a newly made mixtape is dressed. Only the default: every shell, label and
    /// lettering stays free to choose, and tapes already made are never changed.
    var newMixtapeShell: ShellStyle {
        switch self {
        case .analogStudio, .sundayAfternoon, .bedroom96: return .clear
        case .midnightHiFi, .tokyoTapeWorkshop: return .smoke
        }
    }
    var newMixtapeLabel: LabelStyle { .classic }
    var newMixtapeInk: InkStyle { .typewriter }
}

/// The surface everything stands on, and how words and small controls printed straight
/// on it are coloured so they read on it.
struct TableSurface {
    /// The photograph of the surface (Skin), aspect-filled, never stretched.
    var texture: String?
    /// Shown under the photograph, and instead of it if it's missing.
    var base: Color
    /// Words and symbols on the table.
    var ink: Color
    var isLight: Bool
    /// The round buttons and fields on the table.
    var chip: Color
    var chipEdge: Color
    /// Behind a row of the plain list, so its white words read on any surface.
    var row: Color
    var accent: Color
    /// How dark a machine's shadow on the table is.
    var shadow: Double
    /// How the faint ink levels are raised on this surface (strength = floor + scale ×
    /// level), so captions keep their contrast on it.
    var inkFloor: Double = 0
    var inkScale: Double = 1
    /// A photographed room instead of a flat texture: one plate per screen shape.
    var plates: RoomPlates? = nil
    /// A soft wash down from the top edge, so words over a bright wall or window read; it
    /// fades out by `washEnd` of the height.
    var topWash: Color? = nil
    var washStrength: Double = 0
    var washEnd: Double = 0.3

    /// The dark felt Spindle had before rooms: kept for the sheets that open over the
    /// player (a case and booklet, liner notes), which stay dark in every room.
    static let felt = TableSurface(texture: nil, base: Color(red: 0.075, green: 0.075, blue: 0.085),
                                   ink: .white, isLight: false,
                                   chip: Color.black.opacity(0.35), chipEdge: Color.white.opacity(0.12),
                                   row: Color.black.opacity(0.25), accent: .orange, shadow: 0.6)
}

/// The lights of a 3D stage (see Objects3D.baseScene).
struct StageLighting {
    var key: CGFloat
    var keyColor: UIColor
    var shadow: CGFloat
    var rim: CGFloat
    var rimColor: UIColor
    var fill: CGFloat
    var fillColor: UIColor
    /// Strength of the room reflected in glossy parts.
    var room: CGFloat
    /// How bright clear plastic (cases, clear shells) is drawn: a little under full on a
    /// light table, where its lit edges would otherwise burn out to white.
    var clearPlastic: CGFloat = 1
    /// The key light comes from up to the right (shadows fall left) rather than the left.
    var keyFromRight = false
}

/// The three photographs of one room: the tall cover screen, an upright inner screen and
/// a wide one (Skin, "<name>_cover", "_portrait", "_landscape"). The one whose shape is
/// nearest the space it fills is used, aspect-filled from the top so the back edge of the
/// table stays high and the table runs to the bottom.
struct RoomPlates: Equatable {
    let name: String

    enum Shape: String, CaseIterable {
        case cover, portrait, landscape
        /// The photograph's pixel size (asset-manifest.json).
        var pixels: CGSize {
            switch self {
            case .cover: CGSize(width: 1440, height: 3120)
            case .portrait: CGSize(width: 2100, height: 3000)
            case .landscape: CGSize(width: 3000, height: 2100)
            }
        }
        /// The shape it is next to: what folding or unfolding is likely to need next.
        var neighbour: Shape { self == .portrait ? .cover : .portrait }
    }

    func file(_ shape: Shape) -> String { "\(name)_\(shape.rawValue)" }

    /// The plate nearest in shape to a space (by aspect ratio, compared as a ratio).
    static func shape(for size: CGSize) -> Shape {
        guard size.width > 0, size.height > 0 else { return .portrait }
        let r = log(size.height / size.width)
        return Shape.allCases.min { abs(log($0.pixels.height / $0.pixels.width) - r) < abs(log($1.pixels.height / $1.pixels.width) - r) } ?? .portrait
    }
}

// MARK: - Handing it down the view tree

private struct SpindleEnvironmentKey: EnvironmentKey {
    static let defaultValue = SpindleEnvironment.standard
}

private struct TableSurfaceKey: EnvironmentKey {
    static let defaultValue = TableSurface.felt
}

extension EnvironmentValues {
    /// The room chosen in Settings (lights and crate wood in 3D).
    var spindleEnvironment: SpindleEnvironment {
        get { self[SpindleEnvironmentKey.self] }
        set { self[SpindleEnvironmentKey.self] = newValue }
    }

    /// The surface the current view is drawn on. The dark felt unless a view is set on
    /// the room's table (RootView), so sheets and anything not on the table keep their look.
    var tableSurface: TableSurface {
        get { self[TableSurfaceKey.self] }
        set { self[TableSurfaceKey.self] = newValue }
    }
}

extension View {
    /// Draw this on the room's table: its background, and ink for words on it.
    func onTable(_ env: SpindleEnvironment) -> some View {
        environment(\.spindleEnvironment, env)
            .environment(\.tableSurface, env.surface)
    }

    /// Back on the dark felt (for sheets over the table).
    func onFelt() -> some View {
        environment(\.tableSurface, .felt)
    }
}

/// Ink for words and symbols printed straight on the table. `level` is how strong it
/// is on the dark felt (what `.white.opacity(level)` was); each room raises the faint
/// levels as its surface needs, so captions still read.
struct TableInk: ShapeStyle {
    var level: Double = 1

    func resolve(in environment: EnvironmentValues) -> Color {
        let s = environment.tableSurface
        return s.ink.opacity(min(1, s.inkFloor + s.inkScale * level))
    }
}

extension ShapeStyle where Self == TableInk {
    static func tableInk(_ level: Double = 1) -> TableInk { TableInk(level: level) }
}

// MARK: - 3D

extension Objects3D {
    /// Cached crate wood per room (decoded once).
    @MainActor private static var woods: [SpindleEnvironment: UIImage] = [:]

    @MainActor static func crateWood(for env: SpindleEnvironment) -> UIImage {
        if let w = woods[env] { return w }
        let w = Skin.image(env.crateWood) ?? woodImage
        woods[env] = w
        return w
    }

    static let woodMaterialName = "spindle.wood"
    static let clearMaterialName = "spindle.clear"
    /// The room's level for clear plastic made from now on (set by apply).
    static var clearPlasticLevel: CGFloat = SpindleEnvironment.standard.lighting.clearPlastic

    /// Light a stage built by baseScene for a room, and give its crate the room's wood.
    /// Only does anything when the room changed, so it's free to call on every update.
    @MainActor static func apply(_ env: SpindleEnvironment, to scene: SCNScene?) {
        clearPlasticLevel = env.lighting.clearPlastic
        guard let scene else { return }
        let tag = "spindle.env." + env.rawValue
        let root = scene.rootNode
        guard root.name != tag else { return }
        root.name = tag
        let l = env.lighting
        scene.lightingEnvironment.intensity = l.room
        if let key = root.childNode(withName: "spindle.key", recursively: false)?.light {
            key.intensity = l.key
            key.color = l.keyColor
            key.shadowColor = UIColor(white: 0, alpha: l.shadow)
        }
        if let rim = root.childNode(withName: "spindle.rim", recursively: false)?.light {
            rim.intensity = l.rim
            rim.color = l.rimColor
        }
        // Mirror the key (and the rim behind) for a room lit from the right.
        let side: Float = l.keyFromRight ? -1 : 1
        if let keyNode = root.childNode(withName: "spindle.key", recursively: false) {
            keyNode.position = SCNVector3(-180 * side, 420, 260)
            keyNode.look(at: SCNVector3Zero)
        }
        if let rimNode = root.childNode(withName: "spindle.rim", recursively: false) {
            rimNode.position = SCNVector3(220 * side, 160, -260)
            rimNode.look(at: SCNVector3Zero)
        }
        if let fill = root.childNode(withName: "spindle.fill", recursively: false)?.light {
            fill.intensity = l.fill
            fill.color = l.fillColor
        }
        let wood = crateWood(for: env)
        let clear = UIColor(white: l.clearPlastic, alpha: 1)
        root.enumerateHierarchy { node, _ in
            for m in node.geometry?.materials ?? [] {
                if m.name == woodMaterialName { m.diffuse.contents = wood }
                if m.name == clearMaterialName { m.multiply.contents = clear }
            }
        }
    }
}
