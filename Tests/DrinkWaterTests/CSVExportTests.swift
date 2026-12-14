import Foundation
import Testing

@testable import DrinkWater

/// 导出的 CSV 是用户拿去存档 / 交给别人的东西：列要稳定、顺序要固定、
/// 时间要能被表格软件认出来。这里固定时区，避免跟着机器跑。
@Suite("导出 CSV")
struct CSVExportTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "GMT")!
        return c
    }

    private func record(_ day: Int, hour: Int, minute: Int = 0, ml: Int) -> DrinkRecord {
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: day,
                                                     hour: hour, minute: minute, second: 0))!
        return DrinkRecord(date: date, ml: ml)
    }

    @Test("表头固定；每条记录一行，按时间从早到晚")
    func rowsAreSortedAndStable() {
        let records = [
            record(14, hour: 15, ml: 300),
            record(14, hour: 9, minute: 5, ml: 200),
            record(13, hour: 21, ml: 150)
        ]
        let lines = CSVExport.text(records: records, calendar: calendar)
            .split(separator: "\n", omittingEmptySubsequences: true)
        #expect(lines.first == Substring(CSVExport.header))
        #expect(Array(lines.dropFirst()) == [
            "2026-12-13,21:00:00,150",
            "2026-12-14,09:05:00,200",
            "2026-12-14,15:00:00,300"
        ])
    }

    @Test("没有记录：只有表头，不出现空行")
    func emptyExportKeepsHeader() {
        let text = CSVExport.text(records: [], calendar: calendar)
        #expect(text == CSVExport.header + "\n")
    }

    @Test("默认文件名带当天日期")
    func suggestedFilenameUsesToday() {
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 10))!
        #expect(CSVExport.suggestedFilename(now: now, calendar: calendar) == "drinkwater-2026-12-14.csv")
    }
}
