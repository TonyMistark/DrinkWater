import AppKit

/// 品牌图形：与 AppIcon「水位」方案同源的菜单栏模板图标
enum BrandIcon {
    /// 菜单栏图标。模板图，随菜单栏明暗自动反色
    /// - Parameters:
    ///   - size: 边长（pt）
    ///   - filled: 实心滴水，用于提醒时闪烁
    static func statusBar(size: CGFloat = 17, filled: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let s = size
            let cx = s / 2
            let cy = s * 0.395
            let r = s * 0.255
            let drop = dropPath(cx: cx, cy: cy, r: r, tipH: s * 0.575)
            let ink = CGColor(gray: 0, alpha: 1)

            if filled {
                context.addPath(drop)
                context.setFillColor(ink)
                context.fillPath()
                // 镂空水位线，实心状态下仍保留「水位」识别
                context.saveGState()
                context.setBlendMode(.destinationOut)
                context.addPath(wavePath(cx: cx, cy: cy, r: r, width: s * 1.4))
                context.setLineWidth(max(1.1, s * 0.065))
                context.setLineCap(.round)
                context.strokePath()
                context.restoreGState()
            } else {
                context.saveGState()
                context.addPath(drop)
                context.clip()
                context.addPath(waterBodyPath(cx: cx, cy: cy, r: r, width: s * 1.4))
                context.setFillColor(ink)
                context.fillPath()
                context.restoreGState()

                context.addPath(drop)
                context.setLineWidth(max(1.12, s * 0.072))
                context.setLineJoin(.round)
                context.setStrokeColor(ink)
                context.strokePath()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    // MARK: - 路径

    private static func waterLevel(cy: CGFloat, r: CGFloat) -> CGFloat { cy - r * 0.02 }

    private static func wavePoints(cx: CGFloat, cy: CGFloat, r: CGFloat, width: CGFloat) -> [CGPoint] {
        let level = waterLevel(cy: cy, r: r)
        let startX = cx - width / 2
        var points: [CGPoint] = []
        var x = startX
        while x <= cx + width / 2 {
            let phase = (x - startX) / width * 2 * .pi * 1.15 - 0.5
            points.append(CGPoint(x: x, y: level + sin(phase) * r * 0.12))
            x += max(0.2, width / 200)
        }
        return points
    }

    private static func wavePath(cx: CGFloat, cy: CGFloat, r: CGFloat, width: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let points = wavePoints(cx: cx, cy: cy, r: r, width: width)
        path.move(to: points[0])
        for point in points.dropFirst() { path.addLine(to: point) }
        return path
    }

    private static func waterBodyPath(cx: CGFloat, cy: CGFloat, r: CGFloat, width: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let points = wavePoints(cx: cx, cy: cy, r: r, width: width)
        path.move(to: points[0])
        for point in points.dropFirst() { path.addLine(to: point) }
        path.addLine(to: CGPoint(x: cx + width / 2, y: cy - r * 2))
        path.addLine(to: CGPoint(x: cx - width / 2, y: cy - r * 2))
        path.closeSubpath()
        return path
    }

    /// 水滴：圆头 + 尖顶，肩点与圆弧切向连续
    private static func dropPath(cx: CGFloat, cy: CGFloat, r: CGFloat, tipH: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let shoulder = CGFloat.pi * 148 / 180
        let left = CGPoint(x: cx + r * cos(shoulder), y: cy + r * sin(shoulder))
        let right = CGPoint(x: cx + r * cos(.pi - shoulder), y: cy + r * sin(.pi - shoulder))
        let tip = CGPoint(x: cx, y: cy + tipH)
        let pull = r * 0.62
        let leftTangent = CGPoint(x: sin(shoulder), y: -cos(shoulder))
        let rightTangent = CGPoint(x: -sin(shoulder), y: -cos(shoulder))

        path.move(to: tip)
        path.addCurve(to: left,
                      control1: CGPoint(x: tip.x - r * 0.085, y: tip.y - (tip.y - left.y) * 0.58),
                      control2: CGPoint(x: left.x + leftTangent.x * pull, y: left.y + leftTangent.y * pull))
        var angle = 148.0
        while angle <= 392.0 {
            let radians = angle * .pi / 180
            path.addLine(to: CGPoint(x: cx + r * cos(radians), y: cy + r * sin(radians)))
            angle += 1.0
        }
        path.addCurve(to: tip,
                      control1: CGPoint(x: right.x + rightTangent.x * pull, y: right.y + rightTangent.y * pull),
                      control2: CGPoint(x: tip.x + r * 0.085, y: tip.y - (tip.y - right.y) * 0.58))
        path.closeSubpath()
        return path
    }
}
