import DateoTokens
import SwiftTerm
import SwiftUI
import UIKit

/// The agent's tmux in the app, as the web UI's Terminal page: the stack's host
/// worker attaches to tmux in the agent and connects it through the broker:
///
///     app ⇄ WebSocket /api/term ⇄ broker ⇄ host worker ⇄ tmux attach
///
/// Binary frames are terminal bytes both ways; a text frame
/// `{"type":"resize","cols":…,"rows":…}` tells the size. Leaving the screen
/// detaches the view only; tmux and the agent keep running.
struct TerminalScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let agent: String
    var pane: String? = nil
    var title: String? = nil
    /// "login": the agent's account sign-in instead of tmux.
    var mode: String? = nil

    @State private var session = TerminalSession()
    @State private var showShortcuts = false
    @State private var showSwitcher = false
    @State private var sessions: [SessionActivity] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isLogin: Bool { mode == "login" }

    /// The session tmux shows right now (its pane from the terminal title), else the one opened.
    private var shownTitle: String {
        if isLogin { return "Sign in to the account" }
        if let p = session.activePane, let s = sessions.first(where: { $0.pane == p }) { return s.label }
        return title ?? "Terminal"
    }

    var body: some View {
        TerminalRepresentable(session: session)
            .background(Theme.navBg)
            .overlay(alignment: .top) { statusLine }
            // A toast: bottom centre, `space-4` from the edges, fading in and out.
            .overlay(alignment: .bottom) {
                if session.copied {
                    StatusBadge(word: "Copied", tone: .info, icon: .copy).padding(Dateo.space4)
                        .transition(.opacity)
                }
            }
            .animation(Motion.ui(session.copied ? Dateo.durationPanel : Dateo.durationOut, reduce: reduceMotion), value: session.copied)
            .navigationTitle(title ?? agent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(shownTitle).dateoText(.sectionTitle).foregroundStyle(Theme.fg).lineLimit(1)
                        HStack(spacing: Dateo.space1) {
                            AgentMarker(agent: agent, look: model.looks[agent], size: 10)
                            Text((session.activePane ?? pane).map { "\(model.agentName(agent)) · \($0)" } ?? model.agentName(agent))
                                .dateoText(.caption).foregroundStyle(Theme.fgSubtle)
                        }
                    }
                }.noGlass()
                // At most two actions in the top bar, the rest under ⋯ (Mobile 3.1).
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { session.close(); dismiss() } label: { Text("Detach").dateoText(.label) }
                        .accessibilityHint("Closes only this view; the session keeps running")
                    if !isLogin {
                        Menu {
                            Button { showSwitcher = true } label: { Label("Switch session", lucide: .messagesSquare) }
                            Button { showShortcuts = true } label: { Label("Keyboard shortcuts", lucide: .keyboard) }
                        } label: { IconButtonLabel(icon: .ellipsis) }
                        .accessibilityLabel("More terminal actions")
                    }
                }.noGlass()
            }
            .hidesBottomNavigation()
            .sheet(isPresented: $showShortcuts) { ShortcutsSheet() }
            .sheet(isPresented: $showSwitcher) {
                SessionSwitcher(agent: agent, sessions: sessions, active: session.activePane ?? pane) { picked in
                    showSwitcher = false
                    session.switchTo(pane: picked)
                }
                .presentationDetents([.medium, .large])
            }
            .dateoScreen()
            .task {
                guard let client = model.client else { return }
                session.prepare(client: client, agent: agent, pane: isLogin ? nil : pane, mode: mode)
            }
            // The agent's sessions, for the title of the pane on screen and the switcher.
            .polling(every: 5) {
                guard !isLogin, let client = model.client,
                      let r = try? await client.get("/api/activity", as: ActivityResponse.self) else { return }
                sessions = r.agents.first { $0.agent == agent }?.sessions ?? []
            }
            .onDisappear { session.close() }
    }

    @ViewBuilder private var statusLine: some View {
        switch session.state {
        case .connecting:
            HStack(spacing: Dateo.space2) {
                IconView(.loaderCircle, size: 16, spinning: true, delayed: true)
                Text("Opening the terminal…").dateoText(.caption)
            }
            .foregroundStyle(Theme.navFg)
            .padding(Dateo.space3)
        case .open:
            EmptyView()
        case .closed(let reason):
            VStack(spacing: Dateo.space3) {
                Banner(tone: .warning, title: "The terminal closed.",
                       message: Problem.plain(reason) + " The session keeps running; open the terminal again to see it.",
                       actionTitle: "Open the terminal again", action: { session.reconnect() })
            }
            .padding(Dateo.space4)
        }
    }
}

