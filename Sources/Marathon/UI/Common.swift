import SwiftUI
import UIKit

/// Lays its children out left to right and wraps onto new lines (chips, buttons).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let w = rows.map(\.width).max() ?? 0
        let h = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.indices {
                let s = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: min(s.width, bounds.width), height: s.height))
                x += min(s.width, bounds.width) + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for (i, v) in subviews.enumerated() {
            let s = v.sizeThatFits(.unspecified)
            let w = min(s.width, width)
            if !rows[rows.count - 1].indices.isEmpty, rows[rows.count - 1].width + spacing + w > width {
                rows.append(Row())
            }
            var r = rows[rows.count - 1]
            r.width += (r.indices.isEmpty ? 0 : spacing) + w
            r.height = max(r.height, s.height)
            r.indices.append(i)
            rows[rows.count - 1] = r
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}

enum Haptics {
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
}

// MARK: - StatusBadge

/// State as a word on its soft ground, with an optional icon: colour is never
/// the only signal (StatusBadge).
struct StatusBadge: View {
    var word: String
    var tone: Tone
    var icon: Lucide? = nil
    var spinning = false

    var body: some View {
        HStack(spacing: 4) {
            if let icon { IconView(icon, size: 14, spinning: spinning) }
            Text(word).font(.custom(Plex.medium, size: 12.5, relativeTo: .caption)).lineLimit(1)
        }
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(tone.soft, in: RoundedRectangle(cornerRadius: Theme.radiusSm))
        .foregroundStyle(tone.fg)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - EmptyState

/// What a region shows when it has nothing to show: a plural title, one
/// sentence, and the one thing to do next.
struct EmptyState<Actions: View>: View {
    var icon: Lucide
    var title: String
    var message: String?
    @ViewBuilder var actions: Actions

    init(icon: Lucide, title: String, message: String? = nil, @ViewBuilder actions: () -> Actions) {
        self.icon = icon
        self.title = title
        self.message = message
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: Theme.space(3)) {
            IconView(icon, size: 24).foregroundStyle(Theme.fgMuted)
            Text(title).font(.sectionTitle).foregroundStyle(Theme.fg).multilineTextAlignment(.center)
            if let message {
                Text(message).font(.tableText).foregroundStyle(Theme.fgMuted).multilineTextAlignment(.center)
            }
            actions
        }
        .padding(Theme.space(8))
        .frame(maxWidth: .infinity)
    }
}

extension EmptyState where Actions == EmptyView {
    init(icon: Lucide, title: String, message: String? = nil) {
        self.init(icon: icon, title: title, message: message) { EmptyView() }
    }
}

// MARK: - Banner

/// A condition that lasts: a bold first sentence says what, the next what it means.
struct Banner: View {
    var tone: Tone
    var title: String
    var message: String? = nil

    var body: some View {
        HStack(alignment: .top, spacing: Theme.space(2)) {
            IconView(tone == .danger ? .triangleAlert : tone == .warning ? .triangleAlert : .info, size: 16)
                .foregroundStyle(tone.fg)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.labelText).foregroundStyle(Theme.fg)
                if let message { Text(message).font(.captionText).foregroundStyle(Theme.fgMuted) }
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.space(3))
        .background(tone.soft, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(tone.fg.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Buttons

/// The three button roles: one primary per region, the default (outlined) and
/// danger outline. 44 pt tall on touch, `radius-md`, label = verb + object.
struct DateoButtonStyle: ButtonStyle {
    enum Role { case primary, standard, danger }
    var role: Role = .standard
    var fullWidth = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.custom(Plex.medium, size: 16, relativeTo: .body))
            .lineLimit(1)
            .padding(.horizontal, Theme.space(4))
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: Theme.targetTouch)
            .foregroundStyle(fg)
            .background(bg(configuration.isPressed), in: RoundedRectangle(cornerRadius: Theme.radiusMd))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(border, lineWidth: role == .primary ? 0 : 1))
            .opacity(isEnabled ? 1 : 0.5)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.09), value: configuration.isPressed)
    }

    private var fg: Color {
        switch role {
        case .primary: return Theme.brandInk
        case .standard: return Theme.fg
        case .danger: return Theme.danger
        }
    }
    private var border: Color { role == .danger ? Theme.danger : Theme.controlBorder }
    private func bg(_ pressed: Bool) -> Color {
        switch role {
        case .primary: return pressed ? Theme.brandHover : Theme.brand
        case .standard, .danger: return pressed ? Theme.bgHover : Theme.bgSurface
        }
    }
}

