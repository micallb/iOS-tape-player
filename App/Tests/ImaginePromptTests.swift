import XCTest
@testable import Spindle

/// MB, after 1.29.96: the ChatGPT prompt designs for the music on the tape, on Spindle's
/// own base, and fills the cassette's own settings, which Spindle checks on the way in.
@MainActor
final class ImaginePromptTests: XCTestCase {
    private func tape() -> Tape {
        let songs = [TrackRef(title: "Tidepool", artist: "Me", duration: 200),
                     TrackRef(title: "Salt Light", artist: "Me", duration: 240)]
        return Tape(title: "Summer", artist: "Me", source: .files, sideA: songs, sideB: [], minutesPerSide: 30)
    }

    func testTheDesignedPromptIsTheDefaultAndReadsTheMusic() {
        let p = Imagine.chatGPTPrompt(tape(), insert: false, style: .designed, studio: false)
        XCTAssertTrue(p.contains("THREE DIRECTIONS"))
        XCTAssertTrue(p.contains("SPINDLE'S BASE"))
        XCTAssertTrue(p.contains("Tidepool"))
        XCTAssertTrue(p.contains("\"look\""))
        XCTAssertFalse(p.contains("the ONLY picture allowed anywhere"))
        UserDefaults.standard.removeObject(forKey: ImagineStyle.storageKey)
        XCTAssertEqual(ImagineStyle.current, .designed)
    }

    func testTheOriginalReleaseModeKeepsTheOldPrompt() {
        let p = Imagine.chatGPTPrompt(tape(), insert: false, style: .original, studio: true)
        XCTAssertTrue(p.contains("ORIGINAL cassette edition"))
        XCTAssertFalse(p.contains("THREE DIRECTIONS"))
    }

    func testTheLookOffersStudioSettingsOnlyWithStudio() {
        XCTAssertFalse(Imagine.lookSchema(studio: false).contains("hubs"))
        XCTAssertTrue(Imagine.lookSchema(studio: true).contains("hubs"))
        XCTAssertFalse(Imagine.lookSchema(studio: true).contains("graphite"))
    }

    func testALookIsCheckedOnTheWayIn() {
        var t = tape()
        let look: [String: Any] = ["shell": "Cobalt", "tapeType": "chrome", "hubs": "gold",
                                   "screws": "nonsense", "caseTint": "#12ab34", "sideTitleA": "Low Tide"]
        Imagine.applyLook(look, to: &t, studio: false)
        XCTAssertEqual(t.shell, .cobalt)
        XCTAssertEqual(t.tapeType, .chrome)
        XCTAssertNil(t.hubs, "Studio settings wait for Studio")
        XCTAssertNil(t.look)

        Imagine.applyLook(look, to: &t, studio: true)
        XCTAssertEqual(t.hubs, .gold)
        XCTAssertNil(t.look?.screws, "A value Spindle doesn't know is left alone")
        XCTAssertEqual(t.look?.caseTint, "#12AB34")
        XCTAssertEqual(t.look?.casePlastic, .tinted)
        XCTAssertEqual(t.look?.sideTitleA, "Low Tide")
    }

    func testAStudioShellIsNeverTakenFromAnImport() {
        var t = tape()
        t.shell = .smoke
        Imagine.applyLook(["shell": "graphite"], to: &t, studio: true)
        XCTAssertEqual(t.shell, .smoke)
    }
}
