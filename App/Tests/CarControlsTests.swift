import AVFoundation
import XCTest
@testable import Spindle

/// MB: after a pause from the steering wheel, or a call, the wheel's button didn't start the
/// music again.
@MainActor
final class CarControlsTests: XCTestCase {
    private var deck: DeckController!

    override func setUp() async throws {
        deck = DeckController(library: TapeLibrary(), settings: AppSettings())
        deck.insert(Tape(title: "Tape", artist: "Me", source: .files,
                         sideA: [TrackRef(title: "Song", artist: "Me", duration: 600)], sideB: [], minutesPerSide: 30), silent: true)
    }

    override func tearDown() async throws {
        deck.removeTape()
        deck = nil
    }

    private func call(_ type: AVAudioSession.InterruptionType, resume: Bool = false) {
        var info: [AnyHashable: Any] = [AVAudioSessionInterruptionTypeKey: type.rawValue]
        if resume { info[AVAudioSessionInterruptionOptionKey] = AVAudioSession.InterruptionOptions.shouldResume.rawValue }
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: info)
    }

    func testPlayAfterPauseFromTheWheel() {
        XCTAssertTrue(deck.system(.play))
        XCTAssertTrue(deck.isRunning)
        XCTAssertTrue(deck.system(.pause))
        XCTAssertFalse(deck.isRunning)
        XCTAssertTrue(deck.system(.pause), "Paused already is no failure")
        XCTAssertFalse(deck.isRunning)
        XCTAssertTrue(deck.system(.toggle))
        XCTAssertTrue(deck.isRunning)
    }

    func testACallThatSaysItIsOverCarriesOn() {
        deck.system(.play)
        call(.began)
        XCTAssertFalse(deck.isRunning)
        call(.ended, resume: true)
        XCTAssertTrue(deck.isRunning)
    }

    func testTheWheelPlaysAfterACallThatNeverSaysItIsOver() {
        deck.system(.play)
        call(.began)
        XCTAssertFalse(deck.isRunning)
        XCTAssertTrue(deck.system(.play))
        XCTAssertTrue(deck.isRunning)
    }

    func testPausedByHandStaysPausedAfterACall() {
        deck.system(.play)
        call(.began)
        deck.system(.pause)
        call(.ended, resume: true)
        XCTAssertFalse(deck.isRunning)
    }

    func testNothingToPlayIsSaidSo() {
        deck.removeTape()
        XCTAssertFalse(deck.system(.play))
    }

    func testTheRadioPausesAndCarriesOn() {
        deck.radio.turnOn()
        deck.system(.pause)
        XCTAssertTrue(deck.radio.isOn)
        XCTAssertTrue(deck.radio.isHeld)
        deck.system(.play)
        XCTAssertFalse(deck.radio.isHeld)
        call(.began)
        XCTAssertTrue(deck.radio.isHeld)
        call(.ended, resume: true)
        XCTAssertFalse(deck.radio.isHeld)
        deck.radio.turnOff()
    }
}