extension ButtonStyle where Self == DateoButtonStyle {
    static var primary: DateoButtonStyle { DateoButtonStyle(role: .primary) }
    static var standard: DateoButtonStyle { DateoButtonStyle(role: .standard) }
    static var dangerOutline: DateoButtonStyle { DateoButtonStyle(role: .danger) }
}

/// A button's content: Lucide icon left of the label, or a spinner while busy.
struct ButtonLabel: View {
    var title: String
    var icon: Lucide?
    var busy = false

    init(_ title: String, icon: Lucide? = nil, busy: Bool = false) {
        self.title = title
        self.icon = icon
        self.busy = busy
    }

    var body: some View {
        HStack(spacing: Theme.space(2)) {
            if busy { IconView(.loaderCircle, size: 16, spinning: true) } else if let icon { IconView(icon, size: 16) }
            Text(title)
        }
    }
}

// MARK: - Card

/// The one card style: `bg-surface`, 1 px `border`, `radius-lg`.
struct Card<Content: View>: View {
    var padding: CGFloat = Theme.space(4)
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.space(3)) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.bgSurface, in: RoundedRectangle(cornerRadius: Theme.radiusLg))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusLg).stroke(Theme.border, lineWidth: 1))
    }
}

/// A section header in the dateo label style (sentence case, `fg-muted`).
struct SectionHeader: View {
    var title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(.labelText).foregroundStyle(Theme.fgMuted).textCase(nil)
    }
}

// MARK: - Formatting (Content rules)

enum Format {
    private static let nbsp = "\u{00A0}"

    /// "just now", "2 min ago", "3 h ago", "4 days ago".
    static func relative(_ d: Date?, now: Date = Date()) -> String {
        guard let d, d.timeIntervalSince1970 > 0 else { return "—" }
        let s = Int(now.timeIntervalSince(d))
        if s < 45 { return "just now" }
        if s < 3600 { return "\(max(1, s / 60))\(nbsp)min ago" }
        if s < 86400 { return "\(s / 3600)\(nbsp)h ago" }
        let days = s / 86400
        return days == 1 ? "1 day ago" : "\(days) days ago"
    }

    static func relative(seconds: Int64?) -> String {
        guard let s = seconds, s > 0 else { return "—" }
        return relative(Date(timeIntervalSince1970: TimeInterval(s)))
    }

    /// The absolute time, for accessibility and long presses.
    static func absolute(_ d: Date?) -> String {
        guard let d, d.timeIntervalSince1970 > 0 else { return "—" }
        return d.formatted(date: .abbreviated, time: .standard)
    }

    /// Thousands separators (8,412).
    static func number(_ n: Double) -> String {
        n.formatted(.number.precision(.fractionLength(0)))
    }

    /// Compact counts with a non-breaking space: 611 k, 2.8 M.
    static func tokens(_ n: Double) -> String {
        switch n {
        case 1_000_000_000...: return String(format: "%.1f", n / 1e9) + nbsp + "B"
        case 1_000_000...: return String(format: "%.1f", n / 1e6) + nbsp + "M"
        case 10_000...: return String(format: "%.0f", n / 1e3) + nbsp + "k"
        case 1_000...: return String(format: "%.1f", n / 1e3) + nbsp + "k"
        default: return number(n)
        }
    }

    static func cost(_ usd: Double) -> String {
        usd.formatted(.currency(code: "USD").precision(.fractionLength(usd < 100 ? 2 : 0)))
    }

    static func percent(_ share: Double) -> String {
        "\(Int((share * 100).rounded()))\(nbsp)%"
    }

    static func folder(_ path: String) -> String {
        let p = (path as NSString).lastPathComponent
        return p.isEmpty ? path : p
    }
}

extension View {
    /// Runs `action` every `interval` seconds while the view is on screen.
    func polling(every interval: TimeInterval, _ action: @escaping () async -> Void) -> some View {
        task {
            while !Task.isCancelled {
                await action()
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }
}
