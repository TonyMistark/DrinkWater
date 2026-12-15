import Foundation
import Testing

@testable import DrinkWater

/// 数值设置可以直接键入：合法整数才写回，空值、半截数字和越界值一律
/// 不许污染配置；步进器只在区间内微调。
@Suite("数值设置：键盘输入")
struct NumberSettingTests {

    @Test("区间与步进和界面原先的步进器一致")
    func rangesAndSteps() {
        #expect(NumberSetting.intervalMinutes.range == 5...180)
        #expect(NumberSetting.intervalMinutes.step == 5)
        #expect(NumberSetting.dailyGoalML.range == 500...5000)
        #expect(NumberSetting.dailyGoalML.step == 100)
        #expect(NumberSetting.cupML.range == 100...600)
        #expect(NumberSetting.cupML.step == 50)
        #expect(NumberSetting.weightKG.range == 0...200)
        #expect(NumberSetting.weightKG.step == 1)
    }

    @Test("合法输入含首尾边界，忽略首尾空白")
    func acceptsValuesInRange() {
        #expect(NumberSetting.weightKG.value(from: "70") == 70)
        #expect(NumberSetting.weightKG.value(from: " 0 ") == 0)
        #expect(NumberSetting.weightKG.value(from: "200") == 200)
        #expect(NumberSetting.intervalMinutes.value(from: "5") == 5)
        #expect(NumberSetting.intervalMinutes.value(from: "180") == 180)
        #expect(NumberSetting.intervalMinutes.value(from: "37") == 37)
        #expect(NumberSetting.dailyGoalML.value(from: "2200") == 2200)
        #expect(NumberSetting.cupML.value(from: "330") == 330)
    }

    @Test("非法输入一律返回 nil，不静默修正")
    func rejectsInvalidText() {
        for text in ["", "   ", "abc", "12.5", "1e3", "１２０", "45ml", "--10", "+"] {
            #expect(NumberSetting.intervalMinutes.value(from: text) == nil, "「\(text)」不该被当成合法间隔")
        }
        for text in ["0", "4", "181", "-45", "9999"] {
            #expect(NumberSetting.intervalMinutes.value(from: text) == nil, "「\(text)」越界却放行了")
        }
        #expect(NumberSetting.dailyGoalML.value(from: "499") == nil)
        #expect(NumberSetting.dailyGoalML.value(from: "5001") == nil)
        #expect(NumberSetting.cupML.value(from: "601") == nil)
        #expect(NumberSetting.weightKG.value(from: "201") == nil)
        #expect(NumberSetting.weightKG.value(from: "-1") == nil)
    }

    @Test("只有体重把空白当作「没填」，其他项空白非法")
    func emptyTextOnlyMeansUnsetForWeight() {
        #expect(NumberSetting.weightKG.emptyValue == 0)
        #expect(NumberSetting.weightKG.value(from: "") == 0)
        #expect(NumberSetting.weightKG.value(from: "   ") == 0)

        #expect(NumberSetting.intervalMinutes.emptyValue == nil)
        #expect(NumberSetting.intervalMinutes.value(from: "") == nil)
        #expect(NumberSetting.dailyGoalML.value(from: "") == nil)
        #expect(NumberSetting.cupML.value(from: "") == nil)
    }

    @Test("步进器落点始终夹在区间内")
    func clampStaysInRange() {
        #expect(NumberSetting.intervalMinutes.clamp(0) == 5)
        #expect(NumberSetting.intervalMinutes.clamp(185) == 180)
        #expect(NumberSetting.intervalMinutes.clamp(45) == 45)
        #expect(NumberSetting.weightKG.clamp(-3) == 0)
        #expect(NumberSetting.weightKG.clamp(205) == 200)
        #expect(NumberSetting.dailyGoalML.clamp(100) == 500)
    }

    @Test("越界提示带上这一项自己的区间")
    func hintMentionsItsOwnRange() {
        let weight = NumberSetting.weightKG.rangeHint
        #expect(weight.contains("0"))
        #expect(weight.contains("200"))

        let goal = NumberSetting.dailyGoalML.rangeHint
        #expect(goal.contains("500"))
        #expect(goal.contains("5000"))
    }
}
