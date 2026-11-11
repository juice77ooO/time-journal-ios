import SwiftUI

struct TaskFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let task: TaskRecord?
    @State private var title: String
    @State private var estimateText: String
    @State private var hasPlannedStart: Bool
    @State private var plannedStart: Date
    @State private var hasPlannedFinish: Bool
    @State private var plannedFinish: Date
    @State private var errorMessage: String?
    @FocusState private var focusedField: Field?

    private enum Field: Hashable { case title, estimate }

    init(task: TaskRecord? = nil) {
        self.task = task
        _title = State(initialValue: task?.title ?? "")
        _estimateText = State(initialValue: task.map { String($0.estimatedMinutes) } ?? "")
        _hasPlannedStart = State(initialValue: task?.plannedStartAt != nil)
        _plannedStart = State(initialValue: task?.plannedStartAt ?? .now)
        _hasPlannedFinish = State(initialValue: task?.plannedFinishAt != nil)
        _plannedFinish = State(initialValue: task?.plannedFinishAt ?? .now.addingTimeInterval(3600))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("例如：整理项目方案", text: $title)
                        .journalFont(.taskName)
                        .textInputAutocapitalization(.never)
                        .focused($focusedField, equals: .title)
                        .accessibilityLabel("任务名称")
                    HStack {
                        Text("预计有效工时")
                        Spacer()
                        TextField("分钟", text: $estimateText)
                            .keyboardType(.numberPad)
                            .focused($focusedField, equals: .estimate)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 100)
                            .accessibilityLabel("预计有效工时，分钟")
                        Text("分钟").foregroundStyle(JournalTheme.muted)
                    }
                } header: {
                    Text("任务").journalFont(.sectionTitle).foregroundStyle(JournalTheme.ink)
                }
                .listRowBackground(JournalTheme.surface)
                .listRowSeparatorTint(JournalTheme.divider)
                Section {
                    Toggle("设置计划开始", isOn: $hasPlannedStart)
                    if hasPlannedStart {
                        DatePicker("计划开始", selection: $plannedStart, displayedComponents: [.date, .hourAndMinute])
                    }
                    Toggle("设置计划完成", isOn: $hasPlannedFinish)
                    if hasPlannedFinish {
                        DatePicker("计划完成", selection: $plannedFinish, displayedComponents: [.date, .hourAndMinute])
                    }
                } header: {
                    Text("可选计划").journalFont(.sectionTitle).foregroundStyle(JournalTheme.ink)
                } footer: {
                    Text(task?.planLocked == true ? "首次开始后计划已锁定；仍可修改任务名称。" : "计划时间与预计有效工时相互独立，可留空。").journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                }
                .listRowBackground(JournalTheme.surface)
                .listRowSeparatorTint(JournalTheme.divider)
                .disabled(task?.planLocked == true)
                Section {
                    Button(task == nil ? "保存任务" : "保存修改") { save() }
                        .buttonStyle(PrimaryCapsule())
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .journalPage()
            .journalNavigationTitle(task == nil ? "新建任务" : "编辑任务")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("收起键盘") { focusedField = nil }
                }
            }
            .alert("无法保存任务", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("继续编辑", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
        }
    }

    private func save() {
        guard let minutes = Int(estimateText), minutes > 0 else {
            errorMessage = JournalError.invalidEstimate.localizedDescription
            return
        }
        let service = TaskService(context: context)
        do {
            if let task {
                try service.update(task, title: title, estimatedMinutes: minutes,
                                   plannedStartAt: hasPlannedStart ? plannedStart : nil,
                                   plannedFinishAt: hasPlannedFinish ? plannedFinish : nil)
            } else {
                try service.create(title: title, estimatedMinutes: minutes,
                                   plannedStartAt: hasPlannedStart ? plannedStart : nil,
                                   plannedFinishAt: hasPlannedFinish ? plannedFinish : nil)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
