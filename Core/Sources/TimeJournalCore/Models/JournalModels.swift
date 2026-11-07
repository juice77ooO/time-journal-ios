import Foundation
import SwiftData

public enum TaskStatus: String, Codable, CaseIterable, Sendable {
    case notStarted, running, paused, completed, abandoned

    public var label: String {
        switch self {
        case .notStarted: "待开始"
        case .running: "正在计时"
        case .paused: "已暂停"
        case .completed: "已完成"
        case .abandoned: "已放弃"
        }
    }

    public var isFinished: Bool { self == .completed || self == .abandoned }
}

@Model
public final class TaskRecord {
    @Attribute(.unique) public var id: UUID
    public var title: String
    public var createdAt: Date
    public var plannedStartAt: Date?
    public var estimatedMinutes: Int
    public var plannedFinishAt: Date?
    public var actualStartAt: Date?
    public var actualFinishAt: Date?
    public var statusRaw: String
    public var planLocked: Bool

    public var status: TaskStatus {
        get { TaskStatus(rawValue: statusRaw) ?? .notStarted }
        set { statusRaw = newValue.rawValue }
    }

    public init(
        id: UUID = UUID(), title: String, createdAt: Date = .now,
        plannedStartAt: Date? = nil, estimatedMinutes: Int,
        plannedFinishAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.plannedStartAt = plannedStartAt
        self.estimatedMinutes = estimatedMinutes
        self.plannedFinishAt = plannedFinishAt
        self.actualStartAt = nil
        self.actualFinishAt = nil
        self.statusRaw = TaskStatus.notStarted.rawValue
        self.planLocked = false
    }
}

@Model
public final class WorkSession {
    @Attribute(.unique) public var id: UUID
    public var taskID: UUID
    public var startedAt: Date
    public var endedAt: Date?

    public init(id: UUID = UUID(), taskID: UUID, startedAt: Date, endedAt: Date? = nil) {
        self.id = id
        self.taskID = taskID
        self.startedAt = startedAt
        self.endedAt = endedAt
    }
}

@Model
public final class TaskReview {
    @Attribute(.unique) public var id: UUID
    public var taskID: UUID
    public var reasonCodesRaw: String
    public var note: String
    public var reviewedAt: Date?

    public var reasonCodes: [String] {
        get { reasonCodesRaw.isEmpty ? [] : reasonCodesRaw.components(separatedBy: "|") }
        set { reasonCodesRaw = newValue.joined(separator: "|") }
    }

    public var isRecorded: Bool { !reasonCodes.isEmpty || !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public init(id: UUID = UUID(), taskID: UUID, reasonCodes: [String] = [], note: String = "", reviewedAt: Date? = nil) {
        self.id = id
        self.taskID = taskID
        self.reasonCodesRaw = reasonCodes.joined(separator: "|")
        self.note = note
        self.reviewedAt = reviewedAt
    }
}

public enum ReviewReason {
    public static let over: [(code: String, title: String)] = [
        ("complexity", "任务复杂度高于预期"),
        ("new_scope", "中途新增需求"),
        ("rework", "返工或错误修正"),
        ("obstacle", "遇到技术或知识障碍"),
        ("interrupted", "被其他事情打断"),
        ("waiting", "等待他人或外部条件"),
        ("other_over", "其他／不确定")
    ]
    public static let under: [(code: String, title: String)] = [
        ("simpler", "比预想简单"),
        ("reused", "已有经验或资料可以复用"),
        ("focused", "集中注意力且执行效率较高"),
        ("reduced_scope", "实际完成范围缩小"),
        ("overestimated", "初始时间估计过高"),
        ("other_under", "其他／不确定")
    ]
    public static let all = over + under

    public static func title(for code: String) -> String {
        all.first(where: { $0.code == code })?.title ?? code
    }
}