// MARK: - Session

@MainActor
@Observable
final class TerminalSession: NSObject, @preconcurrency TerminalViewDelegate {
    enum State: Equatable { case connecting, open, closed(String) }

    var state: State = .connecting
    var ctrl = false
    /// The pane tmux shows (it sets the terminal title to `stack-pane:%N`).
    var activePane: String?
    /// A program copied text to the clipboard (shown briefly).
    var copied = false

    @ObservationIgnored weak var view: TerminalView?
    @ObservationIgnored private var client: BrokerClient?
    @ObservationIgnored private var agent = ""
    @ObservationIgnored private var pane: String?
    @ObservationIgnored private var mode: String?
    @ObservationIgnored private var socket: URLSessionWebSocketTask?
    @ObservationIgnored private var size = (cols: 80, rows: 24)
    @ObservationIgnored private var sized = false

    func prepare(client: BrokerClient, agent: String, pane: String?, mode: String? = nil) {
        self.client = client
        self.agent = agent
        self.pane = pane
        self.mode = mode
        // Connect once the view knows its size; if layout reports none, use 80 × 24.
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            if socket == nil, state == .connecting { connect() }
        }
        if sized { connect() }
    }

    func attach(_ view: TerminalView) {
        self.view = view
    }

    private func connect() {
        guard socket == nil, let client else { return }
        if client.config.isDemo { demoOpen(); return }
        var c = URLComponents(url: client.config.baseURL, resolvingAgainstBaseURL: false)!
        c.scheme = c.scheme == "https" ? "wss" : "ws"
        c.path = "/api/term"
        c.queryItems = [URLQueryItem(name: "agent", value: agent)]
            + (pane.map { [URLQueryItem(name: "pane", value: $0)] } ?? [])
            + (mode.map { [URLQueryItem(name: "mode", value: $0)] } ?? [])
            + [URLQueryItem(name: "cols", value: String(size.cols)), URLQueryItem(name: "rows", value: String(size.rows))]
        var req = URLRequest(url: c.url!)
        req.setValue("Bearer \(client.config.token)", forHTTPHeaderField: "Authorization")
        let task = URLSession.shared.webSocketTask(with: req)
        socket = task
        state = .connecting
        task.resume()
        receive(task)
        // The first frame tells whether the host worker opened the terminal.
        task.sendPing { [weak self] error in
            Task { @MainActor in
                guard let self, self.socket === task else { return }
                if error == nil, self.state == .connecting { self.state = .open; _ = self.view?.becomeFirstResponder() }
            }
        }
    }

    private func receive(_ task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.socket === task else { return }
                switch result {
                case .success(let message):
                    if self.state != .open { self.state = .open; _ = self.view?.becomeFirstResponder() }
                    if case .data(let d) = message { self.view?.feed(byteArray: ArraySlice([UInt8](d))) }
                    self.receive(task)
                case .failure:
                    self.ended(task)
                }
            }
        }
    }

    private func ended(_ task: URLSessionWebSocketTask) {
        let reason = task.closeReason.flatMap { String(data: $0, encoding: .utf8) }.flatMap { $0.isEmpty ? nil : $0 }
        socket = nil
        if case .closed = state { return }
        state = .closed(reason ?? "The connection to the stack ended, or the host worker (stackctl serve) did not open the terminal. tmux keeps running in the agent.")
    }

    /// Opens another session of the agent: its pane, or the whole tmux.
    func switchTo(pane newPane: String?) {
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        pane = newPane
        activePane = newPane
        view?.feed(text: "\u{1b}[2J\u{1b}[H")
        state = .connecting
        connect()
    }

    func reconnect() {
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        connect()
    }

    func close() {
        if demo { demo = false; state = .closed("Detached. This was the demo terminal."); return }
        guard let s = socket else { return }
        socket = nil
        s.cancel(with: .normalClosure, reason: "detached".data(using: .utf8))
        state = .closed("Detached. tmux keeps running in the agent.")
    }

    // MARK: Demo

    @ObservationIgnored private var demo = false
    @ObservationIgnored private var demoLine: [UInt8] = []

    /// The demo has no tmux: a sample screen, and typing is echoed.
    private func demoOpen() {
        demo = true
        state = .open
        let green = "\u{1b}[32m", blue = "\u{1b}[34m", dim = "\u{1b}[2m", reset = "\u{1b}[0m"
        let screen = [
            "\u{1b}[2J\u{1b}[H\(dim)marathon demo · \(agent)\(pane.map { " · pane \($0)" } ?? "")\(reset)",
            "",
            "\(blue)●\(reset) The checkout page and the cart summary are in place.",
            "  \(green)✓\(reset) Read src/cart/summary.tsx",
            "  \(green)✓\(reset) Edited src/pages/checkout.tsx (+86)",
            "",
            "\(dim)On your stack this is the agent's tmux. Here typing is only echoed.\(reset)",
            "",
            "> ",
        ].joined(separator: "\r\n")
        view?.feed(text: screen)
        _ = view?.becomeFirstResponder()
    }

    private func demoType(_ bytes: [UInt8]) {
        for b in bytes {
            switch b {
            case 13, 10:
                demoLine = []
                view?.feed(text: "\r\n\u{1b}[2m(demo: nothing runs)\u{1b}[0m\r\n> ")
            case 127, 8:
                if !demoLine.isEmpty { demoLine.removeLast(); view?.feed(text: "\u{8} \u{8}") }
            case 32...126:
                demoLine.append(b)
                view?.feed(byteArray: [b][...])
            default:
                break
            }
        }
    }

    /// Bytes from the keyboard or the key bar to tmux.
    func send(_ bytes: [UInt8]) {
        if demo { demoType(bytes); return }
        guard let socket, state == .open else { return }
        socket.send(.data(Data(bytes))) { _ in }
    }

    func send(_ text: String) { send(Array(text.utf8)) }

    func toggleCtrl() {
        ctrl.toggle()
    }

    // MARK: TerminalViewDelegate

    /// Typed keys. With the key bar's Ctrl held, the next letter becomes its
    /// control character (as the web terminal does), then Ctrl lets go.
    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        var bytes = Array(data)
        if ctrl, bytes.count == 1 {
            var c = bytes[0]
            if c >= 97 && c <= 122 { c -= 32 } // a…z to A…Z
            if c >= 64 && c <= 95 { bytes = [c - 64] }
            ctrl = false
        }
        send(bytes)
    }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        guard newCols > 0, newRows > 0 else { return }
        size = (newCols, newRows)
        sized = true
        if let socket, state == .open {
            let json = "{\"type\":\"resize\",\"cols\":\(newCols),\"rows\":\(newRows)}"
            socket.send(.string(json)) { _ in }
        } else if socket == nil, client != nil, state == .connecting {
            connect()
        }
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        if title.hasPrefix("stack-pane:%"), title.dropFirst("stack-pane:%".count).allSatisfy(\.isNumber) {
            activePane = String(title.dropFirst("stack-pane:".count))
        }
    }
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    func bell(source: TerminalView) { Haptics.selection() }
    func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {}

    /// A tapped link opens in the browser, web links only.
    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        guard let url = URL(string: link), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        UIApplication.shared.open(url)
    }

    /// The program in tmux copied text (OSC 52): onto the phone's clipboard.
    func clipboardCopy(source: TerminalView, content: Data) {
        guard let text = String(data: content, encoding: .utf8) else { return }
        UIPasteboard.general.string = text
        copied = true
        Task {
            try? await Task.sleep(for: .milliseconds(1500))
            copied = false
        }
    }
}

