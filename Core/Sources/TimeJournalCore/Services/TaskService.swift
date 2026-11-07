import Foundation
import SwiftData

public enum JournalError: Error, LocalizedError, Equatable {
    case emptyTitle, invalidEstimate, invalidPlan, planLocked
    case invalidState, anotherTaskRunning, mustPause
    case missingSession, invalidInterval, futureInterval, overlappingInterval
    case beforeLastSession, clockMovedBackwards, missingTask, invalidReason

    public var errorDescription: String? {
        switch self {
        case .emptyTitle: "请输入任务名称。"
        case .invalidEstimate: "预计有效工时必须大于 0 分钟。"
        case .invalidPlan: "计划完成时间需晚于计划开始时间。"
        case .planLocked: "首次开始后，原始计划已锁定；仍可修改任务名称。"
        case .invalidState: "当前任务状态不允许此操作。"
        case .anotherTaskRunning: "已有任务正在计时，请先选择切换或取消。"
        case .mustPause: "请先暂停正在计时的任务，再修正时段。"
        case .missingSession: "找不到要修正的工作时段。"
        case .invalidInterval: "开始时间必须早于结束时间。"
        case .futureInterval: "工作时段不能晚于当前时间。"
        case .overlappingInterval: "这个时段与已有工作记录重叠。"
        case .beforeLastSession: "完成时间不能早于最后一段工作结束。"
        case .clockMovedBackwards: "设备时间早于计时开始，无法保存负时长；请检查时间并修正记录。"
        case .missingTask: "找不到任务，请返回列表重试。"
        case .invalidReason: "原因选项无效，请重新选择。"
        }
    }
}

@MainActor
public final class TaskService {
    public let context: ModelContext
    private let persistOverride: (() throws -> Void)?

    public init(context: ModelContext, persistOverride: (() throws -> Void)? = nil) {
        self.context = context
        self.persistOverride = persistOverride
    }

    public func allTasks() throws -> [TaskRecord] {
        try context.fetch(FetchDescriptor<TaskRecord>(sortBy: [SortDescriptor(\TaskRecord.createdAt, order: .reverse)]))
    }

    public func allSessions() throws -> [WorkSession] {
        try context.fetch(FetchDescriptor<WorkSession>(sortBy: [SortDescriptor(\WorkSession.startedAt)]))
    }

    public func allReviews() throws -> [TaskReview] {
        try context.fetch(FetchDescriptor<TaskReview>())
    }

    public func sessions(for task: TaskRecord) throws -> [WorkSession] {
        try allSessions().filter { $0.taskID == task.id }
    }

    public func review(for task: TaskRecord) throws -> TaskReview? {
        try allReviews().first { $0.taskID == task.id }
    }

    @discardableResult
    public func create(
        title: String, estimatedMinutes: Int,
        plannedStartAt: Date? = nil, plannedFinishAt: Date? = nil,
        at now: Date = .now
    ) throws -> TaskRecord {
        let cleanTitle = try validatedTitle(title)
        try validatePlan(estimatedMinutes: estimatedMinutes, start: plannedStartAt, finish: plannedFinishAt)
        return try transaction {
            let task = TaskRecord(title: cleanTitle, createdAt: now, plannedStartAt: plannedStartAt,
                                  estimatedMinutes: estimatedMinutes, plannedFinishAt: plannedFinishAt)
            context.insert(task)
            return task
        }
    }

    public func update(
        _ task: TaskRecord, title: String, estimatedMinutes: Int,
        plannedStartAt: Date?, plannedFinishAt: Date?
    ) throws {
        let cleanTitle = try validatedTitle(title)
        try validatePlan(estimatedMinutes: estimatedMinutes, start: plannedStartAt, finish: plannedFinishAt)
        if task.planLocked && (task.estimatedMinutes != estimatedMinutes || task.plannedStartAt != plannedStartAt || task.plannedFinishAt != plannedFinishAt) {
            throw JournalError.planLocked
        }
        try transaction {
            task.title = cleanTitle
            if !task.planLocked {
                task.estimatedMinutes = estimatedMinutes
                task.plannedStartAt = plannedStartAt
                task.plannedFinishAt = plannedFinishAt
            }
        }
    }

    public func start(_ task: TaskRecord, at now: Date = .now) throws {
        if task.status == .running { return }
        if try allTasks().contains(where: { $0.id != task.id && $0.status == .running }) {
            throw JournalError.anotherTaskRunning
        }
        try transaction { try startUnsaved(task, at: now) }
    }

    public func pause(_ task: TaskRecord, at now: Date = .now) throws {
        if task.status == .paused { return }
        try transaction { try pauseUnsaved(task, at: now) }
    }

    public func switchTo(_ target: TaskRecord, at now: Date = .now) throws {
        if target.status == .running { return }
        let running = try allTasks().filter { $0.status == .running }
        guard running.count <= 1 else { throw JournalError.invalidState }
        try transaction {
            if let current = running.first { try pauseUnsaved(current, at: now) }
            try startUnsaved(target, at: now)
        }
    }

    @discardableResult
    public func complete(_ task: TaskRecord, at now: Date = .now) throws -> Bool {
        if task.status == .completed { return false }
        guard task.status == .running || task.status == .paused else { throw JournalError.invalidState }
        return try transaction {
            if task.status == .running { try closeOpenSession(task, at: now) }
            let latestEnd = try sessions(for: task).compactMap(\.endedAt).max()
            if let latestEnd, now < latestEnd { throw JournalError.beforeLastSession }
            task.actualFinishAt = now
            task.status = .completed
            return true
        }
    }

