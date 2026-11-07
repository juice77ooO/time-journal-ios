import SwiftUI

enum JournalTheme {
    static let ink = Color(red: 0.20, green: 0.12, blue: 0.30)
    static let muted = Color(red: 0.27, green: 0.20, blue: 0.33)
    static let purple = Color(red: 0.43, green: 0.30, blue: 0.89)
    static let pink = Color(red: 0.98, green: 0.78, blue: 0.87)

    static let background = LinearGradient(
        colors: [Color(red: 1.0, green: 0.91, blue: 0.95),
                 Color(red: 0.94, green: 0.88, blue: 1.0),
                 Color(red: 0.96, green: 0.94, blue: 1.0)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

struct GlassCard<Content: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content
            .background {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(dynamicTypeSize.isAccessibilitySize ? Color.white :
                          reduceTransparency ? Color(red: 0.98, green: 0.95, blue: 1) :
                          Color.white.opacity(0.46))
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(.white.opacity(0.8), lineWidth: 1)
                    }
                    .shadow(color: JournalTheme.purple.opacity(0.10), radius: 20, y: 10)
            }
    }
}

struct PrimaryCapsule: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(LinearGradient(colors: [Color(red: 0.50, green: 0.34, blue: 0.80), JournalTheme.purple],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct SecondaryCapsule: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(JournalTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(.white.opacity(configuration.isPressed ? 0.35 : 0.6), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.9), lineWidth: 1))
    }
}

enum JournalFormat {
    static func duration(_ seconds: TimeInterval) -> String {
        let whole = max(0, Int(seconds.rounded(.down)))
        let hours = whole / 3600
        let minutes = (whole % 3600) / 60
        let rest = whole % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, rest) }
        return String(format: "%02d:%02d", minutes, rest)
    }

    static func minutes(_ seconds: TimeInterval) -> String {
        if seconds > 0 && seconds < 60 { return "少于 1 分钟" }
        let rounded = Int((seconds / 60).rounded())
        return "\(rounded) 分钟"
    }

    static func signed(_ seconds: TimeInterval?) -> String {
        guard let seconds else { return "未设置" }
        if seconds == 0 { return "0 分钟" }
        let prefix = seconds > 0 ? "+" : "−"
        let absolute = abs(seconds)
        if absolute < 1 { return "\(prefix)少于 1 秒" }
        if absolute < 60 { return "\(prefix)\(Int(absolute.rounded(.down))) 秒" }
        return "\(prefix)\(minutes(absolute))"
    }

    static func dateTime(_ date: Date?) -> String {
        guard let date else { return "未设置" }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
