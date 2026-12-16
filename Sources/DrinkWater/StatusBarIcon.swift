import AppKit

/// 顶栏显示方式。菜单栏挤满系统图标时，「仅文字」最窄，
/// 至少还能保住「距上次喝水」这段文字。
enum StatusDisplayMode: String, CaseIterable, Identifiable {
    case iconAndText
    case textOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .iconAndText: return t("Icon and text")
        case .textOnly: return t("Text only")
        }
    }

    static let defaultsKey = "drinkwater.statusDisplayMode"

    static var current: StatusDisplayMode {
        UserDefaults.standard.string(forKey: defaultsKey)
            .flatMap(StatusDisplayMode.init(rawValue:)) ?? .iconAndText
    }
}

/// 菜单栏图形。
///
/// 静态图标一律用系统 SF Symbol：模板图、由系统绘制，
/// 不会像自绘路径那样在某些系统版本上画成一张空白位图。
/// 提醒时闪烁仍用品牌图，但先量一遍像素，画空了自动换回 SF Symbol。
enum StatusBarIcon {
    /// SF Symbol 图标，模板图，随菜单栏明暗自动反色。
    static func symbol(filled: Bool) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        let image = NSImage(systemSymbolName: filled ? "drop.fill" : "drop",
                            accessibilityDescription: t("DrinkWater"))?
            .withSymbolConfiguration(configuration)
        image?.isTemplate = true
        return image
    }

    /// 顶栏进度图标：水滴按今日进度灌水——0 只剩描边，1 灌满。
    /// 画空了就回退 SF Symbol，别让顶栏出现一张空白位图。
    static func level(_ fraction: Double) -> NSImage? {
        let clamped = min(max(fraction, 0), 1)
        let drawn = BrandIcon.statusBar(level: clamped)
        if hasInk(drawn) { return drawn }
        return symbol(filled: clamped >= 0.999)
    }

    /// 品牌图（提醒闪烁用）：确实画出像素才用，画空了回退到 SF Symbol。
    static func brand(filled: Bool) -> NSImage? {
        fallback(BrandIcon.statusBar(filled: filled), filled: filled)
    }

    /// 有像素就用 `drawn`，否则回退 SF Symbol。抽出来便于直接测空图。
    static func fallback(_ drawn: NSImage?, filled: Bool) -> NSImage? {
        if let drawn, hasInk(drawn) { return drawn }
        return symbol(filled: filled)
    }

    /// 按 17pt、2x 渲染进位图，数一数有没有可见像素。
    /// 只拿到一张全透明图时，顶栏会「看起来什么都没有」。
    static func hasInk(_ image: NSImage, points: CGFloat = 17) -> Bool {
        inkPixels(image, points: points) > 0
    }

    /// 数一数有多少个不透明像素。水位高低就是看这个数往不往上走。
    static func inkPixels(_ image: NSImage, points: CGFloat = 17) -> Int {
        let side = Int(points) * 2
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: side * 4, bitsPerPixel: 32
        ) else { return 0 }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: points, height: points))
        NSGraphicsContext.restoreGraphicsState()

        guard let data = rep.bitmapData else { return 0 }
        var count = 0
        for offset in stride(from: 3, to: side * side * 4, by: 4) where data[offset] > 8 {
            count += 1
        }
        return count
    }
}
