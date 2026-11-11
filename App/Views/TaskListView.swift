import SwiftUI
import SwiftData

struct TaskListView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \TaskRecord.createdAt, order: .reverse) private var tasks: [TaskRecord]
    @Query private var sessions: [WorkSession]

    @State private var segment = 0
    @State private var showNew = false
    @State private var detailTask: TaskRecord?
    @State private var reviewTask: TaskRecord?
    @State private var pendingStart: TaskRecord?
    @State private var errorMessage: String?

    private var running: TaskRecord? { tasks.first { $0.status == .running } }
    private var visibleTasks: [TaskRecord] {
        TaskListViewModel.visible(tasks: tasks, segment: segment)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    if let running { runningCard(running) }
                    statusSegment
                    if visibleTasks.isEmpty { emptyState }
                    else { taskRows }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 36)
            }
            .journalPage()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showNew) { TaskFormView() }
            .sheet(item: $detailTask) { TaskDetailView(task: $0) }
            .sheet(item: $reviewTask) { ReviewEditorView(task: $0) }
            .alert("切换正在计时的任务？", isPresented: Binding(get: { pendingStart != nil }, set: { if !$0 { pendingStart = nil } })) {
                Button("暂停当前任务并开始新任务") {
                    guard let target = pendingStart else { return }
                    perform { try TaskService(context: context).switchTo(target) }
                    pendingStart = nil
                }
                Button("取消", role: .cancel) { pendingStart = nil }
            } message: { Text("当前任务会暂停，目标任务将开始计时。") }
            .alert("操作未保存", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("知道了", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("任务")
                    .journalFont(.pageTitle)
                    .accessibilityAddTraits(.isHeader)
                    .foregroundStyle(JournalTheme.ink)
                Text(Date.now.formatted(.dateTime.month().day().weekday()))
                    .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
            }
            Spacer()
            Button { showNew = true } label: {
                Image(systemName: "plus")
                    .font(.title2.weight(.medium))
                    .foregroundStyle(JournalTheme.accent)
                    .frame(width: 52, height: 52)
                    .background(JournalTheme.surface, in: Circle())
            }
            .accessibilityLabel("新建任务")
        }
    }

    private var statusSegment: some View {
        Picker("任务状态", selection: $segment) {
            Text("未结束").tag(0)
            Text("已结束").tag(1)
        }
        .pickerStyle(.segmented)
        .journalSegmentColors(selection: segment)
    }

    private var emptyState: some View {
        JournalCard {
            VStack(spacing: 12) {
                Image(systemName: "checkmark.square")
                    .font(.largeTitle)
                    .foregroundStyle(JournalTheme.accent)
                Text(segment == 0 ? (running == nil ? "还没有未结束的任务" : "没有其他未结束的任务") : "还没有已结束的任务")
                    .journalFont(.sectionTitle)
                if segment == 0 && running == nil {
                    Button("新建任务") { showNew = true }
                        .buttonStyle(PrimaryCapsule())
                        .frame(maxWidth: 220)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(28)
        }
    }

    private var taskRows: some View {
        VStack(alignment: .leading, spacing: 12) {
            if segment == 1 {
                Text("已结束")
                    .journalFont(.sectionTitle).foregroundStyle(JournalTheme.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            ForEach(visibleTasks, id: \.id) { task in
                JournalCard {
                    (dynamicTypeSize.isAccessibilitySize
                              ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
                              : AnyLayout(HStackLayout(spacing: 16))) {
                        Button { detailTask = task } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(task.title).journalFont(.taskName).foregroundStyle(JournalTheme.ink)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                                    .multilineTextAlignment(.leading)
                                Text(task.status.isFinished
                                     ? "\(task.status.label) · 预计 \(task.estimatedMinutes) 分钟"
                                     : "预计 \(task.estimatedMinutes) 分钟")
                                    .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                                if let plannedStartAt = task.plannedStartAt, task.status == .notStarted {
                                    Text("计划 \(plannedStartAt.formatted(date: .abbreviated, time: .shortened))")
                                        .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        if !task.status.isFinished && task.status != .running {
                            TaskPlaybackButton(
                                isPaused: task.status == .paused,
                                investedSeconds: TimeMetrics.forTask(task, sessions: sessions).actualWorkSeconds,
                                estimatedMinutes: task.estimatedMinutes
                            ) { start(task) }
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    private func runningCard(_ task: TaskRecord) -> some View {
        JournalCard {
            VStack(alignment: .leading, spacing: 18) {
                Label("正在计时", systemImage: "circle.fill")
                    .journalFont(.auxiliary)
                    .foregroundStyle(JournalTheme.accent)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(JournalTheme.softAccent, in: Capsule())
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 8) {
                        Button { detailTask = task } label: {
                            Text(task.title).journalFont(.taskName).foregroundStyle(JournalTheme.ink)
                                .multilineTextAlignment(.leading)
                        }.buttonStyle(.plain)
                        TimelineView(.periodic(from: .now, by: 1)) { timeline in
                            Text(JournalFormat.duration(TimeMetrics.forTask(task, sessions: sessions, now: timeline.date).actualWorkSeconds))
                                .journalFont(.pageTitle).monospacedDigit()
                                .foregroundStyle(JournalTheme.ink)
                                .minimumScaleFactor(0.65)
                                .lineLimit(1)
                        }
                        Text("已投入 · 预计 \(task.estimatedMinutes) 分钟")
                            .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if dynamicTypeSize < .xxxLarge {
                        Image("Kitten")
                            .resizable().scaledToFit()
                            .frame(width: 110, height: 145)
                            .accessibilityHidden(true)
                    }
                }
                HStack(spacing: 10) {
                    Button("暂停", systemImage: "pause.fill") { perform { try TaskService(context: context).pause(task) } }
                        .buttonStyle(PrimaryCapsule())
                    Button("完成任务") { complete(task) }
                        .buttonStyle(SecondaryCapsule())
                }
            }
            .padding(20)
        }
    }

    private func start(_ task: TaskRecord) {
        if running != nil { pendingStart = task }
        else { perform { try TaskService(context: context).start(task) } }
    }

    private func complete(_ task: TaskRecord) {
        do {
            if try TaskService(context: context).complete(task) { reviewTask = task }
        } catch { errorMessage = error.localizedDescription }
    }

    private func perform(_ operation: () throws -> Void) {
        do { try operation() } catch { errorMessage = error.localizedDescription }
    }
}

/// The ring describes invested time relative to the estimate, not task completion.
private struct TaskPlaybackButton: View {
    let isPaused: Bool
    let investedSeconds: TimeInterval
    let estimatedMinutes: Int
    let action: () -> Void
    @ScaledMetric(relativeTo: .headline) private var diameter: CGFloat = 64

    private var progress: Double {
        guard estimatedMinutes > 0 else { return 0 }
        return min(1, max(0, investedSeconds / (Double(estimatedMinutes) * 60)))
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                if isPaused {
                    Circle().strokeBorder(JournalTheme.softAccent, lineWidth: 4)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(JournalTheme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(2)
                } else {
                    Circle().fill(JournalTheme.accent)
                }
                Image(systemName: "play.fill")
                    .font(.system(size: min(diameter, 88) * 0.32, weight: .semibold))
                    .foregroundStyle(isPaused ? JournalTheme.accent : JournalTheme.onAccent)
                    .offset(x: 2)
            }
            .frame(width: min(diameter, 88), height: min(diameter, 88))
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isPaused ? "继续" : "开始")
        .accessibilityValue(isPaused ? "已投入预计工时的 \(Int((progress * 100).rounded(.down)))%" : "")
        .accessibilityHint(isPaused ? "继续此任务计时。圆环仅表示有效工时相对预计工时的比例，不代表任务完成度。" : "开始此任务计时")
    }
}
