import AppKit
import AVFoundation
import UserNotifications

// MARK: - 窗口类通道

/// 一次提醒最多出一个窗口。全屏浮层已经盖住整块屏幕，再叠一张置顶卡片，
/// 用户看到的就是两个框压在一起。
enum ReminderWindowChannel: Equatable {
    case none
    case panel
    case overlay
}

extension AppSettings {
    /// 窗口类通道的选择规则：浮层 > 卡片 > 通知被拒时的降级卡片。
    func reminderWindowChannel(systemNotificationDenied: Bool) -> ReminderWindowChannel {
        if fullscreenOverlay { return .overlay }
        if reminderPanel { return .panel }
        // 系统通知被拒、又没开窗口通道：降级成置顶卡片，提醒不丢
        return systemNotificationDenied ? .panel : .none
    }
}

final class Notifier: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let soundNames = [
        "Glass", "Ping", "Purr", "Submarine", "Tink", "Pop",
        "Bottle", "Blow", "Frog", "Funk", "Hero", "Morse", "Sosumi", "Basso"
    ]

    private let store: Store
    private let presenter = ReminderPresenter()
    private let synthesizer = AVSpeechSynthesizer()
    private let soundLibrary = SoundLibrary()
    private var pulseTimer: Timer?

    /// 正在闪图标。顶栏按进度换图标要避开这段时间，闪完自己会恢复。
    var isPulsingIcon: Bool { pulseTimer != nil }

    weak var statusButton: NSStatusBarButton?

    var onDrink: (() -> Void)?
    /// 提醒卡片上点了具体档位：带上 ml，直接记这一笔。
    var onDrinkAmount: ((Int) -> Void)?
    var onSnooze: (() -> Void)?

    init(store: Store) {
        self.store = store
        super.init()
        presenter.onDrink = { [weak self] in self?.onDrink?() }
        presenter.onDrinkAmount = { [weak self] ml in self?.onDrinkAmount?(ml) }
        presenter.onSnooze = { [weak self] in self?.onSnooze?() }
    }

    // MARK: - 初始化

    func setUp() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().delegate = self
        refreshActions()
    }

    /// 通知按钮上的「稍后 N 分钟」跟着设置走：设置一改就重新登记分类。
    func refreshActions() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let drinkAction = UNNotificationAction(identifier: "WATER_DRINK", title: t("I drank"), options: [])
        let snoozeAction = UNNotificationAction(
            identifier: "WATER_SNOOZE",
            title: t("Snooze {} min", store.settings.snoozeMinutes),
            options: []
        )
        let category = UNNotificationCategory(identifier: "WATER_REMINDER",
                                              actions: [drinkAction, snoozeAction],
                                              intentIdentifiers: [],
                                              options: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    func requestAuthorization() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            DispatchQueue.main.async {
                self?.store.systemNotificationDenied = !granted
            }
        }
    }

    func refreshAuthorizationStatus() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.store.systemNotificationDenied = (settings.authorizationStatus == .denied)
            }
        }
    }

    // MARK: - 触发提醒

    func notify(isTest: Bool = false) {
        let settings = store.settings
        let lines = ReminderCopy.effectiveLines(settings.reminderLines)
        let sample = (ReminderCopy.titles.randomElement() ?? t("Time for water"),
                      lines.randomElement() ?? ReminderCopy.defaultLines.first ?? "")
        let title = isTest ? t("Water reminder test") : sample.0
        let body = isTest ? t("If you can see this, the notification channel works.") : sample.1
        let progress = t("Today {} / {} ml · {}/{} cups",
                         store.todayTotal,
                         settings.dailyGoalML,
                         store.todayCups,
                         store.cupsGoal)

        if settings.systemBanner {
            post(title: title, body: "\(body) · \(progress)")
        }
        switch settings.reminderWindowChannel(systemNotificationDenied: store.systemNotificationDenied) {
        case .none:
            break
        case .panel:
            presenter.showPanel(title: title, body: body, progress: progress)
        case .overlay:
            presenter.showOverlay(title: title, body: body, progress: progress)
        }
        if settings.soundEnabled {
            playSound()
        }
        if settings.speechEnabled {
            speak(t("{} {} You have had {} ml of water today.", title, body, store.todayTotal))
        }
        if settings.menuBarPulse {
            pulseMenuBar()
        }
        if settings.pushProvider != .none, !isTest {
            sendRemote(title: title, body: "\(body) \(progress)")
        }
    }

    func sendTestPush() {
        guard store.settings.pushProvider != .none else {
            store.pushStatus = t("Choose a push method in Sync first")
            return
        }
        store.pushStatus = t("Sending…")
        RemotePush.send(settings: store.settings,
                        title: t("Water reminder · Test"),
                        body: t("Seeing this on your phone means push is working.")) { [weak self] result in
            switch result {
            case .success(let message):
                self?.store.pushStatus = "✓ " + message
            case .failure(let error):
                self?.store.pushStatus = "✗ " + t("Push failed: {}", error.localizedDescription)
            }
        }
    }

    func previewSound() {
        playSound()
    }

    /// 选一个自己的音效文件。复制失败或格式不支持就返回 false，设置不变。
    @discardableResult
    func importSound(from url: URL) -> Bool {
        guard let name = try? soundLibrary.importSound(from: url) else { return false }
        store.settings.customSoundFile = name
        store.settings.soundEnabled = true
        playSound()
        return true
    }

    /// 回到系统音效。
    func clearCustomSound() {
        soundLibrary.remove(store.settings.customSoundFile)
        store.settings.customSoundFile = ""
    }

    func dismissWindows() {
        presenter.dismissAll()
    }

    // MARK: - 各通道

    private func post(title: String, body: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = nil
        content.categoryIdentifier = "WATER_REMINDER"
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    private func playSound() {
        if let url = soundLibrary.url(for: store.settings.customSoundFile),
           let custom = NSSound(contentsOf: url, byReference: true) {
            custom.play()
            return
        }
        let name = NSSound.Name(store.settings.soundName)
        NSSound(named: name)?.play()
    }

    private func speak(_ text: String) {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        synthesizer.speak(utterance)
    }

    private func pulseMenuBar() {
        guard let button = statusButton else { return }
        pulseTimer?.invalidate()

        // 仅文字模式下不闪图标，提醒仍走通知与声音。
        guard StatusDisplayMode.current == .iconAndText else { return }

        let filled = StatusBarIcon.brand(filled: true)
        let outline = StatusBarIcon.brand(filled: false)

        var count = 0
        pulseTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self, weak button] timer in
            guard let button else {
                timer.invalidate()
                return
            }
            count += 1
            button.image = (count % 2 == 0) ? filled : outline
            if count >= 16 {
                timer.invalidate()
                button.image = StatusBarIcon.level(self?.store.progress ?? 0)
                self?.pulseTimer = nil
            }
        }
    }

    private func sendRemote(title: String, body: String) {
        RemotePush.send(settings: store.settings, title: title, body: body) { [weak self] result in
            switch result {
            case .success:
                self?.store.pushStatus = t("Synced to phone: {}", title)
            case .failure(let error):
                self?.store.pushStatus = t("Phone push failed: {}", error.localizedDescription)
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        DispatchQueue.main.async { [weak self] in
            switch action {
            case "WATER_DRINK":
                self?.onDrink?()
            case "WATER_SNOOZE":
                self?.onSnooze?()
            default:
                break
            }
            completionHandler()
        }
    }
}
