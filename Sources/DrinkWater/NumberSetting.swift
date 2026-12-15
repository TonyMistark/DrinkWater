import Foundation

// MARK: - 可直接键入的数值设置

/// 设置里可以直接敲键盘输入的数值项。
///
/// 合法区间、步进、空白输入的含义只在这里定义一次：输入框、步进器、
/// 越界提示都从这一份定义取值，不会出现「输入框放行 300、步进器卡在
/// 200」这种两套标准。
enum NumberSetting {
    case intervalMinutes
    case dailyGoalML
    case cupML
    case weightKG

    /// 合法区间，含首尾。
    var range: ClosedRange<Int> {
        switch self {
        case .intervalMinutes: return 5...180
        case .dailyGoalML: return 500...5000
        case .cupML: return 100...600
        case .weightKG: return 0...200
        }
    }

    /// 步进按钮的步长。键盘输入不受步长限制——37 分钟的间隔也是合法值。
    var step: Int {
        switch self {
        case .intervalMinutes: return 5
        case .dailyGoalML: return 100
        case .cupML: return 50
        case .weightKG: return 1
        }
    }

    /// 空白输入对应的值。体重留空 = 没填（0）；其他项留空非法——
    /// 拿 0 顶替会把提醒间隔变成 0 分钟。
    var emptyValue: Int? {
        self == .weightKG ? 0 : nil
    }

    /// 输入框文本 → 可写入的值。
    ///
    /// 空白按 `emptyValue` 解释；非整数（小数、字母、全角数字）、越界
    /// 一律返回 nil。调用方拿到 nil 必须保持原值不动，不猜测、不截断。
    func value(from text: String) -> Int? {
        let trimmed = text.trimmed
        if trimmed.isEmpty { return emptyValue }
        guard let value = Int(trimmed), range.contains(value) else { return nil }
        return value
    }

    /// 步进器的落点：夹在区间内。
    func clamp(_ value: Int) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    /// 非法输入时给人看的一句话，带上这一项自己的区间。
    var rangeHint: String {
        t("Enter a whole number between {} and {}.", range.lowerBound, range.upperBound)
    }
}
