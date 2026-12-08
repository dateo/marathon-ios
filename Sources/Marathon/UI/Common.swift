import SwiftUI
import UIKit

/// Lays its children out left to right and wraps onto new lines (chips, buttons).
struct FlowLayout: Layout {
    var spacing: CGFloat = Dateo.space2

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
/// the only signal. Height 22, padding `space-2`, `radius-sm`, `caption` 500, sentence case.
struct StatusBadge: View {
    var word: String
    var tone: Tone
    var icon: Lucide? = nil
    var spinning = false

    var body: some View {
        HStack(spacing: Dateo.space1) {
            if let icon { IconView(icon, size: 14, spinning: spinning) }
            Text(Format.sentence(word)).dateoText(.caption, weight: 500).lineLimit(1)
        }
        .padding(.horizontal, Dateo.space2)
        .frame(minHeight: Theme.badgeH)
        .background(tone.soft, in: RoundedRectangle(cornerRadius: Theme.radiusSm))
        .foregroundStyle(tone.fg)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - EmptyState

/// What a region shows when it has nothing to show: the icon in its tile, a plural
/// title, one sentence, and the one thing to do next. The error variant has
/// `circle-x` in `danger`, what failed, the cause and the next step, and Retry.
struct EmptyState<Actions: View>: View {
    var icon: Lucide
    var title: String
    var message: String?
    var isError = false
    @ViewBuilder var actions: Actions

    init(icon: Lucide, title: String, message: String? = nil, @ViewBuilder actions: () -> Actions) {
        self.icon = icon
        self.title = title
        self.message = message
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: Dateo.space2) {
            IconView(isError ? .circleX : icon, size: 24)
                .foregroundStyle(isError ? Theme.danger : Theme.fgMuted)
                .frame(width: Dateo.space10 + Dateo.space2, height: Dateo.space10 + Dateo.space2)
                .background(Theme.bgSubtle, in: RoundedRectangle(cornerRadius: Theme.radiusLg))
            Text(title).dateoText(.sectionTitle).foregroundStyle(Theme.fg).multilineTextAlignment(.center)
            if let message {
                Text(message).dateoText(.table).foregroundStyle(Theme.fgMuted).multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            actions
        }
        .padding(.vertical, Dateo.space8)
        .padding(.horizontal, Dateo.space6)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
}

extension EmptyState where Actions == EmptyView {
    init(icon: Lucide, title: String, message: String? = nil) {
        self.init(icon: icon, title: title, message: message) { EmptyView() }
    }
}

extension EmptyState where Actions == RetryButton {
    /// The error variant: what failed (`title`), the cause and the next step, and Retry.
    init(errorTitle title: String, error: String, retry: @escaping () async -> Void) {
        self.init(icon: .circleX, title: title, message: Problem.sentence(error)) { RetryButton(action: retry) }
        self.isError = true
    }
}

/// The Retry action of an error state.
struct RetryButton: View {
    var action: () async -> Void
    @State private var busy = false

    var body: some View {
        Button {
            busy = true
            Task { await action(); busy = false }
        } label: { ButtonLabel("Retry", icon: .refreshCw, busy: busy) }
            .buttonStyle(DateoButtonStyle(role: .standard, fullWidth: false))
            .disabled(busy)
    }
}

// MARK: - Problems (Content: what failed, what it means, what to do)

enum Problem {
    /// The cause in plain words, then the next step. Never the raw message alone.
    static func sentence(_ raw: String) -> String {
        let cause = plain(raw)
        return "\(cause) Check that this phone reaches the stack, then retry."
    }

    /// A transport error said in plain words; other messages stay as the stack wrote them.
    static func plain(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("timed out") { return "The stack did not answer in time." }
        if lower.contains("offline") || lower.contains("not connected to the internet") { return "This phone is offline." }
        if lower.contains("could not connect") || lower.contains("cannot connect") || lower.contains("could not be found") {
            return "The stack cannot be reached."
        }
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "The stack gave no reason." }
        let s = Format.sentence(t)
        return s.hasSuffix(".") ? s : s + "."
    }
}

// MARK: - LoadingStates

/// First load of a region: nothing for 300 ms, then skeleton cards in the shape of
/// the region's rows; the shimmer sweeps `bg-subtle` to `bg-sunken` over 1.4 s,
/// static under reduced motion.
struct LoadingSkeleton: View {
    var rows = 4
    @State private var shown = false
    @State private var phase = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Dateo.space3) {
            if shown {
                ForEach(0..<rows, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: Dateo.space2) {
                        block(width: 96, height: 12)
                        block(width: nil, height: 12)
                        block(width: 160, height: 12)
                    }
                    .padding(Dateo.space4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.bgSurface, in: RoundedRectangle(cornerRadius: Theme.radiusLg))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusLg).stroke(Theme.border, lineWidth: 1))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Dateo.space4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement()
        .accessibilityLabel("Loading")
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            shown = true
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: true)) { phase = true }
        }
    }

    private func block(width: CGFloat?, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: Theme.radiusSm)
            .fill(phase ? Theme.bgSunken : Theme.bgSubtle)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

