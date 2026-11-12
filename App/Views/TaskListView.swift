import SwiftUI
import SwiftData

struct TaskListView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \TaskRecord.createdAt, order: .reverse) private var tasks: [TaskRecord]
    @Query private var sessions: [WorkSession]
    @ScaledMetric(relativeTo: .headline) private var rowControlDiameter: CGFloat = 64
    @ScaledMetric(relativeTo: .title2) private var currentTimerSize: CGFloat = 30

    @State private var segment = 0
    @State private var showNew = false
    @State private var detailTask: TaskRecord?
    @State private var reviewTask: TaskRecord?
    @State private var pendingStart: TaskRecord?
    @State private var errorMessage: String?

    private var running: TaskRecord? { tasks.first { $0.status == .running } }
    var body: some View {
        let current = TaskListViewModel.current(tasks: tasks, sessions: sessions)
        let visibleTasks = TaskListViewModel.visible(tasks: tasks, segment: segment, excluding: current?.id)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 4) {
                        header
                        if let current {
                            currentTaskSlot(current)
                        }
                    }
                    statusSegment
                    if visibleTasks.isEmpty { emptyState(hasCurrentTask: current != nil) }
                    else { taskRows(visibleTasks) }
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

    private func emptyState(hasCurrentTask: Bool) -> some View {
        JournalCard {
            VStack(spacing: 12) {
                Image(systemName: "checkmark.square")
                    .font(.largeTitle)
                    .foregroundStyle(JournalTheme.accent)
                Text(segment == 0
                     ? (hasCurrentTask ? "没有其他未结束的任务" : "还没有未结束的任务")
                     : "还没有已结束的任务")
                    .journalFont(.sectionTitle)
                if segment == 0 && !hasCurrentTask {
                    Button("新建任务") { showNew = true }
                        .buttonStyle(PrimaryCapsule())
                        .frame(maxWidth: 220)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(28)
        }
    }

    private func taskRows(_ visibleTasks: [TaskRecord]) -> some View {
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
                                if let plannedStartAt = task.plannedStartAt, !task.status.isFinished {
                                    Text("计划 \(plannedStartAt.formatted(date: .abbreviated, time: .shortened))")
                                        .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("task-row-details")
                        if !task.status.isFinished {
                            TaskPlaybackButton(
                                isPaused: task.status == .paused,
                                investedSeconds: TimeMetrics.forTask(task, sessions: sessions).actualWorkSeconds,
                                estimatedMinutes: task.estimatedMinutes,
                                diameter: min(rowControlDiameter, 88)
                            ) { start(task) }
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    private func currentTaskSlot(_ task: TaskRecord) -> some View {
        let isRunning = task.status == .running
        let state = CurrentTaskAppearance(task: task, sessions: sessions)
        let largeType = dynamicTypeSize.isAccessibilitySize
        let cardLayout = largeType
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        let timerLayout = largeType
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))

        return ZStack(alignment: .top) {
            JournalCard {
                cardLayout {
                    VStack(alignment: .leading, spacing: 4) {
                        timerLayout {
                            if isRunning {
                                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                                    currentTaskTimer(TimeMetrics.forTask(task, sessions: sessions, now: timeline.date).actualWorkSeconds)
                                }
                            } else {
                                currentTaskTimer(TimeMetrics.forTask(task, sessions: sessions).actualWorkSeconds)
                            }
                            Text("预计 \(task.estimatedMinutes) 分钟")
                                .font(.footnote)
                                .foregroundStyle(JournalTheme.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        Button { detailTask = task } label: {
                            Text(task.title)
                                .journalFont(.taskName)
                                .foregroundStyle(JournalTheme.ink)
                                .lineLimit(2, reservesSpace: true)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("current-task-title")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 4) {
                        currentTaskAction(isRunning ? "暂停" : "继续", symbol: isRunning ? "pause.fill" : "play.fill", primary: true) {
                            if isRunning { perform { try TaskService(context: context).pause(task) } }
                            else { start(task) }
                        }
                        .accessibilityIdentifier("current-task-playback")
                        currentTaskAction("完成任务", symbol: "checkmark", primary: false) { complete(task) }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .shadow(color: JournalTheme.accent.opacity(0.1), radius: 10, x: 0, y: 5)
            .padding(.top, 60)

            currentTaskKitten(state)
        }
    }

    private func currentTaskKitten(_ state: CurrentTaskAppearance) -> some View {
        Image(state.asset)
            .resizable()
            .scaledToFit()
            .frame(width: 96, height: 72)
            .overlay(alignment: .topTrailing) {
                Group {
                    switch state {
                    case .running:
                        Path { path in
                            path.move(to: CGPoint(x: 2, y: 9))
                            path.addLine(to: CGPoint(x: 4, y: 2))
                            path.move(to: CGPoint(x: 7, y: 12))
                            path.addLine(to: CGPoint(x: 13, y: 6))
                            path.move(to: CGPoint(x: 10, y: 17))
                            path.addLine(to: CGPoint(x: 18, y: 15))
                        }
                        .stroke(JournalTheme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 20, height: 19)
                    case .paused:
                        Text("z z Z")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(JournalTheme.accent)
                            .rotationEffect(.degrees(-24))
                    case .resumed:
                        Image(systemName: "sparkle")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(.yellow)
                    }
                }
                .offset(x: 5, y: 4)
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    private func currentTaskTimer(_ seconds: TimeInterval) -> some View {
        Text(JournalFormat.duration(seconds))
            .font(.system(size: currentTimerSize, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(JournalTheme.ink)
            .minimumScaleFactor(0.65)
            .lineLimit(1)
            .layoutPriority(1)
            .accessibilityIdentifier("current-task-timer")
    }

    private func currentTaskAction(_ title: String, symbol: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(primary ? JournalTheme.onAccent : JournalTheme.accent)
                .frame(width: 44, height: 44)
                .background(primary ? JournalTheme.accent : JournalTheme.softAccent, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .contentShape(Rectangle())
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

private enum CurrentTaskAppearance {
    case running, paused, resumed

    init(task: TaskRecord, sessions: [WorkSession]) {
        if task.status == .paused {
            self = .paused
        } else if sessions.contains(where: { $0.taskID == task.id && $0.endedAt != nil }) {
            self = .resumed
        } else {
            self = .running
        }
    }

    var asset: String {
        switch self {
        case .running: "PeekingKitten"
        case .paused: "SleepingKitten"
        case .resumed: "WavingKitten"
        }
    }
}

/// The ring describes invested time relative to the estimate, not task completion.
private struct TaskPlaybackButton: View {
    let isPaused: Bool
    let investedSeconds: TimeInterval
    let estimatedMinutes: Int
    let diameter: CGFloat
    let action: () -> Void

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
                    .font(.system(size: diameter * 0.32, weight: .semibold))
                    .foregroundStyle(isPaused ? JournalTheme.accent : JournalTheme.onAccent)
                    .offset(x: 2)
            }
            .frame(width: diameter, height: diameter)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isPaused ? "继续" : "开始")
        .accessibilityValue(isPaused ? "预计工时的 \(Int((progress * 100).rounded(.down)))%" : "")
        .accessibilityHint(isPaused ? "继续此任务计时。圆环仅表示有效工时相对预计工时的比例，不代表任务完成度。" : "开始此任务计时")
    }
}
