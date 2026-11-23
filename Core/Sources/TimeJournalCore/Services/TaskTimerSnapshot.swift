import Foundation

/// Persisted work projected into a system-rendered timer, independent of refresh ticks.
public struct TaskTimerSnapshot: Equatable, Sendable {
    public let taskID: UUID
    public let title: String
    public let estimatedMinutes: Int?
    public let isRunning: Bool
    public let closedSeconds: TimeInterval
    public let runningSince: Date?

    public init(task: TaskRecord, sessions: [WorkSession]) {
        taskID = task.id
        title = task.title
        estimatedMinutes = task.estimatedMinutes > 0 ? task.estimatedMinutes : nil
        isRunning = task.status == .running
        let ownSessions = sessions.filter { $0.taskID == task.id }
        runningSince = isRunning
            ? ownSessions.first { $0.endedAt == nil }?.startedAt : nil
        closedSeconds = ownSessions.reduce(0) { total, session in
            guard let end = session.endedAt else { return total }
            return total + max(0, end.timeIntervalSince(session.startedAt))
        }
    }

    public var countingFrom: Date? {
        runningSince?.addingTimeInterval(-closedSeconds)
    }

    public func elapsed(at date: Date) -> TimeInterval {
        closedSeconds + (runningSince.map { max(0, date.timeIntervalSince($0)) } ?? 0)
    }
}
