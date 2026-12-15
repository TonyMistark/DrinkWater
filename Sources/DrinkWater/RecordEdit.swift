import Foundation

/// 编辑一条已有饮水记录时的输入校验。
///
/// 从界面里拆出来是为了可测：非法水量必须原样返回 nil，调用方据此
/// 保持原记录不变，不能「尽量修正」成 0 或截到 5000。
enum RecordEdit {
    static let allowedML = 1...5000

    /// 输入框里的水量；空白、非数字、越界都算非法。
    static func amount(from text: String) -> Int? {
        guard let value = Int(text.trimmed), allowedML.contains(value) else { return nil }
        return value
    }

    /// 改动后的记录；水量非法时返回 nil。`id` 保持不变，统计与列表
    /// 才能把这次修改认成同一条记录。
    static func updated(_ record: DrinkRecord, date: Date, amountText: String) -> DrinkRecord? {
        guard let ml = amount(from: amountText) else { return nil }
        var updated = record
        updated.date = date
        updated.ml = ml
        return updated
    }
}
