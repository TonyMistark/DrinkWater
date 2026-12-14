import Foundation
import Testing

@testable import DrinkWater

/// 菜单栏上的「距上次喝水」：分钟 → 小时 → 天 → 周 → 月 → 年逐级展开，
/// 零单位不显示。
@Suite("距上次喝水的时间文案")
struct ElapsedTextTests {
    @Test("中文：逐级展开，零单位不显示")
    func chinese() {
        #expect(ElapsedText.describe(0, language: .chinese) == "刚刚")
        #expect(ElapsedText.describe(59.9, language: .chinese) == "刚刚")
        #expect(ElapsedText.describe(60, language: .chinese) == "1分钟")
        #expect(ElapsedText.describe(45 * 60, language: .chinese) == "45分钟")
        #expect(ElapsedText.describe(3599, language: .chinese) == "59分钟")
        #expect(ElapsedText.describe(3600, language: .chinese) == "1小时")
        #expect(ElapsedText.describe(3600 + 120, language: .chinese) == "1小时2分钟")
        #expect(ElapsedText.describe(86400, language: .chinese) == "1天")
        #expect(ElapsedText.describe(86400 + 3600 + 120, language: .chinese) == "1天1小时2分钟")
        #expect(ElapsedText.describe(7 * 86400, language: .chinese) == "1周")
        #expect(ElapsedText.describe(8 * 86400, language: .chinese) == "1周1天")
        #expect(ElapsedText.describe(30 * 86400, language: .chinese) == "1月")
        #expect(ElapsedText.describe(31 * 86400, language: .chinese) == "1月1天")
        #expect(ElapsedText.describe(365 * 86400, language: .chinese) == "1年")
        #expect(ElapsedText.describe(366 * 86400, language: .chinese) == "1年1天")
    }

    @Test("英文：同样的层级，用空格分隔单位")
    func english() {
        #expect(ElapsedText.describe(0, language: .english) == "Just now")
        #expect(ElapsedText.describe(60, language: .english) == "1 min")
        #expect(ElapsedText.describe(3600, language: .english) == "1 hr")
        #expect(ElapsedText.describe(3600 + 120, language: .english) == "1 hr 2 min")
        #expect(ElapsedText.describe(86400 + 3600, language: .english) == "1 d 1 hr")
        #expect(ElapsedText.describe(8 * 86400, language: .english) == "1 wk 1 d")
        #expect(ElapsedText.describe(30 * 86400, language: .english) == "1 mo")
        #expect(ElapsedText.describe(365 * 86400, language: .english) == "1 yr")
    }
}
