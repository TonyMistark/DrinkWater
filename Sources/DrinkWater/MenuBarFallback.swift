import AppKit

/// 系统不接管顶栏项时的兜底：自己在菜单栏里贴一个窗口。
///
/// 为什么需要它：macOS 26 上，链了 SwiftUI 的进程用老式 `NSStatusItem`
/// 建出来的项不会被 Control Center 接管，会被塞进 22 点高的旧式占位条、
/// 压在时钟下面——`isVisible` 还是 true，位图也有像素，就是看不见
/// （判定见 `StatusItemHosting`）。这条通道不受应用控制，改 bundle id、
/// 重启应用、重登都无用，所以在菜单栏层（`.statusBar`，layer 25）
/// 自绘一个窗口，排在系统图标左边。
final class MenuBarFallback {
    private var window: NSWindow?
    private var barView: FallbackBarView?

    /// 左键：打开面板。右键：弹菜单。由 AppDelegate 接。
    var onClick: (() -> Void)?
    var onRightClick: ((NSView) -> Void)?

    var isShown: Bool { window != nil }

    /// 面板要挂在哪：优先挂在这个自绘窗口下面。
    var anchorView: NSView? { window == nil ? nil : barView }

    /// 顶栏项每次改图标 / 改文字都同步过来，两处显示不会走偏。
    func refresh(icon: NSImage?, title: String) {
        guard let barView else { return }
        barView.icon = icon
        barView.title = title
        barView.needsDisplay = true
        layout(animated: false)
    }

    /// 需要时建窗口，不需要就撤掉。
    func setShown(_ shown: Bool, icon: NSImage?, title: String) {
        if shown {
            let created = window == nil
            if created { makeWindow() }
            refresh(icon: icon, title: title)
            if created { StatusItemLog.write("menu bar fallback shown") }
        } else if window != nil {
            window?.orderOut(nil)
            window = nil
            barView = nil
            StatusItemLog.write("menu bar fallback hidden")
        }
    }

    /// 换屏、改分辨率、菜单栏厚度变化后重新摆位置。
    func reposition() {
        layout(animated: false)
    }

    // MARK: - 窗口

    private func makeWindow() {
        let view = FallbackBarView(frame: NSRect(x: 0, y: 0, width: 80, height: 22))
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
        window.orderFrontRegardless()

        self.window = window
        self.barView = view
        layout(animated: false)
    }

    private func layout(animated: Bool) {
        guard let window, let barView else { return }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let barHeight = menuBarHeight(of: screen)
        let width = barView.preferredWidth(fitting: barHeight)
        let x = Self.freeOriginX(width: width, screen: screen)
        let frame = NSRect(x: x, y: screen.frame.maxY - barHeight, width: width, height: barHeight)
        barView.frame = NSRect(origin: .zero, size: frame.size)
        barView.needsDisplay = true
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                window.animator().setFrame(frame, display: true)
            }
        } else if window.frame != frame {
            window.setFrame(frame, display: true)
        }
    }

    private func menuBarHeight(of screen: NSScreen) -> CGFloat {
        let thickness = screen.frame.maxY - screen.visibleFrame.maxY
        return thickness >= 20 ? thickness : 24
    }

    /// 系统图标（Control Center 的 layer 25 窗口）最左边在哪，我们的窗口就贴它左边。
    /// 拿不到就把右边 420 点让出来。
    static func freeOriginX(width: CGFloat, screen: NSScreen) -> CGFloat {
        FallbackGeometry.originX(
            itemWidth: width,
            leftmostSystemItem: systemItemsLeftEdge(on: screen),
            screenMinX: screen.frame.minX,
            screenMaxX: screen.frame.maxX
        )
    }

    private static func systemItemsLeftEdge(on screen: NSScreen) -> CGFloat? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        var leftmost: CGFloat?
        for info in list {
            guard (info[kCGWindowOwnerName as String] as? String) == "Control Center",
                  (info[kCGWindowLayer as String] as? Int) == 25,
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let cgX = bounds["X"], let cgY = bounds["Y"],
                  let cgW = bounds["Width"], let cgH = bounds["Height"]
            else { continue }

            // CG 坐标原点在主屏左上角、y 向下；换成 AppKit 的左下原点再看落在哪块屏。
            let reference = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
            let rect = NSRect(x: cgX, y: reference - cgY - cgH, width: cgW, height: cgH)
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
}
