import SwiftUI

/// A session's conversation, read from its transcript through the agent's
/// relay. A message is typed into the running session, or resumes an ended one.
struct ChatView: View {
    @Environment(AppModel.self) private var model
    let agent: String
    let session: String
    var title: String
    var canStop: Bool = false

    @State private var entries: [ChatEntry] = []
    @State private var cursor: Int64 = 0
    @State private var more = false
    @State private var error: String?
    @State private var draft = ""
    @State private var sending = false
    @State private var loaded = false
    @FocusState private var composing: Bool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if more {
                        Text("Earlier messages are not shown.").font(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                    ForEach(Self.turns(entries)) { turn in
                        TurnView(turn: turn)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding()
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: entries.count) { _, _ in
                withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
        .overlay { if !loaded { ProgressView() } }
        .safeAreaInset(edge: .top) { waitingBanner }
        .safeAreaInset(edge: .bottom) { composer }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if canStop {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) { Task { await stop() } } label: { Image(systemName: "stop.circle") }
                        .accessibilityLabel("Stop")
                }
            }
        }
        .polling(every: 3) { await load() }
    }

    @ViewBuilder private var waitingBanner: some View {
        if let item = model.items.first(where: { $0.sessionId == session }) {
            NavigationLink { InboxItemView(itemId: item.id) } label: {
                HStack {
                    Image(systemName: item.symbol)
                    Text("\(item.kindLabel): \(item.summary)").lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .font(.footnote.weight(.medium))
                .padding(10)
                .background(Color.orange.opacity(0.15))
                .foregroundStyle(.orange)
            }
        }
    }

    private var composer: some View {
        VStack(spacing: 6) {
            if let error { Text(error).font(.caption).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading) }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Message Claude…", text: $draft, axis: .vertical)
                    .lineLimit(1...6)
                    .textFieldStyle(.roundedBorder)
                    .focused($composing)
                Button {
                    Task { await send() }
                } label: {
                    if sending { ProgressView() } else { Image(systemName: "arrow.up.circle.fill").font(.title2) }
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                .accessibilityLabel("Send")
            }
        }
        .padding(.horizontal).padding(.vertical, 8)
        .background(.bar)
    }

    private func load() async {
        guard let client = model.client, !session.isEmpty else { return }
        do {
            let r = try await client.get("/api/chat", query: ["agent": agent, "session": session, "cursor": String(cursor)],
                                         as: ChatResponse.self)
            if cursor == 0 || r.reset == true {
                entries = r.entries
                more = r.more ?? false
            } else if !r.entries.isEmpty {
                entries.append(contentsOf: r.entries)
            }
            cursor = r.cursor
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        loaded = true
    }

    private func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let client = model.client else { return }
        sending = true
        defer { sending = false }
        do {
            try await client.post("/api/chat/send", ["agent": agent, "session": session, "text": text])
            draft = ""
            Haptics.success()
            await load()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }

    private func stop() async {
        do {
            try await model.client?.post("/api/chat/interrupt", ["agent": agent, "session": session])
            Haptics.success()
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: Turns, as the web UI groups them (Chat.jsx turnsOf)

    struct Step: Identifiable, Hashable {
        var tool: ChatEntry
        var result: ChatEntry?
        var id: String { tool.id }
    }

    enum Part: Hashable {
        case text(ChatEntry)
        case steps([Step])
    }

    struct Turn: Identifiable, Hashable {
        var id: String
        var kind: String // user | marker | answer
        var text: String = ""
        var parts: [Part] = []
        var model: String?
        var tokensOut: Int64 = 0
    }

    static func turns(_ entries: [ChatEntry]) -> [Turn] {
        var out: [Turn] = []
        var answer: Turn?
        var results: [String: ChatEntry] = [:]
        for e in entries where e.kind == "result" { if let t = e.tool { results[t] = e } }

        func close() { if let a = answer { out.append(a) }; answer = nil }

        for e in entries {
            switch e.kind {
            case "user", "marker":
                close()
                out.append(Turn(id: e.id, kind: e.kind, text: e.text ?? ""))
            case "result":
                continue
            default:
                if answer == nil { answer = Turn(id: "a-" + e.id, kind: "answer") }
                if let m = e.model { answer!.model = m }
                answer!.tokensOut += e.usage?.out ?? 0
                if e.kind == "tool" {
                    let step = Step(tool: e, result: results[e.id])
                    if case .steps(var s)? = answer!.parts.last {
                        s.append(step)
                        answer!.parts[answer!.parts.count - 1] = .steps(s)
                    } else {
                        answer!.parts.append(.steps([step]))
                    }
                } else if let t = e.text, !t.isEmpty {
                    answer!.parts.append(.text(e))
                }
            }
        }
        close()
        return out
    }
}

private struct TurnView: View {
    var turn: ChatView.Turn

    var body: some View {
        switch turn.kind {
        case "user":
            HStack {
                Spacer(minLength: 40)
                Text(turn.text)
                    .textSelection(.enabled)
                    .padding(12)
                    .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
            }
        case "marker":
            Text(turn.text).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        default:
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(turn.parts.enumerated()), id: \.offset) { _, part in
                    switch part {
                    case .text(let e): MarkdownText(e.text ?? "")
                    case .steps(let steps): StepsView(steps: steps)
                    }
                }
                if let m = turn.model {
                    Text([m, turn.tokensOut > 0 ? "\(Format.tokens(Double(turn.tokensOut))) out" : nil]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.caption2).foregroundStyle(.tertiary)
                }
            }
        }
    }
}

private struct StepsView: View {
    var steps: [ChatView.Step]
    @State private var open = false

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(steps) { s in
                    VStack(alignment: .leading, spacing: 4) {
                        Label(s.tool.title ?? s.tool.name ?? "Step", systemImage: icon(s)).font(.footnote.weight(.medium))
                            .foregroundStyle(s.result?.error == true ? .red : .primary)
                        if let d = s.tool.detail, !d.isEmpty { CodeBlock(code: d, language: s.tool.name ?? "") }
                        if let r = s.result?.text, !r.isEmpty { CodeBlock(code: r, language: "output") }
                    }
                }
            }
            .padding(.top, 6)
        } label: {
            let last = steps.last!
            HStack {
                Image(systemName: icon(last))
                Text(steps.count == 1 ? (last.tool.title ?? last.tool.name ?? "1 step") : "\(steps.count) steps · \(last.tool.title ?? "")")
                    .lineLimit(1)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
    }

    private func icon(_ s: ChatView.Step) -> String {
        guard let r = s.result else { return "circle.dotted" }
        return r.error == true ? "xmark.circle" : "checkmark.circle"
    }
}
