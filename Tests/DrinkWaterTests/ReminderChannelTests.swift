import Foundation
import AppKit
import Testing

@testable import DrinkWater

/// 一次提醒只能出一个窗口：面板与全屏浮层同时开着的用户，以前会看到
/// 两个框摞在屏幕上。
@Suite("提醒窗口通道")
struct ReminderWindowChannelTests {
    @Test("全屏浮层优先于置顶卡片")
    func overlayBeatsPanel() {
        var settings = AppSettings()
        settings.reminderPanel = true
        settings.fullscreenOverlay = true
        #expect(settings.reminderWindowChannel(systemNotificationDenied: false) == .overlay)
        #expect(settings.reminderWindowChannel(systemNotificationDenied: true) == .overlay)
    }

    @Test("只开卡片就出卡片")
    func panelAlone() {
        var settings = AppSettings()
        settings.systemBanner = false
        settings.reminderPanel = true
        #expect(settings.reminderWindowChannel(systemNotificationDenied: false) == .panel)
    }

    @Test("系统通知被拒时降级成卡片")
    func deniedFallsBackToPanel() {
        var settings = AppSettings()
        settings.reminderPanel = false
        settings.fullscreenOverlay = false
        #expect(settings.reminderWindowChannel(systemNotificationDenied: true) == .panel)
    }

    @Test("只有横幅、通知也正常：不弹窗口")
    func bannerOnly() {
        var settings = AppSettings()
        settings.systemBanner = true
        settings.reminderPanel = false
        settings.fullscreenOverlay = false
        #expect(settings.reminderWindowChannel(systemNotificationDenied: false) == .none)
    }
}

// MARK: - 菜单栏项自愈

@Suite("菜单栏项自愈")
struct StatusItemRecoveryTests {
    @Test("瞬时异常不动手：连续两次不健康才重建")
    func needsTwoMisses() {
        var recovery = StatusItemRecovery(missesBeforeRebuild: 2)
        #expect(recovery.observe(healthy: false) == false)
        #expect(recovery.observe(healthy: false) == true)
    }

    @Test("中间恢复过一次就重新计数")
    func healthyResets() {
        var recovery = StatusItemRecovery(missesBeforeRebuild: 2)
        #expect(recovery.observe(healthy: false) == false)
        #expect(recovery.observe(healthy: true) == false)
        #expect(recovery.observe(healthy: false) == false)
        #expect(recovery.observe(healthy: false) == true)
    }

    @Test("阈值最低是 1：第一次异常就重建")
    func thresholdIsClamped() {
        var recovery = StatusItemRecovery(missesBeforeRebuild: 0)
        #expect(recovery.observe(healthy: false) == true)
    }
}

// MARK: - ⌘Q 退出快捷键

@Suite("⌘Q 退出快捷键")
struct QuitShortcutTests {
    private func key(_ characters: String, flags: NSEvent.ModifierFlags) -> NSEvent? {
        NSEvent.keyEvent(with: .keyDown,
                         location: .zero,
                         modifierFlags: flags,
                         timestamp: 0,
                         windowNumber: 0,
                         context: nil,
                         characters: characters,
                         charactersIgnoringModifiers: characters,
                         isARepeat: false,
                         keyCode: 12)
    }

    @Test("⌘Q 就是彻底退出")
    func commandQ() throws {
        let event = try #require(key("q", flags: .command))
        #expect(AppDelegate.isQuitShortcut(event))
    }

    @Test("大写锁定开着也照样退出")
    func capsLock() throws {
        let event = try #require(key("Q", flags: [.command, .capsLock]))
        #expect(AppDelegate.isQuitShortcut(event))
    }

    @Test("没按 ⌘、带了别的修饰键、或按的是别的键都不算")
    func others() throws {
        #expect(!AppDelegate.isQuitShortcut(try #require(key("q", flags: []))))
        #expect(!AppDelegate.isQuitShortcut(try #require(key("q", flags: [.command, .shift]))))
        #expect(!AppDelegate.isQuitShortcut(try #require(key("w", flags: .command))))
    }
}

// MARK: - 单实例

@Suite("单实例交接与清理")
struct SingleInstanceTests {
    private func peer(_ pid: pid_t, version: String?, listener: Bool, regular: Bool = true) -> SingleInstance.Peer {
        SingleInstance.Peer(pid: pid, showsPanel: regular, version: version, hasListener: listener)
    }

    @Test("同版本且带监听：交接给它，本次退出")
    func handsOffToCompatiblePeer() {
        let other = peer(42, version: "0.3.1", listener: true)
        #expect(SingleInstance.decide(peers: [other], currentVersion: "0.3.1") == .handOff(other))
    }

