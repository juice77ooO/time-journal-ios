import Foundation

public struct TaskMetrics {
    public let actualWorkSeconds: TimeInterval
    public let effortDeviationSeconds: TimeInterval?
    public let effortDeviationRate: Double?
    public let startDeviationSeconds: TimeInterval?
    public let finishDeviationSeconds: TimeInterval?
    public let nonWorkSeconds: TimeInterval?
    public let hasClockAnomaly: Bool

    public var hasEffortDeviation: Bool {
        guard let effortDeviationSeconds else { return false }
        return abs(effortDeviationSeconds) > 5 * 60
    }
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

public struct ReviewDashboardSummary {
    public struct Allocation: Identifiable {
        public let id: UUID
        public let title: String
        public let seconds: TimeInterval
    }

    public let comparison: WeekSummary
    public let unfinished: [TaskRecord]
    public let slices: [DaySlice]
    public let allocations: [Allocation]
    public var totalSeconds: TimeInterval { allocations.reduce(0) { $0 + $1.seconds } }
    public var completionRate: Double? {
        let total = comparison.count + unfinished.count
        return total == 0 ? nil : Double(comparison.count) / Double(total)
    }
}

public enum ReviewStatistics {
    public static func day(
        containing date: Date, tasks: [TaskRecord], sessions: [WorkSession],
        now: Date = .now, calendar: Calendar = .current
    ) -> DaySummary {
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let slices = workSlices(tasks: tasks, sessions: sessions, now: now, start: start, end: end)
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
        return comparison(completed: completed, start: interval.start, end: interval.end,
                          sessions: sessions, reviews: reviews, now: now)
    }

    public static func dashboard(
        containing date: Date, weekly: Bool, tasks: [TaskRecord], sessions: [WorkSession],
        reviews: [TaskReview], now: Date = .now, calendar: Calendar = .current
    ) -> ReviewDashboardSummary {
        let totals: WeekSummary
        let slices: [DaySlice]
        if weekly {
            totals = week(containing: date, tasks: tasks, sessions: sessions, reviews: reviews, now: now, calendar: calendar)
            slices = workSlices(tasks: totals.completedTasks, sessions: sessions, now: now)
        } else {
            let daily = day(containing: date, tasks: tasks, sessions: sessions, now: now, calendar: calendar)
            totals = comparison(completed: daily.completedTasks, start: daily.start, end: daily.end,
                                sessions: sessions, reviews: reviews, now: now)
            slices = daily.slices
        }
        let byTask = Dictionary(grouping: slices, by: \.taskID)
        let allocations = tasks.compactMap { task -> ReviewDashboardSummary.Allocation? in
            guard let work = byTask[task.id] else { return nil }
            return .init(id: task.id, title: task.title, seconds: work.reduce(0) { $0 + $1.seconds })
        }.sorted {
            $0.seconds == $1.seconds ? $0.id.uuidString < $1.id.uuidString : $0.seconds > $1.seconds
        }
        let unfinished = tasks.filter { task in
            guard task.status != .abandoned else { return false }
            if task.status == .completed, let finish = task.actualFinishAt, finish < totals.end { return false }
            let planned = task.plannedStartAt ?? task.createdAt
            return (planned >= totals.start && planned < totals.end) || (!weekly && byTask[task.id] != nil)
        }.sorted { $0.createdAt > $1.createdAt }
        return ReviewDashboardSummary(comparison: totals, unfinished: unfinished, slices: slices, allocations: allocations)
    }

    private static func workSlices(
        tasks: [TaskRecord], sessions: [WorkSession], now: Date, start: Date? = nil, end: Date? = nil
    ) -> [DaySlice] {
        let taskByID = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
        return sessions.compactMap { session -> DaySlice? in
            guard let task = taskByID[session.taskID] else { return nil }
            let rawEnd = session.endedAt ?? now
            guard rawEnd >= session.startedAt else { return nil }
            let clippedStart = start.map { max($0, session.startedAt) } ?? session.startedAt
            let clippedEnd = end.map { min($0, rawEnd) } ?? rawEnd
            guard clippedStart < clippedEnd else { return nil }
            return DaySlice(sessionID: session.id, taskID: session.taskID, taskTitle: task.title,
                            taskStatus: task.status, start: clippedStart, end: clippedEnd,
                            isRunning: session.endedAt == nil)
        }.sorted { $0.start < $1.start }
    }

