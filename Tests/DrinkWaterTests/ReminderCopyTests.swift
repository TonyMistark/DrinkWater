import Foundation
import Testing

@testable import DrinkWater

/// 文案库的兜底规则：自定义行去掉首尾空白、空行不算；一行都不剩就回默认。
/// 这条规则不成立就会随机弹出「一条空白通知」。
@Suite("提醒文案库")
struct ReminderCopyTests {
    @Test("没自定义过：用内置文案，且不为空")
    func fallsBackToDefaults() {
        let lines = ReminderCopy.effectiveLines([])
        #expect(!lines.isEmpty)
        #expect(lines == ReminderCopy.defaultLines)
        #expect(!ReminderCopy.titles.isEmpty)
    }

    @Test("自定义文案：去掉首尾空白，空行被跳过")
    func trimsAndSkipsEmptyLines() {
        let custom = [
            ReminderLine(text: "  喝口水  "),
            ReminderLine(text: "   "),
            ReminderLine(text: "")
        ]
        #expect(ReminderCopy.effectiveLines(custom) == ["喝口水"])
    }

    @Test("只剩空白行：等同没写，回到默认文案")
    func whitespaceOnlyFallsBack() {
        let custom = [ReminderLine(text: "  "), ReminderLine(text: "\n")]
        #expect(ReminderCopy.effectiveLines(custom) == ReminderCopy.defaultLines)
    }
}
