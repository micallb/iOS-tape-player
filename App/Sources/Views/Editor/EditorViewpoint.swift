import CoreGraphics

/// Where the designer's canvas looks, and the rules for when that may change: only when
/// the listener picks a workspace or a view. An edit, an undo or a redo never moves it;
/// at most it offers a face that changed off screen ("View spine").
enum EditorViewpoint {
    /// The view a workspace opens on: its whole object.
    static func start(of workspace: EditorWorkspace) -> LookPart { workspace.views[0] }

    /// The view kept when coming back to the editor: the one picked, if this workspace has it.
    static func view(_ view: LookPart, keptIn workspace: EditorWorkspace) -> LookPart {
        workspace.views.contains(view) ? view : start(of: workspace)
    }

    /// The face to offer after an edit, if it changed one this workspace has and isn't on
    /// show. The canvas itself stays where it is.
    static func offer(for edit: TapeEdit?, showing view: LookPart, in workspace: EditorWorkspace) -> LookPart? {
        guard let face = edit?.face, face != view, workspace.views.contains(face) else { return nil }
        return face
    }
}

/// How the workbench divides the screen: the canvas beside the inspector on the open Duo
/// held wide, above it otherwise, and stacked whenever large text needs the room.
struct EditorLayout: Equatable {
    var wide: Bool
    /// The canvas's width beside the inspector (wide), or its height above it (stacked).
    var canvas: CGFloat

    static let minimumColumn: CGFloat = 300

    static func fit(_ size: CGSize, largeCanvas: Bool, largeText: Bool) -> EditorLayout {
        let wide = !largeText && size.width >= minimumColumn * 2 + 40 && size.width > size.height * 1.05
        if wide {
            let canvas = max(minimumColumn, min(size.width - minimumColumn - 20, size.width * 0.58))
            return EditorLayout(wide: true, canvas: canvas)
        }
        // The open Duo held upright gives the canvas half the height; the small cover
        // screen about two fifths; large text leaves the controls more room.
        let upright = size.width >= 560
        let share: CGFloat = largeCanvas ? 0.64 : (largeText ? 0.34 : (upright ? 0.5 : 0.42))
        return EditorLayout(wide: false, canvas: max(200, size.height * share))
    }
}
