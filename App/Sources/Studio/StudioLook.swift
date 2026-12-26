import SwiftUI
import SceneKit
import Observation

// MARK: - Crate materials

/// What the crate and the shelf's boards are made of, chosen apart from the room. The
/// room's own wood, walnut and smoked ash are free (they were the rooms' woods before);
/// the four Studio finishes come from the Studio material set.
enum CrateMaterial: String, CaseIterable, Identifiable {
    case room
    case walnut, smokedAsh
    case darkWalnut, paleAsh, blackAsh, brushedAluminum

    var id: String { rawValue }

    var name: String {
        switch self {
        case .room: "The room's own"
        case .walnut: "Walnut"
        case .smokedAsh: "Smoked ash"
        case .darkWalnut: "Dark walnut, oiled"
        case .paleAsh: "Pale ash"
        case .blackAsh: "Black-stained ash"
        case .brushedAluminum: "Brushed aluminium"
        }
    }

    var isStudio: Bool {
        switch self {
        case .room, .walnut, .smokedAsh: false
        case .darkWalnut, .paleAsh, .blackAsh, .brushedAluminum: true
        }
    }

    var studioItem: StudioItem? { isStudio ? .crateMaterials : nil }

    /// The texture in Skin (grain running across); nil for the room's own.
    var texture: String? {
        switch self {
        case .room: nil
        case .walnut: "crate_walnut"
        case .smokedAsh: "crate_smoked_ash"
        case .darkWalnut: "crate_dark_walnut"
        case .paleAsh: "crate_pale_ash"
        case .blackAsh: "crate_black_ash"
        case .brushedAluminum: "crate_brushed_aluminum"
        }
    }

    /// How it takes the light in 3D: oiled walnut has a soft sheen, raw ash is matt,
    /// aluminium is metal.
    var finish: CrateFinish {
        switch self {
        case .room, .walnut, .smokedAsh: CrateFinish(roughness: 0.74, metalness: 0)
        case .darkWalnut: CrateFinish(roughness: 0.52, metalness: 0)
        case .paleAsh: CrateFinish(roughness: 0.8, metalness: 0)
        case .blackAsh: CrateFinish(roughness: 0.6, metalness: 0)
        case .brushedAluminum: CrateFinish(roughness: 0.36, metalness: 0.85)
        }
    }

    /// The material a texture name belongs to (for a room's default wood).
    static func forTexture(_ name: String) -> CrateMaterial {
        allCases.first { $0.texture == name } ?? .walnut
    }
}

struct CrateFinish: Equatable {
    var roughness: CGFloat
    var metalness: CGFloat
}

// MARK: - Studio lighting

/// A handful of well-tuned adjustments laid over a room's 3D lighting. Neutral changes
/// nothing. Every value is clamped so text and faces stay readable and highlights don't
/// burn out. 3D only: the flat 2D player and shelf are drawn, not lit.
struct LightingAdjust: Codable, Equatable {
    /// Overall brightness, 0.75…1.25.
    var intensity: Double = 1
    /// Cooler (−1) to warmer (+1).
    var warmth: Double = 0
    /// More directional key light (−1) to more soft fill (+1).
    var fill: Double = 0
    /// Where the key light comes from, swung round left (−1) or right (+1) of the room's.
    var direction: Double = 0
    /// Shadow depth, 0.5…1.4 of the room's.
    var shadow: Double = 1

    static let neutral = LightingAdjust()

    static let ranges = (intensity: 0.75...1.25, warmth: -1.0...1.0, fill: -1.0...1.0, direction: -1.0...1.0, shadow: 0.5...1.4)

    var clamped: LightingAdjust {
        LightingAdjust(intensity: intensity.clamped(to: Self.ranges.intensity),
                       warmth: warmth.clamped(to: Self.ranges.warmth),
                       fill: fill.clamped(to: Self.ranges.fill),
                       direction: direction.clamped(to: Self.ranges.direction),
                       shadow: shadow.clamped(to: Self.ranges.shadow))
    }

    var isNeutral: Bool { self == .neutral }

