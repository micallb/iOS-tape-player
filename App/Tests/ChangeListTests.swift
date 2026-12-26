import XCTest
@testable import Spindle

/// MB's change list for 1.29.94: hints once, the designer's place kept, play from the
/// start, the tape seated in every player, the doors that were the wrong way round.
final class HintTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suite = "SpindleTests.hints.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testAHintShowsOnceThenStaysAway() {
        XCTAssertTrue(Hints.shows(.turnPlayer, defaults: defaults))
        Hints.seen(.turnPlayer, defaults: defaults)
        XCTAssertFalse(Hints.shows(.turnPlayer, defaults: defaults))
        XCTAssertTrue(Hints.shows(.cropCover, defaults: defaults))
    }

    func testShowHintsAgainBringsThemBack() {
        Hints.seen(.takeTapeOut, defaults: defaults)
        defaults.set(true, forKey: "showHints")
        XCTAssertTrue(Hints.shows(.takeTapeOut, defaults: defaults))
        defaults.set(false, forKey: "showHints")
        Hints.reset(defaults: defaults)
        XCTAssertTrue(Hints.shows(.takeTapeOut, defaults: defaults))
    }
}

final class EditorRestoreTests: XCTestCase {
    func testThePlaceIsKeptAndCleared() {
        let suite = "SpindleTests.restore.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        var draft = Tape(title: "Summer", artist: "Me", source: .files, sideA: [], sideB: [], minutesPerSide: 30)
        let opened = draft
        draft.title = "Summer, edited"
        EditorRestore.save(EditorRestore(draft: draft, opened: opened, isNew: false, workspace: "jcard",
                                         canvasView: LookPart.back.rawValue, side: .b, labelMore: true, shellMore: nil),
                           defaults: d)
        let back = EditorRestore.pending(defaults: d)
        XCTAssertEqual(back?.draft.title, "Summer, edited")
        XCTAssertEqual(back?.opened.title, "Summer")
        XCTAssertEqual(back?.workspace, "jcard")
        XCTAssertEqual(back?.canvasView, LookPart.back.rawValue)
        XCTAssertEqual(back?.side, .b)
        EditorRestore.clear(defaults: d)
        XCTAssertNil(EditorRestore.pending(defaults: d))
    }
}

final class ChangeListSettingsTests: XCTestCase {
    func testTheNewChoicesStartAsAsked() {
        let suite = "SpindleTests.changes.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        let s = AppSettings(defaults: d)
        XCTAssertFalse(s.resumeTapes, "A tape from the crate plays from the start")
        XCTAssertFalse(s.showHints)
        XCTAssertTrue(s.playingTapeIn3D)
        XCTAssertFalse(s.justListenFillsScreen, "Just Listen keeps its size unless asked")
    }

    func testPairedButtonsShareOneHeight() {
        XCTAssertEqual(ChromeMetrics.pairedHeight, 48)
        XCTAssertGreaterThanOrEqual(ChromeMetrics.pairedHeight, ChromeMetrics.hit)
    }
}

final class PlayerDoorTests: XCTestCase {
    func testEveryPlayerKeepsTheTapeInItsWell() {
        for (id, m) in PlayerMechanics.table {
            XCTAssertEqual(m.carry, .transport, "\(id) carries the tape off in its door")
        }
    }

    func testTheDoorsMBCalledOut() {
        XCTAssertEqual(PlayerMechanics.find("reporter80").hinge, .top, "P-170 hangs from the knuckles along its top edge")
        XCTAssertEqual(PlayerMechanics.find("pocket81").hinge, .left, "Its latch is on the right")
        XCTAssertEqual(PlayerMechanics.find("slim91").hinge, .top, "P-190's lid hangs from the controls' edge")
        XCTAssertEqual(PlayerMechanics.find("sports84").hinge, .right)
    }

