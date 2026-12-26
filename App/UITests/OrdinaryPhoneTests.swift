import XCTest

/// Spindle is designed for iPhone Duo, but Apple offers it on every iPhone, and App Review
/// may open it on one. This walks the App Store build through its main screens on an
/// ordinary iPhone, checks nothing important is off the screen, and keeps a picture of each
/// (built by iphone-check.yml only; the App Store workflow runs it).
@MainActor
final class OrdinaryPhoneTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
        app.launch()
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1.5)
        let picture = XCUIScreen.main.screenshot()
        guard let folder = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "iPhone"
        let file = "\(device) \(name).png".replacingOccurrences(of: " ", with: "_")
        try? picture.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(file))
    }

    /// There, and wholly on the screen.
    private func check(_ label: String) {
        let b = app.buttons[label].firstMatch
        guard b.waitForExistence(timeout: 5) else { return XCTFail("No \(label) button") }
        let screen = app.windows.firstMatch.frame
        XCTAssertTrue(screen.insetBy(dx: -1, dy: -1).contains(b.frame), "\(label) is off the screen: \(b.frame) in \(screen)")
        XCTAssertTrue(b.isHittable, "\(label) can't be pressed")
    }

    private func press(_ label: String) {
        let b = app.buttons[label].firstMatch
        if b.waitForExistence(timeout: 5), b.isHittable { b.tap() } else { XCTFail("Couldn't press \(label)") }
    }

    func testThePlayerAndItsKeys() {
        shot("1 first launch")
        for key in ["Settings", "Tapes", "Play"] { check(key) }
        press("Play")
        shot("2 play")
        XCUIDevice.shared.orientation = .landscapeLeft
        shot("3 on its side")
        for key in ["Settings", "Tapes"] { check(key) }
        XCUIDevice.shared.orientation = .portrait
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testTheTapes() {
        press("Tapes")
        shot("4 tapes")
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testSettings() {
        press("Settings")
        shot("5 settings")
        let about = app.staticTexts["About & support"].firstMatch
        if !about.isHittable { app.swipeUp() }
        if about.waitForExistence(timeout: 3), about.isHittable { about.tap() } else { XCTFail("No About & support") }
        shot("6 about")
        // The App Store build never shows a tip nobody can leave.
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Tips open when'")).firstMatch.exists)
        XCTAssertEqual(app.state, .runningForeground)
    }
}
