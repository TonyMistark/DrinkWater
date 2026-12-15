import Foundation
import Testing

@testable import DrinkWater

/// 编辑已有记录：非法输入不能留下半条改动，合法保存则所有派生数据一起刷新。
@Suite("编辑饮水记录")
struct RecordEditTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "GMT")!
        return c
    }

    private func date(day: Int = 14, hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    @Test("非法水量一律解析失败，不做静默修正")
    func rejectsInvalidAmounts() {
        for text in ["", "   ", "abc", "0", "-1", "5001", "12.5", "1e3"] {
            #expect(RecordEdit.amount(from: text) == nil, "「\(text)」不该被当成合法水量")
        }
    }

    @Test("合法水量含首尾边界，忽略首尾空白")
    func acceptsValidAmounts() {
        #expect(RecordEdit.amount(from: "1") == 1)
        #expect(RecordEdit.amount(from: " 300 ") == 300)
        #expect(RecordEdit.amount(from: "5000") == 5000)
    }

    @Test("非法输入不生成改动后的记录，原记录保持不变")
    func invalidEditLeavesRecordAlone() {
        let original = DrinkRecord(date: date(hour: 9), ml: 250)

        #expect(RecordEdit.updated(original, date: date(hour: 10), amountText: "abc") == nil)
        #expect(RecordEdit.updated(original, date: date(hour: 10), amountText: "0") == nil)
        #expect(RecordEdit.updated(original, date: date(hour: 10), amountText: "5001") == nil)

        #expect(original.ml == 250)
        #expect(original.date == date(hour: 9))
    }

    @Test("合法编辑保留记录 id，只改时间与水量")
    func validEditKeepsIdentity() {
        let original = DrinkRecord(date: date(hour: 9), ml: 250)
        let newDate = date(day: 13, hour: 21)

        let updated = RecordEdit.updated(original, date: newDate, amountText: " 420 ")

        #expect(updated?.id == original.id)
        #expect(updated?.date == newDate)
        #expect(updated?.ml == 420)
    }
}

/// Store 写回：成功后今日进度、7 / 30 天统计、顶栏「距上次喝水」所用的
/// 最后喝水时间都要一起变；失败则原样不动，并立即落盘。
@Suite("Store：编辑记录")
struct StoreRecordEditTests {
    private func makeStore() -> (Store, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DrinkWaterStoreTests-\(UUID().uuidString)", isDirectory: true)
        return (Store(directory: directory), directory)
    }

    private func noon(daysAgo: Int) -> Date {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: -daysAgo,
                                to: calendar.startOfDay(for: Date()))!
        return calendar.date(byAdding: .hour, value: 12, to: day)!
    }

    @Test("保存后今日进度、7 天与 30 天统计、最后喝水时间都随之更新")
    func editRefreshesDerivedValues() {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        store.drink(ml: 200)
        let record = store.records[0]

        #expect(store.updateRecord(record.id, date: noon(daysAgo: 0), ml: 450))

        #expect(store.todayTotal == 450)
        #expect(store.todayCups == 1)
        #expect(store.lastDrinkAt == noon(daysAgo: 0))
        #expect(store.last7Days().reduce(0) { $0 + $1.total } == 450)

        let settings = store.settings
        let week = DrinkInsights.trend(records: store.records, settings: settings, days: 7)
        let month = DrinkInsights.trend(records: store.records, settings: settings, days: 30)
        #expect(week.total == 450)
        #expect(month.total == 450)
        #expect(month.entries.count == 30)
        #expect(month.entries.last?.total == 450)
    }

    @Test("把记录改到昨天：今日归零，昨天与最近 7 天接住")
    func movingRecordToYesterday() {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        store.drink(ml: 250)
        let record = store.records[0]
        let yesterdayNoon = noon(daysAgo: 1)

        #expect(store.updateRecord(record.id, date: yesterdayNoon, ml: 300))

        #expect(store.todayTotal == 0)
        #expect(store.lastDrinkAt == yesterdayNoon)
        #expect(store.last7Days().reduce(0) { $0 + $1.total } == 300)
    }

    @Test("非法水量或记录不存在时返回 false，原记录不动")
    func invalidUpdateKeepsRecord() {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        store.drink(ml: 200)
        let original = store.records[0]

        #expect(!store.updateRecord(original.id, date: noon(daysAgo: 0), ml: 0))
        #expect(!store.updateRecord(original.id, date: noon(daysAgo: 0), ml: 5001))
        #expect(!store.updateRecord(UUID(), date: noon(daysAgo: 0), ml: 250))

        #expect(store.records == [original])
    }

    @Test("修改立即落盘，重开仍是新值")
    func editPersists() {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        store.drink(ml: 200)
        let record = store.records[0]
        let newDate = noon(daysAgo: 2)

        #expect(store.updateRecord(record.id, date: newDate, ml: 380))

        let reopened = Store(directory: directory)
        #expect(reopened.records.count == 1)
        #expect(reopened.records.first?.id == record.id)
        #expect(reopened.records.first?.date == newDate)
        #expect(reopened.records.first?.ml == 380)
    }
}
