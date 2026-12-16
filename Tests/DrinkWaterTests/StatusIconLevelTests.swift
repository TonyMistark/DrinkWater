import XCTest
@testable import DrinkWater

/// 顶栏水滴按进度灌水：水位算术 + 「喝得越多墨越多」。
final class StatusIconLevelTests: XCTestCase {
    private let size: CGFloat = 17
    private var cy: CGFloat { size * 0.395 }
    private var r: CGFloat { size * 0.255 }
    private var tipH: CGFloat { size * 0.575 }

    func testLevelZeroSitsAtDropBottom() {
        let y = BrandIcon.waterLevel(cy: cy, r: r, tipH: tipH, level: 0)
        XCTAssertEqual(y, cy - r, accuracy: 0.01)
    }

    func testLevelOneSitsAtDropTip() {
        let y = BrandIcon.waterLevel(cy: cy, r: r, tipH: tipH, level: 1)
        XCTAssertEqual(y, cy + tipH, accuracy: 0.01)
    }

    func testLevelClampsOutsideRange() {
        // 喝超了不该把水位画到水滴外面，负进度也不该倒挂。
        XCTAssertEqual(BrandIcon.waterLevel(cy: cy, r: r, tipH: tipH, level: 1.8),
                       cy + tipH, accuracy: 0.01)
        XCTAssertEqual(BrandIcon.waterLevel(cy: cy, r: r, tipH: tipH, level: -0.4),
                       cy - r, accuracy: 0.01)
    }

    func testMoreProgressDrawsMoreInk() {
        let empty = StatusBarIcon.inkPixels(StatusBarIcon.level(0)!)
        let quarter = StatusBarIcon.inkPixels(StatusBarIcon.level(0.25)!)
        let half = StatusBarIcon.inkPixels(StatusBarIcon.level(0.5)!)
        let full = StatusBarIcon.inkPixels(StatusBarIcon.level(1)!)
        XCTAssertGreaterThan(empty, 0, "灌空时也必须留住描边，否则顶栏看起来是空的")
        XCTAssertLessThan(quarter, half)
        XCTAssertLessThan(half, full)
    }
}
