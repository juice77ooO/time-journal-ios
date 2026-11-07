import Foundation

enum TaskListViewModel {
    static func visible(tasks: [TaskRecord], segment: Int, query: String) -> [TaskRecord] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !search.isEmpty {
            return tasks.filter { $0.title.localizedCaseInsensitiveContains(search) }
        }
        return tasks.filter { segment == 0 ? (!$0.status.isFinished && $0.status != .running) : $0.status.isFinished }
    }
}
