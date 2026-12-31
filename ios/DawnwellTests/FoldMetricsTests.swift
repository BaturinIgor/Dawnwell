import XCTest
@testable import Dawnwell

final class FoldMetricsTests: XCTestCase {
    func testRegularPhonesAndTheOuterDisplayKeepOneColumn() {
        for width in [375, 393, 440, 466] as [CGFloat] {
            XCTAssertFalse(FoldMetrics.isWide(width - 2 * Metrics.gutter), "\(width)")
        }
    }

    func testTheInnerDisplayGetsTwoColumnsBothWays() {
        for width in [669, 951] as [CGFloat] {
            XCTAssertTrue(FoldMetrics.isWide(width - 2 * Metrics.gutter), "\(width)")
        }
    }

    func testUnknownWidthIsNotWide() {
        XCTAssertFalse(FoldMetrics.isWide(nil))
        XCTAssertFalse(FoldMetrics.isWide(.infinity))
    }

    func testColumnsAreEqualAndFillTheWidth() {
        XCTAssertEqual(FoldMetrics.columnWidth(620) * 2 + FoldMetrics.columnGap, 620)
        XCTAssertEqual(FoldMetrics.columnWidth(5), 0)
    }

    func testEmptyPartLeavesNoGap() {
        XCTAssertEqual(FoldMetrics.stackHeight([100, 0, 50], gap: 16), 166)
        XCTAssertEqual(FoldMetrics.stackHeight([0], gap: 16), 0)
    }
}
