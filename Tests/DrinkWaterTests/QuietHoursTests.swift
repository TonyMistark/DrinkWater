import Foundation
import Testing

@testable import DrinkWater

/// 免打扰时段是「不许打扰」的硬约束：普通时段、跨零点、多个时段首尾相接
/// 都要算对；设置改了之后落盘、重启还得原样回来。
@Suite("免打扰时段")
struct QuietHoursTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "GMT")!
        return c
    }

    private func date(day: Int = 10, hour: Int, minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day,
                                           hour: hour, minute: minute))!
    }

    // MARK: - 单个时段

    @Test("普通时段：左闭右开")
    func normalPeriodBoundaries() {
        let lunch = QuietPeriod(startMinutes: 12 * 60, endMinutes: 14 * 60)
        #expect(!lunch.contains(minuteOfDay: 11 * 60 + 59))
        #expect(lunch.contains(minuteOfDay: 12 * 60))
        #expect(lunch.contains(minuteOfDay: 13 * 60 + 59))
        #expect(!lunch.contains(minuteOfDay: 14 * 60))
    }

    @Test("跨零点时段：22:00–07:00 覆盖前半夜与清晨")
    func crossMidnightPeriod() {
        let night = QuietPeriod(startMinutes: 22 * 60, endMinutes: 7 * 60)
        #expect(!night.contains(minuteOfDay: 12 * 60))
        #expect(night.contains(minuteOfDay: 22 * 60))
        #expect(night.contains(minuteOfDay: 23 * 60 + 59))
        #expect(night.contains(minuteOfDay: 0))
        #expect(night.contains(minuteOfDay: 6 * 60 + 59))
        #expect(!night.contains(minuteOfDay: 7 * 60))
    }

    @Test("起止相同视为空时段，不会全天屏蔽")
    func zeroLengthPeriodIsInactive() {
        let empty = QuietPeriod(startMinutes: 10 * 60, endMinutes: 10 * 60)
        #expect(!empty.contains(minuteOfDay: 10 * 60))
        #expect(!empty.contains(minuteOfDay: 23 * 60))
    }

    // MARK: - 跳过免打扰

    @Test("不在免打扰里：原样返回")
    func nextAllowedKeepsFreeTime() {
        let periods = [QuietPeriod(startMinutes: 12 * 60, endMinutes: 14 * 60)]
        let free = date(hour: 10, minute: 15)
        #expect(QuietHours.nextAllowed(after: free, periods: periods, calendar: calendar) == free)
    }

    @Test("普通时段内：推到当天结束点")
    func nextAllowedPushesToPeriodEnd() {
        let periods = [QuietPeriod(startMinutes: 12 * 60, endMinutes: 14 * 60)]
        #expect(QuietHours.nextAllowed(after: date(hour: 12, minute: 30),
                                       periods: periods,
                                       calendar: calendar) == date(hour: 14, minute: 0))
    }

    @Test("跨零点：半夜推到第二天早上，清晨推到当天早上")
    func nextAllowedHandlesMidnight() {
        let periods = [QuietPeriod(startMinutes: 22 * 60, endMinutes: 7 * 60)]
        #expect(QuietHours.nextAllowed(after: date(hour: 23, minute: 30),
                                       periods: periods,
                                       calendar: calendar) == date(day: 11, hour: 7, minute: 0))
        #expect(QuietHours.nextAllowed(after: date(hour: 6, minute: 30),
                                       periods: periods,
                                       calendar: calendar) == date(hour: 7, minute: 0))
        let sevenSharp = date(hour: 7, minute: 0)
        #expect(QuietHours.nextAllowed(after: sevenSharp,
                                       periods: periods,
                                       calendar: calendar) == sevenSharp)
    }

    @Test("多个时段首尾相接：一路推到最后一个结束")
    func nextAllowedChainsPeriods() {
        let periods = [
            QuietPeriod(startMinutes: 22 * 60, endMinutes: 7 * 60),
            QuietPeriod(startMinutes: 6 * 60, endMinutes: 8 * 60)
        ]
        #expect(QuietHours.nextAllowed(after: date(hour: 23, minute: 0),
                                       periods: periods,
                                       calendar: calendar) == date(day: 11, hour: 8, minute: 0))
    }

    // MARK: - 与工作时段一起排期

    @Test("工作时段之外先顺延到开始，再考虑免打扰")
    func scheduleClampsIntoWorkWindow() {
        var settings = AppSettings()
        settings.activeStartMinutes = 9 * 60
        settings.activeEndMinutes = 21 * 60

        #expect(ReminderRules.nextFire(after: date(hour: 8, minute: 0),
                                       settings: settings,
                                       calendar: calendar) == date(hour: 9, minute: 0))
        #expect(ReminderRules.nextFire(after: date(hour: 21, minute: 30),
                                       settings: settings,
                                       calendar: calendar) == date(day: 11, hour: 9, minute: 0))
    }

    @Test("落在免打扰内：顺延到时段结束")
    func scheduleSkipsQuietPeriod() {
        var settings = AppSettings()
        settings.activeStartMinutes = 9 * 60
        settings.activeEndMinutes = 21 * 60
        settings.quietPeriods = [QuietPeriod(startMinutes: 12 * 60, endMinutes: 14 * 60)]

        #expect(ReminderRules.nextFire(after: date(hour: 12, minute: 30),
                                       settings: settings,
                                       calendar: calendar) == date(hour: 14, minute: 0))
    }

    @Test("跨零点免打扰结束后落在第二天工作时段")
    func scheduleSkipsCrossMidnightPeriod() {
        var settings = AppSettings()
        settings.activeStartMinutes = 9 * 60
        settings.activeEndMinutes = 21 * 60
        settings.quietPeriods = [QuietPeriod(startMinutes: 20 * 60, endMinutes: 7 * 60)]

        // 20:30 已在免打扰里：先到次日 07:00，再顺延到工作时段 09:00。
        #expect(ReminderRules.nextFire(after: date(hour: 20, minute: 30),
                                       settings: settings,
                                       calendar: calendar) == date(day: 11, hour: 9, minute: 0))
    }

    @Test("免打扰盖住工作时段开头：推到它结束")
    func scheduleSkipsQuietAtWorkStart() {
        var settings = AppSettings()
        settings.activeStartMinutes = 9 * 60
        settings.activeEndMinutes = 21 * 60
        settings.quietPeriods = [QuietPeriod(startMinutes: 8 * 60, endMinutes: 10 * 60)]

        #expect(ReminderRules.nextFire(after: date(hour: 8, minute: 30),
                                       settings: settings,
                                       calendar: calendar) == date(hour: 10, minute: 0))
    }

    // MARK: - 持久化

    @Test("免打扰时段随设置一起编码、解码，跨零点数值不变")
    func quietPeriodsRoundTrip() throws {
        var settings = AppSettings()
        settings.quietPeriods = [
            QuietPeriod(startMinutes: 22 * 60, endMinutes: 7 * 60),
            QuietPeriod(startMinutes: 12 * 60, endMinutes: 13 * 60 + 30)
        ]

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)

        #expect(decoded.quietPeriods == settings.quietPeriods)
    }

    @Test("旧配置文件没有这个字段：回退为空数组，不读崩")
    func legacySettingsWithoutQuietPeriods() throws {
        let legacy = #"{"enabled":true,"intervalMinutes":30}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(AppSettings.self, from: legacy)

        #expect(decoded.quietPeriods.isEmpty)
        #expect(decoded.intervalMinutes == 30)
    }
}
