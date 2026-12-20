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

    /// No screenshots (the owner asked for none): just a checkpoint in the log.
    private func shot(_ file: String) { note("checkpoint \(file)") }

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
        note("launch \(env) tapes=\(tapes) layout=\(layout) crate=\(crate): window \(app.windows.firstMatch.frame)")
        return app
    }

    private func shelf(_ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["tapeShelf"].firstMatch }
    private func crate(_ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["tapeCrate"].firstMatch }
    private func value(_ e: XCUIElement) -> String { (e.value as? String) ?? "?" }
    private func number(_ e: XCUIElement) -> Int { Int(value(e).split(separator: " ").first ?? "") ?? -1 }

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
                drag(shelf(app), cases: -2.1)
                expect(shelf(app), "5 of 5", "5 tapes, two more to the last")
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
        let n0 = number(s)
        note("start: \(value(s)) (the tape in the deck)")
        XCTAssertTrue(app.buttons["In the deck"].exists, "the playing tape is the one in the middle")
        drag(s, cases: -1.1)
        expect(s, "\(n0 + 1) of 24", "drag one case left")
        drag(s, cases: -2.1)
        expect(s, "\(n0 + 3) of 24", "drag two more left")
        drag(s, cases: 1.1)
        expect(s, "\(n0 + 2) of 24", "drag one right")
        XCTAssertTrue(tab(app, "TAPES").isSelected, "still on the Tapes tab after swiping")
        XCTAssertFalse(tab(app, "PODCASTS").isSelected, "swiping did not switch to Podcasts")
        note("tabs after swipes: tapes selected = \(tab(app, "TAPES").isSelected), podcasts selected = \(tab(app, "PODCASTS").isSelected)")
        XCTAssertTrue(app.buttons["Load"].exists, "swiping loaded nothing")
        note("after swiping, Load button (not in the deck) exists = \(app.buttons["Load"].exists)")

        // A flick.
        let f0 = number(s)
        s.swipeLeft()
        sleep(2)
        note("fast flick left: \(f0) -> \(number(s))")
        XCTAssertGreaterThan(number(s), f0, "a flick moves forward")
        XCTAssertLessThanOrEqual(number(s) - f0, 5, "a flick carries at most a few cases")
        XCTAssertTrue(tab(app, "TAPES").isSelected, "a flick did not switch tabs")

        // Tap the case to the right of the middle one, then to the left.
        let before = number(s)
        // Where the app's camera puts the next case along (ShelfFit's numbers).
        let aspect = Double(s.frame.width / max(s.frame.height, 1)), tanHalf = tan(13 * Double.pi / 180)
        let five = aspect >= 2.09
        let halfW = aspect < 1.3 ? 69.6 * 1.25 : (five ? 129.5 : 73.8) + 34.8 + 16
        let distance = max(72 / tanHalf, halfW / (tanHalf * aspect)) + 24
        let side = CGFloat(73.8 / (distance * tanHalf * aspect) / 2)
        note("shelf frame \(s.frame), neighbour tap offset \(side)")
        for (dx, want, what) in [(side, before + 1, "tap the case on the right"), (-side, before, "tap the case on the left")] {
            s.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + dx, dy: 0.6)).tap()
            sleep(2)
            expect(s, "\(want) of 24", what)
        }
        XCTAssertTrue(app.buttons["Load"].exists, "tapping a neighbour loaded nothing")
        s.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        sleep(2)
        XCTAssertTrue(app.buttons["In the deck"].exists, "tapping the middle case put it in the deck")
        note("after tapping the middle case, In the deck = \(app.buttons["In the deck"].exists)")

        // Ends: flick right until it stops, then once more.
        for _ in 0..<12 where number(s) > 1 { s.swipeRight(); sleep(1) }
        sleep(1)
        expect(s, "1 of 24", "flicked back to the first")
        s.swipeRight(); sleep(2)
        expect(s, "1 of 24", "past the first it stays on the first")
        for _ in 0..<14 where number(s) < 24 { s.swipeLeft(); sleep(1) }
        sleep(1)
        expect(s, "24 of 24", "flicked on to the last")
        s.swipeLeft(); sleep(2)
        expect(s, "24 of 24", "past the last it stays on the last")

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
        sleep(5)
        note("after turning: device orientation \(XCUIDevice.shared.orientation.rawValue), window \(app.windows.firstMatch.frame)")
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
