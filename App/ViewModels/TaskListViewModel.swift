import Foundation

enum TaskListViewModel {
    static func visible(tasks: [TaskRecord], segment: Int) -> [TaskRecord] {
        tasks.filter { segment == 0 ? (!$0.status.isFinished && $0.status != .running) : $0.status.isFinished }
    }
}
