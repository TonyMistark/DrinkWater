import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSPopoverDelegate {
    private let store = Store()
    private let services = AppServices()
    private lazy var scheduler = ReminderScheduler(store: store)
    private lazy var notifier = Notifier(store: store)

    private var statusItem: NSStatusItem?
    /// 系统不接管顶栏项时，自绘在菜单栏里顶替它的窗口。
    private let menuBarFallback = MenuBarFallback()
    private var popover: NSPopover!
    /// 菜单栏收起时，面板改挂在屏幕角上的隐形锚点窗口下面。
    private var panelAnchor: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    /// 顶栏项体检与自愈：连续两次不健康才重建，重建之间留退避，
    /// 换显示器、菜单展开这类一两秒的瞬时状态不会把项拆了又装。
    private var statusRecovery = StatusItemRecovery(missesBeforeRebuild: 2)
    private var statusWatchdog: Timer?
    private var lastStatusRebuildAt = Date.distantPast
    private var statusRebuildBackoff: TimeInterval = 4
    private var isStatusMenuOpen = false
    /// 顶栏水滴当前灌到哪一格（0…1）。只在这一格变了才重画。
    private var lastIconLevel: Double = -1
    /// 上一次判定的「是否被系统收编」，用来只在翻转时写日志。
    private var lastHostedState: Bool?
    /// ⌘Q 的兜底监听：菜单之外再拦一道，焦点在哪都能彻底退出。
    private var quitShortcutMonitor: Any?
    /// 设置页改「图标 + 文字 / 仅文字」后通知顶栏刷新。
    private var defaultsObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Dock 图标 + 菜单栏并存。策略在 main() 里已设过，这里兜底，
        // 防止中途被别的代码改回 accessory。
        NSApp.setActivationPolicy(.regular)

        setUpMainMenu()
        setUpPopover()
        setUpStatusItem()
        startStatusWatchdog()
        // 面板顶部那个提示的重试按钮：清掉失败计数、立刻重建，再判一次。
        MenuBarHealth.shared.retryAction = { [weak self] in
            guard let self else { return }
            self.statusRebuildBackoff = 4
            self.statusRecovery = StatusItemRecovery(missesBeforeRebuild: 2)
            self.rebuildStatusItem()
            self.refreshMenuBarHosting()
        }
        // 顶栏项被系统搁在旧式占位条里时，改用自绘窗口顶替（原因见 MenuBarFallback）。
        menuBarFallback.onClick = { [weak self] in self?.togglePopover() }
        menuBarFallback.onRightClick = { [weak self] view in self?.showContextMenu(anchoredTo: view) }
        // 启动时序是「项注册了但没有窗口」的常见成因：1.5 秒后强制体检一次，
        // 没挂上就立刻重建，不用等两轮定时器。
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.healStatusItem(force: true)
            self?.logStatusSnapshot("t+1.5")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            self?.logStatusSnapshot("t+5")
        }

        notifier.setUp()
        notifier.requestAuthorization()

        scheduler.onFire = { [weak self] in
            self?.notifier.notify()
        }
        let settingsStore = store
        let focusMonitor = services.focus
        scheduler.shouldHoldReminder = {
            settingsStore.settings.muteDuringFocus && focusMonitor.isFocusActive
        }
        store.settingsChanged = { [weak self] in
            self?.scheduler.recompute()
            self?.notifier.refreshActions()
            self?.updateStatusTitle()
        }

        scheduler.start()
        // 顶栏文字自己走一秒一次的时钟：不依赖提醒是否启用、是否正在倒计时，
        // 暂停提醒时也照样按分钟刷新。
        Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.updateStatusTitle() }
            .store(in: &cancellables)

        notifier.onDrink = { [weak self] in self?.handleDrink() }
        notifier.onDrinkAmount = { [weak self] ml in self?.handleDrink(ml: ml) }
        notifier.onSnooze = { [weak self] in self?.handleSnooze() }

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(handleWake),
                              name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(handleWake),
                              name: NSWorkspace.screensDidWakeNotification, object: nil)

        installQuitShortcutMonitor()

        // 设置页切换「图标 + 文字 / 仅文字」后立刻生效。
        // 用队列版本：默认值可能在后台线程被改写，不能直接进 AppKit。
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.applyStatusDisplayMode() }
        }

        // 又有人点开 DrinkWater 时，由已经在跑的这个实例出面。
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(handleShowPanelRequest),
            name: SingleInstance.showPanelNotification, object: nil)

        updateStatusTitle()

        // 上次没正常退出？把现场摊开；同时每天查一次更新（失败静默）。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self else { return }
            CrashWindowController.shared.presentIfNeeded(store: self.services.crashes)
        }
        Task { [services] in
            await services.updates.checkIfDue()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        scheduler.stop()
        statusWatchdog?.invalidate()
        statusWatchdog = nil
        if let defaultsObserver {
            NotificationCenter.default.removeObserver(defaultsObserver)
            self.defaultsObserver = nil
        }
        DistributedNotificationCenter.default().removeObserver(self)
        if let quitShortcutMonitor {
            NSEvent.removeMonitor(quitShortcutMonitor)
            self.quitShortcutMonitor = nil
        }
    }

    /// 另一份 DrinkWater 启动后把控制权交了过来：激活自己并打开面板。
    @objc private func handleShowPanelRequest(_ notification: Notification) {
        Task { @MainActor in
            NSApp.activate(ignoringOtherApps: true)
            self.presentPanel()
        }
    }

    // MARK: - Dock / 重新打开

    /// 点 Dock 图标：面板没开就打开，开着就提到前面。
    /// 关掉面板后再点 Dock，会再走一遍这里重新打开。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        presentPanel()
        return true
    }

    /// 关掉面板或设置窗口不等于退出：提醒还在跑，Dock 与顶栏项都还在。
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// 换显示器、改分辨率时菜单栏会重排，等系统稳定后再体检一次。
    func applicationDidChangeScreenParameters(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.healStatusItem(force: true)
            self?.menuBarFallback.reposition()
        }
    }

    /// 用户从 Dock / Cmd-Tab 回来时顺手体检一次，异常就补。
    func applicationDidBecomeActive(_ notification: Notification) {
        healStatusItem()
    }

    // MARK: - 主菜单

    private func setUpMainMenu() {
        let mainMenu = NSMenu()
        let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "DrinkWater"
        let appItem = NSMenuItem(title: appName, action: nil, keyEquivalent: "")
        mainMenu.addItem(appItem)

        let appMenu = NSMenu()
        let about = appMenu.addItem(withTitle: t("About DrinkWater"),
                                    action: #selector(aboutFromMenu), keyEquivalent: "")
        about.target = self
        let settings = appMenu.addItem(withTitle: t("Settings…"),
                                       action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        settings.target = self
        appMenu.addItem(.separator())
        let quit = appMenu.addItem(withTitle: t("Quit DrinkWater"),
                                   action: #selector(quitFromMenu), keyEquivalent: "q")
        quit.target = self
        appItem.submenu = appMenu

        NSApp.mainMenu = mainMenu
    }

    // MARK: - 菜单栏

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // 固定的自动保存名：系统按这个名字记住项的位置与可见性，
        // 重建、换屏之后回到原处，而不是落回一个没被排过版的默认坐标。
        statusItem?.autosaveName = "DrinkWaterStatusItem"
        configureStatusItem()
    }

    /// 新建或重建之后，把图标、动作、文字一次性装回去。
    private func configureStatusItem() {
        guard let item = statusItem, let button = item.button else {
            StatusItemLog.write("configure aborted: no button")
            return
        }

        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        button.target = self
        button.action = #selector(statusItemClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])

        item.isVisible = true
        notifier.statusButton = button
        applyStatusDisplayMode()
        logStatusSnapshot("configured")
    }

    /// 把顶栏项此刻的真实状态写进 status-item.log：出问题时不用猜。
    private func logStatusSnapshot(_ tag: String) {
        let item = statusItem
        let button = item?.button
        let window = button?.window
        StatusItemLog.write(
            "\(tag) item=\(item != nil) visible=\(item?.isVisible ?? false)"
            + " len=\(item?.length ?? -999) win=\(window.map { "\($0.frame)" } ?? "nil")"
            + " screen=\(window?.screen.map { "\($0.frame)" } ?? "nil")"
            + " img=\(button?.image.map { "\($0.size)" } ?? "nil") title=\(button?.title ?? "nil")"
            + " screens=\(NSScreen.screens.count)"
        )
        refreshMenuBarHosting()
    }

    /// 判一次「系统有没有真的把图标收进菜单栏」，结果交给面板顶部的提示。
    ///
    /// 没收编时窗口高度是 22 点占位值（正常等于菜单栏厚度 30/33），
    /// 这种情况重建没用，只能让用户去系统设置里把开关打开。
    private func refreshMenuBarHosting() {
        guard let window = statusItem?.button?.window,
              let screen = window.screen ?? NSScreen.main
        else {
            noteHosting(nil, window: nil, screen: nil)
            return
        }
        let hosted = StatusItemHosting.isHosted(
            itemFrame: window.frame,
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame
        )
        noteHosting(hosted, window: window, screen: screen)
        // 没被系统收进菜单栏：图标此刻压在时钟下面，改用自绘窗口顶上，
        // 让用户看得见、点得到。收编正常时把自绘窗口撤掉，回到系统那一套。
        let button = statusItem?.button
        menuBarFallback.setShown(hosted == false, icon: button?.image, title: button?.title ?? "")
        MenuBarHealth.shared.setUnavailable(hosted == false && !menuBarFallback.isShown)
    }

    /// 只在**状态翻转**时写日志：体检两秒一次，逐次写真会把日志刷成几 MB。
    private func noteHosting(_ hosted: Bool?, window: NSWindow?, screen: NSScreen?) {
        defer { lastHostedState = hosted }
        guard hosted != lastHostedState else { return }

        guard hosted == false, let window, let screen else {
            StatusItemLog.write("hosting \(hosted.map { $0 ? "ok" : "missing" } ?? "unknown")")
            return
        }
        let thickness = StatusItemHosting.menuBarThickness(
            screenFrame: screen.frame, visibleFrame: screen.visibleFrame
        )
        StatusItemLog.write(
            "not hosted itemH=\(window.frame.height) barH=\(thickness)"
            + " win=\(window.frame) screen=\(screen.frame)"
        )
    }

    /// 「图标 + 文字」还是「仅文字」：仅文字最窄，菜单栏挤满系统图标时
    /// 至少还能保住时长文字。设置页改完立刻生效。
    private func applyStatusDisplayMode() {
        guard let button = statusItem?.button else { return }
        switch StatusDisplayMode.current {
        case .iconAndText:
            lastIconLevel = -1
            button.image = StatusBarIcon.level(store.progress)
            button.imagePosition = .imageLeading
        case .textOnly:
            button.image = nil
        }
        updateStatusTitle()
    }

    /// 顶栏项每隔两秒体检一次。启动没挂上、被系统摘掉、换过显示器，
    /// 都靠这里补回来——比只在启动时建一次可靠。
    private func startStatusWatchdog() {
        let timer = Timer(timeInterval: 2, target: self,
                          selector: #selector(statusWatchdogTick),
                          userInfo: nil, repeats: true)
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        statusWatchdog = timer
    }

    @objc private func statusWatchdogTick() {
        healStatusItem()
        // 体检顺带判一次收编状态：用户去系统设置把开关打开后，
        // 面板里的提示会在两秒内自己消失。
        refreshMenuBarHosting()
    }

    private func healStatusItem(force: Bool = false) {
        // 右键菜单正展开时别动这个项，否则菜单会跟着一起消失。
        guard !isStatusMenuOpen else { return }

        // 系统有时只是把项标成不可见（换屏、菜单栏拥挤）。先直接改回来，
        // 改不回来（项已被摘掉 / 按钮没了）再走重建。
        if let item = statusItem, !item.isVisible {
            item.isVisible = true
        }

        if isStatusItemHealthy {
            statusRecovery.observe(healthy: true)
            statusRebuildBackoff = 4
            return
        }

        // 定时体检要连续异常才动手；Dock 点击、换屏、唤醒这种明确动作立刻补。
        guard force || statusRecovery.observe(healthy: false) else { return }
        let now = Date()
        guard force || now.timeIntervalSince(lastStatusRebuildAt) >= statusRebuildBackoff else { return }

        lastStatusRebuildAt = now
        statusRebuildBackoff = min(60, statusRebuildBackoff * 2)
        logStatusSnapshot("unhealthy")
        rebuildStatusItem()
    }

    private var isStatusItemHealthy: Bool {
        // isVisible 由系统维护：项被移除时会变成 false（KVO 可观察）。
        // 菜单栏自动隐藏时它仍为 true，所以这里不看 window.isVisible，
        // 免得菜单栏一收起就把好好的项重建一遍。
        guard let item = statusItem, item.isVisible, let button = item.button else { return false }
        guard let window = button.window else { return false }
        return window.frame.width > 0
    }

    /// 系统摘掉的项改不回来，只能摘掉旧的、立一个新的。
    private func rebuildStatusItem() {
        if let old = statusItem {
            NSStatusBar.system.removeStatusItem(old)
        }
        statusItem = nil
        setUpStatusItem()
    }

    private func setUpPopover() {
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentSize = NSSize(width: 380, height: 600)

        let root = ContentView()
            .environmentObject(store)
            .environmentObject(scheduler)
            .environmentObject(notifier)
            .environmentObject(services)
            .environmentObject(services.focus)
        popover.contentViewController = NSHostingController(rootView: root)
    }

    @objc private func statusItemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            presentPanel()
        }
    }

    /// 打开面板（不切换）。左键点击、Dock 图标、主菜单都走这里。
    private func presentPanel() {
        // 顶栏项要是刚好不在，先补回来——面板要挂在它下面。
        healStatusItem(force: true)
        guard let popover else { return }
        if !popover.isShown {
            if let view = menuBarFallback.anchorView {
                popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
            } else if let button = screenAnchoredStatusButton {
                popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            } else {
                // 菜单栏收起来了、顶栏项被挤到屏幕外：挂在看不见的按钮上
                // 面板也会跟着看不见，换成屏幕右上角的隐形锚点。
                showAnchoredToScreen(popover)
            }
        }
        popover.contentViewController?.view.window?.makeKey()
        NSApp.activate(ignoringOtherApps: true)
    }

    /// 能当面板锚点的顶栏按钮：按钮窗口得真的落在某块屏幕里。
    private var screenAnchoredStatusButton: NSStatusBarButton? {
        guard let button = statusItem?.button,
              let window = button.window,
              let screen = window.screen ?? NSScreen.main else { return nil }
        return window.frame.intersects(screen.frame) ? button : nil
    }

    private func showAnchoredToScreen(_ popover: NSPopover) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let frame = NSRect(x: screen.frame.maxX - 20,
                           y: screen.frame.maxY - 20,
                           width: 1,
                           height: 1)
        let anchor = NSWindow(contentRect: frame, styleMask: [.borderless],
                              backing: .buffered, defer: false)
        anchor.isOpaque = false
        anchor.backgroundColor = .clear
        anchor.hasShadow = false
        anchor.ignoresMouseEvents = true
        anchor.level = .statusBar
        anchor.orderFrontRegardless()
        panelAnchor = anchor
        guard let view = anchor.contentView else { return }
        popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }

    func popoverDidClose(_ notification: Notification) {
        panelAnchor?.orderOut(nil)
        panelAnchor = nil
    }

    private func showContextMenu() {
        guard let item = statusItem, let button = item.button else { return }
        let menu = makeContextMenu()
        menu.delegate = self

        isStatusMenuOpen = true
        item.menu = menu
        button.performClick(nil)

        // 菜单收起后才摘掉 menu，左键才能继续打开面板。
        // 正常由 menuDidClose 处理，这里兜底一次。
        isStatusMenuOpen = false
        if item.menu === menu { item.menu = nil }
    }

    func menuDidClose(_ menu: NSMenu) {
        isStatusMenuOpen = false
        if statusItem?.menu === menu { statusItem?.menu = nil }
    }

    /// 自绘顶栏窗口上的右键菜单：直接贴着那块窗口弹出来。
    private func showContextMenu(anchoredTo view: NSView) {
        let menu = makeContextMenu()
        menu.delegate = self
        isStatusMenuOpen = true
        menu.popUp(positioning: nil,
                   at: NSPoint(x: 0, y: view.bounds.minY - 4),
                   in: view)
    }

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: t("Open Panel"), action: #selector(openPanelFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: t("Drink {} ml", store.settings.cupML), action: #selector(drinkFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: t("Remind Me in {} Minutes", store.settings.snoozeMinutes), action: #selector(snoozeFromMenu), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: t("Settings…"), action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        menu.addItem(withTitle: t("Check for Updates…"), action: #selector(checkUpdatesFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: t("About DrinkWater"), action: #selector(aboutFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: t("Report a Problem…"), action: #selector(reportProblemFromMenu), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: store.settings.enabled ? t("Pause Reminders") : t("Resume Reminders"),
                     action: #selector(toggleEnabledFromMenu), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: t("Quit Completely"), action: #selector(quitFromMenu), keyEquivalent: "q")
        menu.items.forEach { $0.target = self }
        return menu
    }

    @objc private func openPanelFromMenu() { togglePopover() }

    @objc private func drinkFromMenu() { handleDrink() }

    @objc private func snoozeFromMenu() { handleSnooze() }

    @objc private func openSettingsFromMenu() {
        SettingsWindowController.shared.show(services: services)
    }

    @objc private func checkUpdatesFromMenu() {
        Task { [services] in
            await services.updates.check(force: true)
        }
        SettingsWindowController.shared.show(services: services)
    }

    @objc private func aboutFromMenu() {
        AboutPanel.show()
    }

    @objc private func reportProblemFromMenu() {
        _ = services.crashes.recordFeedback(note: "", documentName: nil)
        CrashWindowController.shared.presentIfNeeded(store: services.crashes)
    }

    @objc private func toggleEnabledFromMenu() {
        store.settings.enabled.toggle()
        updateStatusTitle()
    }

    // MARK: - 彻底退出

    /// 终止进程：顶栏项、提醒、后台计时一起停。不是关窗口，
    /// 也不会留在后台继续提醒。
    @objc private func quitFromMenu() { NSApp.terminate(nil) }

    /// ⌘Q 可能被弹出层或输入框抢走；应用级监听兜底，
    /// 不管焦点在哪，按下去都是彻底退出。
    private func installQuitShortcutMonitor() {
        quitShortcutMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard Self.isQuitShortcut(event) else { return event }
            Task { @MainActor in self?.quitFromMenu() }
            return nil
        }
    }

    nonisolated static func isQuitShortcut(_ event: NSEvent) -> Bool {
        // 大写锁定、功能键这些不该影响判断。
        let flags = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .function, .numericPad])
        guard flags == .command else { return false }
        return event.charactersIgnoringModifiers?.lowercased() == "q"
    }

    // MARK: - 行为

    /// `ml` 为空时按设置里的一杯算；提醒卡片上点档位时带具体量。
    private func handleDrink(ml: Int? = nil) {
        store.drink(ml: ml.map(QuickAmounts.clamped))
        scheduler.afterActivity()
        notifier.dismissWindows()
        updateStatusTitle()
    }

    private func handleSnooze() {
        scheduler.snooze(minutes: store.settings.snoozeMinutes)
        notifier.dismissWindows()
    }

    @objc private func handleWake() {
        services.focus.refresh()
        scheduler.recompute()
        updateStatusTitle()
        // 睡醒、外接屏亮起后菜单栏会重排，给系统一点时间再体检。
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.healStatusItem(force: true)
        }
    }

    private func updateStatusTitle() {
        guard let button = statusItem?.button else { return }
        let title: String
        if let lastDrink = store.lastDrinkAt {
            title = ElapsedText.describe(Date().timeIntervalSince(lastDrink))
        } else {
            title = t("No drinks yet")
        }
        button.toolTip = t("Time since last drink")
        button.setAccessibilityLabel(t("Time since last drink"))
        button.setAccessibilityValue(title)
        if button.title != title {
            button.title = title
        }
        updateStatusProgressIcon()
        // 自绘窗口和顶栏项同步：文字每秒都在变，两处必须一致。
        menuBarFallback.refresh(icon: button.image, title: title)
    }

    /// 水滴按今日进度灌水。进度量化到 1%，不到 1% 的差别不重画，
    /// 免得每秒都生成一张新位图。
    private func updateStatusProgressIcon() {
        guard StatusDisplayMode.current == .iconAndText,
              let button = statusItem?.button,
              !notifier.isPulsingIcon
        else { return }
        let level = (store.progress * 100).rounded() / 100
        guard level != lastIconLevel else { return }
        lastIconLevel = level
        button.image = StatusBarIcon.level(level)
    }
}

// MARK: - 顶栏项自愈

/// 菜单栏项连续体检失败几次才重建。抽成纯逻辑方便测试：
/// 换显示器时的一两秒不该把顶栏项拆了又装。
struct StatusItemRecovery: Equatable {
    let missesBeforeRebuild: Int
    private(set) var misses = 0

    init(missesBeforeRebuild: Int) {
        self.missesBeforeRebuild = max(1, missesBeforeRebuild)
    }

    /// 记一次体检结果；返回这一次是否该重建。
    @discardableResult
    mutating func observe(healthy: Bool) -> Bool {
        if healthy {
            misses = 0
            return false
        }
        misses += 1
        return misses >= missesBeforeRebuild
    }
}
