import Foundation

public struct TaskMetrics {
    public let actualWorkSeconds: TimeInterval
    public let effortDeviationSeconds: TimeInterval?
    public let effortDeviationRate: Double?
    public let startDeviationSeconds: TimeInterval?
    public let finishDeviationSeconds: TimeInterval?
    public let nonWorkSeconds: TimeInterval?
    public let hasClockAnomaly: Bool
}

public enum TimeMetrics {
    public static func forTask(_ task: TaskRecord, sessions: [WorkSession], now: Date = .now) -> TaskMetrics {
        let own = sessions.filter { $0.taskID == task.id }
        let anomaly = own.contains { ($0.endedAt ?? now) < $0.startedAt }
        let work = own.reduce(0.0) { total, session in
            total + max(0, (session.endedAt ?? now).timeIntervalSince(session.startedAt))
        }
        let completed = task.status == .completed
        let estimate = Double(task.estimatedMinutes) * 60
        let effort = completed ? work - estimate : nil
        let start = task.actualStartAt.flatMap { actual in task.plannedStartAt.map { actual.timeIntervalSince($0) } }
        let finish = completed ? task.actualFinishAt.flatMap { actual in task.plannedFinishAt.map { actual.timeIntervalSince($0) } } : nil
        let nonWork = completed ? task.actualFinishAt.flatMap { finish in
            task.actualStartAt.map { max(0, finish.timeIntervalSince($0) - work) }
        } : nil
        return TaskMetrics(
            actualWorkSeconds: work,
            effortDeviationSeconds: effort,
            effortDeviationRate: effort.map { $0 / estimate },
            startDeviationSeconds: start,
            finishDeviationSeconds: finish,
            nonWorkSeconds: nonWork,
            hasClockAnomaly: anomaly
        )
    }
}

public struct DaySlice: Identifiable {
    public let sessionID: UUID
    public let taskID: UUID
    public let taskTitle: String
    public let taskStatus: TaskStatus
    public let start: Date
    public let end: Date
    public let isRunning: Bool
    public var id: String { "\(sessionID.uuidString)-\(start.timeIntervalSince1970)" }
    public var seconds: TimeInterval { end.timeIntervalSince(start) }
}

public struct DaySummary {
    public let start: Date
    public let end: Date
    public let slices: [DaySlice]
    public let completedTasks: [TaskRecord]
    public var investedSeconds: TimeInterval { slices.reduce(0) { $0 + $1.seconds } }
}

public struct WeekSummary {
    public let start: Date
    public let end: Date
    public let completedTasks: [TaskRecord]
    public let estimatedSeconds: TimeInterval
    public let actualSeconds: TimeInterval
    public let underestimatedCount: Int
    public let overestimatedCount: Int
    public let reviewSampleCount: Int
    public let reasonFrequencies: [(code: String, count: Int)]
    public var count: Int { completedTasks.count }
    public var deviationSeconds: TimeInterval { actualSeconds - estimatedSeconds }
    public var deviationRate: Double? { estimatedSeconds > 0 ? deviationSeconds / estimatedSeconds : nil }
}

public enum ReviewStatistics {
    public static func day(
        containing date: Date, tasks: [TaskRecord], sessions: [WorkSession],
        now: Date = .now, calendar: Calendar = .current
    ) -> DaySummary {
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let taskByID = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
        let slices = sessions.compactMap { session -> DaySlice? in
            guard let task = taskByID[session.taskID] else { return nil }
            let rawEnd = session.endedAt ?? now
            guard rawEnd >= session.startedAt else { return nil }
            let clippedStart = max(start, session.startedAt)
            let clippedEnd = min(end, rawEnd)
            guard clippedStart < clippedEnd else { return nil }
            return DaySlice(sessionID: session.id, taskID: session.taskID, taskTitle: task.title,
                            taskStatus: task.status, start: clippedStart, end: clippedEnd,
                            isRunning: session.endedAt == nil)
        }.sorted { $0.start < $1.start }
        let completed = tasks.filter { task in
            task.status == .completed && task.actualFinishAt.map { $0 >= start && $0 < end } == true
        }.sorted { ($0.actualFinishAt ?? .distantPast) > ($1.actualFinishAt ?? .distantPast) }
        return DaySummary(start: start, end: end, slices: slices, completedTasks: completed)
    }

    public static func week(
        containing date: Date, tasks: [TaskRecord], sessions: [WorkSession],
        reviews: [TaskReview], now: Date = .now, calendar inputCalendar: Calendar = .current
    ) -> WeekSummary {
        var calendar = inputCalendar
        calendar.firstWeekday = 2
        let interval = calendar.dateInterval(of: .weekOfYear, for: date)!
        let completed = tasks.filter { task in
            task.status == .completed && task.actualFinishAt.map { $0 >= interval.start && $0 < interval.end } == true
        }.sorted { ($0.actualFinishAt ?? .distantPast) > ($1.actualFinishAt ?? .distantPast) }
        var estimated = 0.0
        var actual = 0.0
        var under = 0
        var over = 0
        for task in completed {
            let metrics = TimeMetrics.forTask(task, sessions: sessions, now: now)
            estimated += Double(task.estimatedMinutes) * 60
            actual += metrics.actualWorkSeconds
            if let deviation = metrics.effortDeviationSeconds {
                if deviation > 0 { under += 1 }
                if deviation < 0 { over += 1 }
            }
        }
        let completedIDs = Set(completed.map(\.id))
        let relevantReviews = reviews.filter { completedIDs.contains($0.taskID) && !$0.reasonCodes.isEmpty }
        var frequencies: [String: Int] = [:]
        for review in relevantReviews {
            for code in review.reasonCodes { frequencies[code, default: 0] += 1 }
        }
        let ordered = ReviewReason.all.compactMap { reason -> (code: String, count: Int)? in
            guard let count = frequencies[reason.code] else { return nil }
            return (reason.code, count)
        }
        return WeekSummary(start: interval.start, end: interval.end, completedTasks: completed,
                           estimatedSeconds: estimated, actualSeconds: actual,
                           underestimatedCount: under, overestimatedCount: over,
                           reviewSampleCount: relevantReviews.count, reasonFrequencies: ordered)
    }
}
