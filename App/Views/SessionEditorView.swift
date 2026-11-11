import SwiftUI

struct SessionEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let task: TaskRecord
    let session: WorkSession?

    @State private var start: Date
    @State private var end: Date
    @State private var errorMessage: String?
    @State private var confirmDelete = false

    init(task: TaskRecord, session: WorkSession?) {
        self.task = task
        self.session = session
        _start = State(initialValue: session?.startedAt ?? .now.addingTimeInterval(-1800))
        _end = State(initialValue: session?.endedAt ?? .now)
    }

    var body: some View {
        NavigationStack {
            Form {
                if task.status == .running {
                    Section {
                        Text("当前任务仍在计时。先暂停，才能修正或补记原始工作时段。")
                        Button("暂停后修正") {
                            do { try TaskService(context: context).pause(task) }
                            catch { errorMessage = error.localizedDescription }
                        }
                    }
                    .listRowBackground(JournalTheme.surface)
                    .listRowSeparatorTint(JournalTheme.divider)
                } else {
                    Section {
                        DatePicker("开始", selection: $start, displayedComponents: [.date, .hourAndMinute])
                        DatePicker("结束", selection: $end, displayedComponents: [.date, .hourAndMinute])
                        if session?.endedAt == nil {
                            Text("计时中的时段已暂停后才能修改。")
                                .journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                        }
                    } header: {
                        Text("原始工作时段").journalFont(.sectionTitle).foregroundStyle(JournalTheme.ink)
                    }
                    .listRowBackground(JournalTheme.surface)
                    .listRowSeparatorTint(JournalTheme.divider)
                    Section {
                        Button(session == nil ? "添加时段" : "保存修正") { save() }
                            .frame(maxWidth: .infinity)
                            .journalFont(.sectionTitle)
                        if session != nil {
                            Button("删除这段误记", role: .destructive) { confirmDelete = true }
                                .frame(maxWidth: .infinity)
                        }
                    } footer: {
                        Text("时段不能倒序、未来或与任何任务的工作记录重叠。跨日显示仍对应同一条原始记录。").journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                    }
                    .listRowBackground(JournalTheme.surface)
                    .listRowSeparatorTint(JournalTheme.divider)
                }
            }
            .scrollContentBackground(.hidden)
            .journalPage()
            .journalNavigationTitle(session == nil ? "补记工作时段" : "修正工作时段")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .confirmationDialog("删除这段工作记录？", isPresented: $confirmDelete) {
                Button("删除时段", role: .destructive) {
                    guard let session else { return }
                    do { try TaskService(context: context).deleteSession(session, task: task); dismiss() }
                    catch { errorMessage = error.localizedDescription }
                }
                Button("取消", role: .cancel) {}
            } message: { Text("删除后，任务有效工时和相关统计会重新计算。已开始的任务至少保留一段工作记录。") }
            .alert("时段未保存", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("继续编辑", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
        }
    }

    private func save() {
        let service = TaskService(context: context)
        do {
            if let session { try service.updateSession(session, task: task, start: start, end: end) }
            else { try service.addSession(to: task, start: start, end: end) }
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}

struct FinishEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let task: TaskRecord
    @State private var finish: Date
    @State private var errorMessage: String?

    init(task: TaskRecord) {
        self.task = task
        _finish = State(initialValue: task.actualFinishAt ?? .now)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("完成于", selection: $finish, displayedComponents: [.date, .hourAndMinute])
                } header: {
                    Text("实际完成时间").journalFont(.sectionTitle).foregroundStyle(JournalTheme.ink)
                } footer: {
                    Text("完成时间不能早于最后一段工作结束，也不能晚于现在。更改后，日完成列表和周统计会重新归属。").journalFont(.auxiliary).foregroundStyle(JournalTheme.muted)
                }
                .listRowBackground(JournalTheme.surface)
                .listRowSeparatorTint(JournalTheme.divider)
            }
            .scrollContentBackground(.hidden)
            .journalPage()
            .journalNavigationTitle("修正完成时间")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        do { try TaskService(context: context).updateFinish(task, to: finish); dismiss() }
                        catch { errorMessage = error.localizedDescription }
                    }
                }
            }
            .alert("完成时间未保存", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("继续编辑", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
        }
    }
}