// MARK: - Banner

/// A condition that lasts: the tone's icon, a 600 first sentence says what, the next
/// what it means; at most one action. Padding `space-3` `space-4`, `radius-md`, a 1 px
/// border in the soft ground's own colour, `table` text in `fg`.
struct Banner: View {
    var tone: Tone
    var title: String
    var message: String? = nil
    var actionTitle: String? = nil
    var action: (() async -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: Dateo.space3) {
            IconView(icon, size: 16)
                .foregroundStyle(tone.fg)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: Dateo.space1) {
                Text(title).dateoText(.table, weight: 600).foregroundStyle(Theme.fg)
                if let message { Text(message).dateoText(.table).foregroundStyle(Theme.fg) }
                if let actionTitle, let action {
                    BannerAction(title: actionTitle, action: action).padding(.top, Dateo.space1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Dateo.space3)
        .padding(.horizontal, Dateo.space4)
        .background(tone.soft, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(tone.soft, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private var icon: Lucide {
        switch tone {
        case .danger: return .circleX
        case .warning: return .triangleAlert
        case .success: return .circleCheck
        case .info, .neutral: return .info
        }
    }
}

extension Banner {
    /// A failure that lasts, with its cause, the next step and Retry.
    static func error(_ title: String, _ error: String, retry: (() async -> Void)? = nil) -> Banner {
        Banner(tone: .danger, title: title, message: Problem.sentence(error),
               actionTitle: retry == nil ? nil : "Retry", action: retry)
    }
}

private struct BannerAction: View {
    var title: String
    var action: () async -> Void
    @State private var busy = false
    var body: some View {
        Button {
            busy = true
            Task { await action(); busy = false }
        } label: { ButtonLabel(title, icon: title == "Retry" ? .refreshCw : nil, busy: busy) }
            .buttonStyle(DateoButtonStyle(role: .standard, fullWidth: false))
            .disabled(busy)
    }
}

// MARK: - Buttons

/// The three button roles: one primary per region, the default (outlined) and
/// danger outline. `target-touch` tall, `radius-md`, `type-label`, padding `space-3`,
/// pressed moves down 1 pt (none under reduced motion); label = verb + object.
struct DateoButtonStyle: ButtonStyle {
    enum Role { case primary, standard, danger }
    var role: Role = .standard
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        DateoButtonBody(configuration: configuration, role: role, fullWidth: fullWidth)
    }
}

private struct DateoButtonBody: View {
    var configuration: ButtonStyleConfiguration
    var role: DateoButtonStyle.Role
    var fullWidth: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pressed = configuration.isPressed
        configuration.label
            .dateoText(.label)
            .lineLimit(1)
            .padding(.horizontal, Dateo.space3)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: Theme.targetTouch)
            .foregroundStyle(fg)
            .background(bg(pressed), in: RoundedRectangle(cornerRadius: Theme.radiusMd))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(border, lineWidth: role == .primary ? 0 : 1))
            .opacity(isEnabled ? 1 : 0.5)
            .offset(y: pressed && !reduceMotion ? 1 : 0)
            .animation(Motion.ui(pressed ? Dateo.durationPress : Dateo.durationOut, reduce: reduceMotion), value: pressed)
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

/// A button's content: Lucide icon left of the label, or (after 300 ms) a spinner while busy.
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
        HStack(spacing: Dateo.space2) {
            if busy { IconView(.loaderCircle, size: 16, spinning: true, delayed: true) } else if let icon { IconView(icon, size: 16) }
            Text(title)
        }
    }
}

