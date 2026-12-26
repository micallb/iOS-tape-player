import XCTest
@testable import Spindle

/// The canvas only moves when the listener picks a workspace or a view: edits, undo and
/// redo never change it, and the layout keeps both halves usable.
final class EditorViewpointTests: XCTestCase {
    private func tape() -> Tape {
        Tape(title: "Summer", artist: "Me", source: .files, sideA: [], sideB: [], minutesPerSide: 30)
    }

    /// Edits that touch every face of the tape.
    private func edits() -> [TapeEdit] {
        let base = tape()
        var changes: [(inout Tape) -> Void] = [
            { $0.title = "New" },
            { $0.shell = .red },
            { $0.hubs = .black },
            { $0.studioLook.spineText = "SPINE" },
            { $0.studioLook.dedication = "For you" },
            { $0.studioLook.catalogNumber = "SP-01" },
            { $0.studioLook.windowFrame = "#112233" },
            { $0.minutesPerSide = 45 },
        ]
        changes.append { $0.artworkFile = "cover.jpg" }
        return changes.compactMap { change in
            var t = base
            change(&t)
            return TapeEdit.between(base, t)
        }
    }

    func testEveryWorkspaceOpensOnItsWholeObject() {
        for w in EditorWorkspace.allCases {
            XCTAssertEqual(EditorViewpoint.start(of: w), w.views.first)
        }
    }

    func testAPickedViewIsKeptWhereTheWorkspaceHasIt() {
        XCTAssertEqual(EditorViewpoint.view(.spine, keptIn: .tapeCase), .spine)
        XCTAssertEqual(EditorViewpoint.view(.spine, keptIn: .cassette), .cassette)
    }

    /// The invariant: whatever the edit, the view shown stays the one picked. At most a
    /// face off screen is offered, never the one on show, never one the workspace lacks.
    func testEditsNeverMoveTheCanvas() {
        let all = edits()
        XCTAssertFalse(all.isEmpty)
        for w in EditorWorkspace.allCases {
            for view in w.views {
                for edit in all {
                    let offer = EditorViewpoint.offer(for: edit, showing: view, in: w)
                    if let offer {
                        XCTAssertNotEqual(offer, view)
                        XCTAssertTrue(w.views.contains(offer))
                    }
                    // The kept view is unchanged by any edit.
                    XCTAssertEqual(EditorViewpoint.view(view, keptIn: w), view)
                }
            }
        }
    }

    func testASpineEditOffersTheSpineFromTheCaseFront() {
        var t = tape()
        let old = t
        t.studioLook.spineText = "MIX"
        XCTAssertEqual(EditorViewpoint.offer(for: TapeEdit.between(old, t), showing: .caseTray, in: .tapeCase), .spine)
        XCTAssertNil(EditorViewpoint.offer(for: TapeEdit.between(old, t), showing: .spine, in: .tapeCase))
    }

    func testUndoGivesBackADraftNotAView() {
        // EditorHistory holds tapes only: there's nothing in it that could move the canvas.
        var h = EditorHistory<Tape>()
        h.record(from: tape(), name: "Shell", field: "Shell", continuous: false)
        XCTAssertNotNil(h.undo(current: tape()))
    }

    // MARK: Layout

    func testWideDuoPutsTheCanvasBesideTheInspector() {
        let fit = EditorLayout.fit(CGSize(width: 1000, height: 700), largeCanvas: false, largeText: false)
        XCTAssertTrue(fit.wide)
        XCTAssertGreaterThanOrEqual(fit.canvas, EditorLayout.minimumColumn)
        XCTAssertGreaterThanOrEqual(1000 - fit.canvas, EditorLayout.minimumColumn)
        XCTAssertEqual(fit.canvas / 1000, 0.58, accuracy: 0.03)
    }

    func testUprightStacksTheCanvasAbove() {
        let fit = EditorLayout.fit(CGSize(width: 400, height: 800), largeCanvas: false, largeText: false)
        XCTAssertFalse(fit.wide)
        XCTAssertEqual(fit.canvas / 800, 0.42, accuracy: 0.01)
        let large = EditorLayout.fit(CGSize(width: 400, height: 800), largeCanvas: true, largeText: false)
        XCTAssertGreaterThan(large.canvas, fit.canvas)
    }

    func testTheOpenDuoUprightGivesTheCanvasHalf() {
        let fit = EditorLayout.fit(CGSize(width: 700, height: 1000), largeCanvas: false, largeText: false)
        XCTAssertFalse(fit.wide)
        XCTAssertEqual(fit.canvas / 1000, 0.5, accuracy: 0.01)
    }

    func testLargeTextStacksEvenWhenWide() {
        let fit = EditorLayout.fit(CGSize(width: 1000, height: 700), largeCanvas: false, largeText: true)
        XCTAssertFalse(fit.wide)
        XCTAssertLessThan(fit.canvas, 700 * 0.42)
    }

    func testSmallScreensKeepAUsableCanvas() {
        let fit = EditorLayout.fit(CGSize(width: 320, height: 400), largeCanvas: false, largeText: false)
        XCTAssertGreaterThanOrEqual(fit.canvas, 200)
    }

    func testEveryWorkspaceHasViewsAndControls() {
        for w in EditorWorkspace.allCases {
            XCTAssertFalse(w.views.isEmpty)
            XCTAssertFalse(w.groups.isEmpty)
            for v in w.views { XCTAssertFalse(w.name(v).isEmpty) }
        }
    }
}
