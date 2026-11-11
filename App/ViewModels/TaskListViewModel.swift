import Foundation

enum TaskListViewModel {
    static func visible(tasks: [TaskRecord], segment: Int, excluding currentTaskID: UUID?) -> [TaskRecord] {
        tasks.filter { task in
            let matchesSegment = segment == 0 ? !task.status.isFinished : task.status.isFinished
            return matchesSegment && task.id != currentTaskID
        }
    }

    static func current(tasks: [TaskRecord], sessions: [WorkSession]) -> TaskRecord? {
        if let running = tasks.first(where: { $0.status == .running }) { return running }
        // A finished task clears the bar even if an older task is still paused.
        guard let latest = sessions.max(by: { $0.startedAt < $1.startedAt }) else { return nil }
        return tasks.first { $0.id == latest.taskID && $0.status == .paused }
    }
}
