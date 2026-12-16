import XCTest
@testable import DrinkWater

/// 点一下之后那句回执：文案、时长、翻译都得钉住，不然用户还是不知道点上没有。
final class DrinkFeedbackTests: XCTestCase {
    func testMessageCarriesTheAmount() {
        XCTAssertTrue(DrinkFeedback.message(ml: 30).contains("30"))
    }

    func testChineseCopyIsTranslated() {
        XCTAssertEqual(TranslationsZh.table["Logged {} ml"], "已记录 {} ml")
    }

    func testVisibleLongEnoughToReadShortEnoughToNotBlock() {
        XCTAssertGreaterThanOrEqual(DrinkFeedback.visibleSeconds, 1.0)
        XCTAssertLessThanOrEqual(DrinkFeedback.visibleSeconds, 3.0)
        XCTAssertLessThan(DrinkFeedback.fadeSeconds, DrinkFeedback.visibleSeconds)
    }
}
