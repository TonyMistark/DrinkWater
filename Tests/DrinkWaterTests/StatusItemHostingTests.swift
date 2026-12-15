import CoreGraphics
import Testing
@testable import DrinkWater

/// 「系统有没有真的把图标收进菜单栏」的判据。
///
/// 这个判据来自实测：被收编时窗口高度等于菜单栏厚度（内部屏 33、超宽屏 30），
/// 没被收编时拿到的是 22 点高的占位窗口——位置常常压在时钟下面，
/// 但 `item.isVisible` 依然是 true，所以只能比高度。
@Suite("顶栏项是否被系统收编")
struct StatusItemHostingTests {
    /// 内部屏：2560×1664，菜单栏 33。
    private let internalFrame = CGRect(x: 0, y: 0, width: 1470, height: 956)
    private var internalVisible: CGRect {
        CGRect(x: 0, y: 0, width: 1470, height: 956 - 33)
    }

    /// 超宽屏：3440×1440，菜单栏 30。
    private let ultraFrame = CGRect(x: -1970, y: 956, width: 3440, height: 1440)
    private var ultraVisible: CGRect {
        CGRect(x: -1970, y: 956, width: 3440, height: 1440 - 30)
    }

    @Test("厚度取屏幕顶与可见区顶的差")
    func thickness() {
        #expect(StatusItemHosting.menuBarThickness(
            screenFrame: internalFrame, visibleFrame: internalVisible) == 33)
        #expect(StatusItemHosting.menuBarThickness(
            screenFrame: ultraFrame, visibleFrame: ultraVisible) == 30)
    }

    @Test("高度等于菜单栏厚度：被收编")
    func hostedWhenHeightMatchesBar() {
        #expect(StatusItemHosting.isHosted(
            itemFrame: CGRect(x: 975, y: 0, width: 111, height: 33),
            screenFrame: internalFrame, visibleFrame: internalVisible) == true)
        #expect(StatusItemHosting.isHosted(
            itemFrame: CGRect(x: -450, y: 2366, width: 111, height: 30),
            screenFrame: ultraFrame, visibleFrame: ultraVisible) == true)
    }

    @Test("22 点高是占位值：没被收编")
    func placeholderIsNotHosted() {
        #expect(StatusItemHosting.isHosted(
            itemFrame: CGRect(x: 1359, y: 934, width: 111, height: 22),
            screenFrame: internalFrame, visibleFrame: internalVisible) == false)
        #expect(StatusItemHosting.isHosted(
            itemFrame: CGRect(x: -450, y: 2374, width: 111, height: 22),
            screenFrame: ultraFrame, visibleFrame: ultraVisible) == false)
    }

    @Test("菜单栏自动隐藏时判不了，不能误报成被藏起来")
    func autoHiddenIsUnknown() {
        // 菜单栏收起时可见区顶就是屏幕顶，厚度塌到 0。
        #expect(StatusItemHosting.isHosted(
            itemFrame: CGRect(x: 0, y: 0, width: 111, height: 22),
            screenFrame: internalFrame, visibleFrame: internalFrame) == nil)
        // 没有窗口（高度 0）也判不了。
        #expect(StatusItemHosting.isHosted(
            itemFrame: .zero,
            screenFrame: internalFrame, visibleFrame: internalVisible) == nil)
    }
}
