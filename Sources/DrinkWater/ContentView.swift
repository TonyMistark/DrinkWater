import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var scheduler: ReminderScheduler
    @EnvironmentObject private var notifier: Notifier
    @EnvironmentObject private var services: AppServices
    @EnvironmentObject private var focus: FocusMonitor
    /// 顶栏项有没有被系统收进菜单栏；没收编时面板顶部给一条提示。
    @ObservedObject private var menuBarHealth = MenuBarHealth.shared

    @State private var tab: Tab = .today
    @State private var summaryText = ""
    @State private var showSummary = false
    /// 本次饮水量：默认取设置里的每杯容量，可随时改。
    @State private var drinkAmountText = ""
    /// 刚记完一笔的浮层回执；nil 表示当前没有。
    @State private var drinkToast: DrinkToast?

    /// 浮层回执的内容。换成 id 比对，是为了让连点时只有最新的那条在计时。
    private struct DrinkToast: Identifiable, Equatable {
        let id = UUID()
        let ml: Int
    }
    @State private var soundImportFailed = false
    @State private var trendDays = 7
    @State private var exportFailed = false
    /// 正在编辑的那条记录；非 nil 时弹出编辑面板。
    @State private var editingRecord: DrinkRecord?

    enum Tab: String, CaseIterable, Identifiable {
        case today
        case records
        case reminder
        case sync

        var id: String { rawValue }

        var title: String {
            switch self {
            case .today: return t("Today")
            case .records: return t("Records")
            case .reminder: return t("Reminders")
            case .sync: return t("Sync")
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if menuBarHealth.isUnavailable { menuBarBanner }
            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            Divider()

            ScrollView {
                VStack(spacing: 12) {
                    switch tab {
                    case .today: todayTab
                    case .records: recordsTab
                    case .reminder: reminderTab
                    case .sync: syncTab
                    }
                }
                .padding(16)
            }

            Divider()
            quitFooter
        }
        .frame(width: 380, height: 600)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .top) { drinkToastLayer }
        .onAppear {
            notifier.refreshAuthorizationStatus()
            drinkAmountText = String(store.settings.cupML)
        }
        .sheet(isPresented: $showSummary) {
            SummarySheet(text: summaryText)
        }
        .sheet(item: $editingRecord) { record in
            RecordEditSheet(record: record)
        }
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "drop.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: [.cyan, .blue],
                                                startPoint: .top,
                                                endPoint: .bottom))
            Text(t("Drink Water Reminder"))
                .font(.system(size: 15, weight: .semibold, design: .rounded))
            Spacer()
            Text(store.settings.enabled ? t("On") : t("Paused"))
                .font(.caption)
                .foregroundStyle(.secondary)
            Toggle("", isOn: $store.settings.enabled)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()

            Button {
                SettingsWindowController.shared.show(services: services)
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(t("Settings"))
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    // MARK: - 顶栏被藏起来的提示

    /// 系统没把图标收进菜单栏时，这里说清楚「不是你的数据坏了、也不用重装」，
    /// 并给两条出路：去系统设置打开开关、或者立刻重试一次。
    private var menuBarBanner: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(.orange)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(t("The system is hiding the menu bar icon."))
                    .font(.system(size: 11, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
                Text(t("Reminders still work. Turn DrinkWater on under System Settings › Menu Bar › Allow in the Menu Bar."))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 6) {
                Button(t("Open Settings")) { menuBarHealth.openMenuBarSettings() }
                    .buttonStyle(.link)
                    .font(.system(size: 10))
                Button(t("Retry")) { menuBarHealth.retry() }
                    .buttonStyle(.link)
                    .font(.system(size: 10))
            }
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color.orange.opacity(0.12))
        .overlay(alignment: .bottom) { Divider() }
    }

    // MARK: - 彻底退出

    /// 面板底部固定的退出入口：终止进程、提醒一并停止，
    /// 不是关窗口，也不会缩到后台继续提醒。
    private var quitFooter: some View {
        Button {
            NSApp.terminate(nil)
        } label: {
            Label(t("Quit Completely"), systemImage: "power")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .help(t("Quit completely: stop all reminders and close DrinkWater."))
    }

    // MARK: - 今日

    private var todayTab: some View {
        VStack(spacing: 12) {
            progressCard
            actionButtons
            weekCard
            nextReminderCard
        }
    }

    private var progressCard: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color.blue.opacity(0.12), lineWidth: 14)
                Circle()
                    .trim(from: 0, to: max(0.001, store.progress))
                    .stroke(
                        AngularGradient(colors: [.cyan, .blue, .indigo],
                                        center: .center,
                                        startAngle: .degrees(-90),
                                        endAngle: .degrees(270)),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.45), value: store.progress)

                VStack(spacing: 2) {
                    Text("\(store.todayTotal)")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    Text(t("/ {} ml", store.settings.dailyGoalML))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 148, height: 148)
            .padding(.top, 4)

            HStack(spacing: 0) {
                statItem(title: t("Drank"), value: t("{} cups", store.todayCups))
                Divider().frame(height: 24)
                statItem(title: t("Goal"), value: t("{} cups", store.cupsGoal))
                Divider().frame(height: 24)
                statItem(title: t("Done"), value: "\(Int(store.progress * 100))%")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(cardBackground)
    }

    private var actionButtons: some View {
        VStack(spacing: 8) {
            // 常见的一口 / 半杯 / 一杯直接点，输入框只留给非整档的量
            QuickAmountChips { drink($0) }

            HStack(spacing: 8) {
                Text(t("Amount"))
                TextField("", text: $drinkAmountText)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                Text("ml")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Stepper("", value: drinkAmountStepper, in: 1...5000, step: 50)
                    .labelsHidden()
                Spacer()
            }

            // 输错了要说清楚：留空只是还没填，不算错。
            if drinkAmountInvalid {
                Text(t("Enter an amount between 1 and 5000 ml."))
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                if let amount = drinkAmount { drink(amount) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "drop.fill")
                    Text(t("Drink {} ml", drinkAmount ?? store.settings.cupML))
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
            .controlSize(.large)
            .disabled(drinkAmount == nil)

            HStack(spacing: 8) {
                Button {
                    scheduler.snooze(minutes: store.settings.snoozeMinutes)
                } label: {
                    Label(t("{} min later", store.settings.snoozeMinutes), systemImage: "clock.arrow.circlepath")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    store.undoLastDrink()
                } label: {
                    Label(t("Undo"), systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(store.todayCups == 0)
            }
        }
    }

    private var weekCard: some View {
        let streak = DrinkInsights.stats(records: store.records, settings: store.settings, days: 30).streak
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(t("Last 7 Days"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(t("{} days in a row", streak))
                    .font(.caption2)
                    .foregroundStyle(streak >= 2 ? Color.blue : Color.secondary)
            }

            HStack(alignment: .bottom, spacing: 6) {
                ForEach(store.last7Days()) { day in
                    VStack(spacing: 5) {
                        Text(day.total > 0 ? "\(day.total)" : "")
                            .font(.system(size: 8))
                            .foregroundStyle(.secondary)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(barColor(for: day))
                            .frame(height: barHeight(for: day))
                        Text(dayLabel(day.date))
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 92, alignment: .bottom)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var nextReminderCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "bell.badge")
                .foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 2) {
                Text(nextReminderTitle)
                    .font(.callout.weight(.medium))
                Text(t("{} – {} · every {} min",
                       TimeText.minutesLabel(store.settings.activeStartMinutes),
                       TimeText.minutesLabel(store.settings.activeEndMinutes),
                       store.settings.intervalMinutes))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    // MARK: - 记录与报表

    private var recordsTab: some View {
        VStack(spacing: 12) {
            summaryCard
            reportCard
            trendCard
            distributionCard
            recordsCard
        }
    }

    private var trendCard: some View {
        let trend = DrinkInsights.trend(records: store.records, settings: store.settings, days: trendDays)
        return SettingsCard(title: t("Trend")) {
            Picker("", selection: $trendDays) {
                Text(t("Week")).tag(7)
                Text(t("Month")).tag(30)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            HStack(alignment: .bottom, spacing: 2) {
                ForEach(trend.entries) { day in
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(reportBarColor(for: day))
                        .frame(height: reportBarHeight(for: day))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 56, alignment: .bottom)

            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading),
                                GridItem(.flexible(), alignment: .leading)],
                      spacing: 8) {
                metric(t("Total"), t("{} ml", trend.total))
                metric(t("Average day"), t("{} ml", trend.averageDay))
                metric(t("Days on goal"), t("{} / {}", trend.goalDays, trend.days))
                metric(t("Streak"), t("{} days", trend.streak))
            }

            if let change = trend.changePercent {
                Text(t("{}% compared with the previous {} days", change, trend.days))
                    .font(.caption2)
                    .foregroundStyle(change >= 0 ? Color.blue : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(t("No drinks in the previous period to compare."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "text.alignleft")
                    .foregroundStyle(.blue)
                Text(t("Drinking summary"))
                    .font(.callout.weight(.medium))
                Spacer()
            }
            Text(t("One tap turns today and the last 7 days into a few readable lines."))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                summaryText = DrinkInsights.summary(records: store.records, settings: store.settings)
                showSummary = true
            } label: {
                Label(t("Generate Summary"), systemImage: "sparkles")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var reportCard: some View {
        let stats = DrinkInsights.stats(records: store.records, settings: store.settings, days: 30)
        let days = store.lastDays(30)
        return SettingsCard(title: t("30-day report")) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(days) { day in
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(reportBarColor(for: day))
                        .frame(height: reportBarHeight(for: day))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 56, alignment: .bottom)

            HStack {
                Text(days.first.map { shortDate($0.date) } ?? "")
                Spacer()
                Text(t("Today"))
            }
            .font(.system(size: 8))
            .foregroundStyle(.secondary)

            Divider()

            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading),
                                GridItem(.flexible(), alignment: .leading)],
                      spacing: 8) {
                metric(t("Average day"), t("{} ml", stats.averageDay))
                metric(t("On goal"), t("{} / 30 days", stats.goalDays))
                metric(t("Streak"), t("{} days", stats.streak))
                metric(t("Average cup"), t("{} ml", stats.averageCup))
            }
        }
    }

    private var distributionCard: some View {
        let buckets = DrinkInsights.buckets(records: store.records, days: 30)
        let maxML = max(1, buckets.map(\.ml).max() ?? 0)
        return SettingsCard(title: t("By time of day")) {
            ForEach(buckets) { bucket in
                HStack(spacing: 8) {
                    Text(bucket.label)
                        .font(.caption2)
                        .frame(width: 54, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.06))
                            Capsule()
                                .fill(Color.blue.opacity(0.6))
                                .frame(width: geo.size.width * CGFloat(bucket.ml) / CGFloat(maxML))
                        }
                    }
                    .frame(height: 6)
                    Text(t("{} ml", bucket.ml))
                        .font(.system(size: 9))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                }
            }
        }
    }

    private var recordsCard: some View {
        SettingsCard(title: t("Drinking records")) {
            if recordGroups.isEmpty {
                Text(t("No records yet. Drink a glass and it will show up here."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(recordGroups, id: \.day) { group in
                    Text(dayTitle(group.day))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                    ForEach(group.items) { record in
                        HStack(spacing: 8) {
                            Text(timeText(record.date))
                                .font(.caption)
                                .monospacedDigit()
                            Text(t("{} ml", record.ml))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                editingRecord = record
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 10))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help(t("Edit record"))
                            Button {
                                store.deleteRecord(record.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help(t("Delete"))
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            Button {
                exportCSV()
            } label: {
                Label(t("Export CSV…"), systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(store.records.isEmpty)

            if exportFailed {
                Text(t("Could not write the CSV file."))
                    .font(.caption2)
                    .foregroundStyle(.red)
            }
        }
    }

    private var recordGroups: [(day: Date, items: [DrinkRecord])] {
        let calendar = Calendar.current
        let recent = store.records.sorted { $0.date > $1.date }.prefix(40)
        var order: [Date] = []
        var map: [Date: [DrinkRecord]] = [:]
        for record in recent {
            let day = calendar.startOfDay(for: record.date)
            if map[day] == nil { order.append(day) }
            map[day, default: []].append(record)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.semibold))
                .monospacedDigit()
        }
    }

    private func reportBarHeight(for day: DayTotal) -> CGFloat {
        let goal = max(1, store.settings.dailyGoalML)
        let ratio = min(1, Double(day.total) / Double(goal))
        return max(3, CGFloat(ratio) * 56)
    }

    private func reportBarColor(for day: DayTotal) -> Color {
        if day.total >= store.settings.dailyGoalML { return .blue }
        if day.total > 0 { return .blue.opacity(0.4) }
        return Color.primary.opacity(0.08)
    }

    private func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: L10n.isChinese ? "zh_CN" : "en_US")
        formatter.dateFormat = L10n.isChinese ? "M/d" : "MMM d"
        return formatter.string(from: date)
    }

    private func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: L10n.isChinese ? "zh_CN" : "en_US")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return t("Today") }
        if calendar.isDateInYesterday(day) { return t("Yesterday") }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: L10n.isChinese ? "zh_CN" : "en_US")
        formatter.dateFormat = L10n.isChinese ? "M月d日 EEEE" : "EEEE, MMM d"
        return formatter.string(from: day)
    }

    // MARK: - 提醒设置

    private var reminderTab: some View {
        VStack(spacing: 12) {
            SettingsCard(title: t("Reminder rhythm")) {
                NumberSettingRow(title: t("Interval"),
                                 unit: "min",
                                 setting: .intervalMinutes,
                                 value: $store.settings.intervalMinutes)

                Divider()

                HStack {
                    Text(t("Start"))
                    Spacer()
                    DatePicker("", selection: timeBinding(\.activeStartMinutes), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.field)
                }

                Divider()

                HStack {
                    Text(t("End"))
                    Spacer()
                    DatePicker("", selection: timeBinding(\.activeEndMinutes), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.field)
                }

                Divider()

                HStack {
                    Text(t("Snooze length"))
                    Spacer()
                    Picker("", selection: $store.settings.snoozeMinutes) {
                        ForEach([5, 10, 30], id: \.self) { minutes in
                            Text(t("{} min", minutes)).tag(minutes)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }
            }

            SettingsCard(title: t("Quiet Hours")) {
                if store.settings.quietPeriods.isEmpty {
                    Text(t("No quiet periods. Reminders follow the schedule above."))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach($store.settings.quietPeriods) { $period in
                        HStack(spacing: 6) {
                            DatePicker("", selection: timeBinding($period.startMinutes),
                                       displayedComponents: .hourAndMinute)
                                .labelsHidden()
                                .datePickerStyle(.field)
                            Text("–")
                                .foregroundStyle(.secondary)
                            DatePicker("", selection: timeBinding($period.endMinutes),
                                       displayedComponents: .hourAndMinute)
                                .labelsHidden()
                                .datePickerStyle(.field)
                            Spacer()
                            Button {
                                let id = period.id
                                store.settings.quietPeriods.removeAll { $0.id == id }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help(t("Delete"))
                        }
                        .padding(.vertical, 2)
                    }
                }

                Button {
                    store.settings.quietPeriods.append(QuietPeriod())
                } label: {
                    Label(t("Add Quiet Period"), systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Text(t("No reminders are sent during these periods. A range can cross midnight, like 22:00 – 07:00."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SettingsCard(title: t("Water intake")) {
                NumberSettingRow(title: t("Daily goal"),
                                 unit: "ml",
                                 setting: .dailyGoalML,
                                 value: $store.settings.dailyGoalML)
                Divider()
                NumberSettingRow(title: t("Cup size"),
                                 unit: "ml",
                                 setting: .cupML,
                                 value: $store.settings.cupML)
                Divider()
                NumberSettingRow(title: t("Body weight"),
                                 unit: "kg",
                                 setting: .weightKG,
                                 placeholder: t("Not set"),
                                 value: $store.settings.weightKG)

                if let advice = goalAdvice {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t("Suggested goal: {} ml a day", advice.goalML))
                            .font(.caption)
                        Text(t("About {} cups, one every {} min, between {} and {}.",
                               advice.cups,
                               advice.intervalMinutes,
                               TimeText.minutesLabel(store.settings.activeStartMinutes),
                               TimeText.minutesLabel(store.settings.activeEndMinutes)))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(t("Use suggestion")) {
                            store.settings.dailyGoalML = advice.goalML
                            store.settings.intervalMinutes = advice.intervalMinutes
                        }
                        .buttonStyle(.link)
                        .font(.caption2)
                    }
                    .padding(.top, 2)
                }
            }

            SettingsCard(title: t("Reminder copy")) {
                if store.settings.reminderLines.isEmpty {
                    ForEach(ReminderCopy.defaultLines, id: \.self) { line in
                        Text(line)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button(t("Edit copy")) {
                        store.settings.reminderLines = ReminderCopy.defaultLines.map { ReminderLine(text: $0) }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else {
                    ForEach($store.settings.reminderLines) { $line in
                        HStack(spacing: 6) {
                            TextField("", text: $line.text, axis: .vertical)
                                .textFieldStyle(.roundedBorder)
                                .font(.caption)
                                .lineLimit(1...3)
                            Button {
                                let id = line.id
                                store.settings.reminderLines.removeAll { $0.id == id }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help(t("Delete"))
                        }
                    }

                    HStack(spacing: 8) {
                        Button {
                            store.settings.reminderLines.append(ReminderLine())
                        } label: {
                            Label(t("Add line"), systemImage: "plus")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button(t("Restore defaults")) {
                            store.settings.reminderLines = []
                        }
                        .buttonStyle(.link)
                        .font(.caption2)
                    }

                    Text(t("One line per reminder. Empty lines are skipped."))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            SettingsCard(title: t("Mac notification channels")) {
                Toggle(t("Notification banner"), isOn: $store.settings.systemBanner)
                Toggle(t("Floating reminder card"), isOn: $store.settings.reminderPanel)
                Toggle(t("Full-screen overlay"), isOn: $store.settings.fullscreenOverlay)
                Toggle(t("Menu bar icon flash"), isOn: $store.settings.menuBarPulse)
                Toggle(t("Spoken reminder"), isOn: $store.settings.speechEnabled)

                Divider()

                Toggle(t("Alert sound"), isOn: $store.settings.soundEnabled)
                if store.settings.soundEnabled {
                    HStack {
                        Picker("", selection: $store.settings.soundName) {
                            ForEach(Notifier.soundNames, id: \.self) { name in
                                Text(name).tag(name)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .disabled(!store.settings.customSoundFile.isEmpty)

                        Button(t("Preview")) { notifier.previewSound() }
                            .buttonStyle(.link)
                    }

                    HStack(spacing: 6) {
                        Button(t("Choose Sound…")) { pickSoundFile() }
                            .buttonStyle(.link)
                        if store.settings.customSoundFile.isEmpty {
                            Text(t("Using a system sound"))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        } else {
                            Text(store.settings.customSoundFile)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Button(t("Remove")) { notifier.clearCustomSound() }
                                .buttonStyle(.link)
                                .font(.caption2)
                        }
                        Spacer()
                    }

                    if soundImportFailed {
                        Text(t("That sound file could not be used."))
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                }
            }

            SettingsCard(title: t("Launch")) {
                LaunchAtLoginRow()
            }

            SettingsCard(title: t("Focus")) {
                Toggle(t("Pause reminders during Focus"), isOn: $store.settings.muteDuringFocus)

                HStack(spacing: 6) {
                    Circle()
                        .fill(focus.isFocusActive ? Color.indigo : Color.secondary.opacity(0.35))
                        .frame(width: 6, height: 6)
                    Text(focusStatusText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if store.settings.muteDuringFocus && focus.needsPermission {
                        Button(t("Allow Focus Access")) { focus.requestAuthorization() }
                            .buttonStyle(.link)
                            .font(.caption2)
                    }
                }

                Text(t("When a Focus is on, reminders wait and arrive once it ends."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .onChange(of: store.settings.muteDuringFocus) { enabled in
                if enabled, focus.needsPermission {
                    focus.requestAuthorization()
                }
            }

            if store.systemNotificationDenied {
                SettingsCard(title: t("System notifications are off")) {
                    Text(t("Banners will not appear. You can allow notifications for DrinkWater again in System Settings."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button(t("Open Notification Settings")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.link)
                }
            }

            Button {
                notifier.notify(isTest: true)
            } label: {
                Label(t("Test current notification channels"), systemImage: "bell.and.waves.left.and.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    // MARK: - 手机同步

    private var syncTab: some View {
        VStack(spacing: 12) {
            SettingsCard(title: t("Push to phone / watch")) {
                HStack {
                    Text(t("Method"))
                    Spacer()
                    Picker("", selection: $store.settings.pushProvider) {
                        ForEach(PushProvider.allCases) { provider in
                            Text(provider.title).tag(provider)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 170)
                }

                Text(store.settings.pushProvider.hint)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if store.settings.pushProvider != .none {
                SettingsCard(title: t("Setup")) {
                    switch store.settings.pushProvider {
                    case .bark:
                        fieldRow(title: t("Server"), placeholder: "https://api.day.app", text: $store.settings.barkServer)
                        fieldRow(title: t("Device Key"), placeholder: t("Copied from the Bark app"), text: $store.settings.barkKey)
                    case .ntfy:
                        fieldRow(title: t("Server"), placeholder: "https://ntfy.sh", text: $store.settings.ntfyServer)
                        fieldRow(title: t("Topic"), placeholder: "water-ice", text: $store.settings.ntfyTopic)
                    case .pushover:
                        fieldRow(title: t("Token"), placeholder: t("App token"), text: $store.settings.pushoverToken)
                        fieldRow(title: t("User Key"), placeholder: t("User key"), text: $store.settings.pushoverUser)
                    case .custom:
                        fieldRow(title: t("URL template"), placeholder: "https://example.com/hook?title={title}", text: $store.settings.customURL)
                        HStack {
                            Text(t("HTTP method"))
                            Spacer()
                            Picker("", selection: $store.settings.customMethod) {
                                Text("POST").tag("POST")
                                Text("GET").tag("GET")
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 110)
                        }
                    case .none:
                        EmptyView()
                    }
                }

                Button {
                    notifier.sendTestPush()
                } label: {
                    Label(t("Send Test Push"), systemImage: "paperplane")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)

                if let status = store.pushStatus {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(status.hasPrefix("✗") ? .red : .secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            SettingsCard(title: t("About watch reminders")) {
                Text(t("Bark and Pushover notifications reach iPhone first. When iPhone is locked and you are wearing Apple Watch, the system mirrors them to your wrist. ntfy needs the ntfy app on iPhone with the same topic."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 组件

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color(nsColor: .controlBackgroundColor))
    }

    private func statItem(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 13, weight: .semibold, design: .rounded))
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func fieldRow(title: String, placeholder: String, text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .frame(width: 62, alignment: .leading)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.callout)
        }
    }

    // MARK: - 计算

    /// 输入框里合法（1–5000）的水量；留空或非数字时为 nil。
    private var drinkAmount: Int? {
        guard let value = Int(drinkAmountText.trimmed), (1...5000).contains(value) else { return nil }
        return value
    }

    /// 输入了东西但不合法。留空只是还没填，不摆红字。
    private var drinkAmountInvalid: Bool {
        !drinkAmountText.trimmed.isEmpty && drinkAmount == nil
    }

    /// 步进器也改同一个输入框，两处始终一致。
    private var drinkAmountStepper: Binding<Int> {
        Binding(
            get: { drinkAmount ?? store.settings.cupML },
            set: { drinkAmountText = String($0) }
        )
    }

    private var goalAdvice: GoalAdvisor.Recommendation? {
        GoalAdvisor.recommend(weightKG: store.settings.weightKG,
                              activeStartMinutes: store.settings.activeStartMinutes,
                              activeEndMinutes: store.settings.activeEndMinutes,
                              cupML: store.settings.cupML)
    }

    private var nextReminderTitle: String {
        guard store.settings.enabled else { return t("Reminders paused") }
        if scheduler.isSnoozed {
            return t("Snoozed · {}", TimeText.countdown(scheduler.remainingSeconds))
        }
        return t("Next reminder · {}", TimeText.countdown(scheduler.remainingSeconds))
    }

    private var focusStatusText: String {
        guard store.settings.muteDuringFocus else { return t("Not following Focus") }
        switch focus.authorization {
        case .authorized:
            return focus.isFocused == true ? t("Focus is on · reminders held") : t("Focus is off")
        case .denied:
            return t("Focus access denied. Allow it in System Settings.")
        case .notDetermined:
            return t("Allow access to Focus status to use this.")
        case .restricted, .unknown:
            return t("Focus status is unavailable on this Mac.")
        }
    }

    private func barHeight(for day: DayTotal) -> CGFloat {
        let goal = max(1, store.settings.dailyGoalML)
        let ratio = min(1, Double(day.total) / Double(goal))
        return max(4, CGFloat(ratio) * 64)
    }

    private func barColor(for day: DayTotal) -> Color {
        if day.total >= store.settings.dailyGoalML { return .blue }
        if day.total > 0 { return .blue.opacity(0.45) }
        return Color.primary.opacity(0.08)
    }

    private func dayLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: L10n.isChinese ? "zh_CN" : "en_US")
        formatter.dateFormat = "EEEEE"
        return formatter.string(from: date)
    }

    // MARK: - 记录回执

    /// 刚记完一笔的那条浮层。点一下马上有回应，不用去盯进度圈里的小数字。
    private var drinkToastLayer: some View {
        Group {
            if let toast = drinkToast {
                DrinkToastBanner(ml: toast.ml)
                    .padding(.top, 46)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: drinkToast)
    }

    /// 连点两下时以最后一笔为准：只按最新那条计时，前一条的定时器作废。
    private func showDrinkToast(ml: Int) {
        let toast = DrinkToast(ml: ml)
        drinkToast = toast
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(DrinkFeedback.visibleSeconds))
            guard drinkToast?.id == toast.id else { return }
            withAnimation(.easeOut(duration: DrinkFeedback.fadeSeconds)) {
                drinkToast = nil
            }
        }
    }

    // MARK: - 行为

    private func drink(_ ml: Int) {
        let amount = QuickAmounts.clamped(ml)
        store.drink(ml: amount)
        showDrinkToast(ml: amount)
        scheduler.afterActivity()
        notifier.dismissWindows()
    }

    private func exportCSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = CSVExport.suggestedFilename()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try CSVExport.text(records: store.records).write(to: url, atomically: true, encoding: .utf8)
            exportFailed = false
        } catch {
            exportFailed = true
        }
    }

    private func pickSoundFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = t("Pick an audio file for the reminder sound.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        soundImportFailed = !notifier.importSound(from: url)
    }

    private func timeBinding(_ keyPath: WritableKeyPath<AppSettings, Int>) -> Binding<Date> {
        Binding(
            get: { minutesToDate(store.settings[keyPath: keyPath]) },
            set: { store.settings[keyPath: keyPath] = minutesFromDate($0) }
        )
    }

    private func timeBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: { minutesToDate(minutes.wrappedValue) },
            set: { minutes.wrappedValue = minutesFromDate($0) }
        )
    }

    private func minutesToDate(_ minutes: Int) -> Date {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: Date())
        return calendar.date(byAdding: .minute, value: minutes, to: start) ?? Date()
    }

    private func minutesFromDate(_ date: Date) -> Int {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }
}

// MARK: - 喝水总结

struct SummarySheet: View {
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(t("Drinking summary"))
                    .font(.headline)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .keyboardShortcut(.cancelAction)
            }

            ScrollView {
                Text(text)
                    .font(.callout)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                } label: {
                    Label(t("Copy"), systemImage: "doc.on.doc")
                }
                Spacer()
                Button(t("Close")) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 340, height: 300)
    }
}

// MARK: - 编辑饮水记录

/// 改一条已有记录的时间与水量。取消、关闭窗口都不碰原记录；
/// 只有合法水量下点「保存」才会写回 Store。
struct RecordEditSheet: View {
    let record: DrinkRecord
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var date: Date
    @State private var amountText: String

    init(record: DrinkRecord) {
        self.record = record
        _date = State(initialValue: record.date)
        _amountText = State(initialValue: String(record.ml))
    }

    private var amount: Int? {
        RecordEdit.amount(from: amountText)
    }

    private var amountStepper: Binding<Int> {
        Binding(
            get: { amount ?? record.ml },
            set: { amountText = String($0) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(t("Edit record"))
                    .font(.headline)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .keyboardShortcut(.cancelAction)
            }

            HStack {
                Text(t("Date and time"))
                Spacer()
                DatePicker("", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .datePickerStyle(.field)
            }

            HStack(spacing: 8) {
                Text(t("Amount"))
                TextField("", text: $amountText)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 70)
                Text("ml")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Stepper("", value: amountStepper, in: RecordEdit.allowedML, step: 50)
                    .labelsHidden()
                Spacer()
            }

            if amount == nil {
                Text(t("Enter an amount between 1 and 5000 ml."))
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button(t("Cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(t("Save")) { save() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .disabled(amount == nil)
            }
        }
        .padding(18)
        .frame(width: 340)
    }

    private func save() {
        guard let amount, store.updateRecord(record.id, date: date, ml: amount) else { return }
        dismiss()
    }
}

// MARK: - 设置分组卡片

struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }
}

// MARK: - 登录启动行

struct LaunchAtLoginRow: View {
    @State private var isOn: Bool = LaunchAtLogin.isEnabled
    @State private var needsApproval: Bool = LaunchAtLogin.needsApproval
    @State private var error: String?

    var body: some View {
        Toggle(t("Start when I log in"), isOn: Binding(
            get: { isOn },
            set: { set($0) }
        ))

        if needsApproval {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                Text(t("macOS is asking for approval. Open Login Items and flip the switch on."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(t("Open Settings")) { LaunchAtLogin.openSystemSettings() }
                    .buttonStyle(.link)
                    .font(.caption2)
            }
        } else if let error {
            Text(error)
                .font(.caption2)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }

        if !LaunchAtLogin.isSupported {
            Text(t("Not available when running from the source build. Please use the .app."))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func set(_ newValue: Bool) {
        guard LaunchAtLogin.isSupported else {
            isOn = false
            return
        }
        if let reason = LaunchAtLogin.set(newValue) {
            error = reason
            isOn = LaunchAtLogin.isEnabled
            needsApproval = LaunchAtLogin.needsApproval
        } else {
            isOn = LaunchAtLogin.isEnabled
            needsApproval = LaunchAtLogin.needsApproval
            error = nil
        }
    }
}

