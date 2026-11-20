import SwiftUI
import SwiftData

@MainActor
struct ReviewEditorView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Query private var sessions: [WorkSession]
    @Query private var reviews: [TaskReview]

    let task: TaskRecord
    @State private var selectedCodes: [String] = []
    @State private var note = ""
    @State private var savedCodes: [String] = []
    @State private var savedNote = ""
    @State private var noteExpanded = false
    @State private var loaded = false
    @State private var saveStatus: SaveStatus = .idle
    @State private var saveTask: Task<Void, Never>?
    @State private var revision = 0
    @State private var showCloseChoices = false
    @FocusState private var noteFocused: Bool

    private enum SaveStatus { case idle, saving, saved, failed }
    private var isDirty: Bool { selectedCodes != savedCodes || note != savedNote }
    private var metrics: TaskMetrics { TimeMetrics.forTask(task, sessions: sessions) }
    private var choices: [(code: String, title: String)] {
        let metrics = metrics
        let direction = metrics.hasEffortDeviation ? (metrics.effortDeviationSeconds ?? 0) : 0
        let current = direction > 0 ? ReviewReason.over : direction < 0 ? ReviewReason.under : []
        let extra = selectedCodes.filter { code in !current.contains { $0.code == code } }
            .map { (code: $0, title: ReviewReason.title(for: $0)) }
        return current + extra
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    JournalCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("任务已完成", systemImage: "checkmark.circle.fill")
                                .journalFont(.sectionTitle).foregroundStyle(JournalTheme.accent)
                            Text(task.title).journalFont(.taskName).foregroundStyle(JournalTheme.ink)
                            (dynamicTypeSize.isAccessibilitySize
                                      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                      : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))) {
                                metricColumn("预计", value: "\(task.estimatedMinutes) 分钟")
                                metricColumn("实际", value: JournalFormat.minutes(metrics.actualWorkSeconds))
                                metricColumn("工时偏差", value: JournalFormat.signed(metrics.effortDeviationSeconds))
                            }
                            if task.plannedFinishAt != nil {
                                Text("完成时间偏差 \(JournalFormat.signed(metrics.finishDeviationSeconds))")
                                    .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                            }
                        }.padding(20)
                    }

                    JournalCard {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(choices.isEmpty ? "可选的文字说明" : "这项工时偏差的原因")
                                .journalFont(.sectionTitle).foregroundStyle(JournalTheme.ink)
                            if choices.isEmpty {
                                Text("实际与预计工时相差 5 分钟以内，可跳过或添加备注。")
                                    .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                            } else {
                                Text("可多选。点选后自动保存，所有原因均由你自己记录。")
                                    .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), spacing: 9)], spacing: 9) {
                                    ForEach(choices, id: \.code) { reason in
                                        Button {
                                            if selectedCodes.contains(reason.code) {
                                                selectedCodes.removeAll { $0 == reason.code }
                                            } else {
                                                selectedCodes.append(reason.code)
                                            }
                                            scheduleSave(after: .milliseconds(60))
                                        } label: {
                                            HStack(spacing: 5) {
                                                if selectedCodes.contains(reason.code) { Image(systemName: "checkmark") }
                                                Text(reason.title)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                            .journalFont(.auxiliary)
                                            .foregroundStyle(selectedCodes.contains(reason.code) ? JournalTheme.onAccent : JournalTheme.ink)
                                            .frame(maxWidth: .infinity, minHeight: 48)
                                            .padding(.horizontal, 8)
                                            .background(selectedCodes.contains(reason.code) ? JournalTheme.accent : JournalTheme.softAccent, in: RoundedRectangle(cornerRadius: 16))
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityAddTraits(selectedCodes.contains(reason.code) ? .isSelected : [])
                                    }
                                }
                            }
                            HStack {
                                statusLabel
                                Spacer()
                                if saveStatus == .failed {
                                    Button("重试") { flush() }
                                        .journalFont(.sectionTitle)
                                }
                            }
                        }.padding(20)
                    }

                    JournalCard {
                        DisclosureGroup("备注（可选）", isExpanded: $noteExpanded) {
                            TextEditor(text: $note)
                                .journalFont(.auxiliary)
                                .focused($noteFocused)
                                .frame(minHeight: 110)
                                .scrollContentBackground(.hidden)
                                .background(JournalTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                                .accessibilityLabel("复盘备注")
                                .onChange(of: note) { _, _ in if loaded { scheduleSave(after: .milliseconds(550)) } }
                        }
                        .journalFont(.sectionTitle)
                        .tint(JournalTheme.accent)
                        .padding(20)
                    }
                }
                .padding(20)
            }
            .journalPage()
            .journalNavigationTitle("完成与原因")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isDirty ? "收起" : selectedCodes.isEmpty && note.isEmpty ? "跳过" : "完成") { requestClose() }
                        .accessibilityIdentifier("closeReview")
                }
            }
            .interactiveDismissDisabled(isDirty)
            .onAppear { loadSaved() }
            .onChange(of: noteFocused) { _, focused in if !focused && isDirty { flush() } }
            .onChange(of: noteExpanded) { _, expanded in if !expanded && isDirty { flush() } }
            .onChange(of: scenePhase) { _, phase in if phase == .background && isDirty { flush() } }
            .confirmationDialog("有未保存的复盘修改", isPresented: $showCloseChoices) {
                Button("重试保存") { if flush() { dismiss() } else { showCloseChoices = true } }
                Button("返回编辑") {}
                Button("放弃未保存修改", role: .destructive) {
                    selectedCodes = savedCodes
                    note = savedNote
                    dismiss()
                }
            } message: { Text("任务已完成，只有本次原因或备注修改尚未保存。") }
        }
    }

    private func metricColumn(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
            Text(value).journalFont(.sectionTitle).foregroundStyle(JournalTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusLabel: some View {
        Group {
            switch saveStatus {
            case .idle: Text("尚未记录")
            case .saving: Label("保存中", systemImage: "arrow.triangle.2.circlepath")
            case .saved: Label("已保存", systemImage: "checkmark.circle")
            case .failed: Label("未保存，请重试", systemImage: "exclamationmark.circle")
            }
        }
        .journalFont(.auxiliary)
        .foregroundStyle(saveStatus == .failed ? .red : JournalTheme.muted)
    }

    private func loadSaved() {
        guard !loaded else { return }
        let saved = reviews.first { $0.taskID == task.id }
        savedCodes = saved?.reasonCodes ?? []
        selectedCodes = savedCodes
        savedNote = saved?.note ?? ""
        note = savedNote
        noteExpanded = !note.isEmpty
        saveStatus = saved?.isRecorded == true ? .saved : .idle
        loaded = true
    }

    private func scheduleSave(after delay: Duration) {
        revision += 1
        let currentRevision = revision
        saveTask?.cancel()
        saveStatus = .saving
        saveTask = Task { @MainActor in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled && currentRevision == revision else { return }
            _ = persistDraft()
        }
    }

    @discardableResult
    private func persistDraft() -> Bool {
        do {
            try TaskService(context: context).saveReview(for: task, reasonCodes: selectedCodes, note: note)
            savedCodes = selectedCodes
            savedNote = note
            saveStatus = savedCodes.isEmpty && savedNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .idle : .saved
            return true
        } catch {
            saveStatus = .failed
            return false
        }
    }

    @discardableResult
    private func flush() -> Bool {
        saveTask?.cancel()
        revision += 1
        if !isDirty { return true }
        saveStatus = .saving
        return persistDraft()
    }

    private func requestClose() {
        noteFocused = false
        if flush() { dismiss() }
        else { showCloseChoices = true }
    }
}
