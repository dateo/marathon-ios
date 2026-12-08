import SwiftUI

/// The mood an agent's session shows on its face, as the web UI's Agents page
/// derives it (BoopFace expressions there).
enum AgentMood {
    case working, background, waiting, interrupted, finished, sleeping, new, idle

    init(_ s: SessionActivity) {
        switch s.state {
        case .waiting: self = s.waiting == "interrupted" ? .interrupted : .waiting
        case .working: self = .working
        case .background: self = .background
        case .new: self = .new
        case .sleeping: self = .sleeping
        case .idle: self = s.waiting == "idle" ? .finished : .idle
        }
    }
}

/// A flat robot head in the agent's identity colour (`chart-N`), its eyes and a
/// sign that tell the mood: a spinner while it works, an hourglass in the
/// background, a raised hand when it waits for you, an unplugged cable when it
/// was interrupted, a check when it finished, closed eyes and a moon asleep.
/// The web UI draws the same moods with BoopFace; this is the native equivalent.
struct AgentFace: View {
    var agent: String
    var mood: AgentMood
    var size: CGFloat = 40

    var body: some View {
        let colour = Theme.agentColor(agent)
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: size * 0.3)
                .fill(colour)
                .frame(width: size, height: size)
                .overlay { eyes }
            if let sign {
                IconView(sign, size: size * 0.32, spinning: mood == .working)
                    .foregroundStyle(signColour)
                    .padding(size * 0.06)
                    .background(Theme.bgSurface, in: Circle())
                    .overlay(Circle().stroke(Theme.border, lineWidth: 1))
                    .offset(x: size * 0.14, y: size * 0.14)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var eyes: some View {
        let w = size * 0.14
        HStack(spacing: size * 0.18) {
            ForEach(0..<2, id: \.self) { _ in
                if mood == .sleeping {
                    Capsule().fill(Dateo.Value.brandInk.color(dark: false)).frame(width: w * 1.3, height: max(2, size * 0.05))
                } else {
                    Capsule().fill(Dateo.Value.brandInk.color(dark: false)).frame(width: w, height: mood == .waiting ? w * 1.5 : w * 1.2)
                }
            }
        }
        .offset(y: -size * 0.04)
    }

    private var sign: Lucide? {
        switch mood {
        case .working: return .loaderCircle
        case .background: return .hourglass
        case .waiting: return .hand
        case .interrupted: return .unplug
        case .finished: return .check
        case .sleeping: return .moon
        case .new, .idle: return nil
        }
    }

    private var signColour: Color {
        switch mood {
        case .waiting: return Theme.warning
        case .interrupted: return Theme.danger
        case .finished: return Theme.success
        case .working, .background: return Theme.brand
        default: return Theme.fgMuted
        }
    }
}
