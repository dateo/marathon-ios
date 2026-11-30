import SwiftUI

/// Everything the agents wait for, newest first. Requests that block an agent
/// (permissions, questions) come before finished turns.
struct InboxView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let blocking = model.items.filter(\.isBlocking)
        let other = model.items.filter { !$0.isBlocking }

        List {
            if let err = model.inboxError {
                Section { Label(err, systemImage: "wifi.exclamationmark").foregroundStyle(.red).font(.callout) }
            }
            if !blocking.isEmpty {
                Section("Needs an answer") { ForEach(blocking) { row($0) } }
            }
            if !other.isEmpty {
                Section("Finished and other") { ForEach(other) { row($0) } }
            }
        }
        .overlay {
            if model.inboxLoaded, model.items.isEmpty {
                Notice(title: "Nothing waiting", message: "When an agent asks for something, it shows up here and on your lock screen.",
                       symbol: "checkmark.circle")
            } else if !model.inboxLoaded, model.inboxError == nil {
                ProgressView()
            }
        }
        .refreshable { await model.refreshInbox() }
        .navigationTitle("Inbox")
        .navigationDestination(for: String.self) { id in InboxItemView(itemId: id) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { NewSessionView() } label: { Image(systemName: "plus") }
                    .accessibilityLabel("New session")
            }
        }
    }

    private func row(_ it: InboxItem) -> some View {
        NavigationLink(value: it.id) { InboxRow(item: it) }
            .swipeActions(edge: .trailing) {
                if it.kind == "permission" {
                    Button("Allow") { quick(it, "permission.allow", "allow", [:]) }.tint(.green)
                    Button("Deny", role: .destructive) { quick(it, "permission.deny", "deny", ["reason": ""]) }
                } else if it.kind == "idle" || it.kind == "interrupted" {
                    Button("Dismiss") { quick(it, "\(it.kind).dismiss", "dismiss", [:]) }.tint(.gray)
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
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.symbol)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(item.agent).font(.headline)
                    Badge(text: item.kindLabel, color: color)
                    Spacer()
                    Text(Format.relative(item.created)).font(.caption).foregroundStyle(.secondary)
                }
                Text(item.summary).font(.subheadline).lineLimit(3)
                HStack(spacing: 6) {
                    Text(item.folder).font(.caption).foregroundStyle(.secondary)
                    if item.status == "sending" { Badge(text: "Sending", color: .blue) }
                    if item.status == "failed" { Badge(text: "Failed", color: .red) }
                    if item.urgency == "high" { Badge(text: "Urgent", color: .red) }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var color: Color {
        switch item.kind {
        case "permission": return .orange
        case "question", "ask", "dialog": return .purple
        case "interrupted": return .red
        default: return (item.background ?? 0) > 0 ? .blue : .green
        }
    }
}

/// One request with its A2UI surface to answer it.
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
                    if item.status == "failed", let e = item.error {
                        Label(e, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.red)
                            .padding(.horizontal).padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let surface {
                        A2UISurfaceView(surface: surface) { button, context in
                            try await model.act(on: itemId, button: button, context: context)
                            dismiss()
                        }
                        .id(shownId)
                    }
                }
                .navigationTitle(item.agent)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if !item.sessionId.isEmpty {
                        ToolbarItem(placement: .topBarTrailing) {
                            NavigationLink { ChatView(agent: item.agent, session: item.sessionId, title: item.agent) } label: {
                                Image(systemName: "bubble.left.and.text.bubble.right")
                            }
                            .accessibilityLabel("Conversation")
                        }
                    }
                }
                .onAppear { load(item) }
            } else {
                Notice(title: "Answered", message: "This request is no longer waiting: it was answered here, in another window or in the terminal.",
                       symbol: "checkmark.circle")
            }
        }
    }

    /// Builds the surface once per item, so typing is not lost when the inbox refreshes.
    private func load(_ item: InboxItem) {
        guard shownId != item.id else { return }
        surface = A2UISurface(messages: item.a2ui)
        shownId = item.id
    }
}
