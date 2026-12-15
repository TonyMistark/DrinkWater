import AppKit

/// 系统不接管顶栏项时的兜底：自己在菜单栏里贴窗口。
///
/// 为什么需要它：macOS 26 上，链了 SwiftUI 的进程用老式 `NSStatusItem`
/// 建出来的项不会被 Control Center 接管，会被塞进 22 点高的旧式占位条、
/// 压在时钟下面——`isVisible` 还是 true，位图也有像素，就是看不见
/// （判定见 `StatusItemHosting`）。这条通道不受应用控制，改 bundle id、
/// 重启应用、重登都无用，所以在菜单栏层（`.statusBar`，layer 25）
/// 自绘窗口，排在系统图标左边。
///
/// 多屏：系统图标在每块屏的菜单栏里都有一份，跟着鼠标只出现一个反而怪。
/// 所以有菜单栏的屏各放一个镜像窗口，点哪块屏上的都算数。
final class MenuBarFallback {
    private struct Bar {
        let window: NSWindow
        let view: FallbackBarView
    }

    private var bars: [CGDirectDisplayID: Bar] = [:]
    /// 每块屏上系统图标最左边界。枚举窗口不便宜，只在体检 / 换屏时刷一次，
    /// 改标题时靠缓存重摆宽度，不每秒去问系统。
    private var systemEdges: [CGDirectDisplayID: CGFloat] = [:]
    private var lastIcon: NSImage?
    private var lastTitle: String = ""

    /// 左键：打开面板。右键：弹菜单。由 AppDelegate 接。
    var onClick: (() -> Void)?
    var onRightClick: ((NSView) -> Void)?

    var isShown: Bool { !bars.isEmpty }

    /// 面板要挂在鼠标所在那块屏的镜像窗口下面。
    var anchorView: NSView? {
        if let bar = bars[Self.displayID(of: screenUnderMouse())] { return bar.view }
        return bars.values.first?.view
    }

    /// 顶栏项每次改图标 / 改文字都同步过来，几处显示不会走偏。
    func refresh(icon: NSImage?, title: String) {
        lastIcon = icon
        lastTitle = title
        applyContent()
        layout()
    }

    /// 需要时建窗口，不需要就撤掉。
    func setShown(_ shown: Bool, icon: NSImage?, title: String) {
        if shown {
            lastIcon = icon
            lastTitle = title
            let wasEmpty = bars.isEmpty
            syncBars()
            applyContent()
            if wasEmpty && !bars.isEmpty {
                StatusItemLog.write("menu bar fallback shown on \(bars.count) screen(s)")
            }
        } else if !bars.isEmpty {
            for id in Array(bars.keys) { removeBar(id) }
            StatusItemLog.write("menu bar fallback hidden")
        }
    }

    /// 换屏、改分辨率、菜单栏厚度变化后重新摆位置。
    func reposition() {
        guard !bars.isEmpty else { return }
        syncBars()
        layout()
    }

    // MARK: - 每块屏一个窗口

    /// 按当前屏幕集合增删窗口：有系统图标的屏都放一份。
    private func syncBars() {
        let wanted = Self.mirrorTargets()
        for id in Array(bars.keys) where !wanted.contains(id) { removeBar(id) }
        refreshEdges()
        for screen in NSScreen.screens {
            let id = Self.displayID(of: screen)
            guard wanted.contains(id), bars[id] == nil else { continue }
            createBar(on: screen)
        }
    }

    private func refreshEdges() {
        var edges: [CGDirectDisplayID: CGFloat] = [:]
        for screen in NSScreen.screens {
            guard let edge = Self.systemItemsLeftEdge(on: screen) else { continue }
            edges[Self.displayID(of: screen)] = edge
        }
        systemEdges = edges
    }

    private func createBar(on screen: NSScreen) {
        let view = FallbackBarView(frame: NSRect(x: 0, y: 0, width: 80, height: 22))
        view.icon = lastIcon
        view.title = lastTitle
        view.onClick = { [weak self] in self?.onClick?() }
        view.onRightClick = { [weak self] v in self?.onRightClick?(v) }

        let window = NSWindow(contentRect: view.frame,
                              styleMask: [.borderless],
                              backing: .buffered,
                              defer: false)
        window.contentView = view
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .statusBar
        window.isMovable = false
        window.ignoresMouseEvents = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        let barHeight = menuBarHeight(of: screen)
        let width = view.preferredWidth(fitting: barHeight)
        window.setFrame(NSRect(x: originX(width: width, screen: screen),
                               y: screen.frame.maxY - barHeight,
                               width: width,
                               height: barHeight),
                        display: false)
        window.orderFrontRegardless()

        bars[Self.displayID(of: screen)] = Bar(window: window, view: view)
    }

    private func removeBar(_ id: CGDirectDisplayID) {
        bars[id]?.window.orderOut(nil)
        bars[id] = nil
    }

    private func applyContent() {
        for bar in bars.values {
            bar.view.icon = lastIcon
            bar.view.title = lastTitle
            bar.view.needsDisplay = true
        }
    }

    private func layout() {
        for screen in NSScreen.screens {
            guard let bar = bars[Self.displayID(of: screen)] else { continue }
            let barHeight = menuBarHeight(of: screen)
            let width = bar.view.preferredWidth(fitting: barHeight)
            let frame = NSRect(x: originX(width: width, screen: screen),
                               y: screen.frame.maxY - barHeight,
                               width: width,
                               height: barHeight)
            bar.view.frame = NSRect(origin: .zero, size: frame.size)
            bar.view.needsDisplay = true
            if bar.window.frame != frame { bar.window.setFrame(frame, display: true) }
        }
    }

