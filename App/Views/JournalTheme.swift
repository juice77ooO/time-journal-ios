import SwiftUI
import UIKit

enum JournalTheme {
    static let accent = color(0x7C5CFF)
    static let softAccent = color(0xEEE7FF)
    static let backgroundTop = color(0xF1EBFF)
    static let backgroundMiddle = color(0xF7F4FF)
    static let backgroundBottom = color(0xFAFAFE)
    static let ink = color(0x2B3951)
    static let muted = color(0x728095)
    static let subdued = color(0x919CAA)
    static let surface = color(0xFFFFFF)
    static let onAccent = surface
    static let divider = color(0xE9E5F2)
    static let background = LinearGradient(
        colors: [backgroundTop, backgroundMiddle, backgroundBottom],
        startPoint: .top, endPoint: .bottom
    )

    private static func color(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255,
              green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255, opacity: 1)
    }

    /// Color-only overrides; the system owns control structure, sizing and interaction.
    @MainActor static func configureNativeAppearance() {
        let segment = UISegmentedControl.appearance()
        segment.backgroundColor = .clear
        segment.selectedSegmentTintColor = UIColor(surface)
        let clear = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 31)).image { _ in }
        segment.setBackgroundImage(clear, for: .normal, barMetrics: .default)
        segment.setBackgroundImage(clear, for: .selected, barMetrics: .default)
        for states: (UIControl.State, UIControl.State) in [(.normal, .normal), (.selected, .normal), (.normal, .selected)] {
            segment.setDividerImage(clear, forLeftSegmentState: states.0, rightSegmentState: states.1, barMetrics: .default)
        }
        segment.setTitleTextAttributes([.foregroundColor: UIColor(muted)], for: .normal)
        segment.setTitleTextAttributes([.foregroundColor: UIColor(ink)], for: .selected)

        configureTabBar(UITabBar.appearance())
        UITableView.appearance().separatorColor = UIColor(divider)
    }

    @MainActor static func configureTabBar(_ tab: UITabBar) {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(surface)
        appearance.shadowColor = .clear
        appearance.selectionIndicatorTintColor = UIColor(softAccent)
        for item in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance,
                     appearance.compactInlineLayoutAppearance] {
            item.normal.iconColor = UIColor(muted)
            item.normal.titleTextAttributes = [.foregroundColor: UIColor(muted)]
            item.selected.iconColor = UIColor(accent)
            item.selected.titleTextAttributes = [.foregroundColor: UIColor(accent)]
        }
        tab.standardAppearance = appearance
        tab.scrollEdgeAppearance = appearance
        tab.tintColor = UIColor(accent)
        tab.unselectedItemTintColor = UIColor(muted)
    }
}

/// Paint behind the native picker; its labels, touch targets and accessibility stay native.
private struct JournalSegmentColors: ViewModifier {
    let selection: Int
    let count: Int

