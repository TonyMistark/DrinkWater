import Foundation

/// 按体重和作息给一个喝水目标的建议。
///
/// 体重 × 33 ml 是常见的日常饮水量估算；再按工作时段长度摊成「每多少分钟一杯」。
/// 纯函数、不读设置，边界条件直接从参数喂进来测。
enum GoalAdvisor {
    struct Recommendation: Equatable {
        let goalML: Int
        let cups: Int
        let intervalMinutes: Int
    }

    /// 超出这个体重范围就不给建议——宁可不说，也别给一个离谱的数字。
    static let weightRange = 30...200

    static func recommend(weightKG: Int,
                          activeStartMinutes: Int,
                          activeEndMinutes: Int,
                          cupML: Int) -> Recommendation? {
        guard weightRange.contains(weightKG) else { return nil }

        // 目标取整到 50 ml，并夹在 1200–5000 之间：太低不像目标，太高不现实。
        let raw = Double(weightKG) * 33
        let rounded = Int((raw / 50).rounded()) * 50
        let goal = min(5000, max(1200, rounded))

        let cup = max(50, cupML)
        let cups = max(1, Int(ceil(Double(goal) / Double(cup))))

        let window = windowMinutes(start: activeStartMinutes, end: activeEndMinutes)
        let rawInterval = window / max(1, cups)
        let interval = min(180, max(15, (rawInterval / 5) * 5))
        return Recommendation(goalML: goal, cups: cups, intervalMinutes: interval)
    }

    /// 工作时段长度（分钟）；起止相同视为全天。
    static func windowMinutes(start: Int, end: Int) -> Int {
        let span = (end - start + 24 * 60) % (24 * 60)
        return span == 0 ? 24 * 60 : span
    }
}
