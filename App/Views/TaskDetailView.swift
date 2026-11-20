import SwiftUI
import SwiftData

struct TaskDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var sessions: [WorkSession]
    @Query private var reviews: [TaskReview]

    let task: TaskRecord
    @State private var showEdit = false
    @State private var showReview = false
    @State private var showAddSession = false
    @State private var showFinishEditor = false
    @State private var selectedSession: WorkSession?
    @State private var showSwitch = false
    @State private var showAbandon = false
    @State private var showDelete = false
    @State private var errorMessage: String?

    private var ownSessions: [WorkSession] { sessions.filter { $0.taskID == task.id }.sorted { $0.startedAt < $1.startedAt } }
    private var review: TaskReview? { reviews.first { $0.taskID == task.id } }
    private var metrics: TaskMetrics { TimeMetrics.forTask(task, sessions: sessions) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    JournalCard {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(task.status.label)
                                .journalFont(.auxiliary)
                                .foregroundStyle(JournalTheme.accent)
                            Text(task.title).journalFont(.taskName).foregroundStyle(JournalTheme.ink)
                            DetailValueRow(title: "预计有效工时", value: "\(task.estimatedMinutes) 分钟")
                            DetailValueRow(title: task.status == .completed ? "实际有效工时" : "已投入", value: JournalFormat.minutes(metrics.actualWorkSeconds))
                            if task.status == .completed {
                                DetailValueRow(title: "工时偏差", value: JournalFormat.signed(metrics.effortDeviationSeconds))
                                if let rate = metrics.effortDeviationRate {
                                    DetailValueRow(title: "工时偏差率", value: rate.formatted(.percent.precision(.fractionLength(1))))
                                }
                            }
                            if metrics.hasClockAnomaly {
                                Label("检测到设备时间异常，请检查时段记录。", systemImage: "exclamationmark.triangle")
                                    .foregroundStyle(.red).journalFont(.auxiliary)
                            }
                        }.padding(20)
                    }
                    actions
                    JournalCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("计划与实际").journalFont(.sectionTitle)
                            DetailValueRow(title: "计划开始", value: JournalFormat.dateTime(task.plannedStartAt))
                            DetailValueRow(title: "实际开始", value: task.actualStartAt.map { JournalFormat.dateTime($0) } ?? "尚未开始")
                            if task.actualStartAt != nil { DetailValueRow(title: "开始偏差", value: JournalFormat.signed(metrics.startDeviationSeconds)) }
                            DetailValueRow(title: "计划完成", value: JournalFormat.dateTime(task.plannedFinishAt))
                            DetailValueRow(title: "实际完成", value: task.actualFinishAt.map { JournalFormat.dateTime($0) } ?? "尚未完成")
                            if task.status == .completed {
                                DetailValueRow(title: "完成时间偏差", value: JournalFormat.signed(metrics.finishDeviationSeconds))
                                DetailValueRow(title: "执行期间非工作时间", value: JournalFormat.minutes(metrics.nonWorkSeconds ?? 0))
                                Button("修正实际完成时间") { showFinishEditor = true }
                                    .journalFont(.auxiliary)
                            }
                        }.padding(20)
                    }
                    JournalCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("工作时段").journalFont(.sectionTitle)
                                Spacer()
                                Button("补记") { showAddSession = true }
                                    .disabled(task.status == .running)
                            }
                            if ownSessions.isEmpty {
                                Text("尚无工作时段").foregroundStyle(JournalTheme.muted)
                            } else {
                                ForEach(ownSessions, id: \.id) { session in
                                    Button { selectedSession = session } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                                                Text(session.endedAt.map { $0.formatted(date: .omitted, time: .shortened) } ?? "计时中")
                                                    .foregroundStyle(JournalTheme.muted)
                                            }
                                            Spacer()
                                            Text(session.endedAt.map { JournalFormat.minutes($0.timeIntervalSince(session.startedAt)) } ?? "计时中")
                                            Image(systemName: "chevron.right").journalFont(.auxiliary)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    if session.id != ownSessions.last?.id { Divider() }
                                }
                            }
                        }.padding(20)
                    }
                    if task.status == .completed {
                        let hasReview = review?.isRecorded == true
                        let showsReasons = metrics.hasEffortDeviation || review?.reasonCodes.isEmpty == false
                        JournalCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(showsReasons ? "偏差原因与备注" : "备注").journalFont(.sectionTitle)
                                if hasReview {
                                    Text(review?.reasonCodes.isEmpty == true ? "已记录（文字说明）" : "已记录")
                                        .foregroundStyle(JournalTheme.muted)
                                } else if showsReasons {
                                    Text("未记录原因").foregroundStyle(JournalTheme.muted)
                                }
                                if let review, !review.reasonCodes.isEmpty {
                                    Text(review.reasonCodes.map { ReviewReason.title(for: $0) }.joined(separator: " · "))
                                }
                                if let note = review?.note, !note.isEmpty { Text(note).journalFont(.auxiliary) }
                                Button(showsReasons ? "查看或修改原因" : "查看或编辑备注") { showReview = true }
                                    .buttonStyle(SecondaryCapsule())
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
                        }
                    }
                    HStack {
                        if !task.status.isFinished {
                            Button("放弃任务", role: .destructive) { showAbandon = true }
                        }
                        Spacer()
                        Button("删除任务", role: .destructive) { showDelete = true }
                    }
                    .journalFont(.auxiliary)
                    .padding(.horizontal, 8)
                }
                .padding(20)
            }
            .journalPage()
            .journalNavigationTitle("任务详情")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button("编辑") { showEdit = true } }
            }
            .sheet(isPresented: $showEdit) { TaskFormView(task: task) }
            .sheet(isPresented: $showReview) { ReviewEditorView(task: task) }
            .sheet(isPresented: $showAddSession) { SessionEditorView(task: task, session: nil) }
            .sheet(item: $selectedSession) { SessionEditorView(task: task, session: $0) }
            .sheet(isPresented: $showFinishEditor) { FinishEditorView(task: task) }
            .confirmationDialog("切换任务？", isPresented: $showSwitch) {
                Button("暂停当前任务并开始此任务") { perform { try TaskService(context: context).switchTo(task) } }
                Button("取消", role: .cancel) {}
            } message: { Text("正在计时的任务会暂停，此任务将开始计时。") }
            .confirmationDialog("放弃任务？", isPresented: $showAbandon) {
                Button("放弃并保留记录", role: .destructive) { perform { try TaskService(context: context).abandon(task) } }
                Button("取消", role: .cancel) {}
            } message: { Text("已有工作时段会保留，但这项任务不进入完成统计。") }
            .confirmationDialog("删除任务及全部记录？", isPresented: $showDelete) {
                Button("永久删除", role: .destructive) {
                    do { try TaskService(context: context).delete(task); dismiss() }
                    catch { errorMessage = error.localizedDescription }
                }
                Button("取消", role: .cancel) {}
            } message: { Text("任务、工作时段和复盘记录都会删除，此操作无法撤销。") }
            .alert("操作未保存", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("知道了", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            switch task.status {
            case .notStarted, .paused:
                Button(task.status == .paused ? "继续计时" : "开始计时") {
                    do { try TaskService(context: context).start(task) }
                    catch JournalError.anotherTaskRunning { showSwitch = true }
                    catch { errorMessage = error.localizedDescription }
                }.buttonStyle(PrimaryCapsule())
                if task.status == .paused { completeButton }
            case .running:
                Button("暂停") { perform { try TaskService(context: context).pause(task) } }
                    .buttonStyle(PrimaryCapsule())
                completeButton
            case .completed, .abandoned:
                EmptyView()
            }
        }
    }

    private var completeButton: some View {
        Button("完成任务") {
            do { if try TaskService(context: context).complete(task) { showReview = true } }
            catch { errorMessage = error.localizedDescription }
        }.buttonStyle(SecondaryCapsule())
    }

    private func perform(_ operation: () throws -> Void) {
        do { try operation() } catch { errorMessage = error.localizedDescription }
    }
}

private struct DetailValueRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    let value: String

    var body: some View {
        (dynamicTypeSize.isAccessibilitySize
                  ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                  : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))) {
            Text(title).foregroundStyle(JournalTheme.muted)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 6) }
            Text(value).foregroundStyle(JournalTheme.ink).multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .journalFont(.auxiliary)
        .accessibilityElement(children: .combine)
    }
}
