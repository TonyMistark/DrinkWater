import Foundation

// MARK: - 推送方式

enum PushProvider: String, Codable, CaseIterable, Identifiable {
    case none
    case bark
    case ntfy
    case pushover
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return t("Off")
        case .bark: return "Bark"
        case .ntfy: return "ntfy"
        case .pushover: return "Pushover"
        case .custom: return t("Custom Webhook")
        }
    }

    var hint: String {
        switch self {
        case .none:
            return t("Local reminders only.")
        case .bark:
            return t("Install Bark on iPhone and paste its device key below. When iPhone is locked, notifications mirror to Apple Watch automatically.")
        case .ntfy:
            return t("Install the ntfy app on iPhone and subscribe to the same topic. You can also point this at your own server.")
        case .pushover:
            return t("Create an application on the Pushover website to get a token and user key. Apple Watch is supported.")
        case .custom:
            return t("Use {title} and {body} placeholders in the URL. Works with chat bots, Slack, or your own service.")
        }
    }
}

// MARK: - 免打扰时段

/// 一段时间内不发送提醒，比如睡觉或开会。
///
/// 时间用「当天第几分钟」表示；开始晚于结束时按跨零点处理
/// （如 22:00–07:00）。开始与结束相同视为空时段——不生效。
struct QuietPeriod: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var startMinutes: Int = 22 * 60
    var endMinutes: Int = 7 * 60

    init(id: UUID = UUID(), startMinutes: Int = 22 * 60, endMinutes: Int = 7 * 60) {
        self.id = id
        self.startMinutes = startMinutes
        self.endMinutes = endMinutes
    }

    func contains(minuteOfDay: Int) -> Bool {
        guard startMinutes != endMinutes else { return false }
        return WorkWindow.contains(minuteOfDay: minuteOfDay,
                                   start: startMinutes,
                                   end: endMinutes)
    }
}

// MARK: - 提醒文案

/// 用户自己写的一条提醒正文。带 id 是为了在列表里稳定地增删改。
struct ReminderLine: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var text: String = ""

    init(id: UUID = UUID(), text: String = "") {
        self.id = id
        self.text = text
    }
}

// MARK: - 设置

struct AppSettings: Codable, Equatable {
    // 提醒节奏
    var enabled: Bool = true
    var intervalMinutes: Int = 45
    /// 「稍后提醒」的时长，只给 5 / 10 / 30 三档。
    var snoozeMinutes: Int = 10
    var activeStartMinutes: Int = 9 * 60
    var activeEndMinutes: Int = 21 * 60
    /// 免打扰时段；为空表示不额外屏蔽。
    var quietPeriods: [QuietPeriod] = []
    var dailyGoalML: Int = 2000
    var cupML: Int = 250
    /// 体重（kg）；0 表示没填，按体重推荐目标就不可用。
    var weightKG: Int = 0

    // Mac 本机通知方式
    var systemBanner: Bool = true
    var reminderPanel: Bool = false
    var fullscreenOverlay: Bool = false
    var soundEnabled: Bool = true
    var soundName: String = "Glass"
    /// 自己选的音效文件名（存在 `sounds` 目录里）；空串 = 用系统音效。
    var customSoundFile: String = ""
    var speechEnabled: Bool = false
    var menuBarPulse: Bool = true
    /// 自己的提醒文案；空数组表示用内置文案库。
    var reminderLines: [ReminderLine] = []
    /// 专注模式期间暂缓提醒（不弹、不响、不推送），结束后补一次
    var muteDuringFocus: Bool = true

    // 手机 / 手表推送
    var pushProvider: PushProvider = .none
    var barkServer: String = "https://api.day.app"
    var barkKey: String = ""
    var ntfyServer: String = "https://ntfy.sh"
    var ntfyTopic: String = ""
    var pushoverToken: String = ""
    var pushoverUser: String = ""
    var customURL: String = ""
    var customMethod: String = "POST"

    init() {}

