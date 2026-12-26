import XCTest
@testable import Spindle

/// MB: a new Apple Music tape refused to play until another tape had been played. Starting
/// the Apple Music player: only its clock moving counts, and a slow start is waited out.
final class AppleMusicStartTests: XCTestCase {
    func testOnlyAMovingClockCountsAsPlaying() {
        var s = AppleMusicStart(now: 0)
        s.didAsk(now: 0.5)
        XCTAssertEqual(s.step(now: 0.75, playing: true, time: 0), .wait)
        XCTAssertEqual(s.step(now: 1, playing: true, time: 0), .wait, "Still buffering")
        XCTAssertEqual(s.step(now: 1.25, playing: true, time: 0.2), .rolling)
    }

    func testAPausedPlayerIsAskedAgainNotGivenUpOn() {
        var s = AppleMusicStart(now: 0)
        s.didAsk(now: 0.5)
        XCTAssertEqual(s.step(now: 1.5, playing: false, time: 0), .wait)
        XCTAssertEqual(s.step(now: 2.25, playing: false, time: 0), .play)
        s.didAsk(now: 2.25)
        XCTAssertEqual(s.step(now: 2.5, playing: false, time: 0), .wait)
    }

    func testAQueueThatNeverAnswersIsPlayedAnyway() {
        var s = AppleMusicStart(now: 0)
        XCTAssertEqual(s.step(now: 4, playing: false, time: 0), .wait)
        XCTAssertEqual(s.step(now: 5.25, playing: false, time: 0), .play)
    }

    func testItStartsOverThenGivesUp() {
        var s = AppleMusicStart(now: 0)
        s.didAsk(now: 1)
        XCTAssertEqual(s.step(now: 10.5, playing: true, time: 0), .restart)
        s.didRestart(now: 10.5)
        XCTAssertFalse(s.asked)
        XCTAssertEqual(s.step(now: 20.75, playing: false, time: 0), .restart)
        s.didRestart(now: 20.75)
        XCTAssertEqual(s.step(now: 31, playing: false, time: 0), .giveUp)
    }

    func testAClockFromBeforeARestartDoesNotCount() {
        var s = AppleMusicStart(now: 0)
        s.didAsk(now: 1)
        XCTAssertEqual(s.step(now: 1.25, playing: true, time: 7), .wait)
        s.didRestart(now: 11)
        s.didAsk(now: 11.5)
        XCTAssertEqual(s.step(now: 11.75, playing: true, time: 0), .wait)
        XCTAssertEqual(s.step(now: 12, playing: true, time: 0.25), .rolling)
    }

    func testTheSeekToTheTapesPlaceDoesNotCount() {
        var s = AppleMusicStart(now: 0)
        s.didAsk(now: 1)
        XCTAssertEqual(s.step(now: 1.25, playing: true, time: 0), .wait)
        XCTAssertEqual(s.step(now: 1.5, playing: true, time: 120), .wait, "Jumped, not played")
        XCTAssertEqual(s.step(now: 1.75, playing: true, time: 120), .wait)
        XCTAssertEqual(s.step(now: 2, playing: true, time: 120.2), .rolling)
    }
}
