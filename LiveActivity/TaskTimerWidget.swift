import ActivityKit
import SwiftUI
import WidgetKit

@main
struct TaskTimerWidget: Widget {
    private let accent = Color(.sRGB, red: 124 / 255, green: 92 / 255, blue: 1)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TaskTimerActivityAttributes.self) { context in
            TaskTimerLockScreenView(state: context.state)
                .activityBackgroundTint(TaskTimerLockScreenView.background)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    timerIcon(context.state)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    timerText(context.state)
                }
            } compactLeading: {
                timerIcon(context.state)
            } compactTrailing: {
                timerText(context.state)
            } minimal: {
                timerIcon(context.state)
            }
            .keylineTint(accent)
        }
    }

    private func timerIcon(_ state: TaskTimerActivityAttributes.ContentState) -> some View {
        Image(systemName: state.isRunning ? "play.circle" : "pause.circle")
            .font(.system(size: 19, weight: .medium))
            .foregroundStyle(accent)
            .accessibilityIdentifier(state.isRunning ? "island-running" : "island-paused")
            .accessibilityLabel(state.isRunning ? "开始图标" : "暂停图标")
            .accessibilityValue(state.isRunning ? "计时中" : "已暂停")
    }

    private func timerText(_ state: TaskTimerActivityAttributes.ContentState) -> some View {
        TaskTimerElapsedText(state: state)
        .frame(width: 58, alignment: .trailing)
        .font(.subheadline.weight(.semibold))
        .monospacedDigit()
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityIdentifier("island-elapsed")
    }
}