    // 逐字段容错解码：以后加字段也不会读崩旧配置文件
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        intervalMinutes = try c.decodeIfPresent(Int.self, forKey: .intervalMinutes) ?? d.intervalMinutes
        snoozeMinutes = try c.decodeIfPresent(Int.self, forKey: .snoozeMinutes) ?? d.snoozeMinutes
        activeStartMinutes = try c.decodeIfPresent(Int.self, forKey: .activeStartMinutes) ?? d.activeStartMinutes
        activeEndMinutes = try c.decodeIfPresent(Int.self, forKey: .activeEndMinutes) ?? d.activeEndMinutes
        quietPeriods = try c.decodeIfPresent([QuietPeriod].self, forKey: .quietPeriods) ?? d.quietPeriods
        dailyGoalML = try c.decodeIfPresent(Int.self, forKey: .dailyGoalML) ?? d.dailyGoalML
        cupML = try c.decodeIfPresent(Int.self, forKey: .cupML) ?? d.cupML
        weightKG = try c.decodeIfPresent(Int.self, forKey: .weightKG) ?? d.weightKG
        systemBanner = try c.decodeIfPresent(Bool.self, forKey: .systemBanner) ?? d.systemBanner
        reminderPanel = try c.decodeIfPresent(Bool.self, forKey: .reminderPanel) ?? d.reminderPanel
        fullscreenOverlay = try c.decodeIfPresent(Bool.self, forKey: .fullscreenOverlay) ?? d.fullscreenOverlay
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? d.soundEnabled
        soundName = try c.decodeIfPresent(String.self, forKey: .soundName) ?? d.soundName
        customSoundFile = try c.decodeIfPresent(String.self, forKey: .customSoundFile) ?? d.customSoundFile
        speechEnabled = try c.decodeIfPresent(Bool.self, forKey: .speechEnabled) ?? d.speechEnabled
        menuBarPulse = try c.decodeIfPresent(Bool.self, forKey: .menuBarPulse) ?? d.menuBarPulse
        reminderLines = try c.decodeIfPresent([ReminderLine].self, forKey: .reminderLines) ?? d.reminderLines
        muteDuringFocus = try c.decodeIfPresent(Bool.self, forKey: .muteDuringFocus) ?? d.muteDuringFocus
        pushProvider = try c.decodeIfPresent(PushProvider.self, forKey: .pushProvider) ?? d.pushProvider
        barkServer = try c.decodeIfPresent(String.self, forKey: .barkServer) ?? d.barkServer
        barkKey = try c.decodeIfPresent(String.self, forKey: .barkKey) ?? d.barkKey
        ntfyServer = try c.decodeIfPresent(String.self, forKey: .ntfyServer) ?? d.ntfyServer
        ntfyTopic = try c.decodeIfPresent(String.self, forKey: .ntfyTopic) ?? d.ntfyTopic
        pushoverToken = try c.decodeIfPresent(String.self, forKey: .pushoverToken) ?? d.pushoverToken
        pushoverUser = try c.decodeIfPresent(String.self, forKey: .pushoverUser) ?? d.pushoverUser
        customURL = try c.decodeIfPresent(String.self, forKey: .customURL) ?? d.customURL
        customMethod = try c.decodeIfPresent(String.self, forKey: .customMethod) ?? d.customMethod
    }
}

// MARK: - 记录

struct DrinkRecord: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var date: Date
    var ml: Int
}

struct DayTotal: Identifiable {
    let id: Date
    let date: Date
    let total: Int
}

// MARK: - 小工具

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

enum TimeText {
    static func minutesLabel(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        return String(format: "%02d:%02d", h, m)
    }

    static func countdown(_ seconds: Int) -> String {
        if seconds <= 0 { return t("Reminder imminent") }
        if seconds < 60 { return t("in {}s", seconds) }
        let m = seconds / 60
        let s = seconds % 60
        return s == 0 ? t("in {}m", m) : t("in {}m {}s", m, s)
    }
}

// MARK: - 距上次喝水

/// 菜单栏上的「距上次喝水多久」。
///
/// 逐级展开：分钟 → 小时 → 天 → 周 → 月 → 年，零单位不显示。
/// 月按 30 天、年按 365 天折算——菜单栏只需要一个稳定、可读的近似值，
/// 不跟着日历的月末跳动。
enum ElapsedText {
    private static let yearMinutes = 365 * 24 * 60
    private static let monthMinutes = 30 * 24 * 60
    private static let weekMinutes = 7 * 24 * 60
    private static let dayMinutes = 24 * 60

    static func describe(_ seconds: TimeInterval, language: Language = L10n.current) -> String {
        let totalMinutes = Int(max(0, seconds)) / 60
        guard totalMinutes > 0 else {
            return language == .chinese ? "刚刚" : "Just now"
        }

        let values = components(totalMinutes)
        let units: [(chinese: String, english: String)] = [
            ("年", "yr"), ("月", "mo"), ("周", "wk"), ("天", "d"), ("小时", "hr"), ("分钟", "min")
        ]

        let parts = values.enumerated().compactMap { index, value -> String? in
            guard value > 0 else { return nil }
            return language == .chinese
                ? "\(value)\(units[index].chinese)"
                : "\(value) \(units[index].english)"
        }
        return parts.joined(separator: language == .chinese ? "" : " ")
    }

    private static func components(_ totalMinutes: Int) -> [Int] {
        var rest = totalMinutes
        let years = rest / yearMinutes
        rest %= yearMinutes
        let months = rest / monthMinutes
        rest %= monthMinutes
        let weeks = rest / weekMinutes
        rest %= weekMinutes
        let days = rest / dayMinutes
        rest %= dayMinutes
        let hours = rest / 60
        let minutes = rest % 60
        return [years, months, weeks, days, hours, minutes]
    }
}