    /// A short key for "has this changed", rounded so tiny slider jitter doesn't relight.
    var signature: String {
        String(format: "%.2f,%.2f,%.2f,%.2f,%.2f", intensity, warmth, fill, direction, shadow)
    }

    struct Preset: Identifiable {
        let name: String
        let value: LightingAdjust
        var id: String { name }
    }

    static let presets: [Preset] = [
        Preset(name: "Room", value: .neutral),
        Preset(name: "Bright day", value: LightingAdjust(intensity: 1.1, warmth: -0.2, fill: 0.4, direction: 0, shadow: 0.8)),
        Preset(name: "Evening lamp", value: LightingAdjust(intensity: 0.92, warmth: 0.7, fill: -0.3, direction: -0.45, shadow: 1.15)),
        Preset(name: "Gallery", value: LightingAdjust(intensity: 1.04, warmth: 0.05, fill: -0.55, direction: 0.5, shadow: 1.3)),
    ]

    /// The room's lights with this laid over them, and how far to swing the key (radians).
    func applied(to base: StageLighting) -> (lighting: StageLighting, swing: Float) {
        let a = clamped
        var l = base
        let k = CGFloat(a.intensity)
        // Fill up means key down a little, and the reverse, so the total stays even.
        let f = CGFloat(a.fill)
        l.key = min(1150, base.key * k * (1 - 0.22 * f))
        l.fill = min(280, max(55, base.fill * k * (1 + 0.75 * f)))
        l.rim = min(420, base.rim * k)
        l.room = min(1.05, max(0.6, base.room * (0.85 + 0.15 * k)))
        l.keyColor = Self.tint(base.keyColor, warmth: a.warmth)
        l.fillColor = Self.tint(base.fillColor, warmth: a.warmth * 0.6)
        l.shadow = min(0.72, max(0.12, base.shadow * CGFloat(a.shadow)))
        return (l, Float(a.direction) * 0.85)
    }

    private static func tint(_ c: UIColor, warmth w: Double) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, al: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &al)
        let t = CGFloat(abs(w)) * 0.5
        // Towards a 3200 K lamp, or a 7500 K sky, never all the way.
        let (tr, tg, tb): (CGFloat, CGFloat, CGFloat) = w >= 0 ? (1, 0.84, 0.66) : (0.86, 0.92, 1)
        return UIColor(red: r + (tr - r) * t, green: g + (tg - g) * t, blue: b + (tb - b) * t, alpha: al)
    }
}

extension Comparable {
    func clamped(to r: ClosedRange<Self>) -> Self { min(max(self, r.lowerBound), r.upperBound) }
}

// MARK: - The stage as drawn

/// Everything a 3D stage and the drawn shelf need from the look: the room, the crate's
/// material and the lighting adjustments, already resolved against Studio access.
struct StageLook: Equatable {
    var environment: SpindleEnvironment
    var crateTexture: String
    var crateFinish: CrateFinish
    var light: LightingAdjust
    /// Bumped when the chosen personal room changes, so its light is applied again.
    var roomRevision: Int = 0

    static func plain(_ env: SpindleEnvironment) -> StageLook {
        StageLook(environment: env, crateTexture: env.crateWood,
                  crateFinish: CrateMaterial.forTexture(env.crateWood).finish, light: .neutral)
    }

    var signature: String {
        "\(environment.rawValue)|\(crateTexture)|\(crateFinish.roughness),\(crateFinish.metalness)|\(light.signature)|\(roomRevision)"
    }
}

private struct StageLookKey: EnvironmentKey {
    static let defaultValue = StageLook.plain(.standard)
}

extension EnvironmentValues {
    /// The resolved look (room, crate material, Studio lighting) for 3D stages and the shelf.
    var stageLook: StageLook {
        get { self[StageLookKey.self] }
        set { self[StageLookKey.self] = newValue }
    }
}

// MARK: - The Studio look choices

/// The Studio look choices, kept apart from the room: crate material and lighting.
/// Saved in UserDefaults (so a backup carries them), and only once an edit settles.
@Observable
final class StudioLook {
    static let shared = StudioLook()

