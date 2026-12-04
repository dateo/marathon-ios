import SwiftUI

/// Everything the agents wait for, newest first: what needs you, then finished turns.
struct InboxView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let needs = model.items.filter(\.needsYou)
        let finished = model.items.filter { !$0.needsYou }

        List {
            if model.config?.isDemo == true {
                Banner(tone: .info, title: "This is the demo, with sample data.",
                       message: "Answer the requests, open the agents, the terminal and the other tabs. Sign out under More › Settings to connect your stack.")
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
            }
            if let err = model.inboxError {
                Banner(tone: .danger, title: "The stack does not answer.", message: err)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
            }
            if !needs.isEmpty {
                Section { ForEach(needs) { row($0) } } header: { SectionHeader("Needs you") }
                    .dateoRow()
            }
            if !finished.isEmpty {
                Section { ForEach(finished) { row($0) } } header: { SectionHeader("Finished turns") }
                    .dateoRow()
            }
        }
        .dateoList()
        .overlay {
            if model.inboxLoaded, model.items.isEmpty {
                EmptyState(icon: .inbox, title: "No waiting requests",
                           message: "When an agent needs a decision or an answer, it appears here and on your lock screen.")
            } else if !model.inboxLoaded, model.inboxError == nil {
                IconView(.loaderCircle, size: 24, spinning: true).foregroundStyle(Theme.fgMuted)
            }
        }
        .refreshable { await model.refreshInbox() }
        .navigationTitle("Inbox")
        .navigationDestination(for: String.self) { id in InboxItemView(itemId: id) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { NewSessionView() } label: { IconView(.plus, size: 20) }
                    .accessibilityLabel("New session")
            }
        }
        .brandToolbar()
        .dateoScreen()
    }

    private func row(_ it: InboxItem) -> some View {
        NavigationLink(value: it.id) { InboxRow(item: it) }
            .swipeActions(edge: .trailing) {
                if it.kind == "permission" {
                    Button { quick(it, "permission.allow", "allow", [:]) } label: { Label("Allow", lucide: .check) }
                        .tint(Theme.success)
                    Button(role: .destructive) { quick(it, "permission.deny", "deny", ["reason": ""]) } label: { Label("Deny", lucide: .x) }
                        .tint(Theme.danger)
                } else if it.kind == "idle" || it.kind == "interrupted" {
                    Button { quick(it, "\(it.kind).dismiss", "dismiss", [:]) } label: { Label("Dismiss", lucide: .x) }
                        .tint(Theme.fgSubtle)
                }
            }
    }

    private func quick(_ it: InboxItem, _ event: String, _ source: String, _ ctx: JSONValue) {
        Task {
            do {
                try await model.act(on: it.id, button: .init(id: source, label: source, event: event, primary: false, context: ctx), context: ctx)
                Haptics.success()
            } catch {
                model.inboxError = error.localizedDescription
                Haptics.error()
            }
        }
    }
}

struct InboxRow: View {
    var item: InboxItem

    var body: some View {
        let b = item.badge
        VStack(alignment: .leading, spacing: Theme.space(1) + 2) {
            HStack(spacing: Theme.space(2)) {
                AgentChip(agent: item.agent)
                StatusBadge(word: b.word, tone: b.tone, icon: b.icon)
                if item.urgency == "high" { StatusBadge(word: "Urgent", tone: .danger) }
                Spacer(minLength: 0)
                Text(Format.relative(item.created)).font(.captionText).foregroundStyle(Theme.fgSubtle)
                    .accessibilityLabel(Format.absolute(item.created))
            }
            Text(item.summary).font(.tableText).foregroundStyle(Theme.fg).lineLimit(3)
            if let s = item.sessionName {
                HStack(spacing: 4) {
                    IconView(.messagesSquare, size: 14)
                    Text(s).font(.captionText).lineLimit(1)
                }
                .foregroundStyle(Theme.fgMuted)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Session: \(s)")
            }
            HStack(spacing: Theme.space(2)) {
                Text(item.folder).font(.dataSmall).foregroundStyle(Theme.fgSubtle).lineLimit(1)
                if item.status == "sending" { StatusBadge(word: "Sending…", tone: .info, icon: .loaderCircle, spinning: true) }
                if item.status == "failed" { StatusBadge(word: "Not delivered", tone: .danger, icon: .circleX) }
            }
        }
        .padding(.vertical, Theme.space(1))
    }
}

/// One request: its facts, then its A2UI surface to answer it.
struct InboxItemView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let itemId: String
    @State private var surface: A2UISurface?
    @State private var shownId: String?

    var body: some View {
        Group {
            if let item = model.item(itemId) {
                VStack(spacing: 0) {
                    header(item)
                    if let surface {
                        A2UISurfaceView(surface: surface) { button, context in
                            try await model.act(on: itemId, button: button, context: context)
                            dismiss()
                        }
                        .id(shownId)
                    }
                }
                .background(Theme.bgPage)
                .toolbar {
                    if !item.sessionId.isEmpty {
                        ToolbarItem(placement: .topBarTrailing) {
                            NavigationLink { ChatView(agent: item.agent, session: item.sessionId, title: item.sessionName ?? item.agent) } label: {
                                IconView(.messagesSquare, size: 20)
                            }
                            .accessibilityLabel("Open the conversation")
                        }
                    }
                }
                .onAppear { load(item) }
            } else {
                EmptyState(icon: .circleCheck, title: "Answered",
                           message: "This request no longer waits: it was answered here, on the web or in the terminal.")
                    .frame(maxHeight: .infinity)
                    .background(Theme.bgPage)
            }
        }
        .navigationTitle(model.item(itemId).map { model.agentName($0.agent) } ?? "Request")
        .navigationBarTitleDisplayMode(.inline)
        .dateoScreen()
    }

    private func header(_ item: InboxItem) -> some View {
        let b = item.badge
        return VStack(alignment: .leading, spacing: Theme.space(2)) {
            HStack(spacing: Theme.space(2)) {
                AgentChip(agent: item.agent)
                StatusBadge(word: b.word, tone: b.tone, icon: b.icon)
                Spacer(minLength: 0)
                Text(Format.relative(item.created)).font(.captionText).foregroundStyle(Theme.fgSubtle)
            }
            if let s = item.sessionName {
                Text("Session: \(s)").font(.labelText).foregroundStyle(Theme.fg).lineLimit(2)
            }
            Text(item.cwd).font(.dataSmall).foregroundStyle(Theme.fgSubtle).lineLimit(1).truncationMode(.middle)
            if item.kind == "ask" {
                Text(item.source == "phei"
                     ? "Asked through phei (also answerable in its channels and at the terminal)"
                     : "Asked through the stack MCP server (ask_user)")
                    .font(.captionText).foregroundStyle(Theme.fgMuted)
            }
            if item.status == "failed", let e = item.error {
                Banner(tone: .danger, title: "Not delivered.", message: e)
            }
        }
        .padding(Theme.space(4))
        .background(Theme.bgSurface)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 1) }
    }

    /// Builds the surface once per item, so typing is not lost when the inbox refreshes.
    private func load(_ item: InboxItem) {
        guard shownId != item.id else { return }
        surface = A2UISurface(messages: item.a2ui)
        shownId = item.id
    }
}
