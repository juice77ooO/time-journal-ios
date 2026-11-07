import SwiftUI
import SwiftData

struct TaskListView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var timerFontSize: CGFloat = 44
    @Query(sort: \TaskRecord.createdAt, order: .reverse) private var tasks: [TaskRecord]
    @Query private var sessions: [WorkSession]

    @State private var segment = 0
    @State private var query = ""
    @State private var isSearching = false
    @FocusState private var searchFocused: Bool
    @State private var showNew = false
    @State private var detailTask: TaskRecord?
    @State private var reviewTask: TaskRecord?
    @State private var pendingStart: TaskRecord?
    @State private var errorMessage: String?

    private var running: TaskRecord? { tasks.first { $0.status == .running } }
    private var visibleTasks: [TaskRecord] {
        TaskListViewModel.visible(tasks: tasks, segment: segment, query: query)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    if query.isEmpty, let running { runningCard(running) }
                    searchAndSegment
                    if isSearching {
                        TextField("搜索所有任务名称", text: $query)
                            .focused($searchFocused)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("搜索所有任务名称")
                    }
                    if visibleTasks.isEmpty { emptyState }
                    else { taskRows }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 36)
            }
            .background(JournalTheme.background.ignoresSafeArea())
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
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(JournalTheme.ink)
                Text(Date.now.formatted(.dateTime.month().day().weekday()))
                    .font(.subheadline).foregroundStyle(JournalTheme.muted)
            }
            Spacer()
            Button { showNew = true } label: {
                Image(systemName: "plus")
                    .font(.title2.weight(.medium))
                    .frame(width: 52, height: 52)
                    .background(.white.opacity(0.55), in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.9), lineWidth: 1))
            }
            .accessibilityLabel("新建任务")
        }
    }

    private var searchAndSegment: some View {
        HStack(spacing: 10) {
            Picker("任务状态", selection: $segment) {
                Text("未结束").tag(0)
                Text("已结束").tag(1)
            }
            .pickerStyle(.segmented)
            Button {
                isSearching.toggle()
                if isSearching { searchFocused = true }
                else { query = ""; searchFocused = false }
            } label: {
                Image(systemName: isSearching ? "xmark" : "magnifyingglass")
                    .font(.headline)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.5), in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.9), lineWidth: 1))
            }
            .accessibilityLabel(isSearching ? "关闭搜索" : "搜索所有任务")
        }
        .accessibilityHint("搜索时显示全部状态的匹配任务")
    }

    private var emptyState: some View {
        GlassCard {
            VStack(spacing: 12) {
                Image(systemName: query.isEmpty ? "checkmark.square" : "magnifyingglass")
                    .font(.largeTitle)
                    .foregroundStyle(JournalTheme.purple)
                Text(query.isEmpty ? (segment == 0 ? (running == nil ? "还没有未结束的任务" : "没有其他未结束的任务") : "还没有已结束的任务") : "没有找到匹配的任务")
                    .font(.headline)
                if query.isEmpty && segment == 0 && running == nil {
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
            if query.isEmpty { Text(segment == 0 ? "待开始与已暂停" : "已结束").font(.title3.bold()).foregroundStyle(JournalTheme.ink) }
            ForEach(visibleTasks, id: \.id) { task in
                GlassCard {
                    HStack(spacing: 12) {
                        Image(systemName: task.status == .paused ? "pause.circle.fill" : task.status.isFinished ? "checkmark.circle.fill" : "doc.text.fill")
                            .font(.title2)
                            .foregroundStyle(JournalTheme.purple)
                            .frame(width: 44, height: 44)
                            .background(JournalTheme.purple.opacity(0.08), in: Circle())
                        Button { detailTask = task } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(task.title).font(.headline).foregroundStyle(JournalTheme.ink).lineLimit(2)
                                Text("\(task.status.label) · 预计 \(task.estimatedMinutes) 分钟")
                                    .font(.subheadline).foregroundStyle(JournalTheme.muted)
                                if let plannedStartAt = task.plannedStartAt, task.status == .notStarted {
                                    Text("计划 \(plannedStartAt.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption).foregroundStyle(JournalTheme.muted)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        if !task.status.isFinished && task.status != .running {
                            Button(task.status == .paused ? "继续" : "开始") { start(task) }
                                .buttonStyle(.borderedProminent)
                                .tint(JournalTheme.purple)
                                .controlSize(.large)
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    private func runningCard(_ task: TaskRecord) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 18) {
                Label("正在计时", systemImage: "circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(JournalTheme.purple)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(.white.opacity(0.55), in: Capsule())
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 8) {
                        Button { detailTask = task } label: {
                            Text(task.title).font(.title2.bold()).foregroundStyle(JournalTheme.ink)
                                .multilineTextAlignment(.leading)
                        }.buttonStyle(.plain)
                        TimelineView(.periodic(from: .now, by: 1)) { timeline in
                            Text(JournalFormat.duration(TimeMetrics.forTask(task, sessions: sessions, now: timeline.date).actualWorkSeconds))
                                .font(.system(size: timerFontSize, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(JournalTheme.ink)
                                .minimumScaleFactor(0.65)
                                .lineLimit(1)
                        }
                        Text("已投入 · 预计 \(task.estimatedMinutes) 分钟")
                            .font(.subheadline).foregroundStyle(JournalTheme.muted)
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