    var crate: CrateMaterial = .room
    var lighting: LightingAdjust = .neutral

    private let d = UserDefaults.standard
    private static let crateKey = "studio.crateMaterial"
    private static let lightingKey = "studio.lighting"

    init() { reload() }

    func reload() {
        crate = d.string(forKey: Self.crateKey).flatMap(CrateMaterial.init(rawValue:)) ?? .room
        if let data = d.data(forKey: Self.lightingKey), let l = try? JSONDecoder().decode(LightingAdjust.self, from: data) {
            lighting = l.clamped
        } else {
            lighting = .neutral
        }
    }

    func save() {
        d.set(crate.rawValue, forKey: Self.crateKey)
        if let data = try? JSONEncoder().encode(lighting.clamped) { d.set(data, forKey: Self.lightingKey) }
    }

    /// The look as it is drawn for `env`: a Studio choice only while Studio keeps it, the
    /// free default otherwise (the choice itself stays saved).
    func stage(for env: SpindleEnvironment) -> StageLook {
        let studio = Studio.shared
        let chosen = studio.keeps(crate.studioItem) ? crate : .room
        let roomWood = env.crateWood
        let texture = chosen.texture ?? roomWood
        let finish = chosen == .room ? CrateMaterial.forTexture(roomWood).finish : chosen.finish
        let light = studio.keeps(.advancedLighting) ? lighting.clamped : .neutral
        return StageLook(environment: env, crateTexture: texture, crateFinish: finish, light: light,
                         roomRevision: env == .personal ? PersonalRooms.shared.revision : 0)
    }
}

// MARK: - Lighting the stage

extension Objects3D {
    /// Cached crate textures (decoded once).
    @MainActor private static var crateTextures: [String: UIImage] = [:]

    @MainActor static func crateTexture(_ name: String) -> UIImage {
        if let w = crateTextures[name] { return w }
        let w = Skin.image(name) ?? woodImage
        crateTextures[name] = w
        return w
    }

    /// Light a stage built by baseScene for a look and give its crate the chosen material.
    /// Only does anything when the look changed, so it's free to call on every update.
    @MainActor static func apply(_ look: StageLook, to scene: SCNScene?) {
        let env = look.environment
        clearPlasticLevel = env.lighting.clearPlastic
        guard let scene else { return }
        let tag = "spindle.look." + look.signature
        let root = scene.rootNode
        guard root.name != tag else { return }
        root.name = tag
        let (l, swing) = look.light.applied(to: env.lighting)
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
        // Mirror the key (and the rim behind) for a room lit from the right, then swing it
        // round the stage as far as the Studio direction asks.
        let side: Float = l.keyFromRight ? -1 : 1
        func swung(_ x: Float, _ z: Float) -> (Float, Float) {
            (x * cos(swing) - z * sin(swing), x * sin(swing) + z * cos(swing))
        }
        if let keyNode = root.childNode(withName: "spindle.key", recursively: false) {
            let (x, z) = swung(-180 * side, 260)
            keyNode.position = SCNVector3(x, 420, z)
            keyNode.look(at: SCNVector3Zero)
        }
        if let rimNode = root.childNode(withName: "spindle.rim", recursively: false) {
            let (x, z) = swung(220 * side, -260)
            rimNode.position = SCNVector3(x, 160, z)
            rimNode.look(at: SCNVector3Zero)
        }
        if let fill = root.childNode(withName: "spindle.fill", recursively: false)?.light {
            fill.intensity = l.fill
            fill.color = l.fillColor
        }
        let wood = crateTexture(look.crateTexture)
        let clear = UIColor(white: l.clearPlastic, alpha: 1)
        root.enumerateHierarchy { node, _ in
            for m in node.geometry?.materials ?? [] {
                if m.name == woodMaterialName {
                    m.diffuse.contents = wood
                    m.roughness.contents = look.crateFinish.roughness
                    m.metalness.contents = look.crateFinish.metalness
                }
                if m.name == clearMaterialName { m.multiply.contents = clear }
            }
        }
    }
}
