import XCTest

/// TEMPORARY portrait-shelf review (removed before review): drives the real app on the
/// simulator with real touches, checks what the shelf reports, and saves screenshots.
final class ShelfReviewTests: XCTestCase {
    private var dir: URL {
        URL(fileURLWithPath: ProcessInfo.processInfo.environment["SHOTS_DIR"] ?? NSTemporaryDirectory())
    }

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private func note(_ s: String) {
        let line = "[\(name)] \(s)\n"
        print(line, terminator: "")
        let url = dir.appendingPathComponent("log.txt")
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func shot(_ file: String) {
        let s = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: s)
        a.name = file
        a.lifetime = .keepAlways
        add(a)
        try? s.pngRepresentation.write(to: dir.appendingPathComponent(file + ".png"))
        note("shot \(file)")
    }

    @discardableResult
    private func launch(_ env: String, tapes: Int, podcasts: Int = 0, playing: Bool = false, crate: String = "threeD",
                        layout: String = "studio", clearFocus: Bool = true, extra: [String] = []) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        var args = ["-shelfReview", "YES", "-shelfCount", "\(tapes)", "-shelfPodcasts", "\(podcasts)",
                    "-environment", env, "-layoutMode", layout, "-crateStyle", crate,
                    "-motionLighting", "NO", "-haptics", "NO", "-mechanicalSounds", "0",
                    "-browserMode", "rack", "-tapeSort", "shelf", "-tapeSortReversed", "NO"]
        if clearFocus { args += ["-shelfClearFocus", "YES"] }
        if playing { args += ["-screenshotPlay", "YES"] }
        app.launchArguments = args + extra
        app.launch()
        sleep(7)
        return app
    }

    private func shelf(_ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["tapeShelf"].firstMatch }
    private func crate(_ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["tapeCrate"].firstMatch }
    private func value(_ e: XCUIElement) -> String { (e.value as? String) ?? "?" }

    /// Points of drag per case, as the app works it out (one case's share of the width).
    private func step(_ e: XCUIElement) -> CGFloat {
        let f = e.frame
        let five = f.width / max(f.height, 1) >= 2.09
        return max(64, f.width / (five ? 5 : 3))
    }

    /// A slow, held drag sideways by `cases` cases (negative = finger to the left).
    private func drag(_ e: XCUIElement, cases: CGFloat) {
        let start = e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        let end = start.withOffset(CGVector(dx: cases * step(e), dy: 0))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.35)
        sleep(1)
    }

    private func tab(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    private func expect(_ e: XCUIElement, _ want: String, _ what: String) {
        let got = value(e)
        note("\(what): \(got) (want \(want))\(got == want ? "" : "  <-- MISMATCH")")
        XCTAssertEqual(got, want, what)
    }

    // MARK: rooms × collection sizes

    func testCountsAnalogStudio() { counts("analogStudio") }
    func testCountsMidnightHiFi() { counts("midnightHiFi") }

    private func counts(_ env: String) {
        for n in [0, 1, 2, 5, 24] {
            let app = launch(env, tapes: n, podcasts: 0)
            if n == 0 {
                XCTAssertFalse(shelf(app).exists, "no shelf with no tapes")
                note("0 tapes: shelf exists = \(shelf(app).exists)")
            } else {
                XCTAssertTrue(shelf(app).waitForExistence(timeout: 5), "shelf with \(n)")
                expect(shelf(app), "1 of \(n)", "\(n) tapes, first")
                XCTAssertFalse(crate(app).exists, "no deep crate in portrait")
                note("frame \(shelf(app).frame)")
            }
            shot("\(env)-count-\(n)")
            if n == 2 {
                drag(shelf(app), cases: -1.1)
                expect(shelf(app), "2 of 2", "2 tapes after a drag left")
                drag(shelf(app), cases: -1.1)
                expect(shelf(app), "2 of 2", "2 tapes, drag past the end stays")
                shot("\(env)-count-2-second")
            }
            if n == 5 {
                drag(shelf(app), cases: -2.1)
                expect(shelf(app), "3 of 5", "5 tapes after dragging two left")
                shot("\(env)-count-5-middle")
            }
            app.terminate()
        }
    }

    // MARK: swipe, tap, load, tabs

    func testSwipeTapLoadAnalogStudio() { swipeTapLoad("analogStudio") }
    func testSwipeTapLoadMidnightHiFi() { swipeTapLoad("midnightHiFi") }

    private func swipeTapLoad(_ env: String) {
        let app = launch(env, tapes: 24, podcasts: 3, playing: true)
        let s = shelf(app)
        XCTAssertTrue(s.waitForExistence(timeout: 5))
        expect(s, "1 of 24", "start (tape 1 playing)")
        XCTAssertTrue(app.buttons["In the deck"].exists, "tape 1 is in the deck")
        shot("\(env)-swipe-0-start")

        drag(s, cases: -1.1)
        expect(s, "2 of 24", "drag one case left")
        shot("\(env)-swipe-1-left-one")
        drag(s, cases: -2.1)
        expect(s, "4 of 24", "drag two more left")
        shot("\(env)-swipe-2-left-two-more")
        drag(s, cases: 1.1)
        expect(s, "3 of 24", "drag one right")
        shot("\(env)-swipe-3-right-one")
        XCTAssertTrue(tab(app, "TAPES").isSelected, "still on the Tapes tab after swiping")
        XCTAssertFalse(tab(app, "PODCASTS").isSelected, "swiping did not switch to Podcasts")
        note("tabs after swipes: tapes selected = \(tab(app, "TAPES").isSelected), podcasts selected = \(tab(app, "PODCASTS").isSelected)")
        XCTAssertTrue(app.buttons["Load"].exists, "swiping loaded nothing (tape 3 not in the deck)")
        note("Load button (not loaded) exists = \(app.buttons["Load"].exists)")

        // A flick.
        s.swipeLeft()
        sleep(2)
        note("after a fast flick left: \(value(s))")
        shot("\(env)-swipe-4-flick")
        XCTAssertTrue(tab(app, "TAPES").isSelected, "a flick did not switch tabs")

        // Tap the case to the right of the middle one, then to the left.
        let before = Int(value(s).split(separator: " ").first ?? "") ?? 0
        let w = s.frame.width, offset = (w / (s.frame.width / max(s.frame.height, 1) >= 2.09 ? 5 : 3)) / w
        s.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + offset, dy: 0.55)).tap()
        sleep(2)
        expect(s, "\(before + 1) of 24", "tap the case on the right")
        shot("\(env)-tap-1-right-neighbour")
        s.coordinate(withNormalizedOffset: CGVector(dx: 0.5 - offset, dy: 0.55)).tap()
        sleep(2)
        expect(s, "\(before) of 24", "tap the case on the left")
        XCTAssertTrue(app.buttons["Load"].exists, "tapping a neighbour loaded nothing")
        // Tap the middle case: loads it (the crate's existing tap).
        s.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).tap()
        sleep(2)
        XCTAssertTrue(app.buttons["In the deck"].exists, "tapping the middle case put it in the deck")
        note("after tapping the middle case, In the deck = \(app.buttons["In the deck"].exists)")
        shot("\(env)-tap-2-middle-loaded")

        // Ends.
        drag(s, cases: 30)
        expect(s, "1 of 24", "long drag right stops at the first")
        shot("\(env)-end-first")

        // Podcasts by the tab.
        tab(app, "PODCASTS").tap()
        sleep(3)
        let p = shelf(app)
        expect(p, "1 of 3", "podcasts tab")
        drag(p, cases: -1.1)
        expect(p, "2 of 3", "podcasts, drag left")
        XCTAssertTrue(tab(app, "PODCASTS").isSelected, "still on Podcasts after swiping")
        shot("\(env)-podcasts")
        tab(app, "TAPES").tap()
        sleep(2)

        // Search.
        let field = app.textFields["Search tapes and songs"]
        if field.exists {
            field.tap()
            field.typeText("Harbour")
            sleep(2)
            expect(shelf(app), "1 of 1", "search for one tape")
            shot("\(env)-search")
        } else {
            note("search field not found")
        }
        app.terminate()
    }

    // MARK: rotation, relaunch, the other layouts

    func testRotationAndRelaunch() {
        let env = "analogStudio"
        let app = launch(env, tapes: 24, podcasts: 0, playing: true)
        let s = shelf(app)
        XCTAssertTrue(s.waitForExistence(timeout: 5))
        drag(s, cases: -3.1)
        expect(s, "4 of 24", "on tape 4 before turning")
        shot("rotate-0-portrait-before")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(4)
        note("landscape: shelf exists = \(shelf(app).exists), crate exists = \(crate(app).exists)")
        XCTAssertTrue(crate(app).exists, "landscape keeps the deep crate")
        XCTAssertFalse(shelf(app).exists, "no shelf in landscape")
        shot("rotate-1-landscape-crate")
        XCUIDevice.shared.orientation = .portrait
        sleep(4)
        expect(shelf(app), "4 of 24", "back upright, still on tape 4")
        shot("rotate-2-portrait-after")
        app.terminate()

        // A relaunch builds the browser afresh, as folding does: the tape is kept by id.
        let again = launch(env, tapes: 24, podcasts: 0, clearFocus: false)
        expect(shelf(again), "4 of 24", "relaunched, still on tape 4")
        shot("relaunch-kept-selection")
        again.terminate()
    }

    func testOffline() {
        let app = launch("midnightHiFi", tapes: 8, extra: ["-shelfOffline", "YES"])
        let s = shelf(app)
        XCTAssertTrue(s.waitForExistence(timeout: 5))
        drag(s, cases: -3.1)
        note("offline, tape 4 (streamed): \(s.label)")
        XCTAssertTrue(s.label.contains("needs a connection"), "streamed tape shows as unavailable offline")
        shot("offline-unavailable-middle")
        app.terminate()
    }

    func testTwoDRackUnchanged() {
        let app = launch("analogStudio", tapes: 24, crate: "topDown")
        XCTAssertFalse(shelf(app).exists, "2D rack chosen: no shelf")
        note("2D: shelf exists = \(shelf(app).exists)")
        shot("2d-rack-portrait-studio")
        app.terminate()
        let list = launch("analogStudio", tapes: 24, extra: ["-browserMode", "list"])
        XCTAssertFalse(shelf(list).exists, "list chosen: no shelf")
        shot("list-portrait-studio")
        list.terminate()
    }

    func testCoverSheetCrateUnchanged() {
        let app = launch("analogStudio", tapes: 24, layout: "portable", extra: ["-shelfReviewSheet", "YES"])
        sleep(3)
        note("cover sheet: crate exists = \(crate(app).exists), shelf exists = \(shelf(app).exists)")
        XCTAssertTrue(crate(app).exists, "the cover screen's sheet keeps the deep crate")
        XCTAssertFalse(shelf(app).exists)
        shot("cover-sheet-crate")
        app.terminate()
    }
}
