import SwiftUI
import UIKit
import SceneKit

/// The room Spindle is set in: the surface the machines and the crate stand on, the
/// light over them, the wood of the crate, the ink of the words printed on the table,
/// and how a newly made mixtape is dressed. Chosen once in Settings › Look; everything
/// that draws the room reads it from here, so another room is one more case below.
enum SpindleEnvironment: String, CaseIterable, Identifiable {
    case analogStudio, midnightHiFi

    /// A new install, and any stored value this version doesn't know.
    static let standard: SpindleEnvironment = .analogStudio

    var id: String { rawValue }

    var name: String {
        switch self {
        case .analogStudio: "Analog Studio"
        case .midnightHiFi: "Midnight Hi-Fi"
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
        }
    }

    // MARK: The crate

    /// The crate's wood (Skin, flat grain running across); the drawn pine if it's missing.
    var crateWood: String {
        switch self {
        case .analogStudio: "crate_walnut"
        case .midnightHiFi: "crate_smoked_ash"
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
        }
    }

    // MARK: New mixtapes

    /// How a newly made mixtape is dressed. Only the default: every shell, label and
    /// lettering stays free to choose, and tapes already made are never changed.
    var newMixtapeShell: ShellStyle {
        switch self {
        case .analogStudio: return .clear
        case .midnightHiFi: return .smoke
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
