import SwiftUI
import SwiftData

@main
struct TimeJournalApp: App {
    private let container: ModelContainer?
    private let storageError: String?

    init() {
        JournalTheme.configureNativeAppearance()
        do {
            let arguments = ProcessInfo.processInfo.arguments
            let configuration: ModelConfiguration
            if arguments.contains("--timejournal-ui-test") {
                configuration = ModelConfiguration(isStoredInMemoryOnly: true)
            } else if let index = arguments.firstIndex(of: "--timejournal-ui-test-persistent"),
                      arguments.indices.contains(index + 1) {
                configuration = ModelConfiguration("TimeJournalUITest-\(arguments[index + 1])")
            } else {
                configuration = ModelConfiguration("TimeJournal2")
            }
            let opened = try ModelContainer(for: TaskRecord.self, WorkSession.self, TaskReview.self,
                                            configurations: configuration)
            opened.mainContext.autosaveEnabled = false
            container = opened
            storageError = nil
        } catch {
            container = nil
            storageError = error.localizedDescription
        }
    }

    var body: some Scene {
        WindowGroup {
            if let container {
                MainTabs()
                    .environment(\.colorScheme, .light)
                    .modifier(TaskTimerLiveActivity())
                    .modelContainer(container)
            } else {
                StorageFailureView(message: storageError ?? "无法打开本地数据库。")
            }
        }
    }
}

private struct MainTabs: View {
    @State private var selection = 0
    var body: some View {
        TabView(selection: $selection) {
            TaskListView()
                .tabItem { Label("任务", systemImage: "checkmark.square") }
                .tag(0)
            ReviewDashboardView()
                .tabItem { Label("复盘", systemImage: "chart.bar") }
                .tag(1)
        }
        .journalFont(.auxiliary)
        .tint(JournalTheme.accent)
        .toolbarBackground(JournalTheme.surface, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .background(JournalTabBarColors(selection: selection).allowsHitTesting(false).accessibilityHidden(true))
    }
}

private struct StorageFailureView: View {
    let message: String

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.largeTitle)
            Text("无法打开本地记录")
                .journalFont(.pageTitle)
            Text("数据未被清空。请检查设备存储空间，稍后重新打开应用。")
                .multilineTextAlignment(.center)
            Text(message)
                .journalFont(.auxiliary)
                .foregroundStyle(JournalTheme.muted)
                .textSelection(.enabled)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .journalPage()
        .preferredColorScheme(.light)
        .accessibilityElement(children: .combine)
    }
}
