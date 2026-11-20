import Charts
import SwiftUI
import SwiftData

struct ReviewDashboardView: View {
    private enum Panel: String, Identifiable {
        case deviation = "任务偏差明细"
        case completion = "任务完成情况"
        var id: Self { self }
    }

    @ScaledMetric(relativeTo: .subheadline) private var periodSegmentWidth = 52.0
    @Query private var tasks: [TaskRecord]
    @Query private var sessions: [WorkSession]
    @Query private var reviews: [TaskReview]
    @State private var mode = 0
    @State private var selectedDay: Date?
    @State private var selectedWeek: Date?
    @State private var choosingDate = false
    @State private var panel: Panel?
    @State private var completedTab = true
    @State private var reviewTask: TaskRecord?
    @State private var detailTask: TaskRecord?

    private let linkColor = Color(red: 0.33, green: 0.23, blue: 0.67)
    private var weekly: Bool { mode == 1 }
    private var selection: Binding<Date> {
        Binding {
            (weekly ? selectedWeek : selectedDay) ?? .now
        } set: {
            if weekly { selectedWeek = $0 } else { selectedDay = $0 }
            choosingDate = false
        }
    }

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 15)) { timeline in
                let stats = summary(at: timeline.date)
                ScrollView {
                    VStack(spacing: 12) {
                        dateControls(stats.comparison)
                        if weekly {
                            ReviewWeeklyAnalysis(trend: ReviewStatistics.weekTrend(
                                containing: selectedWeek ?? timeline.date, tasks: tasks,
                                sessions: sessions, now: timeline.date
                            ))
                        } else {
                            module("整体执行情况", panel: .deviation) { execution(stats.comparison) }
                            module("任务完成情况", panel: .completion, link: "详情") { completion(stats) }
                            JournalCard {
                                VStack(alignment: .leading, spacing: 14) {
                                    Text("各任务时间分布").journalFont(.sectionTitle)
                                        .accessibilityAddTraits(.isHeader)
                                    ReviewDailyDistribution(stats: stats, tasks: tasks, sessions: sessions, now: timeline.date)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Color.clear.frame(height: 96)
                }
            }
            .journalPage()
            .journalNavigationTitle("复盘")
            .toolbar {
                let item = ToolbarItem(placement: .topBarTrailing) {
                    periodSwitch
                }
                if #available(iOS 26, *) {
                    item.sharedBackgroundVisibility(.hidden)
                } else {
                    item
                }
            }
            .sheet(item: $panel) { details($0) }
        }
    }

    private var periodSwitch: some View {
        HStack(spacing: 0) {
            periodButton("今天", value: 0, identifier: "reviewPeriodToday")
            periodButton("周", value: 1, identifier: "reviewPeriodWeek")
        }
        .background {
            Capsule().fill(JournalTheme.softAccent).frame(height: 36)
        }
        .buttonStyle(.plain)
        .transaction { $0.disablesAnimations = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("复盘周期")
    }

    private func periodButton(_ title: String, value: Int, identifier: String) -> some View {
        let selected = mode == value
        return Button {
            mode = value
        } label: {
            Text(title)
                .font(.subheadline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(selected ? JournalTheme.ink : linkColor)
                .frame(width: min(periodSegmentWidth, 76), height: 44)
                .background {
                    if selected {
                        Capsule().fill(JournalTheme.surface).frame(height: 36)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private func summary(at now: Date) -> ReviewDashboardSummary {
        ReviewStatistics.dashboard(
            containing: (weekly ? selectedWeek : selectedDay) ?? now, weekly: weekly,
            tasks: tasks, sessions: sessions, reviews: reviews, now: now
        )
    }
    private func dateControls(_ stats: WeekSummary) -> some View {
        let start = stats.start.formatted(weekly ? .dateTime.month().day() : .dateTime.year().month().day().weekday())
        let end = stats.end.addingTimeInterval(-1).formatted(.dateTime.month().day())
        return HStack {
            dateStep(-1)
            Spacer(minLength: 0)
            Button {
                choosingDate = true
            } label: {
                Label(weekly ? "\(start) – \(end)" : start, systemImage: "calendar")
                    .font(.subheadline)
                    .foregroundStyle(linkColor)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 44)
            }
            .accessibilityHint(weekly ? "选择所在周" : "选择日期")
            .popover(isPresented: $choosingDate) {
                VStack {
                    DatePicker(weekly ? "选择所在周" : "选择日期", selection: selection, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                    Button(weekly ? "回到本周" : "回到今天") {
                        if weekly { selectedWeek = nil } else { selectedDay = nil }
                        choosingDate = false
                    }
                }
                .padding(12)
                .presentationCompactAdaptation(.popover)
            }
            Spacer(minLength: 0)
            dateStep(1)
        }
    }

    private func dateStep(_ offset: Int) -> some View {
        Button {
            let unit: Calendar.Component = weekly ? .weekOfYear : .day
            let date = selection.wrappedValue
            selection.wrappedValue = Calendar.current.date(byAdding: unit, value: offset, to: date) ?? date
        } label: {
            Image(systemName: offset < 0 ? "chevron.left" : "chevron.right")
                .foregroundStyle(linkColor)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("\(offset < 0 ? "上一" : "下一")\(weekly ? "周" : "天")")
    }

    private func module<Content: View>(
        _ name: String, panel destination: Panel, link: String? = nil, @ViewBuilder content: () -> Content
    ) -> some View {
        JournalCard {
            VStack(alignment: .leading, spacing: 8) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(name).journalFont(.sectionTitle).fixedSize()
                        Spacer(minLength: 8)
                        panelButton(destination, title: link).fixedSize()
                    }
                    VStack(alignment: .leading) {
                        Text(name).journalFont(.sectionTitle)
                        panelButton(destination, title: link).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                content()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
            .padding(.top, 2)
        }
    }

    private func panelButton(_ destination: Panel, title: String?) -> some View {
        Button {
            completedTab = true
            panel = destination
        } label: {
            Text(title ?? destination.rawValue)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(linkColor)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(destination.rawValue)
    }

    private func execution(_ stats: WeekSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            let estimate = JournalFormat.minutes(stats.estimatedSeconds)
            let actual = JournalFormat.minutes(stats.actualSeconds)
            let deviation = stats.count > 0 ? JournalFormat.signed(stats.deviationSeconds) : "暂无数据"
            let rate = signedPercent(stats.deviationRate)
            ViewThatFits(in: .horizontal) {
                VStack(spacing: 8) {
                    HStack {
                        metric("预计耗时", estimate)
                        metric("实际耗时", actual)
                    }
                    HStack {
                        metric("时间偏差", deviation)
                        metric("偏差率", rate)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    metric("预计耗时", estimate)
                    metric("实际耗时", actual)
                    metric("时间偏差", deviation)
                    metric("偏差率", rate)
                }
            }
            Text("样本 \(stats.count) 项 · 按完成时间统计")
                .font(.caption).foregroundStyle(JournalTheme.ink.opacity(0.86))
        }
    }

    private func completion(_ stats: ReviewDashboardSummary) -> some View {
        let complete = metric("已完成", "\(stats.comparison.count) 项")
        let incomplete = metric("未完成", "\(stats.unfinished.count) 项")
        let rate = metric("完成率", percent(stats.completionRate))
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .top) {
                complete
                incomplete
                rate
            }
            VStack(alignment: .leading, spacing: 8) {
                complete
                incomplete
                rate
            }
        }
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(JournalTheme.ink.opacity(0.86))
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func details(_ destination: Panel) -> some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 15)) { timeline in
                let stats = summary(at: timeline.date)
                VStack(spacing: 0) {
                    if destination == .completion {
                        HStack(spacing: 24) {
                            completionTab("已完成", count: stats.comparison.count, selected: true)
                            completionTab("未完成", count: stats.unfinished.count, selected: false)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 20)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            if destination == .deviation {
                                deviationDetails(stats.comparison)
                            } else {
                                completionDetails(stats)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                    }
                }
            }
            .journalPage()
            .journalNavigationTitle(destination.rawValue)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("关闭") { panel = nil } }
            }
            .sheet(item: $reviewTask) { ReviewEditorView(task: $0) }
            .sheet(item: $detailTask) { TaskDetailView(task: $0) }
        }
    }

    private func completionTab(_ title: String, count: Int, selected: Bool) -> some View {
        Button { completedTab = selected } label: {
            HStack(spacing: 7) {
                Text(title).font(.subheadline.weight(completedTab == selected ? .semibold : .regular))
                Text("\(count)").font(.caption)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(JournalTheme.softAccent, in: RoundedRectangle(cornerRadius: 5))
            }
            .foregroundStyle(completedTab == selected ? linkColor : JournalTheme.muted)
            .frame(minHeight: 44)
            .overlay(alignment: .bottom) {
                if completedTab == selected { Rectangle().fill(JournalTheme.accent).frame(height: 2) }
            }
        }
        .accessibilityLabel("\(title) \(count)")
        .accessibilityAddTraits(completedTab == selected ? .isSelected : [])
    }

    @ViewBuilder
    private func deviationDetails(_ stats: WeekSummary) -> some View {
        Text("样本 \(stats.count) 项 · 按实际完成时间归属")
            .font(.caption).foregroundStyle(JournalTheme.muted)
        if stats.completedTasks.isEmpty {
            Text("该周期暂无已完成任务。").font(.subheadline)
        }
        ForEach(stats.completedTasks, id: \.id) { task in
            completedTaskCard(task)
        }
    }

    private func completionDetails(_ stats: ReviewDashboardSummary) -> some View {
        let list = completedTab ? stats.comparison.completedTasks : stats.unfinished
        return VStack(alignment: .leading, spacing: 12) {
            if list.isEmpty {
                Text(completedTab ? "还没有已完成任务" : "这段时间没有未完成任务")
                    .journalFont(.sectionTitle)
                Text(completedTab ? "完成任务后，会在这里汇总。" : stats.comparison.count > 0 ? "本周期纳入统计的任务均已完成。" : "有计划或实际记录的任务会显示在这里。")
                    .font(.subheadline).foregroundStyle(JournalTheme.muted)
            }
            ForEach(list, id: \.id) { task in
                Button { detailTask = task } label: {
                    JournalCard {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(task.title).font(.subheadline)
                                Text("预计 \(task.estimatedMinutes) 分钟 · \(task.status.label)")
                                    .font(.caption).foregroundStyle(JournalTheme.muted)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right").font(.caption)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(14)
                    }
                }.buttonStyle(.plain)
            }
            Text(completedTab
                 ? "按实际完成日期归属。"
                 : "按计划开始日期归属，无计划开始时使用创建日期；当天已有计时的未完成任务也计入。已放弃任务排除。")
                .font(.caption).foregroundStyle(JournalTheme.muted)
        }
    }

    private func completedTaskCard(_ task: TaskRecord) -> some View {
        let metrics = TimeMetrics.forTask(task, sessions: sessions)
        let review = reviews.first { $0.taskID == task.id }
        let reasons = review?.reasonCodes ?? []
        let deviation = metrics.effortDeviationSeconds ?? 0
        return JournalCard {
            VStack(alignment: .leading, spacing: 8) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        deviationValue(deviation)
                        Text(signedPercent(metrics.effortDeviationRate)).font(.subheadline.weight(.semibold))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        deviationValue(deviation)
                        Text(signedPercent(metrics.effortDeviationRate)).font(.subheadline.weight(.semibold))
                    }
                }
                Text(task.title).font(.subheadline)
                Text("预计 \(task.estimatedMinutes) 分钟 · 实际 \(JournalFormat.minutes(metrics.actualWorkSeconds))")
                    .font(.caption).foregroundStyle(JournalTheme.muted)
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        if !reasons.isEmpty {
                            Text("记录原因 · \(reasons.map(ReviewReason.title).joined(separator: "、"))")
                                .font(.caption).fixedSize(horizontal: false, vertical: true)
                            reasonButton("修改原因", task: task)
                        } else if review?.isRecorded == true {
                            Text(review?.note ?? "").font(.caption)
                            reasonButton(metrics.hasEffortDeviation ? "修改原因" : "修改备注", task: task)
                        } else if metrics.hasEffortDeviation {
                            reasonButton("补充原因", task: task)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button { detailTask = task } label: {
                        Text("任务详情").font(.caption).foregroundStyle(linkColor)
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }.fixedSize()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(17)
        }
    }

    private func deviationValue(_ value: TimeInterval) -> some View {
        Text(JournalFormat.signed(value)).font(.title2.bold()).monospacedDigit()
    }

    private func reasonButton(_ title: String, task: TaskRecord) -> some View {
        Button { reviewTask = task } label: {
            Text(title).font(.caption).foregroundStyle(linkColor)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
    }

    private func signedPercent(_ value: Double?) -> String {
        guard let value else { return "暂无数据" }
        return (value > 0 ? "+" : "") + value.formatted(.percent.precision(.fractionLength(0...1)))
    }

    private func percent(_ value: Double?) -> String {
        value?.formatted(.percent.precision(.fractionLength(0...1))) ?? "暂无数据"
    }
}

private struct ReviewDailyDistribution: View {
    let stats: ReviewDashboardSummary
    let tasks: [TaskRecord]
    let sessions: [WorkSession]
    let now: Date
    @State private var selectedID: String?
    private let colors: [Color] = [JournalTheme.accent, .teal, .orange, .pink, .indigo, .mint, .brown]

    private var items: [ReviewDashboardSummary.Allocation] {
        stats.allocations.sorted { firstStart($0.id) < firstStart($1.id) }
    }
    private var selected: ReviewDashboardSummary.Allocation? {
        items.first { $0.id.uuidString == selectedID } ?? items.first
    }

    var body: some View {
        if let selected {
            let task = tasks.first { $0.id == selected.id }
            VStack(alignment: .leading, spacing: 12) {
                Text(selected.title).font(.subheadline)
                HStack(alignment: .top) {
                    value("预计时长", "\(task?.estimatedMinutes ?? 0) 分钟")
                    value(task?.status == .completed ? "实际时长" : "已投入", JournalFormat.minutes(selected.seconds))
                    value("偏差率", deviation(task))
                }
                Chart {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        BarMark(x: .value("任务", item.id.uuidString), y: .value("分钟", item.seconds / 60), width: 24)
                            .foregroundStyle(colors[index % colors.count].opacity(item.id == selected.id ? 1 : 0.45))
                            .annotation(position: .top) {
                                if item.id == selected.id {
                                    Text(JournalFormat.minutes(item.seconds)).font(.caption2)
                                }
                            }
                    }
                }
                .chartXSelection(value: $selectedID)
                .chartGesture { proxy in
                    SpatialTapGesture().onEnded { proxy.selectXValue(at: $0.location.x) }
                }
                .chartXAxis {
                    AxisMarks { axis in
                        AxisValueLabel {
                            if let id = axis.as(String.self), let uuid = UUID(uuidString: id) {
                                Text(firstStart(uuid), format: .dateTime.hour().minute()).font(.caption2)
                            }
                        }
                    }
                }
                .frame(height: 150)
                .accessibilityIdentifier("dailyDistributionChart")
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    Button {
                        selectedID = item.id.uuidString
                    } label: {
                        HStack(spacing: 7) {
                            Circle().fill(colors[index % colors.count]).frame(width: 7, height: 7)
                            Text(item.title).font(.caption).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            Text(JournalFormat.minutes(item.seconds)).font(.caption)
                        }
                        .frame(minHeight: 34)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(item.id == selected.id ? .isSelected : [])
                }
                Text("柱形按当天工作时段计算，偏差率按整项已完成任务计算。")
                    .font(.caption2).foregroundStyle(JournalTheme.muted)
                if task?.status != .completed {
                    Text("任务尚未完成，偏差率在完成后计算。").font(.caption).foregroundStyle(JournalTheme.muted)
                }
            }
        } else {
            Text("暂无工作时段").font(.subheadline).foregroundStyle(JournalTheme.ink.opacity(0.86))
        }
    }

    private func firstStart(_ id: UUID) -> Date {
        stats.slices.first { $0.taskID == id }?.start ?? .distantPast
    }

    private func deviation(_ task: TaskRecord?) -> String {
        guard let task, task.status == .completed, task.estimatedMinutes > 0 else { return "—" }
        let metrics = TimeMetrics.forTask(task, sessions: sessions, now: now)
        guard let rate = metrics.effortDeviationRate else { return "—" }
        return (rate > 0 ? "+" : "") + rate.formatted(.percent.precision(.fractionLength(0...1)))
    }

    private func value(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(JournalTheme.muted)
            Text(text).font(.caption.weight(.semibold)).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ReviewWeeklyAnalysis: View {
    let trend: ReviewWeekTrend
    private struct TimeNode: Equatable {
        let date: Date
        let deviation: Bool
    }

    @State private var selectedNode: TimeNode?
    @State private var tooltipSize = CGSize(width: 200, height: 54)
    private let orange = Color(red: 179 / 255, green: 123 / 255, blue: 61 / 255)
    private var calendar: Calendar { .current }
    private var dates: [Date] { trend.days.map { middle($0.date) } }
    private var countCeiling: Int {
        max(2, Int(ceil(Double(trend.days.map { max($0.completedTasks.count, $0.unfinishedTasks.count) }.max() ?? 0) / 2)) * 2)
    }
    private var minuteCeiling: Double {
        max(60, ceil((trend.days.compactMap(\.investedSeconds).max() ?? 0) / 3600) * 60)
    }
    private var rateCeiling: Double {
        max(0.1, ceil((trend.days.compactMap(\.deviationRate).map(abs).max() ?? 0) * 10) / 10)
    }

    var body: some View {
        VStack(spacing: 12) {
            JournalCard {
                VStack(alignment: .leading, spacing: 14) {
                    Text("任务分析").journalFont(.sectionTitle).accessibilityAddTraits(.isHeader)
                    HStack(alignment: .top, spacing: 16) {
                        if trend.completedCount > 0 { countTotal("本周累计完成", trend.completedCount) }
                        if trend.unfinishedCount > 0 { countTotal("本周未完成", trend.unfinishedCount) }
                    }
                    HStack(spacing: 20) {
                        countKey("已完成数", opacity: 1)
                        countKey("未完成数", opacity: 0.4)
                    }
                    if trend.completedCount + trend.unfinishedCount == 0 {
                        Text("本周暂无任务记录").font(.subheadline).foregroundStyle(JournalTheme.muted)
                    }
                    countChart
                    Text("未完成按计划日期归属，已完成按完成日期归属；柱高表示任务数。")
                        .font(.caption2).foregroundStyle(JournalTheme.muted)
                }.padding(16)
            }
            JournalCard {
                VStack(alignment: .leading, spacing: 14) {
                    Text("时间分析").journalFont(.sectionTitle).accessibilityAddTraits(.isHeader)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("本周总投入").font(.caption).foregroundStyle(JournalTheme.muted)
                        Text(hours(trend.investedSeconds)).font(.title2.weight(.semibold)).monospacedDigit()
                            .accessibilityIdentifier("weeklyInvestment")
                    }
                    HStack(spacing: 16) {
                        lineKey("总时长 · 左轴", color: JournalTheme.accent, dashed: false)
                        lineKey("整体时间偏差率 · 右轴", color: orange, dashed: true)
                    }
                    timeChart
                    Text("总时长按工作发生日统计。偏差率按当日完成任务的整项工时计算，使用（实际 − 预计）÷ 预计。")
                        .font(.caption2).foregroundStyle(JournalTheme.muted)
                }.padding(16)
            }
        }
        .onChange(of: trend.days.first?.date) { _, _ in selectedNode = nil }
    }

    private var countChart: some View {
        Chart {
            ForEach(trend.days) { day in
                if !day.completedTasks.isEmpty { countMark(day, completed: true) }
                if !day.unfinishedTasks.isEmpty { countMark(day, completed: false) }
            }
        }
        .chartXScale(domain: chartInterval)
        .chartYScale(domain: 0...countCeiling)
        .chartXAxis {
            AxisMarks(values: dates) { axis in
                AxisValueLabel {
                    if let date = axis.as(Date.self) { Text("\(calendar.component(.day, from: date))").font(.caption2) }
                }
            }
        }
        .chartYAxis { AxisMarks(position: .leading, values: [0, countCeiling / 2, countCeiling]) }
        .chartYAxisLabel("项", position: .leading)
        .frame(height: 145)
        .accessibilityIdentifier("weeklyTaskChart")
        .accessibilityRepresentation {
            VStack {
                ForEach(trend.days) { day in
                    if !day.completedTasks.isEmpty {
                        Text("\(day.date.formatted(.dateTime.month().day())) 已完成 \(day.completedTasks.count) 项")
                    }
                    if !day.unfinishedTasks.isEmpty {
                        Text("\(day.date.formatted(.dateTime.month().day())) 未完成 \(day.unfinishedTasks.count) 项")
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("weeklyTaskChart")
        }
    }

    private func countMark(_ day: ReviewWeekDay, completed: Bool) -> some ChartContent {
        let count = completed ? day.completedTasks.count : day.unfinishedTasks.count
        return BarMark(
            x: .value("日期", markDate(day.date, completed: completed)),
            y: .value("任务数量", count), width: 9
        )
        .foregroundStyle(JournalTheme.accent.opacity(completed ? 1 : 0.4))
        .accessibilityLabel("\(day.date.formatted(.dateTime.month().day())) \(completed ? "已完成" : "未完成")")
        .accessibilityValue("\(count) 项")
    }

    private var timeChart: some View {
        Chart {
            ForEach(Array(trend.days.enumerated()), id: \.element.id) { index, day in
                if let seconds = day.investedSeconds {
                    LineMark(x: .value("日期", middle(day.date)), y: .value("分钟", seconds / 60), series: .value("系列", "总时长"))
                        .foregroundStyle(JournalTheme.accent).lineStyle(StrokeStyle(lineWidth: 2))
                    timePoint(day, deviation: false)
                }
                if let rate = day.deviationRate {
                    LineMark(
                        x: .value("日期", middle(day.date)), y: .value("偏差率", normalized(rate)),
                        series: .value("系列", "偏差率\(rateSegment(index))")
                    )
                    .foregroundStyle(orange).lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    timePoint(day, deviation: true)
                }
            }
        }
        .chartXScale(domain: chartInterval)
        .chartYScale(domain: 0...minuteCeiling)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let anchor = proxy.plotFrame {
                    let plotFrame = geometry[anchor]
                    ZStack(alignment: .topLeading) {
                        Color.clear.contentShape(Rectangle())
                            .onTapGesture { selectedNode = nil }
                        ForEach(trend.days) { day in
                            timeNodeButton(day, deviation: false, proxy: proxy, plotFrame: plotFrame)
                            timeNodeButton(day, deviation: true, proxy: proxy, plotFrame: plotFrame)
                        }
                        if let selectedNode,
                           let day = trend.days.first(where: { $0.date == selectedNode.date }),
                           let point = nodePosition(day, deviation: selectedNode.deviation, proxy: proxy, plotFrame: plotFrame) {
                            timeTooltip(day)
                                .onGeometryChange(for: CGSize.self) { $0.size } action: { tooltipSize = $0 }
                                .position(
                                    x: max(tooltipSize.width / 2, min(geometry.size.width - tooltipSize.width / 2, point.x)),
                                    y: point.y - 8 - tooltipSize.height / 2
                                )
                                .allowsHitTesting(false)
                                .zIndex(2)
                        }
                    }
                }
            }
        }
        .chartYAxisLabel(position: .leading, alignment: .top) {
            Text("总时长（分钟）").font(.caption2).foregroundStyle(JournalTheme.accent)
                .accessibilityIdentifier("weeklyDurationAxisTitle")
        }
        .chartYAxisLabel(position: .trailing, alignment: .top) {
            Text("整体时间偏差率").font(.caption2).foregroundStyle(orange)
                .accessibilityIdentifier("weeklyDeviationAxisTitle")
        }
        .chartXAxis {
            AxisMarks(values: dates) { axis in
                AxisValueLabel {
                    if let date = axis.as(Date.self) { Text("\(calendar.component(.day, from: date))").font(.caption2) }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, minuteCeiling / 2, minuteCeiling])
            AxisMarks(position: .trailing, values: [0, minuteCeiling / 2, minuteCeiling]) { axis in
                AxisValueLabel {
                    if let value = axis.as(Double.self) {
                        Text(percent((value / minuteCeiling * 2 - 1) * rateCeiling)).foregroundStyle(orange).font(.caption2)
                    }
                }
            }
        }
        .frame(height: 160)
        .accessibilityElement(children: .contain)
    }

    private var chartInterval: ClosedRange<Date> {
        let start = trend.days.first?.date ?? .now
        return start...(calendar.date(byAdding: .day, value: 7, to: start)!)
    }

    private func timePoint(_ day: ReviewWeekDay, deviation: Bool) -> some ChartContent {
        let value = deviation ? normalized(day.deviationRate ?? 0) : (day.investedSeconds ?? 0) / 60
        return PointMark(x: .value("日期", middle(day.date)), y: .value("数值", value))
            .foregroundStyle(deviation ? orange : JournalTheme.accent)
            .symbolSize(22)

    }

    private func timeTooltip(_ day: ReviewWeekDay) -> some View {
        VStack(spacing: 5) {
            HStack(spacing: 12) {
                Text("总时长")
                Spacer(minLength: 0)
                Text(JournalFormat.minutes(day.investedSeconds ?? 0)).fontWeight(.semibold)
            }.foregroundStyle(JournalTheme.accent)
            HStack(spacing: 12) {
                Text("整体时间偏差率")
                Spacer(minLength: 0)
                Text(percent(day.deviationRate)).fontWeight(.semibold)
            }.foregroundStyle(orange)
        }
        .font(.caption2)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 180)
        .padding(10)
        .background(JournalTheme.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(JournalTheme.divider))
        .shadow(color: JournalTheme.ink.opacity(0.12), radius: 5, y: 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("weeklyTimeTooltip")
    }

    @ViewBuilder
    private func timeNodeButton(_ day: ReviewWeekDay, deviation: Bool, proxy: ChartProxy, plotFrame: CGRect) -> some View {
        if let point = nodePosition(day, deviation: deviation, proxy: proxy, plotFrame: plotFrame) {
            Button {
                selectedNode = TimeNode(date: day.date, deviation: deviation)
            } label: {
                Color.clear.frame(width: 44, height: 44).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .position(point)
            .accessibilityLabel("\(day.date.formatted(.dateTime.month().day())) \(deviation ? "整体时间偏差率" : "总时长")")
            .accessibilityValue(deviation ? percent(day.deviationRate) : JournalFormat.minutes(day.investedSeconds ?? 0))
            .accessibilityIdentifier("weekly-node-\(deviation ? "rate" : "duration")-\(calendar.component(.weekday, from: day.date))")
        }
    }

    private func nodePosition(_ day: ReviewWeekDay, deviation: Bool, proxy: ChartProxy, plotFrame: CGRect) -> CGPoint? {
        let value = deviation ? day.deviationRate.map(normalized) : day.investedSeconds.map { $0 / 60 }
        guard let value, let x = proxy.position(forX: middle(day.date)), let y = proxy.position(forY: value) else { return nil }
        return CGPoint(x: plotFrame.minX + x, y: plotFrame.minY + y)
    }

    private func countTotal(_ title: String, _ count: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(JournalTheme.muted)
            Text("\(count) 项").font(.title2.weight(.semibold)).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func countKey(_ title: String, opacity: Double) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(JournalTheme.accent.opacity(opacity)).frame(width: 8, height: 8)
            Text(title).font(.caption2)
        }
    }

    private func lineKey(_ title: String, color: Color, dashed: Bool) -> some View {
        HStack(spacing: 5) {
            Path { path in path.move(to: .zero); path.addLine(to: CGPoint(x: 16, y: 0)) }
                .stroke(color, style: StrokeStyle(lineWidth: 2, dash: dashed ? [4, 3] : []))
                .frame(width: 16, height: 2)
            Text(title).font(.caption2)
        }.foregroundStyle(color)
    }

    private func rateSegment(_ index: Int) -> Int {
        trend.days.prefix(index + 1).filter { $0.deviationRate == nil }.count
    }

    private func normalized(_ rate: Double) -> Double {
        (rate / rateCeiling + 1) * minuteCeiling / 2
    }

    private func middle(_ date: Date) -> Date {
        calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date)!
    }

    private func markDate(_ date: Date, completed: Bool) -> Date {
        calendar.date(bySettingHour: completed ? 8 : 16, minute: 0, second: 0, of: date)!
    }

    private func percent(_ value: Double?) -> String {
        guard let value else { return "—" }
        return (value > 0 ? "+" : "") + value.formatted(.percent.precision(.fractionLength(0...1)))
    }

    private func hours(_ seconds: TimeInterval) -> String {
        if seconds > 0 && seconds < 60 { return "0小时少于1分钟" }
        let minutes = Int(seconds / 60)
        return "\(minutes / 60)小时\(minutes % 60)分钟"
    }
}
