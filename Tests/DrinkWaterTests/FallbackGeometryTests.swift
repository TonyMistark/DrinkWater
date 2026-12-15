import XCTest
@testable import DrinkWater

/// 自绘顶栏窗口的摆放算术：贴着系统图标左边，拿不到就让出右边，最左留 40 点。
final class FallbackGeometryTests: XCTestCase {
    func testSitsLeftOfSystemItems() {
        let x = FallbackGeometry.originX(itemWidth: 78,
                                         leftmostSystemItem: 1021,
                                         screenMinX: 0,
                                         screenMaxX: 1470)
        XCTAssertEqual(x, 1021 - 78 - 6, accuracy: 0.5)
    }

    func testWithoutSystemItemsReservesRightSide() {
        let x = FallbackGeometry.originX(itemWidth: 100,
                                         leftmostSystemItem: nil,
                                         screenMinX: 0,
                                         screenMaxX: 1470)
        XCTAssertEqual(x, 1470 - 420 - 100, accuracy: 0.5)
    }

    func testNeverCrossesLeftMargin() {
        // 图标很宽、系统图标又很靠左：宁可叠加也不能被推出屏幕。
        let x = FallbackGeometry.originX(itemWidth: 400,
                                         leftmostSystemItem: -1900,
                                         screenMinX: -1970,
                                         screenMaxX: 1470)
        XCTAssertEqual(x, -1970 + 40, accuracy: 0.5)
    }

    func testHandlesNegativeOriginScreen() {
        // 超宽屏在主屏左边，坐标是负的。
        let x = FallbackGeometry.originX(itemWidth: 78,
                                         leftmostSystemItem: 907,
                                         screenMinX: -1970,
                                         screenMaxX: 1470)
        XCTAssertEqual(x, 907 - 78 - 6, accuracy: 0.5)
    }
}
