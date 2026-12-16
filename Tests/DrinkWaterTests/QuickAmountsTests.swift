import XCTest
@testable import DrinkWater

/// 档位是给人手点的，顺序、去重、范围都得钉住，不然界面会摆出一排乱七八糟的按钮。
final class QuickAmountsTests: XCTestCase {
    func testPresetsAreTheAgreedAmounts() {
        XCTAssertEqual(QuickAmounts.presets, [10, 30, 50, 100, 200])
    }

    func testPresetsAscendingAndUnique() {
        let presets = QuickAmounts.presets
        XCTAssertEqual(presets, presets.sorted())
        XCTAssertEqual(Set(presets).count, presets.count)
    }

    func testPresetsWithinAcceptedRange() {
        for ml in QuickAmounts.presets {
            XCTAssertTrue((1...5000).contains(ml), "\(ml) 越界")
            XCTAssertEqual(QuickAmounts.clamped(ml), ml)
        }
    }

    func testClampedKeepsOutOfRangeAmountsInTheLedger() {
        XCTAssertEqual(QuickAmounts.clamped(0), 1)
        XCTAssertEqual(QuickAmounts.clamped(-30), 1)
        XCTAssertEqual(QuickAmounts.clamped(6000), 5000)
    }
}
