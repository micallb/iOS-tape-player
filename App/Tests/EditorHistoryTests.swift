import XCTest
@testable import Spindle

/// Undo and redo in the tape designer are named steps: a pick, a preset or a reset is one
/// step; a run of typing in one field, or one colour drag, is one step; no timer.
final class EditorHistoryTests: XCTestCase {
    func testPicksAreSeparateSteps() {
        var h = EditorHistory<Int>()
        h.record(from: 0, name: "Shell", field: "Shell", continuous: false)
        h.record(from: 1, name: "Shell", field: "Shell", continuous: false)
        XCTAssertEqual(h.undoSteps.count, 2)
        XCTAssertEqual(h.undoName, "Shell")
    }

    func testTypingInOneFieldIsOneStep() {
        var h = EditorHistory<String>()
        h.record(from: "", name: "Label", field: "Label", continuous: true)
        h.record(from: "M", name: "Label", field: "Label", continuous: true)
        h.record(from: "Mi", name: "Label", field: "Label", continuous: true)
        XCTAssertEqual(h.undoSteps.count, 1)
        XCTAssertEqual(h.undo(current: "Mix"), "")
    }

    func testAnotherFieldEndsTheRun() {
        var h = EditorHistory<Int>()
        h.record(from: 0, name: "Label", field: "Label", continuous: true)
        h.record(from: 1, name: "Spine", field: "Spine", continuous: true)
        h.record(from: 2, name: "Label", field: "Label", continuous: true)
        XCTAssertEqual(h.undoSteps.map(\.name), ["Label", "Spine", "Label"])
    }

    func testEndRunSplitsTheSameField() {
        var h = EditorHistory<Int>()
        h.record(from: 0, name: "Label paper", field: "Label paper", continuous: true)
        h.endRun()
        h.record(from: 1, name: "Label paper", field: "Label paper", continuous: true)
        XCTAssertEqual(h.undoSteps.count, 2)
    }

    func testUndoThenRedoRestoresExactly() {
        var h = EditorHistory<Int>()
        h.record(from: 10, name: "Shell", field: "Shell", continuous: false)
        XCTAssertTrue(h.canUndo)
        XCTAssertFalse(h.canRedo)
        XCTAssertEqual(h.undo(current: 11), 10)
        XCTAssertTrue(h.canRedo)
        XCTAssertEqual(h.redoName, "Shell")
        XCTAssertEqual(h.redo(current: 10), 11)
        XCTAssertFalse(h.canRedo)
    }

    func testANewEditClearsRedo() {
        var h = EditorHistory<Int>()
        h.record(from: 0, name: "Shell", field: "Shell", continuous: false)
        _ = h.undo(current: 1)
        h.record(from: 0, name: "Hubs", field: "Hubs", continuous: false)
        XCTAssertFalse(h.canRedo)
    }

    func testUndoAfterTypingStartsAFreshRun() {
        var h = EditorHistory<String>()
        h.record(from: "", name: "Label", field: "Label", continuous: true)
        _ = h.undo(current: "Mix")
        h.record(from: "", name: "Label", field: "Label", continuous: true)
        XCTAssertEqual(h.undoSteps.count, 1)
    }

    func testNothingToUndoOrRedo() {
        var h = EditorHistory<Int>()
        XCTAssertNil(h.undo(current: 1))
        XCTAssertNil(h.redo(current: 1))
        XCTAssertFalse(h.canUndo)
    }

    func testHistoryIsBounded() {
        var h = EditorHistory<Int>()
        for i in 0..<200 { h.record(from: i, name: "Shell", field: "Shell", continuous: false) }
        XCTAssertEqual(h.undoSteps.count, h.limit)
        XCTAssertEqual(h.undoSteps.first?.value, 200 - h.limit)
    }

    // MARK: What a change to a tape is called

    private func tape() -> Tape {
        Tape(title: "Summer", artist: "Me", source: .files, sideA: [], sideB: [], minutesPerSide: 30)
    }

    func testTypingTheTitleRunsOn() {
        var t = tape()
        let old = t
        t.title = "Summer 98"
        let edit = TapeEdit.between(old, t)
        XCTAssertEqual(edit?.continuous, true)
        XCTAssertEqual(edit?.face, .label)
    }

    func testPickingAShellIsOneStepOnTheCassette() {
        var t = tape()
        let old = t
        t.shell = old.shell == .black ? .red : .black
        let edit = TapeEdit.between(old, t)
        XCTAssertEqual(edit?.name, "Shell")
        XCTAssertEqual(edit?.continuous, false)
        XCTAssertEqual(edit?.face, .cassette)
    }

    func testSpineTextShowsOnTheSpine() {
        var t = tape()
        let old = t
        t.studioLook.spineText = "MIX"
        XCTAssertEqual(TapeEdit.between(old, t)?.face, .spine)
    }

    func testLengthChangeHasNoFace() {
        var t = tape()
        let old = t
        t.minutesPerSide = 45
        let edit = TapeEdit.between(old, t)
        XCTAssertEqual(edit?.name, "Tape length")
        XCTAssertNil(edit?.face)
    }

    func testNoChangeIsNoStep() {
        // The same tape on both sides (two new tapes differ in their id and date).
        let t = tape()
        XCTAssertNil(TapeEdit.between(t, t))
    }

    /// A whole draft is restored by undo: every field of the tape comes back together.
    func testUndoRestoresTheWholeDraft() {
        var h = EditorHistory<Tape>()
        let before = tape()
        var after = before
        after.shell = .red
        after.studioLook.spineText = "MIX"
        after.title = "Other"
        h.record(from: before, name: "Design", field: "Design", continuous: false)
        XCTAssertEqual(h.undo(current: after), before)
    }
}
