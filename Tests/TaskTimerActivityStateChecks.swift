import Foundation

@main
struct TaskTimerActivityStateChecks {
    static func main() throws {
        typealias State = TaskTimerActivityAttributes.ContentState
        let legacy = Data(#"{"elapsedMinutes":61,"isRunning":false}"#.utf8)
        let decoded = try JSONDecoder().decode(State.self, from: legacy)
        precondition(decoded.taskTitle == nil && decoded.estimatedMinutes == nil)
        precondition(decoded.countingFrom == nil && decoded.displayTime == "01:01")
        precondition(decoded.systemUsesDarkAppearance == nil)
        precondition(decoded.estimatedDisplayTime == "未设置")

        let current = State(elapsedMinutes: 0, isRunning: true, countingFrom: .now,
                            taskTitle: "整理需求与验收标准", estimatedMinutes: 90, systemUsesDarkAppearance: true)
        let roundTrip = try JSONDecoder().decode(State.self, from: JSONEncoder().encode(current))
        precondition(roundTrip == current)
        precondition(roundTrip.estimatedDisplayTime == "01:30")
        precondition(State(elapsedMinutes: 150, isRunning: false, estimatedMinutes: 45).displayTime == "02:30")
        precondition(State(elapsedMinutes: 0, isRunning: false, estimatedMinutes: 0).estimatedDisplayTime == "未设置")
        let attributes = TaskTimerActivityAttributes(taskID: UUID())
        let attributesSize = try JSONEncoder().encode(attributes).count
        for title in [String(repeating: "需求👩🏽‍💻", count: 500), String(repeating: "\u{0000}", count: 600)] {
            let summary = State.titleForActivity(title)
            precondition(summary.utf8.count <= 512 && title.hasPrefix(summary))
            let bounded = State(elapsedMinutes: 0, isRunning: true, countingFrom: .now,
                                taskTitle: summary, estimatedMinutes: 45)
            let size = try JSONEncoder().encode(bounded).count + attributesSize
            precondition(size < 4096)
        }
        print("PASS: legacy decoding, state round trip, HH:mm, missing estimate, Unicode summary and 4 KB payload checks")
    }
}
