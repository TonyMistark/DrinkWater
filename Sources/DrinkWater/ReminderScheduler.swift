import Foundation
import Combine

// MARK: - 工作时段计算

enum WorkWindow {
    static func contains(minuteOfDay: Int, start: Int, end: Int) -> Bool {
        if start == end { return true }          // 起止相同视为全天
        if start < end { return minuteOfDay >= start && minuteOfDay < end }
        return minuteOfDay >= start || minuteOfDay < end  // 跨零点
    }

    static func minuteOfDay(_ date: Date, calendar: Calendar = .current) -> Int {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }

    static func contains(_ date: Date, settings: AppSettings, calendar: Calendar = .current) -> Bool {
        contains(minuteOfDay: minuteOfDay(date, calendar: calendar),
                 start: settings.activeStartMinutes,
                 end: settings.activeEndMinutes)
    }

    static func nextStart(after date: Date, startMinutes: Int, calendar: Calendar = .current) -> Date {
        let todayStart = calendar.startOfDay(for: date)
        guard let startToday = calendar.date(byAdding: .minute, value: startMinutes, to: todayStart) else {
            return date
        }
        if startToday > date { return startToday }
        return calendar.date(byAdding: .day, value: 1, to: startToday) ?? date
    }

    /// 把时间点收拢进工作时段；落在时段外就顺延到下一次开始
    static func clamp(_ date: Date, settings: AppSettings, calendar: Calendar = .current) -> Date {
        if contains(date, settings: settings, calendar: calendar) { return date }
        return nextStart(after: date, startMinutes: settings.activeStartMinutes, calendar: calendar)
    }
}

// MARK: - 免打扰时段

enum QuietHours {
    static func contains(_ date: Date, in periods: [QuietPeriod], calendar: Calendar = .current) -> Bool {
        let minute = WorkWindow.minuteOfDay(date, calendar: calendar)
        return periods.contains { $0.contains(minuteOfDay: minute) }
    }

    /// 若 `date` 落在某个免打扰时段里，返回该时段结束后的第一个时间点；
    /// 否则原样返回。多个时段首尾相接时继续往后推到全部结束。
    static func nextAllowed(after date: Date, periods: [QuietPeriod], calendar: Calendar = .current) -> Date {
        guard !periods.isEmpty else { return date }
        var current = date
        // 每个时段最多把时间推到它自己的结束点，向前推进必然收敛；
        // 上限只是给脏数据兜底。
        for _ in 0..<366 {
            let minute = WorkWindow.minuteOfDay(current, calendar: calendar)
            guard let period = periods.first(where: { $0.contains(minuteOfDay: minute) }),
                  let end = endDate(of: period, containing: current, calendar: calendar),
                  end > current else { break }
            current = end
        }
        return current
    }

    /// 覆盖 `date` 的这个时段的结束时间——跨零点时落在第二天。
    private static func endDate(of period: QuietPeriod,
                                containing date: Date,
                                calendar: Calendar) -> Date? {
        let startOfDay = calendar.startOfDay(for: date)
        guard let todayEnd = calendar.date(byAdding: .minute, value: period.endMinutes, to: startOfDay) else {
            return nil
        }
        return todayEnd > date ? todayEnd : calendar.date(byAdding: .day, value: 1, to: todayEnd)
    }
}

// MARK: - 提醒时间规则

enum ReminderRules {
    /// 把候选时间收拢成「工作时段内、且不在免打扰时段」的最近时间点。
    static func nextFire(after candidate: Date,
                         settings: AppSettings,
                         calendar: Calendar = .current) -> Date {
        var date = WorkWindow.clamp(candidate, settings: settings, calendar: calendar)
        for _ in 0..<366 {
            let allowed = QuietHours.nextAllowed(after: date, periods: settings.quietPeriods, calendar: calendar)
            let clamped = WorkWindow.clamp(allowed, settings: settings, calendar: calendar)
            if clamped == allowed { return allowed }
            if clamped <= date { return clamped }
            date = clamped
        }
        return date
    }
}

// MARK: - 调度器

final class ReminderScheduler: ObservableObject {
    @Published private(set) var nextFireAt: Date?
    @Published private(set) var remainingSeconds: Int = 0
    /// 手动「稍后提醒 / 暂停」设置的覆盖时间点
    @Published private(set) var isSnoozed = false

    private let store: Store
    private var timer: Timer?
    private var overrideNext: Date?

    var onFire: (() -> Void)?
    /// 到点时是否应该暂缓（专注模式）。返回 true 就把这一次推迟 5 分钟，
    /// **不记为已提醒**——专注结束后照常补上。
    var shouldHoldReminder: (() -> Bool)?

    init(store: Store) {
        self.store = store
    }

    func start() {
        recompute()
        timer?.invalidate()
        // .common 模式：菜单弹出、窗口拖动时也照常走
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// 喝水 / 跳过之后调用：清掉稍后提醒，重新从当前时间计时
    func afterActivity() {
        overrideNext = nil
        isSnoozed = false
        recompute()
    }

    /// 稍后提醒 / 暂停
    func snooze(minutes: Int) {
        overrideNext = Date().addingTimeInterval(TimeInterval(minutes * 60))
        isSnoozed = true
        recompute()
    }

    func cancelSnooze() {
        afterActivity()
    }

    func recompute(now: Date = Date()) {
        guard store.settings.enabled else {
            nextFireAt = nil
            remainingSeconds = 0
            return
        }

        var candidate: Date
        if let override = overrideNext, override > now {
            candidate = override
        } else {
            overrideNext = nil
            isSnoozed = false
            candidate = store.lastActionAt.addingTimeInterval(TimeInterval(store.settings.intervalMinutes * 60))
            // 睡醒 / 退出重进导致错过时间点：立即补一次
            if candidate < now { candidate = now }
        }

        nextFireAt = ReminderRules.nextFire(after: candidate, settings: store.settings)
        updateCountdown(now: now)
    }

    private func tick() {
        let now = Date()
        if let fire = nextFireAt, now >= fire {
            // 安全网：免打扰时段或工作时段是后来改的、或者时间点算岔了，
            // 到点也不能发提醒，重新排到最近的可提醒时间。
            if !WorkWindow.contains(now, settings: store.settings)
                || QuietHours.contains(now, in: store.settings.quietPeriods) {
                nextFireAt = ReminderRules.nextFire(after: now, settings: store.settings)
                updateCountdown(now: now)
                return
            }
            if shouldHoldReminder?() == true {
                nextFireAt = ReminderRules.nextFire(after: now.addingTimeInterval(5 * 60),
                                                    settings: store.settings)
                updateCountdown(now: now)
                return
            }
            store.markReminded(at: now)
            overrideNext = nil
            isSnoozed = false
            onFire?()
            recompute(now: now)
        } else {
            updateCountdown(now: now)
        }
    }

    private func updateCountdown(now: Date) {
        guard let fire = nextFireAt else {
            remainingSeconds = 0
            return
        }
        remainingSeconds = max(0, Int(fire.timeIntervalSince(now).rounded()))
    }
}