/// An icon-only control with a `target-touch` hit area around its glyph.
struct IconButtonLabel: View {
    var icon: Lucide
    var size: CGFloat = 20
    var body: some View {
        IconView(icon, size: size)
            .frame(minWidth: Theme.targetTouch, minHeight: Theme.targetTouch)
            .contentShape(Rectangle())
    }
}

/// The row's ⋯ menu: the same actions as its swipe and long-press shortcuts, always visible.
struct RowMenu<Items: View>: View {
    var label: String
    @ViewBuilder var items: Items
    var body: some View {
        Menu { items } label: { IconButtonLabel(icon: .ellipsis) }
            .buttonStyle(.borderless)
            .foregroundStyle(Theme.fgMuted)
            .accessibilityLabel(label)
    }
}

// MARK: - Card

/// The one card style: `bg-surface`, 1 px `border`, `radius-lg`.
struct Card<Content: View>: View {
    var padding: CGFloat = Dateo.space4
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Dateo.space3) { content }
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
        Text(title).dateoText(.label).foregroundStyle(Theme.fgMuted).dateoHeader()
    }
}

// MARK: - Formatting (Content rules)

enum Format {
    private static let nbsp = "\u{00A0}"

    /// Sentence case for a word from the stack ("leader" -> "Leader").
    static func sentence(_ s: String) -> String {
        guard let first = s.first, first.isLowercase else { return s }
        return first.uppercased() + s.dropFirst()
    }

    /// "Just now", "2 min ago", "3 h ago", "4 days ago".
    static func relative(_ d: Date?, now: Date = Date()) -> String {
        guard let d, d.timeIntervalSince1970 > 0 else { return "—" }
        let s = Int(now.timeIntervalSince(d))
        if s < 45 { return "Just now" }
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

    /// The clock time of a moment today ("10:42").
    static func clock(_ d: Date) -> String {
        d.formatted(date: .omitted, time: .shortened)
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

    /// An attention count for a badge: nothing for 0, capped at "99+".
    static func count(_ n: Int) -> String? {
        n <= 0 ? nil : n > 99 ? "99+" : "\(n)"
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

/// A search field as a dateo input (not the system's glass capsule): `bg-surface`,
/// 1 px `control-border`, `radius-md`, 44 pt high, a 16 pt Lucide search icon and
/// 16 pt text, in a band on the page ground above the list.
struct SearchField: View {
    var prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: Dateo.space2) {
            IconView(.search, size: 16).foregroundStyle(Theme.fgSubtle)
            TextField(prompt, text: $text)
                .inputText()
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: { IconButtonLabel(icon: .x) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.fgSubtle)
                    .accessibilityLabel("Clear the search")
                    .padding(.trailing, -Dateo.space3)
            }
        }
        .inputStyle()
        .padding(.horizontal, Dateo.space4)
        .padding(.vertical, Dateo.space2)
        .background(Theme.bgPage)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 1) }
    }
}

/// A segmented control (SegmentedControl): a `bg-subtle` track with a 1 px
/// `control-border` and `radius-md`, 44 pt high; the selected segment on
/// `bg-surface` with `fg` text, the others `fg-muted`, labels in `label` 500.
struct Segmented<Value: Hashable>: View {
    var label: String
    @Binding var selection: Value
    var options: [(value: Value, title: String)]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, o in
                let on = o.value == selection
                Button {
                    withAnimation(Motion.ui(Dateo.durationIn, reduce: reduceMotion)) { selection = o.value }
                    Haptics.selection()
                } label: {
                    Text(o.title).dateoText(.label, weight: 500).lineLimit(1)
                        .foregroundStyle(on ? Theme.fg : Theme.fgMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: Theme.radiusSm).fill(Theme.bgSurface)
                                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusSm).stroke(Theme.border, lineWidth: 1))
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(Dateo.space1)
        .frame(height: Theme.targetTouch)
        .background(Theme.bgSubtle, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(Theme.controlBorder, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}