    @Test("对方版本更高：同样交接")
    func handsOffToNewerPeer() {
        let other = peer(43, version: "0.4.0", listener: true)
        #expect(SingleInstance.decide(peers: [other], currentVersion: "0.3.1") == .handOff(other))
    }

    @Test("旧版本：结束它并接管")
    func replacesLegacyVersion() {
        let legacy = peer(44, version: "0.2.0", listener: false, regular: false)
        #expect(SingleInstance.decide(peers: [legacy], currentVersion: "0.3.1") == .replace([legacy]))
    }

    @Test("同版本但没有交接监听：视为旧构建，结束并接管")
    func replacesVersionWithoutListener() {
        let oldBuild = peer(45, version: "0.3.1", listener: false)
        #expect(SingleInstance.decide(peers: [oldBuild], currentVersion: "0.3.1") == .replace([oldBuild]))
    }

    @Test("版本读不到（卷已卸载）：视为失效实例")
    func replacesUnreadablePeer() {
        let dead = peer(46, version: nil, listener: true)
        #expect(SingleInstance.decide(peers: [dead], currentVersion: "0.3.1") == .replace([dead]))
    }

    @Test("当前版本未知时不交接，全部清理")
    func replacesWhenCurrentVersionUnknown() {
        let other = peer(47, version: "0.3.1", listener: true)
        #expect(SingleInstance.decide(peers: [other], currentVersion: nil) == .replace([other]))
    }

    @Test("多个合格实例时优先能显示面板的那个")
    func prefersPanelCapablePeer() {
        let accessory = peer(48, version: "0.3.1", listener: true, regular: false)
        let regular = peer(49, version: "0.3.1", listener: true)
        #expect(SingleInstance.decide(peers: [accessory, regular], currentVersion: "0.3.1") == .handOff(regular))
    }

    @Test("没有其它实例：正常启动")
    func noPeers() {
        #expect(SingleInstance.decide(peers: [], currentVersion: "0.3.1") == .replace([]))
    }

    @Test("版本号逐段按数字比较")
    func versionOrdering() {
        #expect(SingleInstance.isVersionAtLeast("0.3.1", current: "0.3.1"))
        #expect(SingleInstance.isVersionAtLeast("0.10.0", current: "0.9.9"))
        #expect(SingleInstance.isVersionAtLeast("1.0", current: "0.9.9"))
        #expect(SingleInstance.isVersionAtLeast("0.3", current: "0.3.0"))
        #expect(SingleInstance.isVersionAtLeast("0.3.1-beta2", current: "0.3.1"))
        #expect(!SingleInstance.isVersionAtLeast("0.2.0", current: "0.3.1"))
        #expect(!SingleInstance.isVersionAtLeast("0.3", current: "0.3.1"))
        #expect(!SingleInstance.isVersionAtLeast("abc", current: "0.3.1"))
    }

    @Test("测试进程不是打包应用，不参与单实例判断")
    func testRunnerHasNoAppBundle() {
        #expect(SingleInstance.otherApplications().isEmpty)
    }
}

// MARK: - 顶栏图标

@Suite("顶栏图标与显示方式")
@MainActor
struct StatusBarIconTests {
    @Test("系统符号图标可用、是模板图，且画出来有像素")
    func systemSymbolsHaveInk() throws {
        let outline = try #require(StatusBarIcon.symbol(filled: false))
        let filled = try #require(StatusBarIcon.symbol(filled: true))
        #expect(outline.isTemplate)
        #expect(filled.isTemplate)
        #expect(StatusBarIcon.hasInk(outline))
        #expect(StatusBarIcon.hasInk(filled))
    }

    @Test("自绘品牌图在 17pt 下确实有像素，不是一张空白位图")
    func brandIconHasInk() {
        #expect(StatusBarIcon.hasInk(BrandIcon.statusBar()))
        #expect(StatusBarIcon.hasInk(BrandIcon.statusBar(filled: true)))
    }

    @Test("自绘图被画空时自动回退到系统符号")
    func blankBrandFallsBack() throws {
        let blank = NSImage(size: NSSize(width: 17, height: 17))
        #expect(!StatusBarIcon.hasInk(blank))
        let fallback = try #require(StatusBarIcon.fallback(blank, filled: true))
        #expect(StatusBarIcon.hasInk(fallback))
    }

    @Test("显示方式能从存储值还原，未知值退回图标 + 文字")
    func displayModeRoundTrip() {
        #expect(StatusDisplayMode(rawValue: "iconAndText") == .iconAndText)
        #expect(StatusDisplayMode(rawValue: "textOnly") == .textOnly)
        #expect(StatusDisplayMode(rawValue: "nope") == nil)
    }
}
