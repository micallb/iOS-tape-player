import XCTest
@testable import Spindle

/// The shared sizes the app's controls rely on.
final class DesignSystemTests: XCTestCase {
    func testTargetsAreAtLeast44Points() {
        XCTAssertGreaterThanOrEqual(ChromeMetrics.hit, 44)
        XCTAssertGreaterThanOrEqual(ChromeMetrics.row, 48)
    }

    func testSpacingSteps() {
        XCTAssertEqual([ChromeSpace.xs, ChromeSpace.s, ChromeSpace.m, ChromeSpace.l, ChromeSpace.xl, ChromeSpace.xxl],
                       [4, 8, 12, 16, 24, 32])
        XCTAssertEqual(ChromeSpace.margin(false), 16)
        XCTAssertEqual(ChromeSpace.margin(true), 24)
    }

    func testCornerRadii() {
        XCTAssertTrue((8...12).contains(ChromeMetrics.groupRadius))
        XCTAssertTrue((6...8).contains(ChromeMetrics.tileRadius))
    }

    func testMeaningIsNeverColourAlone() {
        for role in [ChromeRole.success, .warning, .destructive, .selection] {
            XCTAssertNotNil(role.symbol)
        }
    }

    func testEachActionHasOneSymbol() {
        let symbols = [ChromeSymbol.undo, ChromeSymbol.redo, ChromeSymbol.designs, ChromeSymbol.fit,
                       ChromeSymbol.reset, ChromeSymbol.close, ChromeSymbol.copy, ChromeSymbol.share,
                       ChromeSymbol.retry, ChromeSymbol.delete]
        XCTAssertEqual(symbols.count, Set(symbols).count)
    }
}
