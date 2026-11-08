import SwiftUI

enum JournalTheme {
    static let ink = Color(red: 0.14, green: 0.23, blue: 0.21)
    static let muted = Color(red: 0.34, green: 0.41, blue: 0.40)
    static let accent = Color(red: 0.16, green: 0.38, blue: 0.32)
    static let surface = Color(red: 0.98, green: 0.99, blue: 0.99)
    static let softAccent = Color(red: 0.85, green: 0.93, blue: 0.89)
    static let pausedAccent = Color(red: 0.58, green: 0.35, blue: 0.15)
    static let pausedTrack = Color(red: 0.89, green: 0.83, blue: 0.75)
    static let background = LinearGradient(
        colors: [Color(red: 225.0 / 255, green: 252.0 / 255, blue: 241.0 / 255),
                 Color(red: 247.0 / 255, green: 249.0 / 255, blue: 252.0 / 255)],
        startPoint: .top, endPoint: .bottom
    )
}

/// Values at the default Dynamic Type size; all roles scale with user settings.
enum JournalTextStyle {
    case pageTitle, sectionTitle, taskName, auxiliary

    var size: CGFloat {
        switch self {
        case .pageTitle: 20
        case .sectionTitle, .taskName: 17
        case .auxiliary: 15
        }
    }

    var weight: Font.Weight {
        switch self {
        case .pageTitle: .bold
        case .sectionTitle, .taskName: .semibold
        case .auxiliary: .regular
        }
    }

    var relativeTo: Font.TextStyle {
        switch self {
        case .pageTitle: .title3
        case .sectionTitle, .taskName: .headline
        case .auxiliary: .subheadline
        }
    }
}

private struct JournalFont: ViewModifier {
    let style: JournalTextStyle
    @ScaledMetric private var size: CGFloat

    init(style: JournalTextStyle) {
        self.style = style
        _size = ScaledMetric(wrappedValue: style.size, relativeTo: style.relativeTo)
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: style.weight))
    }
}

private struct JournalNavigationTitle: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String

    private var heading: some View {
        Text(title)
            .journalFont(.pageTitle)
            .foregroundStyle(JournalTheme.ink)
            .accessibilityAddTraits(.isHeader)
    }

    func body(content: Content) -> some View {
        Group {
                // The native navigation bar cannot grow to fit accessibility titles.
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 0) {
                        heading
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                        content.clipped()
                    }
                    .background(JournalTheme.background.ignoresSafeArea())
                } else {
                    content
                }
        }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if dynamicTypeSize.isAccessibilitySize {
                        Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                    } else {
                        heading
                    }
                }
            }
    }
}

extension View {
    func journalFont(_ style: JournalTextStyle) -> some View {
        modifier(JournalFont(style: style))
    }

    func journalNavigationTitle(_ title: String) -> some View {
        modifier(JournalNavigationTitle(title: title))
    }

    func journalPage() -> some View {
        journalFont(.auxiliary)
            .tint(JournalTheme.accent)
            .background(JournalTheme.background.ignoresSafeArea())
    }
}

struct JournalCard<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content.background(JournalTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct PrimaryCapsule: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .journalFont(.sectionTitle)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(JournalTheme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct SecondaryCapsule: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .journalFont(.sectionTitle)
            .foregroundStyle(JournalTheme.accent)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(JournalTheme.softAccent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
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
