import ActivityKit
import Foundation

struct TaskTimerActivityAttributes: ActivityAttributes {
    let taskID: UUID

    struct ContentState: Codable, Hashable {
        let elapsedMinutes: Int
        let isRunning: Bool
        var countingFrom: Date? = nil
        // Optional fields also decode activities created before the lock screen card update.
        var taskTitle: String? = nil
        var estimatedMinutes: Int? = nil
        var systemUsesDarkAppearance: Bool? = nil

        var displayTime: String {
            String(format: "%02d:%02d", elapsedMinutes / 60, elapsedMinutes % 60)
        }

        var estimatedDisplayTime: String {
            guard let estimatedMinutes, estimatedMinutes > 0 else { return "未设置" }
            return String(format: "%02d:%02d", estimatedMinutes / 60, estimatedMinutes % 60)
        }

        /// Keep even JSON-escaped titles below ActivityKit's combined 4 KB budget.
        /// This is a display summary; the persisted task name stays untouched.
        static func titleForActivity(_ title: String) -> String {
            var summary = ""
            var bytes = 0
            for character in title {
                let size = String(character).utf8.count
                guard bytes + size <= 512 else { break }
                summary.append(character)
                bytes += size
            }
            return summary.isEmpty ? "当前任务" : summary
        }
    }
}
