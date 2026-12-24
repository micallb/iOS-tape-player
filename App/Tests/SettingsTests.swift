import XCTest
@testable import Spindle

/// Settings' pages and saved preferences: every preference has one page, a stored choice
/// is read back, and Expanded now playing is the default only where nothing is stored.
final class SettingsTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suite = "SpindleTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testNowPlayingIsExpandedWithNothingStored() {
        XCTAssertEqual(AppSettings(defaults: defaults).nowPlayingRibbon, .expanded)
    }

    func testAStoredCompactChoiceIsKept() {
        defaults.set("compact", forKey: "nowPlayingRibbon")
        XCTAssertEqual(AppSettings(defaults: defaults).nowPlayingRibbon, .compact)
    }

    func testAnUnknownStoredValueFallsBackToExpanded() {
        defaults.set("giant", forKey: "nowPlayingRibbon")
        XCTAssertEqual(AppSettings(defaults: defaults).nowPlayingRibbon, .expanded)
    }

    func testARestoreWithoutTheSettingReadsExpanded() {
        let s = AppSettings(defaults: defaults)
        s.nowPlayingRibbon = .compact
        defaults.removeObject(forKey: "nowPlayingRibbon")
        s.reload()
        XCTAssertEqual(s.nowPlayingRibbon, .expanded)
    }

    func testChoicesSurviveSaveAndReload() {
        let s = AppSettings(defaults: defaults)
        s.nowPlayingRibbon = .compact
        s.columnIn3D = true
        s.volume = 0.5
        s.matchRoomAppearance = !s.matchRoomAppearance
        let match = s.matchRoomAppearance
        s.save()
        let again = AppSettings(defaults: defaults)
        XCTAssertEqual(again.nowPlayingRibbon, .compact)
        XCTAssertTrue(again.columnIn3D)
        XCTAssertEqual(again.volume, 0.5, accuracy: 0.0001)
        XCTAssertEqual(again.matchRoomAppearance, match)
    }

    func testAFreshInstallOpensInTheListeningRoom() {
        XCTAssertEqual(AppSettings(defaults: defaults).environment, .firstLaunch)
    }

    func testAnOlderInstallKeepsTheStandardRoom() {
        defaults.set(true, forKey: "cleanByDefault")
        XCTAssertEqual(AppSettings(defaults: defaults).environment, .standard)
    }

    // MARK: Pages

    func testThereAreSixPagesInOrder() {
        XCTAssertEqual(SettingsRoute.allCases.map(\.title), [
            "Your listening space", "Display & controls", "Playback & sound",
            "Music & library", "Spindle Studio", "About & support",
        ])
        for r in SettingsRoute.allCases {
            XCTAssertFalse(r.symbol.isEmpty)
            XCTAssertFalse(r.formerNames.isEmpty)
        }
    }

    /// Every preference AppSettings saves is on exactly one page (or is bookkeeping).
    /// MB's review: what a new install starts with.
    func testAFreshInstallStartsWithTheReviewedDefaults() {
        let s = AppSettings(defaults: defaults)
        XCTAssertFalse(s.foldToPlay)
        XCTAssertFalse(s.columnIn3D, "In 3D you press the machine itself unless asked")
        XCTAssertEqual(s.autoReverse, .once)
        XCTAssertEqual(s.hiss, 0.25, accuracy: 0.0001)
        XCTAssertEqual(s.wowFlutter, 0.05, accuracy: 0.0001)
        XCTAssertTrue(s.soundsFollowPlayer)
    }

    func testAStoredChoiceOfTheNewDefaultsIsKept() {
        defaults.set(true, forKey: "cleanByDefault")
        defaults.set(true, forKey: "foldToPlay")
        defaults.set(false, forKey: "soundsFollowPlayer")
        let s = AppSettings(defaults: defaults)
        XCTAssertTrue(s.foldToPlay)
        XCTAssertFalse(s.soundsFollowPlayer)
    }

    func testRetiredSettingsHaveNoPage() {
        let onPages = Set(SettingsRoute.allCases.flatMap(\.keys))
        XCTAssertFalse(onPages.contains("crateControls"))
        XCTAssertFalse(onPages.contains("tapeEQ"))
    }

    func testEveryPreferenceHasOnePage() {
        let s = AppSettings(defaults: defaults)
        s.save()
        let saved = Set((defaults.persistentDomain(forName: suite) ?? [:]).keys)
        let onPages = SettingsRoute.allCases.flatMap(\.keys)
        XCTAssertEqual(onPages.count, Set(onPages).count, "A preference is on two pages")
        let appKeys = saved.subtracting(SettingsRoute.bookkeeping)
        XCTAssertEqual(appKeys.subtracting(onPages), [], "Preferences with no page")
    }
}

/// The expanded bar keeps the full height its art, waveform and times need.
final class NowPlayingHeightTests: XCTestCase {
    func testExpandedHeightHoldsTheTimes() {
        XCTAssertEqual(FaceMetrics.stripHeight(expanded: true), 150)
        XCTAssertEqual(FaceMetrics.stripHeight(expanded: false), FaceMetrics.strip)
    }
}

/// Analog Studio and Midnight Hi-Fi are no longer offered.
final class RetiredRoomTests: XCTestCase {
    func testRetiredRoomsAreNotOffered() {
        XCTAssertFalse(SpindleEnvironment.curated.contains(.analogStudio))
        XCTAssertFalse(SpindleEnvironment.curated.contains(.midnightHiFi))
    }

    func testAStoredRetiredRoomReadsAsTheStandardRoom() {
        let suite = "SpindleTests.retired.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        d.set("analogStudio", forKey: "environment")
        XCTAssertEqual(AppSettings(defaults: d).environment, .standard)
        XCTAssertEqual(SpindleEnvironment.standard, .listeningRoom)
    }
}

/// The label maker letterings are gone; a tape saved with one reads as Typewriter.
final class RetiredLetteringTests: XCTestCase {
    func testALabelMakerTapeReadsAsTypewriter() throws {
        for raw in ["labelMaker", "labelMakerRed"] {
            let data = try JSONEncoder().encode([raw])
            let ink = try JSONDecoder().decode([InkStyle].self, from: data)
            XCTAssertEqual(ink, [.typewriter])
        }
    }
}
