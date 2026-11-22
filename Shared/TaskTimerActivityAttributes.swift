import ActivityKit
import Foundation

struct TaskTimerActivityAttributes: ActivityAttributes {
    let taskID: UUID

    struct ContentState: Codable, Hashable {
        let elapsedMinutes: Int
        let isRunning: Bool
        var countingFrom: Date? = nil

        var displayTime: String {
            String(format: "%02d:%02d", elapsedMinutes / 60, elapsedMinutes % 60)
        }
    }
}
