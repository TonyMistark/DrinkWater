import AppKit
import Foundation

// MARK: - 自检日志

/// 顶栏问题只靠猜太难，把关键状态按行追加到
/// `~/Library/Application Support/DrinkWater/status-item.log`。
/// 只在启动、异常、重建时写，不做逐帧记录；文件超过 256 KB 时保留后半段。
enum StatusItemLog {
    static let directory: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("DrinkWater", isDirectory: true)
    static let fileURL = directory.appendingPathComponent("status-item.log")

    private static let queue = DispatchQueue(label: "cn.ice.drinkwater.status-log", qos: .utility)
    private static let maxBytes = 256 * 1024

    static func write(_ message: String) {
        let line = "\(timestamp()) \(message)\n"
        queue.async {
            let fileManager = FileManager.default
            try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

            if let size = (try? fileManager.attributesOfItem(atPath: fileURL.path))?[.size] as? NSNumber,
               size.intValue > maxBytes,
               let data = try? Data(contentsOf: fileURL) {
                try? data.suffix(maxBytes / 2).write(to: fileURL, options: .atomic)
            }

            if let handle = try? FileHandle(forWritingTo: fileURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: Data(line.utf8))
            } else {
                try? Data(line.utf8).write(to: fileURL)
            }
        }
    }

    private static func timestamp() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: Date())
    }
}

// MARK: - 顶栏健康状态

/// 给面板用的顶栏状态：重建多次仍挂不上时置为 true，
/// 面板顶部会提示去系统设置打开「允许在菜单栏中显示」，并给重试按钮。
@MainActor
final class MenuBarHealth: ObservableObject {
    static let shared = MenuBarHealth()

    @Published private(set) var isUnavailable = false
    /// AppDelegate 安装的重试动作（清空计数、立刻重建）。
    var retryAction: (() -> Void)?

    private init() {}

    func setUnavailable(_ value: Bool) {
        guard isUnavailable != value else { return }
        isUnavailable = value
        StatusItemLog.write("panel hint \(value ? "shown" : "hidden")")
    }

    func retry() {
        StatusItemLog.write("user tapped retry")
        retryAction?()
    }

    func openMenuBarSettings() {
        StatusItemLog.write("user opened Control Center settings")
        let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension")
        if let url { NSWorkspace.shared.open(url) }
    }
}

// MARK: - 顶栏摆位检查

/// 纯几何判断，便于测试：项存在、有窗口，不代表用户看得见——
/// macOS 26 上见过窗口被摆到 x = -1 的情况，AX 查得到，屏幕上没有。
enum StatusItemPlacement {
    static func issue(frame: CGRect, screens: [CGRect], menuBarAutoHidden: Bool) -> String? {
        guard frame.width >= 8, frame.height >= 8 else {
            return "window too small \(frame.size)"
        }
        // 菜单栏自动隐藏时窗口本来就会移出屏幕，别误判成异常。
        guard !menuBarAutoHidden else { return nil }

        guard let screen = screens.first(where: { $0.intersects(frame) }) else {
            return "window off every screen frame=\(frame)"
        }
        guard frame.minX >= screen.minX - 0.5,
              frame.maxX <= screen.maxX + 0.5,
              frame.maxY <= screen.maxY + 2
        else {
            return "window outside screen frame=\(frame) screen=\(screen)"
        }
        return nil
    }
}