    func body(content: Content) -> some View {
        content.background {
            GeometryReader { geometry in
                let radius: CGFloat = if #available(iOS 26, *) { geometry.size.height / 2 } else { 8 }
                let width = geometry.size.width / CGFloat(count)
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: radius).fill(JournalTheme.softAccent)
                    RoundedRectangle(cornerRadius: max(0, radius - 2))
                        .fill(JournalTheme.surface)
                        .frame(width: max(0, width - 4), height: max(0, geometry.size.height - 4))
                        .offset(x: CGFloat(selection) * width + 2)
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// Draw the palette over the existing tab bar using its own item and label frames.
/// Native tab items retain navigation, hit testing, accessibility and safe-area layout.
struct JournalTabBarColors: UIViewRepresentable {
    let selection: Int

    func makeUIView(context: Context) -> UIView { StylingView() }
    func updateUIView(_ uiView: UIView, context: Context) {
        (uiView as? StylingView)?.refresh(selection: selection)
    }

    private final class StylingView: UIView {
        private var lastSelection: Int?

        func refresh(selection: Int) {
            guard lastSelection != selection else { return }
            lastSelection = selection
            DispatchQueue.main.async { [weak self] in self?.applyColors() }
            // Re-read the native frames after the system's selection animation settles.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self, self.lastSelection == selection else { return }
                self.applyColors()
            }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            DispatchQueue.main.async { [weak self] in self?.applyColors() }
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            DispatchQueue.main.async { [weak self] in self?.applyColors() }
        }
        func applyColors() {
            guard let window else { return }
            visit(window)
        }
        private func visit(_ view: UIView) {
            if let tab = view as? UITabBar {
                let paint = tab.subviews.compactMap { $0 as? PaletteView }.first ?? PaletteView()
                guard paint.update(from: tab) else {
                    paint.restoreNativeRendering()
                    paint.removeFromSuperview()
                    return
                }
                for child in tab.subviews where child !== paint { paint.maskNativeRendering(child) }
                paint.frame = tab.bounds
                if paint.superview == nil { tab.addSubview(paint) }
                tab.bringSubviewToFront(paint)
                paint.setNeedsDisplay()
                return
            }
            view.subviews.forEach { visit($0) }
        }
    }

    private final class PaletteView: UIView {
        struct Item {
            let frame: CGRect
            let imageFrame: CGRect
            let textFrame: CGRect
            let font: UIFont
            let image: UIImage?
            let title: String
            let selected: Bool
        }
        var items: [Item] = []
        private struct NativeMask {
            weak var view: UIView?
            let original: CALayer?
        }
        private var masks: [ObjectIdentifier: NativeMask] = [:]

        func maskNativeRendering(_ view: UIView) {
            let key = ObjectIdentifier(view)
            if masks[key] == nil { masks[key] = NativeMask(view: view, original: view.layer.mask) }
            // A rendering mask preserves the native views' accessibility and hit testing.
            let mask = CALayer()
            mask.frame = view.bounds
            view.layer.mask = mask
        }

        func restoreNativeRendering() {
            for saved in masks.values { saved.view?.layer.mask = saved.original }
            masks.removeAll()
        }

        init() {
            super.init(frame: .zero)
            backgroundColor = .clear
            isUserInteractionEnabled = false
            accessibilityElementsHidden = true
            isOpaque = false
            clipsToBounds = true
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        private func descendants(_ view: UIView, accessibleOnly: Bool = false) -> [UIView] {
            view.subviews.filter {
                !($0 is PaletteView) && !$0.isHidden && (!accessibleOnly || !$0.accessibilityElementsHidden)
            }.flatMap { [$0] + descendants($0, accessibleOnly: accessibleOnly) }
        }
        func update(from tab: UITabBar) -> Bool {
            let views = (tab.accessibilityElements?.compactMap { $0 as? UIView } ?? []) +
                descendants(tab, accessibleOnly: true)
            var result: [Item] = []
            for item in tab.items ?? [] {
                guard let title = item.title,
                      let button = views.first(where: {
                          $0.accessibilityLabel == title && $0.accessibilityTraits.contains(.button) &&
                          $0.convert($0.bounds, to: tab).intersection(tab.bounds).width > 20 &&
                          $0.convert($0.bounds, to: tab).intersection(tab.bounds).height > 20
                      }) else { return false }
                let nativeFrame = button.convert(button.bounds, to: tab)
                let accessibleFrame = tab.window.map { window in
                    tab.convert(window.convert(button.accessibilityFrame, from: window.screen.coordinateSpace), from: window)
                } ?? nativeFrame
                let frame = accessibleFrame.width > 20 && accessibleFrame.height > 20 ? accessibleFrame : nativeFrame
                func alignedFrame(_ view: UIView) -> CGRect {
                    let original = view.convert(view.bounds, to: tab)
                    let xScale = frame.width / nativeFrame.width
                    let yScale = frame.height / nativeFrame.height
                    return CGRect(x: frame.minX + (original.minX - nativeFrame.minX) * xScale,
                                  y: frame.minY + (original.minY - nativeFrame.minY) * yScale,
                                  width: original.width * xScale, height: original.height * yScale)
                }
                let children = descendants(button)
                let image = children.compactMap { $0 as? UIImageView }.first { $0.image != nil }
                let label = children.compactMap { $0 as? UILabel }.first { $0.text == title }
                let selected = item === tab.selectedItem
                result.append(Item(frame: frame,
                    imageFrame: image.map(alignedFrame) ?? CGRect(x: frame.midX - 12, y: frame.minY + 8, width: 24, height: 24),
                    textFrame: label.map(alignedFrame) ?? CGRect(x: frame.minX, y: frame.maxY - 16, width: frame.width, height: 14),
                    font: label?.font ?? .systemFont(ofSize: 10, weight: .medium),
                    image: selected ? (item.selectedImage ?? item.image) : item.image,
                    title: title, selected: selected))
            }
            items = result
            return !items.isEmpty
        }
        override func draw(_ rect: CGRect) {
            guard let first = items.first else { return }
            let group = items.dropFirst().reduce(first.frame) { $0.union($1.frame) }.insetBy(dx: -4, dy: -4)
            UIColor(JournalTheme.surface).setFill()
            UIBezierPath(roundedRect: group, cornerRadius: group.height / 2).fill()
            for item in items {
                if item.selected {
                    UIColor(JournalTheme.softAccent).setFill()
                    UIBezierPath(roundedRect: item.frame, cornerRadius: item.frame.height / 2).fill()
                }
                let color = UIColor(item.selected ? JournalTheme.accent : JournalTheme.muted)
                item.image?.withTintColor(color, renderingMode: .alwaysOriginal).draw(in: item.imageFrame)
                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = .center
                (item.title as NSString).draw(in: item.textFrame, withAttributes: [
                    .font: item.font, .foregroundColor: color, .paragraphStyle: paragraph
                ])
            }
        }
    }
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
    func journalSegmentColors(selection: Int, count: Int = 2) -> some View {
        modifier(JournalSegmentColors(selection: selection, count: count))
    }
    func journalFont(_ style: JournalTextStyle) -> some View {
        modifier(JournalFont(style: style))
    }

    func journalNavigationTitle(_ title: String) -> some View {
        modifier(JournalNavigationTitle(title: title))
    }

    func journalPage() -> some View {
        journalFont(.auxiliary)
            .foregroundStyle(JournalTheme.ink)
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
            .foregroundStyle(JournalTheme.onAccent)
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
