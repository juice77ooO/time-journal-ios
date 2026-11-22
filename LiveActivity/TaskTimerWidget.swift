import ActivityKit
import SwiftUI
import WidgetKit

@main
struct TaskTimerWidget: Widget {
    private let accent = Color(.sRGB, red: 124 / 255, green: 92 / 255, blue: 1)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TaskTimerActivityAttributes.self) { context in
            HStack {
                timerIcon(context.state)
                Spacer()
                timerText(context.state)
            }
            .padding()
            .activityBackgroundTint(Color(.sRGB, red: 0.13, green: 0.10, blue: 0.20))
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
        Group {
            if #available(iOS 18.0, *), state.isRunning, let start = state.countingFrom {
                Text(.durationOffset(to: start),
                     format: .time(pattern: .hourMinute(padHourToLength: 2, roundSeconds: .towardZero)))
                    .frame(width: 58, alignment: .trailing)
            } else {
                Text(state.displayTime).fixedSize()
            }
        }
        .font(.subheadline.weight(.semibold))
        .monospacedDigit()
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityIdentifier("island-elapsed")
    }
}
