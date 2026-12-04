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
    @State private var angle: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ icon: Lucide, size: CGFloat = 16, spinning: Bool = false) {
        self.icon = icon
        self.size = size
        self.spinning = spinning
    }

    var body: some View {
        LucideShape(icon: icon)
            .stroke(style: StrokeStyle(lineWidth: 2 * size / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(angle))
            .onAppear {
                guard spinning, !reduceMotion else { return }
                withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { angle = 360 }
            }
            .accessibilityHidden(true)
    }
}

extension Lucide {
    private static var cache: [String: UIImage] = [:]

    /// The icon as a template image, for the places that only take images
    /// (tab bar, menus, swipe actions, labels).
    func uiImage(size: CGFloat = 22) -> UIImage {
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

    var image: Image { Image(uiImage: uiImage()) }
}

extension Label where Title == Text, Icon == Image {
    /// A label with a Lucide icon (for menus, swipe actions, tab items).
    init(_ title: String, lucide: Lucide) {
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
        case .m: return dark ? Color(uiColor: UIColor(hex: 0x5C95F2)) : Color(uiColor: UIColor(hex: 0x1F5FD1))
        case .word: return dark ? Color(uiColor: UIColor(hex: 0xE8ECF2)) : Color(uiColor: UIColor(hex: 0x121823))
        case .endorsement: return dark ? Color(uiColor: UIColor(hex: 0xB3BDCB)) : Color(uiColor: UIColor(hex: 0x465163))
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
        HStack(spacing: 6) {
            AgentMarker(agent: agent, look: look, size: 10)
            Text(name).font(.labelText).foregroundStyle(Theme.fg)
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
            RoundedRectangle(cornerRadius: 2).fill(Theme.agentColor(agent)).frame(width: size, height: size)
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
        return Color(uiColor: UIColor(hex: v))
    }
}

private struct BrandIconShape: Shape {
    var path: Path
    func path(in rect: CGRect) -> Path {
        path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / 24, y: rect.height / 24))
    }
}
