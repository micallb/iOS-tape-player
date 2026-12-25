import XCTest
@testable import Spindle

/// MB: the tips show before the App Store has them, as placeholders that can't be bought.
@MainActor
final class TipJarTests: XCTestCase {
    func testEveryTipHasAPlaceholder() {
        XCTAssertEqual(TipJar.tips.count, 4)
        XCTAssertEqual(Set(TipJar.tips.map(\.id)).count, 4)
        for t in TipJar.tips {
            XCTAssertTrue(t.id.hasPrefix("com.chariotventures.spindle.tip."))
            XCTAssertFalse(t.name.isEmpty)
            XCTAssertTrue(t.planned.hasPrefix("$"))
        }
    }

    func testTheSideloadedBuildShowsThem() {
        XCTAssertTrue(TipJar.showsPlaceholders)
    }
}
