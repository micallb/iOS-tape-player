import SwiftUI
import Observation

/// A tape's appearance, saved under a name of your own (Studio), to dress other tapes the
/// same way: the shell and its finish, the labels, lettering and colours, hubs, tape,
/// screws, J-card and case, condition and sounds. Never anything that is the tape's own:
/// its title, artist, music and sides, its length, cover, dedication, notes, side names,
/// dates or catalogue number.
struct AppearancePreset: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var shell: ShellStyle
    var label: LabelStyle
    var ink: InkStyle
    var jcard: JCardStyle?
    var hubs: HubColor?
    var look: TapeLook?

    init(name: String, from tape: Tape) {
        self.name = name
        shell = tape.shell
        label = tape.label
        ink = tape.ink
        jcard = tape.jcard
        hubs = tape.hubs
        let l = tape.studioLook.appearanceOnly
        look = l.isEmpty ? nil : l
    }

    /// Dress `tape` this way, keeping everything that is the tape's own.
    func apply(to tape: inout Tape) {
        tape.shell = shell
        tape.label = label
        tape.ink = ink
        tape.jcard = jcard
        tape.hubs = hubs
        tape.studioLook = tape.studioLook.keepingPersonal(onto: look ?? TapeLook())
    }

    /// The tape's appearance, as `apply` would leave it, to compare.
    static func same(_ a: Tape, _ b: Tape) -> Bool {
        a.shell == b.shell && a.label == b.label && a.ink == b.ink && a.jcard == b.jcard && a.hubs == b.hubs
            && a.studioLook.appearanceOnly == b.studioLook.appearanceOnly
    }
}

/// The saved appearances and the one new tapes start with. Kept in UserDefaults, so a
/// backup carries them and a restore brings them back.
@Observable
final class AppearancePresets {
    static let shared = AppearancePresets()

    private(set) var presets: [AppearancePreset] = []
    /// The appearance a new mixtape starts with, if one is chosen.
    private(set) var defaultID: UUID?

    private let d = UserDefaults.standard
    private static let listKey = "studio.appearancePresets"
    private static let defaultKey = "studio.defaultAppearance"

    init() { reload() }

    func reload() {
        if let data = d.data(forKey: Self.listKey), let list = try? JSONDecoder().decode([AppearancePreset].self, from: data) {
            presets = list
        } else {
            presets = []
        }
        defaultID = d.string(forKey: Self.defaultKey).flatMap(UUID.init(uuidString:))
        if let id = defaultID, !presets.contains(where: { $0.id == id }) { defaultID = nil }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(presets) { d.set(data, forKey: Self.listKey) }
        if let defaultID { d.set(defaultID.uuidString, forKey: Self.defaultKey) } else { d.removeObject(forKey: Self.defaultKey) }
    }

    /// Save `tape`'s appearance as a new preset.
    @discardableResult
    func add(_ name: String, from tape: Tape) -> AppearancePreset {
        let p = AppearancePreset(name: Self.cleanName(name, fallback: "My look \(presets.count + 1)"), from: tape)
        presets.append(p)
        save()
        return p
    }

    /// Replace a preset's appearance with `tape`'s, keeping its name.
    func update(_ id: UUID, from tape: Tape) {
        guard let i = presets.firstIndex(where: { $0.id == id }) else { return }
        var p = AppearancePreset(name: presets[i].name, from: tape)
        p.id = id
        presets[i] = p
        save()
    }

    func rename(_ id: UUID, to name: String) {
        guard let i = presets.firstIndex(where: { $0.id == id }) else { return }
        presets[i].name = Self.cleanName(name, fallback: presets[i].name)
        save()
    }

    func delete(_ id: UUID) {
        presets.removeAll { $0.id == id }
        if defaultID == id { defaultID = nil }
        save()
    }

    /// Choose the appearance new tapes start with; nil for the room's usual one.
    func setDefault(_ id: UUID?) {
        defaultID = id
        save()
    }

    var defaultPreset: AppearancePreset? {
        guard let defaultID else { return nil }
        return presets.first { $0.id == defaultID }
    }

    private static func cleanName(_ name: String, fallback: String) -> String {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? fallback : String(t.prefix(40))
    }
}

/// Colours that go together for a label, its lettering, the J-card's accent and the spine:
/// a starting point next to the free colour pickers, never a limit on them.
struct LabelPalette: Identifiable {
    let name: String
    let paper: UInt32
    let lettering: UInt32
    let accent: UInt32
    let spine: UInt32
    var id: String { name }

    static let all: [LabelPalette] = [
        LabelPalette(name: "Cream and ink", paper: 0xF3EBD8, lettering: 0x23262D, accent: 0xC8452B, spine: 0xF3EBD8),
        LabelPalette(name: "Kraft", paper: 0xC9A97E, lettering: 0x2B1D12, accent: 0x7A3E1D, spine: 0xB8946A),
        LabelPalette(name: "Midnight", paper: 0x1F2433, lettering: 0xF1E9D2, accent: 0xE0A84A, spine: 0x1F2433),
        LabelPalette(name: "Forest", paper: 0x1E3A2B, lettering: 0xEDE3C8, accent: 0xC3A45B, spine: 0x1E3A2B),
        LabelPalette(name: "Seafoam", paper: 0xD7EEE6, lettering: 0x1D3B3A, accent: 0x2A8A84, spine: 0xBFE3D7),
        LabelPalette(name: "Sunset", paper: 0xFBE3C8, lettering: 0x4A1E14, accent: 0xE0562A, spine: 0xF4B37A),
        LabelPalette(name: "Blush", paper: 0xF6DCE3, lettering: 0x4B2233, accent: 0xC24B78, spine: 0xF0C3D0),
        LabelPalette(name: "Newsprint", paper: 0xEDEDEA, lettering: 0x111111, accent: 0x111111, spine: 0xFFFFFF),
    ]
}

extension Color {
    /// "#RRGGBB" for a colour given as 0xRRGGBB.
    static func hexText(_ v: UInt32) -> String { String(format: "#%06X", v) }
}
