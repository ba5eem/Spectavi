import XCTest
@testable import SpectaviKit

final class LabelLayoutTests: XCTestCase {
    func item(_ id: String, x: Double, y: Double, priority: Double) -> LabelLayout.Item {
        .init(id: id, x: x, y: y, width: 100, height: 20, priority: priority)
    }

    func testSeparateLabelsStayPut() {
        let lifts = LabelLayout.lifts(for: [item("a", x: 0, y: 100, priority: 0), item("b", x: 300, y: 100, priority: 1)])
        XCTAssertEqual(lifts, ["a": 0, "b": 0])
    }

    func testOverlappingLabelsStackNearestLowest() {
        let lifts = LabelLayout.lifts(for: [
            item("far", x: 10, y: 100, priority: 2),
            item("near", x: 0, y: 100, priority: 1),
            item("mid", x: 20, y: 102, priority: 1.5),
        ], gap: 4)
        XCTAssertEqual(lifts["near"], 0)
        XCTAssertEqual(lifts["mid"], 26)  // 102 - 80 + 4: bottom edge 4 pt above "near"
        XCTAssertEqual(lifts["far"], 48)  // 100 - 56 + 4: above "mid"
    }

    func testLabelsThatCannotFitAreDropped() {
        let many = (0..<20).map { item("\($0)", x: 0, y: 300, priority: Double($0)) }
        let lifts = LabelLayout.lifts(for: many, gap: 4, maxLift: 100)
        XCTAssertEqual(lifts.count, 5) // lifts 0, 24, 48, 72, 96
    }
}
