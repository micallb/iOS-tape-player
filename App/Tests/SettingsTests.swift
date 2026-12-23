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
        s.keysInDrawer = false
        s.volume = 0.5
        s.matchRoomAppearance = !s.matchRoomAppearance
        let match = s.matchRoomAppearance
        s.save()
        let again = AppSettings(defaults: defaults)
        XCTAssertEqual(again.nowPlayingRibbon, .compact)
        XCTAssertFalse(again.keysInDrawer)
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