    public func abandon(_ task: TaskRecord, at now: Date = .now) throws {
        if task.status == .abandoned { return }
        guard !task.status.isFinished else { throw JournalError.invalidState }
        try transaction {
            if task.status == .running { try closeOpenSession(task, at: now) }
            task.status = .abandoned
        }
    }

    public func delete(_ task: TaskRecord) throws {
        try transaction {
            for session in try sessions(for: task) { context.delete(session) }
            if let review = try review(for: task) { context.delete(review) }
            context.delete(task)
        }
    }

    @discardableResult
    public func addSession(to task: TaskRecord, start: Date, end: Date, at now: Date = .now) throws -> WorkSession {
        guard task.status != .running else { throw JournalError.mustPause }
        try validateInterval(start: start, end: end, task: task, excluding: nil, now: now)
        return try transaction {
            let session = WorkSession(taskID: task.id, startedAt: start, endedAt: end)
            context.insert(session)
            task.actualStartAt = min(task.actualStartAt ?? start, start)
            if task.status == .notStarted {
                task.status = .paused
                task.planLocked = true
            }
            return session
        }
    }

    public func updateSession(_ session: WorkSession, task: TaskRecord, start: Date, end: Date, at now: Date = .now) throws {
        guard task.status != .running else { throw JournalError.mustPause }
        guard session.taskID == task.id, session.endedAt != nil else { throw JournalError.missingSession }
        try validateInterval(start: start, end: end, task: task, excluding: session.id, now: now)
        try transaction {
            session.startedAt = start
            session.endedAt = end
            task.actualStartAt = try sessions(for: task).map(\.startedAt).min()
        }
    }

    public func deleteSession(_ session: WorkSession, task: TaskRecord) throws {
        guard task.status != .running else { throw JournalError.mustPause }
        guard session.taskID == task.id else { throw JournalError.missingSession }
        let remaining = try sessions(for: task).filter { $0.id != session.id }
        guard !remaining.isEmpty else { throw JournalError.invalidState }
        try transaction {
            context.delete(session)
            task.actualStartAt = remaining.map(\.startedAt).min()
        }
    }

    public func updateFinish(_ task: TaskRecord, to date: Date, at now: Date = .now) throws {
        guard task.status == .completed else { throw JournalError.invalidState }
        guard date <= now else { throw JournalError.futureInterval }
        if let latestEnd = try sessions(for: task).compactMap(\.endedAt).max(), date < latestEnd {
            throw JournalError.beforeLastSession
        }
        try transaction { task.actualFinishAt = date }
    }

    public func saveReview(
        for task: TaskRecord, reasonCodes: [String], note: String,
        at now: Date = .now
    ) throws {
        guard task.status == .completed else { throw JournalError.invalidState }
        let allCodes = Set(ReviewReason.all.map(\.code))
        guard reasonCodes.allSatisfy({ allCodes.contains($0) }) else { throw JournalError.invalidReason }
        let uniqueReasons = Array(NSOrderedSet(array: reasonCodes)) as? [String] ?? reasonCodes
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        try transaction {
            if uniqueReasons.isEmpty && cleanNote.isEmpty {
                if let existing = try review(for: task) { context.delete(existing) }
            } else if let existing = try review(for: task) {
                existing.reasonCodes = uniqueReasons
                existing.note = note
                existing.reviewedAt = now
            } else {
                context.insert(TaskReview(taskID: task.id, reasonCodes: uniqueReasons, note: note, reviewedAt: now))
            }
        }
    }

    private func validatedTitle(_ title: String) throws -> String {
        let result = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.isEmpty else { throw JournalError.emptyTitle }
        return result
    }

    private func validatePlan(estimatedMinutes: Int, start: Date?, finish: Date?) throws {
        guard estimatedMinutes > 0 else { throw JournalError.invalidEstimate }
        if let start, let finish, finish <= start { throw JournalError.invalidPlan }
    }

    private func startUnsaved(_ task: TaskRecord, at now: Date) throws {
        guard task.status == .notStarted || task.status == .paused else { throw JournalError.invalidState }
        let existing = try allSessions()
        guard existing.allSatisfy({ $0.endedAt != nil }) else { throw JournalError.anotherTaskRunning }
        if let latestEnd = existing.compactMap(\.endedAt).max(), now < latestEnd { throw JournalError.clockMovedBackwards }
        context.insert(WorkSession(taskID: task.id, startedAt: now))
        task.actualStartAt = min(task.actualStartAt ?? now, now)
        task.planLocked = true
        task.status = .running
    }

    private func pauseUnsaved(_ task: TaskRecord, at now: Date) throws {
        guard task.status == .running else { throw JournalError.invalidState }
        try closeOpenSession(task, at: now)
        task.status = .paused
    }

    private func closeOpenSession(_ task: TaskRecord, at now: Date) throws {
        guard let open = try sessions(for: task).first(where: { $0.endedAt == nil }) else { throw JournalError.missingSession }
        guard now > open.startedAt else { throw JournalError.clockMovedBackwards }
        open.endedAt = now
    }

    private func validateInterval(start: Date, end: Date, task: TaskRecord, excluding id: UUID?, now: Date) throws {
        guard start < end else { throw JournalError.invalidInterval }
        guard end <= now else { throw JournalError.futureInterval }
        if task.status == .completed, let finish = task.actualFinishAt, end > finish { throw JournalError.beforeLastSession }
        for other in try allSessions() where other.id != id {
            let otherEnd = other.endedAt ?? now
            if start < otherEnd && other.startedAt < end { throw JournalError.overlappingInterval }
        }
    }

    @discardableResult
    private func transaction<T>(_ operation: () throws -> T) throws -> T {
        do {
            let result = try operation()
            if let persistOverride { try persistOverride() } else { try context.save() }
            return result
        } catch {
            context.rollback()
            throw error
        }
    }
}