// MARK: - The SwiftTerm view

private struct TerminalRepresentable: UIViewRepresentable {
    var session: TerminalSession

    func makeUIView(context: Context) -> TerminalView {
        // `data` in IBM Plex Mono, scaled with Dynamic Type.
        let font = UIFont.dateo(.data)
        let view = TerminalView(frame: .zero, font: font)
        view.terminalDelegate = session
        // The frame's colours: `nav-bg` ground, the dark theme's `fg` text, `brand` caret.
        view.nativeBackgroundColor = Dateo.Value.navBg.uiColor(dark: false)
        view.nativeForegroundColor = Dateo.Value.fg.uiColor(dark: true)
        view.caretColor = Dateo.Value.brand.uiColor(dark: true)
        view.keyboardAppearance = .dark
        view.optionAsMetaKey = true
        view.inputAccessoryView = KeyBarHost(session: session)
        session.attach(view)
        return view
    }

    func updateUIView(_ view: TerminalView, context: Context) {}
}

// MARK: - Key bar: what phone keyboards lack

/// Esc, Tab, Ctrl (sticky), ^C, the tmux prefix ^B, arrows and page keys, as on the web.
private struct KeyBar: View {
    var session: TerminalSession

    static let keys: [(String, String?)] = [
        ("Esc", "\u{1b}"), ("Tab", "\t"), ("Ctrl", nil), ("^C", "\u{03}"), ("^B", "\u{02}"),
        ("Left", "\u{1b}[D"), ("Up", "\u{1b}[A"), ("Down", "\u{1b}[B"), ("Right", "\u{1b}[C"),
        ("PgUp", "\u{1b}[5~"), ("PgDn", "\u{1b}[6~"),
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Dateo.space2) {
                ForEach(Self.keys, id: \.0) { label, seq in
                    let on = seq == nil && session.ctrl
                    Button {
                        if let seq { session.send(seq) } else { session.toggleCtrl() }
                        Haptics.selection()
                    } label: {
                        // The frame's colours in both themes: `nav-hover` keys, `nav-fg-active` labels.
                        Group {
                            if let arrow = Self.arrow(label) { IconView(arrow, size: 20) } else { Text(label).dateoText(.label) }
                        }
                        .frame(minWidth: Theme.targetTouch, minHeight: Theme.targetTouch)
                        .padding(.horizontal, Dateo.space1)
                        .foregroundStyle(on ? Dateo.Value.brandInk.color(dark: true) : Theme.navFgActive)
                        .background(on ? Dateo.Value.brand.color(dark: true) : Theme.navHover,
                                    in: RoundedRectangle(cornerRadius: Theme.radiusMd))
                        .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(Dateo.Value.borderStrong.color(dark: true), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Self.spoken(label))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, Dateo.space2)
            .padding(.vertical, Dateo.space1)
        }
        .background(Theme.navBg)
    }

