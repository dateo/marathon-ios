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
                       message: "Answer the requests, open the agents, the terminal and the other tabs. Sign out under More to connect your stack.")
                    .listRowInsets(EdgeInsets(top: Dateo.space2, leading: Dateo.space4, bottom: Dateo.space2, trailing: Dateo.space4))
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            // Offline: the last known requests stay, with their time (Mobile 6).
            if let err = model.inboxError {
                Banner(tone: .warning, title: offlineLine,
                       message: Problem.plain(err) + " The requests below are the last known; they update when the stack answers.",
                       actionTitle: "Retry", action: { await model.refreshInbox() })
                    .listRowInsets(EdgeInsets(top: Dateo.space2, leading: Dateo.space4, bottom: Dateo.space2, trailing: Dateo.space4))
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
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
            } else if !model.inboxLoaded, let err = model.inboxError {
                EmptyState(errorTitle: "The inbox could not be loaded", error: err) { await model.refreshInbox() }
            } else if !model.inboxLoaded {
                LoadingSkeleton()
            }
        }
        .refreshable { await model.refreshInbox() }
        .navigationTitle("Inbox")
        .navigationDestination(for: String.self) { id in InboxItemView(itemId: id) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { NewSessionView() } label: { IconButtonLabel(icon: .plus) }
                    .accessibilityLabel("New session")
            }.noGlass()
        }
        .brandToolbar()
        .dateoScreen()
    }

    /// "Inbox · last updated 10:42 · Offline".
    private var offlineLine: String {
        model.inboxUpdated.map { "Inbox · last updated \(Format.clock($0)) · Offline" } ?? "Inbox · Offline"
    }

    private func row(_ it: InboxItem) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Button { model.inboxPath.append(it.id) } label: { InboxRow(item: it).contentShape(Rectangle()) }
                .buttonStyle(.plain)
            RowMenu(label: "Actions for this request") { actions(it) }
        }
        .swipeActions(edge: .trailing) {
            if it.kind == "permission" {
                Button { quick(it, "permission.allow", "allow", [:]) } label: { Label("Allow", lucide: .check) }
                    .tint(Theme.success)
                Button { quick(it, "permission.deny", "deny", ["reason": ""]) } label: { Label("Deny", lucide: .x) }
                    .tint(Theme.danger)
            } else if it.kind == "idle" || it.kind == "interrupted" {
                Button { quick(it, "\(it.kind).dismiss", "dismiss", [:]) } label: { Label("Dismiss", lucide: .x) }
                    .tint(Theme.fgMuted)
            }
        }
        .contextMenu { actions(it) }
    }

    /// The row's actions: its ⋯ menu, long-press and the swipe shortcuts.
    @ViewBuilder private func actions(_ it: InboxItem) -> some View {
        Button { model.inboxPath.append(it.id) } label: { Label("Open the request", lucide: .chevronRight) }
        if it.kind == "permission" {
            Button { quick(it, "permission.allow", "allow", [:]) } label: { Label("Allow", lucide: .check) }
            Button { quick(it, "permission.deny", "deny", ["reason": ""]) } label: { Label("Deny", lucide: .x) }
        } else if it.kind == "idle" || it.kind == "interrupted" {
            Button { quick(it, "\(it.kind).dismiss", "dismiss", [:]) } label: { Label("Dismiss", lucide: .x) }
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
        VStack(alignment: .leading, spacing: Dateo.space1) {
            HStack(spacing: Dateo.space2) {
                AgentChip(agent: item.agent)
                StatusBadge(word: b.word, tone: b.tone, icon: b.icon)
                if item.urgency == "high" { StatusBadge(word: "Urgent", tone: .danger) }
                Spacer(minLength: 0)
                Text(Format.relative(item.created)).dateoText(.caption).foregroundStyle(Theme.fgSubtle)
                    .accessibilityLabel(Format.absolute(item.created))
            }
            Text(MarkdownText.preview(item.summary)).dateoText(.table).foregroundStyle(Theme.fg).lineLimit(3)
            if let s = item.sessionName {
                HStack(spacing: Dateo.space1) {
                    IconView(.messagesSquare, size: 16)
                    Text(s).dateoText(.caption).lineLimit(1)
                }
                .foregroundStyle(Theme.fgMuted)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Session: \(s)")
            }
            HStack(spacing: Dateo.space2) {
                Text(item.folder).dateoText(.data).foregroundStyle(Theme.fgSubtle).lineLimit(1)
                if item.status == "sending" { StatusBadge(word: "Sending…", tone: .info, icon: .loaderCircle, spinning: true) }
                if item.status == "failed" { StatusBadge(word: "Not delivered", tone: .danger, icon: .circleX) }
            }
        }
        .padding(.vertical, Dateo.space1)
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
                                IconButtonLabel(icon: .messagesSquare)
                            }
                            .accessibilityLabel("Open the conversation")
                        }.noGlass()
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
        .hidesBottomNavigation()
        .dateoScreen()
    }

    private func header(_ item: InboxItem) -> some View {
        let b = item.badge
        return VStack(alignment: .leading, spacing: Dateo.space2) {
            HStack(spacing: Dateo.space2) {
                AgentChip(agent: item.agent)
                StatusBadge(word: b.word, tone: b.tone, icon: b.icon)
                Spacer(minLength: 0)
                Text(Format.relative(item.created)).dateoText(.caption).foregroundStyle(Theme.fgSubtle)
            }
            if let s = item.sessionName {
                Text("Session: \(s)").dateoText(.label).foregroundStyle(Theme.fg).lineLimit(2)
            }
            Text(item.cwd).dateoText(.data).foregroundStyle(Theme.fgSubtle).lineLimit(1).truncationMode(.middle)
            if item.kind == "ask" {
                Text(item.source == "phei"
                     ? "Asked through phei. You can also answer in its channels or at the terminal."
                     : "Asked by the agent. You can also answer at the terminal.")
                    .dateoText(.caption).foregroundStyle(Theme.fgMuted)
            }
            if item.status == "failed", let e = item.error {
                Banner(tone: .danger, title: "Your answer was not delivered.",
                       message: Problem.plain(e) + " Answer again below.")
            }
        }
        .padding(Dateo.space4)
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
