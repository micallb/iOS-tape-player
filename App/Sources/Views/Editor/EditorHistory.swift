import Foundation

/// Undo and redo for the tape designer, as named steps. A pick (a shell, a label, a
/// preset, a reset) is one step. A run of typing in one field, or one drag of one colour,
/// is one step, ended by an edit to anything else, an undo or a redo; there's no timer.
/// Undo and redo only change the draft: never the workspace or the canvas.
struct EditorHistory<Value: Equatable> {
    struct Step {
        let name: String
        let value: Value
    }

    private(set) var undoSteps: [Step] = []
    private(set) var redoSteps: [Step] = []
    /// The field of a run of typing or dragging still going on.
    private(set) var openField: String?
    var limit = 80

    var canUndo: Bool { !undoSteps.isEmpty }
    var canRedo: Bool { !redoSteps.isEmpty }
    /// What Undo or Redo would take back or bring back, for its label.
    var undoName: String? { undoSteps.last?.name }
    var redoName: String? { redoSteps.last?.name }

    /// An edit has happened: `old` is the value before it. A continuous edit to the field
    /// already open joins the step that run began with.
    mutating func record(from old: Value, name: String, field: String, continuous: Bool) {
        redoSteps.removeAll()
        if continuous, let open = openField, open == field, !undoSteps.isEmpty { return }
        undoSteps.append(Step(name: name, value: old))
        if undoSteps.count > limit { undoSteps.removeFirst(undoSteps.count - limit) }
        openField = continuous ? field : nil
    }

    /// End a run (a field lost focus, or an action came between).
    mutating func endRun() { openField = nil }

    /// The value to go back to, given the one shown now; nil when there's nothing to undo.
    mutating func undo(current: Value) -> Value? {
        guard let step = undoSteps.popLast() else { return nil }
        redoSteps.append(Step(name: step.name, value: current))
        openField = nil
        return step.value
    }

    mutating func redo(current: Value) -> Value? {
        guard let step = redoSteps.popLast() else { return nil }
        undoSteps.append(Step(name: step.name, value: current))
        openField = nil
        return step.value
    }
}

/// What one change to a tape was, in words, with the field it touched, whether it runs
/// on (typing, a colour drag) and the face of the tape it shows on.
struct TapeEdit: Equatable {
    let name: String
    let field: String
    let continuous: Bool
    let face: LookPart?

    static func text(_ name: String, _ field: String, _ face: LookPart?) -> TapeEdit {
        TapeEdit(name: name, field: field, continuous: true, face: face)
    }

    static func pick(_ name: String, _ field: String, _ face: LookPart?) -> TapeEdit {
        TapeEdit(name: name, field: field, continuous: false, face: face)
    }

    /// Steps that run on while you type or drag: the words and the colours.
    static let runsOn: Set<String> = [
        "Label", "Side name", "Dedication", "Side line", "Formulation name", "Back panel", "Spine",
        "Label paper", "Lettering colour", "Window frame", "J-card accent", "Case tray", "Case plastic",
        "Liner notes",
    ]

    /// The change from `old` to `new`; nil when nothing changed.
    static func between(_ old: Tape, _ new: Tape) -> TapeEdit? {
        guard old != new else { return nil }
        if let (part, name) = LookPart.changed(from: old, to: new) {
            return TapeEdit(name: name, field: name, continuous: runsOn.contains(name), face: part)
        }
        if old.linerNotes != new.linerNotes { return .text("Liner notes", "Liner notes", nil) }
        if old.sideA != new.sideA || old.sideB != new.sideB { return .pick("Songs", "Songs", nil) }
        if old.minutesPerSide != new.minutesPerSide { return .pick("Tape length", "Tape length", nil) }
        if old.tapeType != new.tapeType { return .pick("Tape type", "Tape type", .cassette) }
        if old.look?.sounds != new.look?.sounds { return .pick("Deck sounds", "Deck sounds", nil) }
        return .pick("Change", "Change", nil)
    }
}
