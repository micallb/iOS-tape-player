import Foundation

/// The tape designer's place, kept when Spindle goes to the background: the draft with
/// its unsaved edits, the tape as it opened, the workspace, the view on the canvas and
/// the side. Back in Spindle the designer is still open as it was; if iOS ended Spindle
/// in the background, the designer opens again on the next launch with all of it (MB:
/// switching apps lost the design). Undo and redo survive a trip away while Spindle
/// keeps running; after iOS ends it, the edits are kept but the undo steps start afresh.
struct EditorRestore: Codable {
    var draft: Tape
    var opened: Tape
    var isNew: Bool
    var workspace: String
    var canvasView: String
    var side: Side
    var labelMore: Bool?
    var shellMore: Bool?

    static let key = "editor.restore"

    static func save(_ r: EditorRestore, defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(r) else { return }
        defaults.set(data, forKey: key)
    }

    static func pending(defaults: UserDefaults = .standard) -> EditorRestore? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(EditorRestore.self, from: data)
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
    }
}