    /// MB: every door but the Hotline's opened away from the camera.
    func testEveryDoorOpensTowardYou() {
        // About x a positive turn sends the top away; about y, the right side.
        XCTAssertGreaterThan(PhotoPlate.swing(.top), 0)
        XCTAssertGreaterThan(PhotoPlate.swing(.right), 0)
        XCTAssertLessThan(PhotoPlate.swing(.bottom), 0)
        XCTAssertLessThan(PhotoPlate.swing(.left), 0)
    }

    func testTheWellIsAWholeCassetteInsideTheBay() {
        let ratio = CassetteGeometry.width / CassetteGeometry.height
        // A tall, narrow window in a big door (the P-180's kind): the tape stands upright, whole.
        let tall = PhotoPlate.well(window: CGRect(x: 120, y: 40, width: 60, height: 300),
                                   door: CGRect(x: 0, y: 0, width: 300, height: 420))
        XCTAssertEqual(tall.height / tall.width, ratio, accuracy: 0.01)
        XCTAssertTrue(CGRect(x: 0, y: 0, width: 300, height: 420).contains(tall))
        XCTAssertGreaterThanOrEqual(tall.width, 60, "Never narrower than the window that shows it")
        // A wide slot: the tape lies flat.
        let wide = PhotoPlate.well(window: CGRect(x: 50, y: 100, width: 200, height: 40),
                                   door: CGRect(x: 20, y: 20, width: 260, height: 220))
        XCTAssertEqual(wide.width / wide.height, ratio, accuracy: 0.01)
        XCTAssertTrue(CGRect(x: 20, y: 20, width: 260, height: 220).contains(wide))
    }
}

final class ControlColumnChoiceTests: XCTestCase {
    private func settings() -> (AppSettings, UserDefaults, String) {
        let suite = "SpindleTests.column.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        return (AppSettings(defaults: d), d, suite)
    }

    func testTodaysOrderIsTheDefault() {
        let (s, d, suite) = settings()
        defer { d.removePersistentDomain(forName: suite) }
        XCTAssertEqual(s.columnItems, ColumnItem.allCases)
        XCTAssertEqual(s.columnItems.first, .settings, "Settings on top")
        XCTAssertEqual(s.columnItems.dropFirst().first, .tapes, "Tapes under it")
    }

    func testAChosenOrderAndHiddenKeysAreKept() {
        let (s, d, suite) = settings()
        defer { d.removePersistentDomain(forName: suite) }
        s.columnOrder = [.nowPlaying, .settings, .tapes]
        s.columnHidden = [.views, .settings, .keys]
        s.save()
        let again = AppSettings(defaults: d)
        XCTAssertEqual(Array(again.columnItems.prefix(3)), [.nowPlaying, .settings, .tapes])
        XCTAssertFalse(again.columnItems.contains(.views))
        XCTAssertTrue(again.columnItems.contains(.settings), "Settings can't be hidden")
        XCTAssertTrue(again.columnItems.contains(.keys), "A player never loses its keys")
        XCTAssertEqual(again.columnItems.count, ColumnItem.allCases.count - 1, "Keys not in the stored order still show")
    }

    /// MB: too many round buttons. The whole column on the opened Duo is eight at most.
    func testTheColumnIsShortAndFits() {
        let (s, d, suite) = settings()
        defer { d.removePersistentDomain(forName: suite) }
        let studio = ColumnContents(crate: true)
        XCTAssertEqual(studio.items(s).reduce(0) { $0 + $1.count }, 8)
        let cover = ColumnContents(tapes: true)
        XCTAssertEqual(cover.items(s).reduce(0) { $0 + $1.count }, 7)
        for height in [360.0, 480, 640] as [CGFloat] {
            XCTAssertLessThanOrEqual(studio.length(s) * studio.pitch(s, height: height), height, "Cut off at \(height)")
        }
    }

    func testTheColumnsKeysAreTheSameForEveryPlayer() {
        XCTAssertEqual(KeyFunction.column, [.play, .fastForward, .rewind, .stop])
        XCTAssertFalse(ColumnItem.keys.canHide)
    }
}
