import XCTest
@testable import UsageCore

final class HeatTipTests: XCTestCase {
    private func at(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
        HeatTip.origin(cursorX: x, cursorY: y, width: 160, cardWidth: 360, cardHeight: 715)
    }

    func testSitsRightOfAndAboveThePointer() {
        XCTAssertEqual(at(100, 600).x, 110)
        XCTAssertEqual(at(100, 600).y, 570)
    }

    func testStaysInsideTheCard() {
        XCTAssertEqual(at(340, 600).x, 360 - 160 - 6) // right edge
        XCTAssertEqual(at(-20, 600).x, 6)             // left edge
        XCTAssertEqual(at(100, 10).y, 4)              // top
        XCTAssertEqual(at(100, 760).y, 715 - 25 - 4)  // bottom
    }
}
