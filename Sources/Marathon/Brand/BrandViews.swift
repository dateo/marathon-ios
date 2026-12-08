import DateoTokens
import SwiftUI
import UIKit

// MARK: - Lucide icons

/// A Lucide icon as a shape: the 24-unit outline scaled to the frame.
struct LucideShape: Shape {
    var icon: Lucide
    func path(in rect: CGRect) -> Path {
        icon.unitPath.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / 24, y: rect.height / 24))
    }
}

/// A Lucide icon at one of the design system's sizes (14 in badges, 16 in
/// buttons and rows, 20 in lists, 24 in empty states), stroke 2 on its grid,
/// round caps and joins, in the current foreground style.
struct IconView: View {
    var icon: Lucide
    var size: CGFloat = 16
    var spinning = false
    /// A busy spinner shows only after 300 ms (LoadingStates); a state icon at once.
    var delayed = false
    @State private var angle: Double = 0
    @State private var visible = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ icon: Lucide, size: CGFloat = 16, spinning: Bool = false, delayed: Bool = false) {
        self.icon = icon
        self.size = size
        self.spinning = spinning
        self.delayed = delayed
        _visible = State(initialValue: !delayed)
    }

    var body: some View {
        LucideShape(icon: icon)
            .stroke(style: StrokeStyle(lineWidth: 2 * size / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(angle))
            .opacity(visible ? 1 : 0)
            .task {
                if delayed {
                    try? await Task.sleep(for: .milliseconds(300))
                    visible = true
                }
                // The spinner turns once per 0.9 s; under reduced motion it stays still.
                guard spinning, !reduceMotion else { return }
                withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { angle = 360 }
            }
            .accessibilityHidden(true)
    }
}

extension Lucide {
    private static var cache: [String: UIImage] = [:]

    /// The icon as a template image, for the places that only take images: 20 in the
    /// bottom navigation, 16 in menus and swipe actions (Iconography sizes).
    func uiImage(size: CGFloat = 20) -> UIImage {
        let key = "\(rawValue)@\(size)"
        if let img = Self.cache[key] { return img }
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let img = renderer.image { ctx in
            let scale = size / 24
            let path = unitPath.applying(CGAffineTransform(scaleX: scale, y: scale)).cgPath
            let c = ctx.cgContext
            c.addPath(path)
            c.setLineWidth(2 * scale)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.setStrokeColor(UIColor.black.cgColor)
            c.strokePath()
        }.withRenderingMode(.alwaysTemplate)
        Self.cache[key] = img
        return img
    }

    /// The bottom navigation's 20 pt icon.
    var image: Image { Image(uiImage: uiImage()) }
    /// A menu's 16 pt icon.
    var menuImage: Image { Image(uiImage: uiImage(size: 16)) }
}

extension Label where Title == Text, Icon == Image {
    /// A label with a 16 pt Lucide icon, for menus and swipe actions.
    init(_ title: String, lucide: Lucide) {
        self.init { Text(title) } icon: { lucide.menuImage }
    }

    /// A bottom-navigation item: 20 pt Lucide icon above its label.
    init(tab title: String, lucide: Lucide) {
        self.init { Text(title) } icon: { lucide.image }
    }
}

// MARK: - The marathon mark

/// The marathon mark, drawn from the brand masters (never redrawn or retyped):
/// the m and its point in `brand`, "arathon" in `fg`, "by dateo" in `fg-muted`.
/// `onDark` uses the dark ground colours in either theme (the frame, `nav-bg`).
struct MarathonMark: View {
    var kind: MarathonMarkKind
    var height: CGFloat
    var onDark = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let size = kind.size
        let width = height * size.width / size.height
        let dark = onDark || scheme == .dark
        ZStack(alignment: .topLeading) {
            ForEach(kind.parts, id: \.self) { part in
                MarkPartShape(kind: kind, part: part).fill(color(part, dark: dark))
            }
        }
        .frame(width: width, height: height)
        .accessibilityElement()
        .accessibilityLabel(kind == .wordmarkByDateo ? "marathon by dateo" : "marathon")
    }

    private func color(_ part: MarathonMarkPart, dark: Bool) -> Color {
        switch part {
        case .m: return Dateo.Value.brand.color(dark: dark)
        case .word: return Dateo.Value.fg.color(dark: dark)
        case .endorsement: return Dateo.Value.fgMuted.color(dark: dark)
        }
    }
}

private struct MarkPartShape: Shape {
    var kind: MarathonMarkKind
    var part: MarathonMarkPart
    func path(in rect: CGRect) -> Path {
        let s = kind.size
        return kind.unitPath(part).applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / s.width, y: rect.height / s.height))
    }
}

// MARK: - Agent chip

/// An agent by name with its identity colour (`chart-N`), as everywhere in marathon.
struct AgentChip: View {
    var agent: String
    var body: some View {
        let look = AppModel.shared.looks[agent]
        let name = AppModel.shared.agentName(agent)
        HStack(spacing: Dateo.space2) {
            AgentMarker(agent: agent, look: look, size: 10)
            Text(name).dateoText(.label).foregroundStyle(Theme.fg)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name == agent ? agent : "\(name), \(agent)")
    }
}

/// An agent's icon: the logo an admin chose, else its identity colour as a square.
struct AgentMarker: View {
    var agent: String
    var look: AgentLook?
    /// The square's size; a logo is drawn larger, to read as one.
    var size: CGFloat = 10

    var body: some View {
        if let icon = look?.brandIcon {
            AgentBrandIconView(icon: icon, size: size + 6)
        } else {
            RoundedRectangle(cornerRadius: Theme.radiusSm).fill(Theme.agentColor(agent)).frame(width: size, height: size)
        }
    }
}

/// A brand logo, filled in its colour (or the text colour); the generic icon is Lucide's Sparkles.
struct AgentBrandIconView: View {
    var icon: AgentBrandIcon
    var size: CGFloat = 16

    var body: some View {
        Group {
            if let path = icon.unitPath {
                BrandIconShape(path: path).fill(colour, style: FillStyle(eoFill: false))
                    .frame(width: size, height: size)
            } else {
                IconView(.sparkles, size: size).foregroundStyle(Theme.fgMuted)
            }
        }
        .accessibilityHidden(true)
    }

    /// The brand's own colour: logos keep it, as on the web (the one exception
    /// to Theme colours, like the terminal). A logo without a colour follows the text.
    private var colour: Color {
        guard let hex = icon.hexColour, let v = UInt32(hex.dropFirst(), radix: 16) else { return Theme.fg }
        return Color(uiColor: UIColor(dateoHex: v))
    }
}

private struct BrandIconShape: Shape {
    var path: Path
    func path(in rect: CGRect) -> Path {
        path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / 24, y: rect.height / 24))
    }
}
