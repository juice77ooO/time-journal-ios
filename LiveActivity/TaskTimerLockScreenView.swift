import ActivityKit
import SwiftUI

struct TaskTimerLockScreenView: View {
    let state: TaskTimerActivityAttributes.ContentState
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .subheadline) private var titleSize = 16.0
    @ScaledMetric(relativeTo: .caption) private var labelSize = 12.0
    @ScaledMetric(relativeTo: .caption2) private var stateSize = 11.0
    @ScaledMetric(relativeTo: .largeTitle) private var elapsedSize = 44.0
    @ScaledMetric(relativeTo: .title3) private var estimateSize = 23.0

    private var isDark: Bool { state.systemUsesDarkAppearance ?? (colorScheme == .dark) }
    private var background: Color { isDark ? .black : .white }
    private var primary: Color { isDark ? .white : .black }
    private let timer = Color(.sRGB, red: 124 / 255, green: 92 / 255, blue: 1)
    private var usesCompactSpacing: Bool { dynamicTypeSize >= .xxLarge }

    var body: some View {
        VStack(alignment: .leading, spacing: usesCompactSpacing ? 6 : 8) {
            HStack(alignment: .top, spacing: 10) {
                Text(state.taskTitle ?? "当前任务")
                    .font(.system(size: min(titleSize, 20), weight: .semibold))
                    .foregroundStyle(primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("lock-task-title")
                status
            }
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 1) {
                    metricLabel("实际用时", color: timer)
                    TaskTimerElapsedText(state: state)
                        .font(.system(size: min(elapsedSize, 50), weight: .semibold))
                        .foregroundStyle(timer)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .minimumScaleFactor(0.7)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("lock-actual")

                VStack(alignment: .trailing, spacing: 3) {
                    metricLabel("预计用时")
                    Text(state.estimatedDisplayTime)
                        .font(.system(size: min(estimateSize, 28), weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(primary)
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
                .padding(.bottom, 3)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("lock-estimate")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, usesCompactSpacing ? 10 : 14)
        .background(background)
        .activityBackgroundTint(background)
        .activitySystemActionForegroundColor(primary)
        .accessibilityElement(children: .contain)
    }

    private var status: some View {
        HStack(spacing: 4) {
            Image(systemName: state.isRunning ? "play.fill" : "pause.fill")
                .accessibilityHidden(true)
            Text(state.isRunning ? "计时中" : "已暂停")
        }
        .font(.system(size: min(stateSize, 14), weight: .semibold))
        .foregroundStyle(primary)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lock-state")
    }

    private func metricLabel(_ label: String, color: Color? = nil) -> some View {
        Text(label)
            .font(.system(size: min(labelSize, 16), weight: .medium))
            .foregroundStyle(color ?? primary)
            .lineLimit(1)
    }
}

/// Both system presentations render the same persisted effective-time origin.
struct TaskTimerElapsedText: View {
    let state: TaskTimerActivityAttributes.ContentState

    var body: some View {
        Group {
            if #available(iOS 18.0, *), state.isRunning, let start = state.countingFrom {
                Text(.durationOffset(to: start),
                     format: .time(pattern: .hourMinute(padHourToLength: 2, roundSeconds: .towardZero)))
            } else {
                Text(state.displayTime)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}
