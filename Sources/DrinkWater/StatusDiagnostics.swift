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

/// 给面板用的顶栏状态：图标**没被系统收进菜单栏**时置为 true，
/// 面板顶部会提示去系统设置打开「允许在菜单栏中显示」，并给重试按钮。
///
/// 这种情况重建一百次也没用：系统给的是一个 22 点高的占位窗口，位置常常压在
/// 时钟下面，`item.isVisible` 照样是 true。能做的只有把话说清楚，让用户知道
/// 不是喝水记录坏了、也不用重装。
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

// MARK: - 顶栏项是否真的被收编

/// 系统到底有没有把这一项收进菜单栏——只能靠几何判断，没有公开 API。
///
/// 被收编时，项的窗口高度等于菜单栏厚度（内部屏 33、超宽屏 30）；
/// 没被收编时拿到的是 22 点高的占位窗口，位置还常常压在时钟下面，
/// 而 `item.isVisible` 依然是 true、图标位图也有像素，所以只能比高度。
///
/// 菜单栏自动隐藏时厚度会塌到 0，那时判不了——返回 nil，别吓人。
enum StatusItemHosting {
    /// 菜单栏厚度 = 屏幕顶到底部可见区顶的差（可见区已经扣掉菜单栏）。
    static func menuBarThickness(screenFrame: CGRect, visibleFrame: CGRect) -> CGFloat {
        max(0, screenFrame.maxY - visibleFrame.maxY)
    }

    /// 判不了时返回 nil；判得了就明确给 true / false。
    static func isHosted(itemFrame: CGRect, screenFrame: CGRect, visibleFrame: CGRect) -> Bool? {
        let thickness = menuBarThickness(screenFrame: screenFrame, visibleFrame: visibleFrame)
        guard thickness >= 20, itemFrame.height > 0 else { return nil }
        // 菜单栏厚度本身会随分辨率/缩放取整，留 2 点余量。
        return itemFrame.height >= thickness - 2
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