    /// Arrow keys as chevrons (the Plex subset has no arrow glyphs).
    static func arrow(_ label: String) -> Lucide? {
        switch label {
        case "Left": return .chevronLeft
        case "Up": return .chevronUp
        case "Down": return .chevronDown
        case "Right": return .chevronRight
        default: return nil
        }
    }

    static func spoken(_ label: String) -> String {
        switch label {
        case "^C": return "Control C"
        case "^B": return "Control B, the terminal's prefix key"
        case "PgUp": return "Page up"
        case "PgDn": return "Page down"
        case "Esc": return "Escape"
        default: return label
        }
    }
}

/// Hosts the SwiftUI key bar as the keyboard's accessory view.
private final class KeyBarHost: UIInputView {
    private let host: UIHostingController<KeyBar>

    init(session: TerminalSession) {
        host = UIHostingController(rootView: KeyBar(session: session))
        super.init(frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: Theme.targetTouch + Dateo.space2), inputViewStyle: .keyboard)
        allowsSelfSizing = true
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: trailingAnchor),
            host.view.topAnchor.constraint(equalTo: topAnchor),
            host.view.bottomAnchor.constraint(equalTo: bottomAnchor),
            host.view.heightAnchor.constraint(equalToConstant: Theme.targetTouch + Dateo.space2),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}

