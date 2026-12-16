import Foundation

/// 记完一笔水之后的即时回执。
///
/// 为什么需要：点档位时进度圈里的数字会跳、环会走、顶栏水滴会涨，但这些变化
/// 都在余光里、幅度又小（30 ml 只涨 1.5%），点完没有明确反馈就会以为没点上，
/// 于是再点一次、多记一笔。所以面板上浮一条「已记录 30 ml」，一两秒后自己淡出。
enum DrinkFeedback {
    /// 停留时长：够看清数字，又不至于挡着紧接着的下一次点击。
    static let visibleSeconds: Double = 1.8

    /// 淡出时长。移走时短一点，别拖沓。
    static let fadeSeconds: Double = 0.25

    static func message(ml: Int) -> String {
        t("Logged {} ml", ml)
    }
}