    private func menuBarHeight(of screen: NSScreen) -> CGFloat {
        let thickness = screen.frame.maxY - screen.visibleFrame.maxY
        return thickness >= 20 ? thickness : 24
    }

    private func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    static func displayID(of screen: NSScreen?) -> CGDirectDisplayID {
        guard let number = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else { return 0 }
        return number.uint32Value
    }

    /// 该在哪些屏上放镜像：菜单栏里真有系统图标的屏都放；
    /// 一个都读不到（没权限、或系统正忙）就退回主屏，别一个都不放。
    private static func mirrorTargets() -> Set<CGDirectDisplayID> {
        let eligible = NSScreen.screens
            .filter { systemItemsLeftEdge(on: $0) != nil }
            .map { displayID(of: $0) }
        let main = NSScreen.main.map { displayID(of: $0) }
        return FallbackGeometry.mirrorTargets(eligible: eligible, main: main)
    }

    /// 系统图标（Control Center 的 layer 25 窗口）在这块屏最左边在哪，我们的窗口就贴它左边。
    /// 拿不到就把右边 420 点让出来。
    private func originX(width: CGFloat, screen: NSScreen) -> CGFloat {
        FallbackGeometry.originX(
            itemWidth: width,
            leftmostSystemItem: systemEdges[Self.displayID(of: screen)],
            screenMinX: screen.frame.minX,
            screenMaxX: screen.frame.maxX
        )
    }

    private static func systemItemsLeftEdge(on screen: NSScreen) -> CGFloat? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        // CG 坐标原点在主屏左上角、y 向下，主屏高度就是换算基准。
        let primaryHeight = CGDisplayBounds(CGMainDisplayID()).height
        var leftmost: CGFloat?
        for info in list {
            guard (info[kCGWindowOwnerName as String] as? String) == "Control Center",
                  (info[kCGWindowLayer as String] as? Int) == 25,
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let cgX = bounds["X"], let cgY = bounds["Y"],
                  let cgW = bounds["Width"], let cgH = bounds["Height"]
            else { continue }

            let rect = NSRect(x: cgX, y: primaryHeight - cgY - cgH, width: cgW, height: cgH)
            guard rect.maxY >= screen.frame.maxY - 40,
                  rect.minX >= screen.frame.minX,
                  rect.minX < screen.frame.maxX
            else { continue }
            leftmost = min(leftmost ?? rect.minX, rect.minX)
        }
        return leftmost
    }
}

/// 菜单栏里自绘的那一小块：图标 + 倒计时文字，左键走 onClick，右键走 onRightClick。
final class FallbackBarView: NSView {
    var icon: NSImage?
    var title: String = ""
    var onClick: (() -> Void)?
    var onRightClick: ((NSView) -> Void)?

    private var font: NSFont { .monospacedDigitSystemFont(ofSize: 11, weight: .medium) }

    override var isFlipped: Bool { false }

    func preferredWidth(fitting barHeight: CGFloat) -> CGFloat {
        let textWidth = (title as NSString).size(withAttributes: [.font: font]).width
        let iconWidth: CGFloat = icon == nil ? 0 : 18
        return max(28, ceil(textWidth + iconWidth) + 16)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill()

        var cursorX: CGFloat = 8
        if let icon {
            let size = NSSize(width: 12, height: 16)
            let rect = NSRect(x: cursorX,
                              y: (bounds.height - size.height) / 2,
                              width: size.width,
                              height: size.height)
            icon.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            cursorX += 18
        }

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.labelColor
        ]
        let text = title as NSString
        let size = text.size(withAttributes: attributes)
        let rect = NSRect(x: cursorX,
                          y: (bounds.height - size.height) / 2,
                          width: max(0, bounds.width - cursorX - 8),
                          height: size.height)
        text.draw(in: rect, withAttributes: attributes)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        // 右键菜单需要 mouseDown 之后再看类型，简单起见按鼠标键分派。
        if event.modifierFlags.contains(.control) {
            onRightClick?(self)
        } else {
            onClick?()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        onRightClick?(self)
    }
}

/// 自绘窗口摆哪：纯算术，方便单测（换屏、系统图标宽度变化都只影响输入）。
enum FallbackGeometry {
    /// 贴着系统图标左边；拿不到系统图标位置就把右边 420 点留出来；
    /// 再挤也不能压到屏幕最左边 40 点以内。
    static func originX(itemWidth: CGFloat,
                       leftmostSystemItem: CGFloat?,
                       screenMinX: CGFloat,
                       screenMaxX: CGFloat) -> CGFloat {
        let margin: CGFloat = 6
        let leftLimit = screenMinX + 40
        guard let leftmost = leftmostSystemItem else {
            return max(leftLimit, screenMaxX - 420 - itemWidth)
        }
        return max(leftLimit, leftmost - itemWidth - margin)
    }

    /// 镜像放哪几块屏：有系统图标的屏都放；一块都读不到就只放主屏；主屏也不知道就返回空。
    static func mirrorTargets(eligible: [CGDirectDisplayID],
                              main: CGDirectDisplayID?) -> Set<CGDirectDisplayID> {
        let screens = Set(eligible)
        if !screens.isEmpty { return screens }
        if let main { return [main] }
        return []
    }
}
