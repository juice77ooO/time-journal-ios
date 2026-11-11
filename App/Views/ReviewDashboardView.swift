import SwiftUI
import SwiftData

struct ReviewDashboardView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var tasks: [TaskRecord]
    @Query private var sessions: [WorkSession]
    @Query private var reviews: [TaskReview]

    @State private var mode = 0
    @State private var selectedDay = Date()
    @State private var selectedWeek = Date()
    @State private var editingSlice: DaySlice?
    @State private var reviewTask: TaskRecord?
    @State private var detailTask: TaskRecord?

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 30)) { timeline in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Picker("复盘粒度", selection: $mode) {
                            Text("日").tag(0)
                            Text("周").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .journalSegmentColors(selection: mode)
                        if mode == 0 { dayContent(now: timeline.date) }
                        else { weekContent(now: timeline.date) }
                    }
                    .padding(20)
                    .padding(.bottom, 24)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Color.clear.frame(height: 96)
                }
            }
            .journalPage()
            .journalNavigationTitle("复盘")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if mode == 0 { selectedDay = .now }
                        else { selectedWeek = .now }
                    } label: {
                        if dynamicTypeSize.isAccessibilitySize {
                            Image(systemName: "calendar")
                        } else {
                            Text(mode == 0 ? "今天" : "本周")
                        }
                    }
                    .accessibilityLabel(mode == 0 ? "回到今天" : "回到本周")
                }
            }
            .sheet(item: $editingSlice) { slice in
                if let task = tasks.first(where: { $0.id == slice.taskID }),
                   let session = sessions.first(where: { $0.id == slice.sessionID }) {
                    SessionEditorView(task: task, session: session)
                }
            }
            .sheet(item: $reviewTask) { ReviewEditorView(task: $0) }
            .sheet(item: $detailTask) { TaskDetailView(task: $0) }
        }
    }

    private func dayContent(now: Date) -> some View {
        let summary = ReviewStatistics.day(containing: selectedDay, tasks: tasks, sessions: sessions, now: now)
        return VStack(alignment: .leading, spacing: 20) {
            dateControls(selection: $selectedDay, unit: .day, range: summary.start...summary.end.addingTimeInterval(-1), label: "选择日期")
            JournalCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("当天实际投入").journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                    Text(JournalFormat.minutes(summary.investedSeconds))
                        .journalFont(.pageTitle).monospacedDigit().foregroundStyle(JournalTheme.ink)
                    Text("按当天工作时段计算，非整项任务工时。")
                        .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(22)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("实际时间线").journalFont(.sectionTitle).foregroundStyle(JournalTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                if summary.slices.isEmpty {
                    emptyCard("当天无工作时段", detail: "当天尚未计时或补记。")
                } else {
                    ForEach(Array(summary.slices.enumerated()), id: \.element.id) { index, slice in
                        if index > 0 {
                            let previous = summary.slices[index - 1]
                            if slice.start > previous.end {
                                Text("\(previous.end.formatted(date: .omitted, time: .shortened))—\(slice.start.formatted(date: .omitted, time: .shortened)) 无工作记录")
                                    .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                                    .padding(.leading, 18)
                            }
                        }
                        Button { editingSlice = slice } label: {
                            JournalCard {
                                HStack(alignment: .top, spacing: 12) {
                                    RoundedRectangle(cornerRadius: 2).fill(JournalTheme.accent)
                                        .frame(width: 4)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text("\(slice.start.formatted(date: .omitted, time: .shortened))—\(slice.end.formatted(date: .omitted, time: .shortened))")
                                            .journalFont(.auxiliary).monospacedDigit()
                                        Text(slice.taskTitle).journalFont(.taskName)
                                        Text("\(slice.isRunning ? "计时中 · " : "")\(slice.taskStatus.label) · 本段 \(JournalFormat.minutes(slice.seconds))")
                                            .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").journalFont(.auxiliary)
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("day-session-\(slice.sessionID.uuidString)")
                        .accessibilityHint("查看并修正这条原始工作时段")
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("当天完成的任务").journalFont(.sectionTitle).foregroundStyle(JournalTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                if !summary.completedTasks.isEmpty {
                    Text("以下偏差按整项任务计算，与上方当天投入不同。")
                        .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                }
                if summary.completedTasks.isEmpty {
                    emptyCard("当天无完成任务", detail: "未完成任务仍见于时间线。")
                } else {
                    ForEach(sortedCompleted(summary.completedTasks), id: \.id) { task in
                        completedTaskCard(task)
                    }
                }
            }
        }
    }

    private func weekContent(now: Date) -> some View {
        let summary = ReviewStatistics.week(containing: selectedWeek, tasks: tasks, sessions: sessions, reviews: reviews, now: now)
        return VStack(alignment: .leading, spacing: 20) {
            dateControls(selection: $selectedWeek, unit: .weekOfYear, range: summary.start...summary.end.addingTimeInterval(-1), label: "选择所在周")
            JournalCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text("本周已完成 \(summary.count) 项任务")
                        .journalFont(.sectionTitle).foregroundStyle(JournalTheme.ink)
                    Text("\(summary.start.formatted(date: .abbreviated, time: .omitted))—\(summary.end.addingTimeInterval(-1).formatted(date: .abbreviated, time: .omitted))")
                        .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                    if summary.count == 0 {
                        Text("暂无完成任务，偏差率暂无数据。")
                            .foregroundStyle(JournalTheme.muted)
                    } else {
                        weekValue("预计有效工时合计", JournalFormat.minutes(summary.estimatedSeconds))
                        weekValue("实际有效工时合计", JournalFormat.minutes(summary.actualSeconds))
                        weekValue("总工时偏差", "\(JournalFormat.signed(summary.deviationSeconds)) · \(summary.deviationRate?.formatted(.percent.precision(.fractionLength(1))) ?? "暂无数据")")
                        weekValue("低估／高估任务", "\(summary.underestimatedCount)／\(summary.overestimatedCount) 项")
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
            }
            if summary.count > 0 {
                JournalCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("用户记录的原因").journalFont(.sectionTitle)
                        Text("有标签的复盘样本 \(summary.reviewSampleCount)／\(summary.count) 项；一项可选多个原因。")
                            .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                        if summary.reasonFrequencies.isEmpty {
                            Text("本周还没有原因标签。")
                                .foregroundStyle(JournalTheme.muted)
                        } else {
                            ForEach(summary.reasonFrequencies, id: \.code) { item in
                                weekValue(ReviewReason.title(for: item.code), "\(item.count) 次")
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("完成任务来源").journalFont(.sectionTitle).foregroundStyle(JournalTheme.ink)
                    ForEach(summary.completedTasks, id: \.id) { task in
                        Button { detailTask = task } label: {
                            JournalCard {
                                HStack {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(task.title).journalFont(.taskName)
                                        Text("预计 \(task.estimatedMinutes) 分钟 · 实际 \(JournalFormat.minutes(TimeMetrics.forTask(task, sessions: sessions).actualWorkSeconds))")
                                            .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").journalFont(.auxiliary)
                                }.padding(16)
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func completedTaskCard(_ task: TaskRecord) -> some View {
        let metrics = TimeMetrics.forTask(task, sessions: sessions)
        let review = reviews.first { $0.taskID == task.id }
        let needsReason = (metrics.effortDeviationSeconds ?? 0) != 0 && review?.isRecorded != true
        return JournalCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(task.title).journalFont(.taskName).foregroundStyle(JournalTheme.ink)
                Text("预计 \(task.estimatedMinutes) 分钟 · 实际 \(JournalFormat.minutes(metrics.actualWorkSeconds)) · 偏差 \(JournalFormat.signed(metrics.effortDeviationSeconds))")
                    .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                Text(needsReason ? "未记录原因" : review?.isRecorded == true ? "已记录复盘" : "工时一致，可选备注")
                    .journalFont(.auxiliary)
                    .foregroundStyle(needsReason ? JournalTheme.accent : JournalTheme.muted)
                HStack {
                    Button(needsReason ? "补充原因" : "查看复盘") { reviewTask = task }
                        .journalFont(.sectionTitle)
                    Spacer()
                    Button("任务详情") { detailTask = task }
                        .journalFont(.auxiliary)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
        }
    }

    private func sortedCompleted(_ input: [TaskRecord]) -> [TaskRecord] {
        input.sorted { left, right in
            let l = (TimeMetrics.forTask(left, sessions: sessions).effortDeviationSeconds ?? 0) != 0 && reviews.first(where: { $0.taskID == left.id })?.isRecorded != true
            let r = (TimeMetrics.forTask(right, sessions: sessions).effortDeviationSeconds ?? 0) != 0 && reviews.first(where: { $0.taskID == right.id })?.isRecorded != true
            if l != r { return l }
            return (left.actualFinishAt ?? .distantPast) > (right.actualFinishAt ?? .distantPast)
        }
    }

    private func dateControls(selection: Binding<Date>, unit: Calendar.Component, range: ClosedRange<Date>, label: String) -> some View {
        return HStack(spacing: 8) {
                Button { selection.wrappedValue = Calendar.current.date(byAdding: unit, value: -1, to: selection.wrappedValue) ?? selection.wrappedValue } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }.accessibilityLabel("上一\(unit == .day ? "天" : "周")")
                Spacer(minLength: 0)
                DatePicker(label, selection: selection, displayedComponents: .date)
                    .labelsHidden()
                    .accessibilityLabel(label)
                Spacer(minLength: 0)
                Button { selection.wrappedValue = Calendar.current.date(byAdding: unit, value: 1, to: selection.wrappedValue) ?? selection.wrappedValue } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44)
                }.accessibilityLabel("下一\(unit == .day ? "天" : "周")")
        }
        .background(JournalTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .foregroundStyle(JournalTheme.ink)
        .accessibilityValue("\(range.lowerBound.formatted(date: .abbreviated, time: .omitted)) 至 \(range.upperBound.formatted(date: .abbreviated, time: .omitted))")
    }

    private func emptyCard(_ title: String, detail: String) -> some View {
        JournalCard {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "info.circle")
                    .foregroundStyle(JournalTheme.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).journalFont(.auxiliary)
                    Text(detail).journalFont(.auxiliary).foregroundStyle(JournalTheme.ink)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        }
    }

    private func weekValue(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).foregroundStyle(JournalTheme.muted)
            Spacer(minLength: 8)
            Text(value).foregroundStyle(JournalTheme.ink).multilineTextAlignment(.trailing)
        }.journalFont(.auxiliary)
    }
}
