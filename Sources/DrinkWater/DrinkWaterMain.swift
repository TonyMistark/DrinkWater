import AppKit

@main
enum DrinkWaterMain {
    @MainActor
    static func main() {
        // 同一份应用只跑一个实例。判定规则见 SingleInstance：
        //   - 对方版本不低于当前、且带 show-panel 监听：把启动交给它，本次静默退出；
        //   - 旧版本 / 失效实例（比如依赖的 DMG 卷已卸载）：结束它，本次接管。
        // 绝不能让「交接给一个收不到通知的旧进程」变成点一下只闪一下。
        let others = SingleInstance.otherApplications()
        let peers = others.map(SingleInstance.peerInfo(for:))
        let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        switch SingleInstance.decide(peers: peers, currentVersion: currentVersion) {
        case .handOff(let peer):
            if let app = others.first(where: { $0.processIdentifier == peer.pid }) {
                SingleInstance.handOff(to: app)
                exit(0)
            }
        case .replace:
            SingleInstance.terminate(others)
        }

        let app = NSApplication.shared
        // Dock 入口常驻：顶栏项被系统挤掉或用户找不到时，还能从 Dock 进来。
        // 没有窗口时不退出应用（见 AppDelegate）。
        app.setActivationPolicy(.regular)

        DefaultsMigration.copyLegacySettings()

        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

// MARK: - 旧版本的个人设置

/// 换过 bundle id 的版本（`cn.ice.drinkwater` → `cn.ice.drinkwater.app`）。
///
/// 昵称这类「用户自己写的」设置存在应用自己的偏好域里，域跟着 bundle id 走；
/// 换了 id 就成了一份空白设置。喝水记录与设置正文在
/// `Application Support/DrinkWater/state.json`，与 id 无关，不受影响——
/// 这里只把旧域里缺的那几个键补过来，不覆盖新域已有的值。
enum DefaultsMigration {
    static let legacyBundleIDs = ["cn.ice.drinkwater"]

    static func copyLegacySettings(defaults: UserDefaults = .standard) {
        guard let current = Bundle.main.bundleIdentifier else { return }
        for legacy in legacyBundleIDs where legacy != current {
            guard let old = UserDefaults(suiteName: legacy) else { continue }
            for (key, value) in old.dictionaryRepresentation() {
                // 系统往偏好域里塞的一堆东西不该跟着搬家。
                if key.hasPrefix("NS") || key.hasPrefix("Apple") || key.hasPrefix("com.apple") { continue }
                if defaults.object(forKey: key) == nil { defaults.set(value, forKey: key) }
            }
        }
    }
}

// MARK: - 单实例
enum SingleInstance {
    /// 唤起已运行实例用的跨进程通知：新进程还没进 run loop，
    /// 看不到对方的窗口，只能请对方自己激活并打开面板。
    static let showPanelNotification = Notification.Name("cn.ice.drinkwater.show-panel")

    /// 支持交接的构建在 Info.plist 里带这个键。没有它的构建（v0.2.0 及更早，
    /// 或本功能之前打出的 v0.3.1）收不到 show-panel，交接过去只会「闪一下」。
    static let listenerKey = "DWHandoffListener"

    /// 一个同 bundle id 的其它实例，去掉进程句柄后便于测试。
    struct Peer: Equatable {
        let pid: pid_t
        /// 能显示 Dock / 面板的实例（activationPolicy == .regular）
        let showsPanel: Bool
        /// 从对方 Info.plist 读到的版本；读不到（卷已卸载 / 路径失效）为 nil
        let version: String?
        /// 对方是否带 handoff 监听标记
        let hasListener: Bool
    }

    enum Decision: Equatable {
        /// 交给这个实例：激活并发 show-panel，本次退出
        case handOff(Peer)
        /// 旧版 / 失效实例：全部结束，本次接管
        case replace([Peer])
    }

    // MARK: 进程

    static func otherApplications() -> [NSRunningApplication] {
        // 开发版（`swift run`，没有 bundle id）不参与判断，免得和打包版打架。
        guard let bundleID = Bundle.main.bundleIdentifier else { return [] }
        let pid = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication
            .runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != pid }
    }

    static func peerInfo(for app: NSRunningApplication) -> Peer {
        let info = infoPlist(of: app)
        return Peer(
            pid: app.processIdentifier,
            showsPanel: app.activationPolicy == .regular,
            version: info?["CFBundleShortVersionString"] as? String,
            hasListener: info?[listenerKey] != nil
        )
    }

    private static func infoPlist(of app: NSRunningApplication) -> [String: Any]? {
        guard let url = app.bundleURL?.appendingPathComponent("Contents/Info.plist"),
              let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        else { return nil }
        return plist as? [String: Any]
    }

    // MARK: 判定

    /// 只有「版本不低于当前 + 带监听」的实例才值得交接；
    /// 其余一律视为旧版或失效实例，由本次启动清理并接管。
    static func decide(peers: [Peer], currentVersion: String?) -> Decision {
        guard let currentVersion else { return .replace(peers) }
        let eligible = peers.filter { peer in
            guard peer.hasListener, let version = peer.version else { return false }
            return isVersionAtLeast(version, current: currentVersion)
        }
        // 能显示面板的优先，其次随便挑一个合格的。
        if let target = eligible.first(where: { $0.showsPanel }) ?? eligible.first {
            return .handOff(target)
        }
        return .replace(peers)
    }

    /// 逐段按数字比较版本号："0.10.0" > "0.9.9"，"0.3" == "0.3.0"。
    /// 读不出数字（空串 / "abc"）视为不满足，交回调用方按旧版处理。
    static func isVersionAtLeast(_ candidate: String, current: String) -> Bool {
        let lhs = versionComponents(candidate)
        let rhs = versionComponents(current)
        guard !lhs.isEmpty, !rhs.isEmpty else { return false }
        for index in 0..<max(lhs.count, rhs.count) {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0
            if left != right { return left > right }
        }
        return true
    }

    private static func versionComponents(_ text: String) -> [Int] {
        var values: [Int] = []
        for part in text.split(separator: ".", omittingEmptySubsequences: true) {
            let digits = part.prefix { $0.isNumber }
            guard let value = Int(digits) else { break }
            values.append(value)
        }
        return values
    }

    // MARK: 动作

    /// 把本次启动交给现有实例：激活它，并请它打开面板。
    static func handOff(to other: NSRunningApplication) {
        _ = other.activate(options: [.activateAllWindows])
        postShowPanelRequest()
        // 对方如果还在启动，监听可能还没挂上：稍等补一次。
        // 面板重复打开是幂等的，不会因此多出第二个。
        Thread.sleep(forTimeInterval: 0.25)
        postShowPanelRequest()
    }

    private static func postShowPanelRequest() {
        DistributedNotificationCenter.default().postNotificationName(
            showPanelNotification, object: nil, userInfo: nil, deliverImmediately: true)
    }

    /// 结束旧版 / 失效实例，并等它们真正退出，避免两个进程同时排程。
    static func terminate(_ apps: [NSRunningApplication]) {
        guard !apps.isEmpty else { return }
        for app in apps { app.terminate() }
        waitForExit(apps, timeout: 2)
        let survivors = apps.filter { !$0.isTerminated }
        for app in survivors { app.forceTerminate() }
        waitForExit(survivors, timeout: 1)
    }

    private static func waitForExit(_ apps: [NSRunningApplication], timeout: TimeInterval) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline, apps.contains(where: { !$0.isTerminated }) {
            // isTerminated 靠系统通知更新，转一下 run loop 才看得到。
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
    }
}
