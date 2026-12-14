import Foundation

/// 把饮水记录导出成 CSV：一行一条，按时间从早到晚。
///
/// 表头固定用英文列名，Excel / Numbers / 脚本都能直接认；日期与时间拆成两列，
/// 都不含逗号，因此不需要引号转义。
enum CSVExport {
    static let header = "date,time,ml"

    static func text(records: [DrinkRecord], calendar: Calendar = .current) -> String {
        var lines = [header]
        for record in records.sorted(by: { $0.date < $1.date }) {
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second],
                                                from: record.date)
            let date = String(format: "%04d-%02d-%02d",
                              parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
            let time = String(format: "%02d:%02d:%02d",
                              parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
            lines.append("\(date),\(time),\(record.ml)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// 保存面板的默认文件名：`drinkwater-2026-12-14.csv`。
    static func suggestedFilename(now: Date = Date(), calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        return String(format: "drinkwater-%04d-%02d-%02d.csv",
                      parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