// MARK: - Session switcher

/// The agent's sessions; picking one opens its pane in this terminal (the
/// web terminal's session rail on a phone).
private struct SessionSwitcher: View {
    var agent: String
    var sessions: [SessionActivity]
    var active: String?
    var pick: (String?) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { pick(nil) } label: {
                        HStack(spacing: Dateo.space2) {
                            IconView(.squareTerminal, size: 16).foregroundStyle(Theme.fgMuted)
                            Text("The whole terminal of \(AppModel.shared.agentName(agent))").dateoText(.table).foregroundStyle(Theme.fg)
                        }
                    }
                }
                .dateoRow()
                Section {
                    ForEach(sessions.filter { !($0.pane ?? "").isEmpty }) { s in
                        Button { pick(s.pane) } label: {
                            HStack(spacing: Dateo.space3) {
                                AgentFace(agent: agent, mood: AgentMood(s), size: Dateo.space8)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(s.label).dateoText(.table).foregroundStyle(Theme.fg).lineLimit(1)
                                    if let step = s.currentStep {
                                        Text(step).dateoText(.caption, weight: 500).foregroundStyle(Theme.fg).lineLimit(1)
                                    } else if s.state == .waiting {
                                        Text("Waiting for you").dateoText(.caption).foregroundStyle(Theme.warning)
                                    }
                                }
                                Spacer(minLength: 0)
                                if s.pane == active { IconView(.check, size: 16).foregroundStyle(Theme.brand) }
                            }
                        }
                        .accessibilityLabel("\(s.label) in the terminal")
                    }
                } header: { SectionHeader("Sessions") }
                .dateoRow()
            }
            .dateoList()
            .navigationTitle("Switch session")
            .navigationBarTitleDisplayMode(.inline)
            .dateoScreen()
        }
    }
}

// MARK: - Shortcuts

private struct ShortcutsSheet: View {
    @Environment(\.dismiss) private var dismiss

    static let groups: [(String, [(String, String)])] = [
        ("Leave", [("Detach", "Back to the app; the session keeps running"), ("^b d", "Detach (the same)")]),
        ("Windows", [("^b C", "New agent session window"), ("^b c", "New shell window"), ("^b n / p", "Next or previous window"), ("^b 0…9 / w", "Go to a window or pick one")]),
        ("Panes", [("^b % / \"", "Split side by side or one above the other"), ("^b and an arrow key", "Move to the pane in that direction"), ("^b z / x", "Zoom or close the pane")]),
        ("Scroll", [("^b [", "Scroll (q ends)"), ("PgUp / PgDn", "Page up or down in scroll mode")]),
        ("The agent", [("Esc", "Interrupt the agent"), ("Esc Esc", "Rewind or edit"), ("/", "Slash commands")]),
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("^b means Ctrl-b, then the key. On the key bar: ^B, then the key.")
                        .dateoText(.caption).foregroundStyle(Theme.fgMuted)
                }
                .dateoRow()
                ForEach(Self.groups, id: \.0) { title, rows in
                    Section {
                        ForEach(rows, id: \.0) { key, what in
                            HStack(alignment: .firstTextBaseline, spacing: Dateo.space3) {
                                Text(key).dateoText(.data).foregroundStyle(Theme.fg).frame(width: Dateo.space10 * 3, alignment: .leading)
                                Text(what).dateoText(.table).foregroundStyle(Theme.fgMuted)
                            }
                        }
                    } header: { SectionHeader(title) }
                    .dateoRow()
                }
            }
            .dateoList()
            .navigationTitle("Keyboard shortcuts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() }.dateoText(.label) }.noGlass()
            }
            .dateoScreen()
        }
    }
}
