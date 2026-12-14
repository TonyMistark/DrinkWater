import Foundation

/// 提醒文案库：标题是一套固定的短句，正文可以由用户自己改。
///
/// 设置里存的是用户的行；数组为空 = 用内置文案。空行会被丢掉，
/// 免得随机抽到一条空白通知。
enum ReminderCopy {
    static var titles: [String] {
        [
            t("Time for water"),
            t("Hydration check"),
            t("Don't wait until you're thirsty"),
            t("Your glass is waiting"),
            t("Small sips work best"),
            t("You're almost there"),
            t("Quick reminder")
        ]
    }

    static var defaultLines: [String] {
        [
            t("Stand up, grab a glass, and give your shoulders a stretch."),
            t("A few sips will keep your head clear."),
            t("One glass now makes the rest of the day easier."),
            t("Put down what you're doing and take a sip."),
            t("150–250 ml at a time beats one big gulp."),
            t("One more glass to get closer to today's goal."),
            t("Sitting still plus dehydration is the fastest way to feel sleepy.")
        ]
    }

    /// 实际使用的正文：非空的自定义行优先，全部为空时回到内置库。
    static func effectiveLines(_ custom: [ReminderLine]) -> [String] {
        let trimmed = custom.map { $0.text.trimmed }.filter { !$0.isEmpty }
        return trimmed.isEmpty ? defaultLines : trimmed
    }
}