    private static func comparison(
        completed: [TaskRecord], start: Date, end: Date, sessions: [WorkSession], reviews: [TaskReview], now: Date
    ) -> WeekSummary {
        var estimated = 0.0
        var actual = 0.0
        var under = 0
        var over = 0
        for task in completed {
            let metrics = TimeMetrics.forTask(task, sessions: sessions, now: now)
            estimated += Double(task.estimatedMinutes) * 60
            actual += metrics.actualWorkSeconds
            if metrics.hasEffortDeviation, let deviation = metrics.effortDeviationSeconds {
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
        return WeekSummary(start: start, end: end, completedTasks: completed,
                           estimatedSeconds: estimated, actualSeconds: actual,
                           underestimatedCount: under, overestimatedCount: over,
                           reviewSampleCount: relevantReviews.count, reasonFrequencies: ordered)
    }
}

public struct ReviewWeekDay: Identifiable {
    public let date: Date
    public let completedTasks: [TaskRecord]
    public let unfinishedTasks: [TaskRecord]
    public let investedSeconds: TimeInterval?
    public let completedActualSeconds: TimeInterval
    public let completedEstimatedSeconds: TimeInterval
    public let unfinishedActualSeconds: TimeInterval
    public var id: Date { date }
    public var deviationRate: Double? {
        completedEstimatedSeconds > 0
            ? (completedActualSeconds - completedEstimatedSeconds) / completedEstimatedSeconds : nil
    }
}

public struct ReviewWeekTrend {
    public let days: [ReviewWeekDay]
    public var completedCount: Int { days.reduce(0) { $0 + $1.completedTasks.count } }
    public var unfinishedCount: Int { days.reduce(0) { $0 + $1.unfinishedTasks.count } }
    public var investedSeconds: TimeInterval { days.reduce(0) { $0 + ($1.investedSeconds ?? 0) } }
}

extension ReviewStatistics {
    public static func weekTrend(
        containing date: Date, tasks: [TaskRecord], sessions: [WorkSession],
        now: Date = .now, calendar input: Calendar = .current
    ) -> ReviewWeekTrend {
        var calendar = input
        calendar.firstWeekday = 2
        let interval = calendar.dateInterval(of: .weekOfYear, for: date)!
        let days = (0..<7).map { offset in
            let start = calendar.date(byAdding: .day, value: offset, to: interval.start)!
            let end = calendar.date(byAdding: .day, value: 1, to: start)!
            let future = start > now
            let daily = day(containing: start, tasks: tasks, sessions: sessions, now: now, calendar: calendar)
            let completed = future ? [] : daily.completedTasks
            let unfinished = tasks.filter { task in
                guard !task.status.isFinished else { return false }
                let planned = task.plannedStartAt ?? task.createdAt
                return planned >= start && planned < end
            }
            return ReviewWeekDay(
                date: start, completedTasks: completed, unfinishedTasks: unfinished,
                investedSeconds: future ? nil : daily.investedSeconds,
                completedActualSeconds: completed.reduce(0) { $0 + TimeMetrics.forTask($1, sessions: sessions, now: now).actualWorkSeconds },
                completedEstimatedSeconds: completed.reduce(0) { $0 + Double($1.estimatedMinutes) * 60 },
                unfinishedActualSeconds: unfinished.reduce(0) { $0 + TimeMetrics.forTask($1, sessions: sessions, now: now).actualWorkSeconds }
            )
        }
        return ReviewWeekTrend(days: days)
    }
}
