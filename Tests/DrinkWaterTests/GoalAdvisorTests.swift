import Foundation
import Testing

@testable import DrinkWater

/// 目标建议只是「算个数给人参考」，但边界必须钉死：体重没填、离谱的体重、
/// 全天时段、跨零点时段都不能算出荒唐的间隔。
@Suite("按体重推荐目标")
struct GoalAdvisorTests {
    @Test("70 kg、250 ml 杯、12 小时时段：2300 ml，10 杯，每 70 分钟")
    func typicalCase() {
        let advice = GoalAdvisor.recommend(weightKG: 70,
                                           activeStartMinutes: 9 * 60,
                                           activeEndMinutes: 21 * 60,
                                           cupML: 250)
        #expect(advice == GoalAdvisor.Recommendation(goalML: 2300, cups: 10, intervalMinutes: 70))
    }

    @Test("体重偏轻：目标兜到下限 1200 ml")
    func clampsToLowerBound() {
        let advice = GoalAdvisor.recommend(weightKG: 30,
                                           activeStartMinutes: 9 * 60,
                                           activeEndMinutes: 21 * 60,
                                           cupML: 250)
        #expect(advice?.goalML == 1200)
    }

    @Test("体重再大也不超过 5000 ml")
    func clampsToUpperBound() {
        let advice = GoalAdvisor.recommend(weightKG: 200,
                                           activeStartMinutes: 9 * 60,
                                           activeEndMinutes: 21 * 60,
                                           cupML: 250)
        #expect(advice?.goalML == 5000)
    }

    @Test("没填体重或不合理：不给建议")
    func rejectsMissingOrAbsurdWeight() {
        #expect(GoalAdvisor.recommend(weightKG: 0, activeStartMinutes: 0,
                                      activeEndMinutes: 0, cupML: 250) == nil)
        #expect(GoalAdvisor.recommend(weightKG: 29, activeStartMinutes: 0,
                                      activeEndMinutes: 0, cupML: 250) == nil)
        #expect(GoalAdvisor.recommend(weightKG: 201, activeStartMinutes: 0,
                                      activeEndMinutes: 0, cupML: 250) == nil)
    }

    @Test("起止相同视为全天；跨零点时段按实际长度算")
    func windowLength() {
        #expect(GoalAdvisor.windowMinutes(start: 9 * 60, end: 9 * 60) == 24 * 60)
        #expect(GoalAdvisor.windowMinutes(start: 22 * 60, end: 6 * 60) == 8 * 60)
        #expect(GoalAdvisor.windowMinutes(start: 9 * 60, end: 21 * 60) == 12 * 60)
    }

    @Test("杯很小、时段也短：间隔兜到 15 分钟，不会算出「每 3 分钟一杯」")
    func clampsInterval() {
        let advice = GoalAdvisor.recommend(weightKG: 200,
                                           activeStartMinutes: 9 * 60,
                                           activeEndMinutes: 15 * 60,
                                           cupML: 50)
        #expect(advice?.intervalMinutes == 15)
    }
}
