import ActivityKit
import OSLog
import SwiftData
import SwiftUI
import UIKit

struct TaskTimerLiveActivity: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var systemColorScheme
    @Query private var tasks: [TaskRecord]
    @Query private var sessions: [WorkSession]
    @State private var controller = LiveTimerActivityController()

    private struct Input: Equatable {
        let phase: ScenePhase
        let timer: TaskTimerSnapshot?
        let usesDarkAppearance: Bool
    }

    private var timer: TaskTimerSnapshot? {
        guard let task = TaskListViewModel.current(tasks: tasks, sessions: sessions) else { return nil }
        return TaskTimerSnapshot(task: task, sessions: sessions)
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: Input(phase: scenePhase, timer: timer, usesDarkAppearance: systemColorScheme == .dark), initial: true) { _, input in
                controller.apply(input.timer, isForeground: input.phase == .active, usesDarkAppearance: input.usesDarkAppearance)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                controller.apply(timer, isForeground: true, usesDarkAppearance: systemColorScheme == .dark)
            }
            .task {
                guard #available(iOS 18.0, *) else { return }
                for await _ in ActivityAuthorizationInfo().activityEnablementUpdates {
                    controller.apply(timer, isForeground: scenePhase == .active, usesDarkAppearance: systemColorScheme == .dark)
                }
            }
            .alert("实时活动未开启", isPresented: Binding(get: { controller.error != nil }, set: { if !$0 { controller.error = nil } })) {
                Button("知道了") { controller.error = nil }
            } message: { Text(controller.error ?? "") }
    }
}

@MainActor @Observable
private final class LiveTimerActivityController {
    private typealias TimerActivity = Activity<TaskTimerActivityAttributes>
    private let logger = Logger(subsystem: "com.evanna.timejournal2", category: "LiveTimer")
    var error: String?
    private var timer: TaskTimerSnapshot?
    private var worker: Task<Void, Never>?
    private var pendingUpdate = false
    private var canStart = false
    private var systemUsesDarkAppearance = false
    private var reportedUnavailableTaskID: UUID?
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    func apply(_ snapshot: TaskTimerSnapshot?, isForeground: Bool, usesDarkAppearance: Bool) {
        guard #available(iOS 18.0, *) else { return }
        if isForeground {
            systemUsesDarkAppearance = usesDarkAppearance
        }
        let enabled = ActivityAuthorizationInfo().areActivitiesEnabled
        timer = enabled ? snapshot : nil
        canStart = isForeground
        if !enabled, isForeground, let snapshot, reportedUnavailableTaskID != snapshot.taskID {
            error = "请在系统设置中允许“工时手记”的实时活动。任务计时已保存。"
            reportedUnavailableTaskID = snapshot.taskID
        } else if enabled || snapshot == nil {
            reportedUnavailableTaskID = nil
        }
        if !isForeground, backgroundTask == .invalid, !TimerActivity.activities.isEmpty {
            backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Update task Live Activity") { [weak self] in
                self?.finishBackgroundTask()
            }
        }
        enqueueUpdate()
    }

    // Apply state arriving during an awaited update before finishing the worker.
    private func enqueueUpdate() {
        pendingUpdate = true
        guard worker == nil else { return }
        worker = Task {
            while pendingUpdate {
                pendingUpdate = false
                await synchronize(allowingStart: canStart)
            }
            worker = nil
            finishBackgroundTask()
        }
    }

    private func synchronize(allowingStart: Bool) async {
        let desired = timer
        var matching: TimerActivity?
        for activity in TimerActivity.activities {
            if let desired, activity.attributes.taskID == desired.taskID, matching == nil,
               activity.activityState == .active || activity.activityState == .stale {
                matching = activity
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        guard let desired, timer == desired else { return }
        let state = TaskTimerActivityAttributes.ContentState(
            elapsedMinutes: Int(desired.elapsed(at: .now) / 60),
            isRunning: desired.isRunning,
            countingFrom: desired.countingFrom,
            taskTitle: TaskTimerActivityAttributes.ContentState.titleForActivity(desired.title),
            estimatedMinutes: desired.estimatedMinutes,
            systemUsesDarkAppearance: systemUsesDarkAppearance
        )
        let content = ActivityContent(state: state, staleDate: nil)
        if let matching {
            if matching.content.state != state { await matching.update(content) }
        } else if allowingStart, canStart, UIApplication.shared.applicationState == .active {
            do {
                _ = try TimerActivity.request(attributes: TaskTimerActivityAttributes(taskID: desired.taskID),
                                              content: content, pushType: nil)
            } catch {
                logger.error("Could not start timer Live Activity: \(error.localizedDescription, privacy: .public)")
                self.error = "灵动岛未能开启：\(error.localizedDescription)\n任务计时已保存。返回 App 后会再次尝试。"
            }
        }
    }

    private func finishBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}
