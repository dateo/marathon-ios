import PhotosUI
import UIKit
import SwiftUI
import UniformTypeIdentifiers

/// A session's conversation (dateo ConversationThread): your messages as brand
/// bubbles, answers as full-width documents, the steps an agent took as one
/// collapsed trace line, and the prompt card. A message is typed into the
/// running session, or resumes an ended one.
struct ChatView: View {
    @Environment(AppModel.self) private var model
    let agent: String
    let session: String
    var title: String
    var canStop: Bool = false
    /// The tmux pane the session runs in, when known: the terminal opens on it.
    var pane: String? = nil

    @State private var entries: [ChatEntry] = []
    @State private var cursor: Int64 = 0
    @State private var more = false
    @State private var error: String?
    /// Why the transcript could not be read (sending has its own `error`).
    @State private var loadError: String?
    @State private var errorTitle = "Not sent."
    @State private var draft = ""
    @State private var sending = false
    @State private var loaded = false
    /// This session's live activity (its name, step and whether it can be renamed).
    @State private var live: SessionActivity?
    @State private var canRename = false
    @State private var renaming: RenameTarget?
    @FocusState private var composing: Bool
    @State private var dictation = Dictation()
    /// The draft as it was when dictation started; the words heard go after it.
    @State private var dictationBase = ""
    /// Which dictation may still write into the draft: sending ends it.
    @State private var dictationRun = UUID()
    /// Whether the stack lets this app dictate (`SPEECH_TO_TEXT_APP`); on until it says otherwise.
    @State private var dictationOn = true
    /// Files for the next message, uploaded as soon as they are picked.
    @State private var attachments: [Attachment] = []
    @State private var canUpload = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var choosingPhotos = false
    @State private var takingPhoto = false
    @State private var choosingFiles = false
    /// Messages sent while the agent works, until the transcript has them.
    @State private var queued: [Queued] = []
    @State private var confirmStop = false
    /// Why Send did nothing (nothing written yet, files still uploading).
    @State private var sendHint: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Queued: Identifiable, Hashable { let id = UUID(); var text: String; var sent: Date }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Dateo.space5) {
                    if more { MarkerLine(text: "Earlier messages are not shown") }
                    ForEach(Self.turns(entries)) { turn in
                        TurnView(turn: turn, agent: agent, session: session)
                    }
                    ForEach(queued) { q in QueuedBubble(text: q.text, agent: agent) }
                    if loaded, entries.isEmpty {
                        EmptyState(icon: .messagesSquare, title: "No messages yet",
                                   message: "Write the first prompt for \(agent) below.")
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(Dateo.space4)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: entries.count) { _, _ in
                withAnimation(Motion.ui(Dateo.durationPanel, reduce: reduceMotion)) { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
        .background(Theme.bgPage)
        .overlay {
            if entries.isEmpty, let loadError {
                EmptyState(errorTitle: "The conversation could not be loaded", error: loadError) { await load() }
                    .background(Theme.bgPage)
            } else if !loaded {
                LoadingSkeleton(rows: 3).background(Theme.bgPage)
            }
        }
        .safeAreaInset(edge: .top) { waitingBanner }
        .safeAreaInset(edge: .bottom) { composer }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: Dateo.space3) {
                    NavigationLink {
                        SessionDetailsView(agent: agent, session: session, cwd: live?.cwd ?? "",
                                           media: SessionMedia(entries), partial: more)
                    } label: { IconView(.info, size: 20) }
                    .accessibilityLabel("What the session worked with")
                    // A local-model agent has only its conversation: no terminal.
                    if !model.isLocal(agent) {
                        NavigationLink { TerminalScreen(agent: agent, pane: pane, title: title) } label: { IconView(.squareTerminal, size: 20) }
                            .accessibilityLabel("Open the terminal")
                    }
                }
            }.noGlass()
            ToolbarItem(placement: .principal) {
                Button {
                    if canRename, !session.isEmpty {
                        renaming = RenameTarget(agent: agent, session: session, current: live?.title ?? "")
                    }
                } label: {
                    VStack(spacing: 0) {
                        HStack(spacing: Dateo.space1) {
                            Text(live?.label ?? title).dateoText(.sectionTitle).foregroundStyle(Theme.fg).lineLimit(1)
                            if canRename { IconView(.pencil, size: 16).foregroundStyle(Theme.fgMuted) }
                        }
                        HStack(spacing: Dateo.space1) {
                            AgentMarker(agent: agent, look: model.looks[agent], size: 10)
                            Text(live?.currentStep ?? agent).dateoText(.caption).foregroundStyle(Theme.fgSubtle).lineLimit(1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(canRename ? "Rename session" : (live?.label ?? title))
            }.noGlass()
        }
        .hidesBottomNavigation()
        .confirmationDialog("Stop session \u{201C}\(live?.label ?? title)\u{201D}?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button("Stop session", role: .destructive) { Task { await stop() } }
        } message: {
            Text("The agent stops its current turn. The conversation stays, and you can continue it with a new prompt.")
        }
        .renameSession($renaming) { Task { await loadLive() } }
        .polling(every: 4) { await loadLive() }
        .task { await loadSpeech() }
        .dateoScreen()
        .polling(every: 3) { await load() }
        .environment(\.openURL, OpenURLAction { url in
            // An agent's own address (localhost:3000) opens through the stack's forwarded port.
            if let base = model.config?.baseURL,
               let mapped = AgentLinks.rewrite(url, agent: agent, ports: model.ports[agent] ?? [], base: base) {
                return .systemAction(mapped)
            }
            return .systemAction
        })
        .photosPicker(isPresented: $choosingPhotos, selection: $photoItems, maxSelectionCount: Attachments.maxFiles, matching: .images)
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            photoItems = []
            Task { await attachPhotos(items) }
        }
        .fullScreenCover(isPresented: $takingPhoto) {
            CameraPicker(isPresented: $takingPhoto) { img in Task { await attachImage(img) } }.ignoresSafeArea()
        }
        .fileImporter(isPresented: $choosingFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { Task { await attachFiles(urls) } }
        }
    }

    /// A request of this session waits in the inbox: one tap to answer it.
    @ViewBuilder private var waitingBanner: some View {
        if let item = model.items.first(where: { $0.sessionId == session }) {
            let b = item.badge
            NavigationLink { InboxItemView(itemId: item.id) } label: {
                HStack(spacing: Dateo.space2) {
                    StatusBadge(word: b.word, tone: b.tone, icon: b.icon)
                    Text(MarkdownText.preview(item.summary)).dateoText(.table).foregroundStyle(Theme.fg).lineLimit(1)
                    Spacer(minLength: 0)
                    IconView(.chevronRight, size: 16).foregroundStyle(Theme.fgMuted)
                }
                .padding(.horizontal, Dateo.space4)
                .frame(minHeight: Theme.rowHTouch)
                .background(b.tone.soft)
            }
            .buttonStyle(.plain)
        }
    }

    /// The prompt card: `bg-surface`, `control-border`, `radius-lg`; Send or Stop at the end.
    private var composer: some View {
        VStack(spacing: Dateo.space2) {
            if let loadError, !entries.isEmpty { Banner.error("The conversation could not be updated.", loadError) }
            if let error { Banner.error(errorTitle, error) }
            if let problem = dictation.problem { Banner(tone: .warning, title: "No dictation.", message: problem) }
            if let sendHint {
                Text(sendHint).dateoText(.caption).foregroundStyle(Theme.fgMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !attachments.isEmpty {
                AttachmentChips(items: attachments) { a in attachments.removeAll { $0.id == a.id } }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(alignment: .bottom, spacing: Dateo.space2) {
                if canUpload { attachMenu }
                TextField("Message \(agent)…", text: $draft, axis: .vertical)
                    .inputText()
                    .lineLimit(1...8)
                    .focused($composing)
                    .padding(.vertical, Dateo.space3)
                    .onChange(of: draft) { _, _ in sendHint = nil }
                if dictationOn { dictateButton }
                if canStop {
                    Button { confirmStop = true } label: { IconButtonLabel(icon: .square) }
                        .foregroundStyle(Theme.danger)
                        .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(Theme.danger, lineWidth: 1))
                        .accessibilityLabel("Stop session")
                }
                // Send stays enabled: a press with nothing to send says why (Mobile 4.4).
                Button {
                    if canSend { Task { await send() } } else { explainSend() }
                } label: {
                    IconView(sending ? .loaderCircle : .arrowUp, size: 20, spinning: sending, delayed: sending)
                        .frame(width: Theme.targetTouch, height: Theme.targetTouch)
                        .foregroundStyle(Theme.brandInk)
                        .background(Theme.brand, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
                }
                .disabled(sending)
                .accessibilityLabel("Send")
            }
            .padding(.leading, Dateo.space3).padding(.trailing, Dateo.space1).padding(.vertical, Dateo.space1)
            .background(Theme.bgSurface, in: RoundedRectangle(cornerRadius: Theme.radiusLg))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusLg)
                .stroke(composing ? Theme.brand : Theme.controlBorder, lineWidth: composing ? 2 : 1))
        }
        .padding(.horizontal, Dateo.space4).padding(.vertical, Dateo.space2)
        .background(Theme.bgPage)
    }

    /// The session in the agents' live activity (`/api/activity`).
    private func loadLive() async {
        guard let client = model.client,
              let r = try? await client.get("/api/activity", as: ActivityResponse.self) else { return }
        model.noteAgents(r.agents)
        guard let a = r.agents.first(where: { $0.agent == agent }) else { return }
        live = a.sessions?.first { $0.sessionId == session }
        canRename = a.has("rename")
        canUpload = a.has("uploads") && !session.isEmpty
    }

    /// Says why Send did nothing, and puts the cursor where the message goes.
    private func explainSend() {
        let uploading = attachments.contains { $0.path == nil && $0.error == nil }
        sendHint = uploading ? "Wait until the files are uploaded, then send." : "Write a message or attach a file, then send."
        composing = true
        Haptics.error()
    }

    /// Text, or uploaded files, and nothing still uploading.
    private var canSend: Bool {
        let hasText = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let ready = attachments.filter { $0.path != nil }
        let pending = attachments.contains { $0.path == nil && $0.error == nil }
        return (hasText || !ready.isEmpty) && !pending
    }

    /// The paperclip: photos, the camera or files, up to 10 per message.
    private var attachMenu: some View {
        Menu {
            Button { choosingPhotos = true } label: { Label("Photo library", lucide: .image) }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { takingPhoto = true } label: { Label("Take a photo", lucide: .camera) }
            }
            Button { choosingFiles = true } label: { Label("Choose files", lucide: .file) }
        } label: {
            IconButtonLabel(icon: .paperclip).foregroundStyle(Theme.fgMuted)
        }
        .disabled(sending || attachments.count >= Attachments.maxFiles)
        .accessibilityLabel("Attach photos or files")
    }

    // MARK: Attaching

    private func attachPhotos(_ items: [PhotosPickerItem]) async {
        for (i, item) in items.enumerated() {
            guard let data = try? await item.loadTransferable(type: Data.self) else {
                attachments.append(Attachment(name: "Photo", bytes: 0, error: "This photo could not be read.", isImage: true))
                continue
            }
            if let img = UIImage(data: data), let jpeg = img.jpegForAgent {
                await upload(name: UploadNames.photo(i), data: jpeg, isImage: true)
            } else {
                await upload(name: UploadNames.photo(i), data: data, isImage: true)
            }
        }
    }

    private func attachImage(_ img: UIImage) async {
        guard let jpeg = img.jpegForAgent else { return }
        await upload(name: UploadNames.photo(), data: jpeg, isImage: true)
    }

    private func attachFiles(_ urls: [URL]) async {
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                attachments.append(Attachment(name: url.lastPathComponent, bytes: 0, error: "This file could not be read.", isImage: false))
                continue
            }
            let ext = url.pathExtension.lowercased()
            await upload(name: url.lastPathComponent, data: data, isImage: ["png", "jpg", "jpeg", "gif", "webp", "heic"].contains(ext))
        }
    }

    /// `POST /api/chat/upload`: the agent's relay saves the file under
    /// ~/chat-uploads/<session>/ and answers its path.
    private func upload(name: String, data: Data, isImage: Bool) async {
        guard attachments.count < Attachments.maxFiles else { return }
        var a = Attachment(name: name, bytes: data.count, isImage: isImage)
        if data.count > Attachments.maxBytes {
            a.error = "Larger than \(Attachments.maxBytesWords)."
            attachments.append(a)
            return
        }
        attachments.append(a)
        let id = a.id
        do {
            let r = try await model.client?.post("/api/chat/upload", ["agent": agent, "session": session, "name": name,
                                                                       "data": data.base64EncodedString()])
            guard let i = attachments.firstIndex(where: { $0.id == id }) else { return }
            if let path = r?["path"]?.string, !path.isEmpty {
                attachments[i].path = path
            } else {
                attachments[i].error = "The stack did not say where it saved the file."
            }
        } catch {
            guard let i = attachments.firstIndex(where: { $0.id == id }) else { return }
            attachments[i].error = (error as? BrokerError).map { (e: BrokerError) -> String in
                if case .http(409, _) = e { return "This agent cannot take files yet: recreate its container." }
                if case .http(413, _) = e { return "Larger than \(Attachments.maxBytesWords)." }
                return e.localizedDescription
            } ?? error.localizedDescription
            Haptics.error()
        }
    }

    /// `GET /api/transcribe`: the stack's switch for this app's microphone. A
    /// stack too old to say, or one that cannot be asked, leaves it on.
    private func loadSpeech() async {
        guard let client = model.client,
              let r = try? await client.get("/api/transcribe", as: SpeechInfo.self) else { return }
        dictationOn = r.app ?? true
        if !dictationOn { dictation.stop() }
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
            // A queued message is shown until the transcript has it.
            if !queued.isEmpty {
                let typed = Set(entries.suffix(40).filter { $0.kind == "user" }.map { ($0.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) })
                queued.removeAll { typed.contains($0.text) || Date().timeIntervalSince($0.sent) > 600 }
            }
            cursor = r.cursor
            loadError = nil
        } catch {
            if (error as? BrokerError)?.isUnauthorized == true { model.sessionEnded(); return }
            loadError = error.localizedDescription
        }
        loaded = true
    }

    /// The microphone: tap to dictate on the phone, tap again to stop.
    private var dictateButton: some View {
        Button {
            if dictation.isActive {
                dictation.stop()
            } else {
                dictationBase = draft
                let run = UUID()
                dictationRun = run
                Task {
                    await dictation.start { heard in
                        if dictationRun == run { draft = Dictation.joined(dictationBase, heard) }
                    }
                }
            }
        } label: {
            IconView(dictation.isActive ? .square : .mic, size: dictation.isActive ? 16 : 20)
                .frame(width: Theme.targetTouch, height: Theme.targetTouch)
                .foregroundStyle(dictation.isActive ? Theme.danger : Theme.fgMuted)
                .overlay {
                    if dictation.state == .listening {
                        RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(Theme.danger, lineWidth: 1)
                    }
                }
        }
        .disabled(sending || dictation.state == .starting)
        .accessibilityLabel(dictation.isActive ? "Stop dictation" : "Dictate")
    }

    private func send() async {
        let paths = attachments.compactMap(\.path)
        let text = Attachments.compose(draft, paths: paths)
        guard !text.isEmpty, canSend, let client = model.client else { return }
        let working = live?.state == .working
        dictation.stop()
        dictationRun = UUID() // late words of that dictation stay out of the next draft
        sending = true
        defer { sending = false }
        do {
            try await client.post("/api/chat/send", ["agent": agent, "session": session, "text": text])
            draft = ""
            error = nil
            attachments = []
            if working { queued.append(Queued(text: text, sent: Date())) }
            Haptics.success()
            await load()
        } catch {
            errorTitle = "Not sent."
            self.error = error.localizedDescription
            Haptics.error()
        }
    }

    private func stop() async {
        do {
            try await model.client?.post("/api/chat/interrupt", ["agent": agent, "session": session])
            error = nil
            Haptics.success()
        } catch {
            errorTitle = "The session did not stop."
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
        var tokensIn: Int64 = 0
        var tokensOut: Int64 = 0
        /// Pictures you pasted into your message.
        var images: [ChatEntry.Picture] = []
        /// Read while the agent worked (a message typed during a turn).
        var midTurn = false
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
                out.append(Turn(id: e.id, kind: e.kind, text: e.text ?? "", images: e.images ?? [], midTurn: e.midTurn == true))
            case "result":
                continue
            default:
                if answer == nil { answer = Turn(id: "a-" + e.id, kind: "answer") }
                if let m = e.model { answer!.model = m }
                answer!.tokensIn += e.usage?.`in` ?? 0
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

/// A line that is nobody's message, between two hairlines.
private struct MarkerLine: View {
    var text: String
    var body: some View {
        HStack(spacing: Dateo.space3) {
            Rectangle().fill(Theme.border).frame(height: 1)
            Text(text).dateoText(.caption).foregroundStyle(Theme.fgSubtle).multilineTextAlignment(.center)
            Rectangle().fill(Theme.border).frame(height: 1)
        }
    }
}

/// Your message as a brand bubble, with the files it names and the pictures you pasted.
private struct UserBubble: View {
    var text: String
    var agent: String
    var session: String
    var images: [ChatEntry.Picture] = []
    var caption: String? = nil

    var body: some View {
        let parts = Attachments.split(text)
        VStack(alignment: .trailing, spacing: Dateo.space1) {
            if !parts.text.isEmpty {
                HStack {
                    Spacer(minLength: Dateo.space10 + Dateo.space2)
                    Text(parts.text)
                        .dateoText(.body)
                        .foregroundStyle(Theme.brandInk)
                        .textSelection(.enabled)
                        .padding(.horizontal, Dateo.space3).padding(.vertical, Dateo.space2)
                        .background(Theme.brand, in: UnevenRoundedRectangle(
                            topLeadingRadius: Theme.radiusLg, bottomLeadingRadius: Theme.radiusLg,
                            bottomTrailingRadius: Theme.radiusSm, topTrailingRadius: Theme.radiusLg))
                }
            }
            if !parts.files.isEmpty {
                HStack { Spacer(minLength: Dateo.space10 + Dateo.space2); AttachedFileChips(agent: agent, files: parts.files) }
            }
            if !images.isEmpty {
                HStack {
                    Spacer(minLength: Dateo.space10 + Dateo.space2)
                    ChatPictureStrip(agent: agent, session: session,
                                     pictures: images.map { ChatPicture(ref: $0.ref, caption: "Your picture") }, label: "Your picture")
                        .fixedSize(horizontal: images.count < 3, vertical: false)
                }
            }
            if let caption { Text(caption).dateoText(.caption).foregroundStyle(Theme.fgSubtle) }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// A message sent while the agent works, until the transcript has it.
private struct QueuedBubble: View {
    var text: String
    var agent: String
    var body: some View {
        UserBubble(text: text, agent: agent, session: "", caption: "Queued: the agent reads it within its turn")
            .opacity(0.75)
    }
}

private struct TurnView: View {
    var turn: ChatView.Turn
    var agent: String
    var session: String
    @State private var details = false

    var body: some View {
        switch turn.kind {
        case "user":
            UserBubble(text: turn.text, agent: agent, session: session, images: turn.images,
                       caption: turn.midTurn ? "Read while the agent worked" : nil)
        case "marker":
            MarkerLine(text: turn.text)
        default:
            VStack(alignment: .leading, spacing: Dateo.space3) {
                ForEach(Array(turn.parts.enumerated()), id: \.offset) { _, part in
                    switch part {
                    case .text(let e): MarkdownText(e.text ?? "")
                    case .steps(let steps):
                        StepsView(steps: steps)
                        let pics = steps.flatMap { s in (s.result?.images ?? []).map { ChatPicture(ref: $0.ref, caption: s.tool.title ?? s.tool.name ?? "") } }
                        if !pics.isEmpty {
                            ChatPictureStrip(agent: agent, session: session, pictures: pics).padding(.leading, Dateo.space5)
                        }
                    }
                }
                if let m = turn.model {
                    Button { details.toggle() } label: {
                        HStack(spacing: Dateo.space1) {
                            IconView(details ? .chevronDown : .chevronRight, size: 16)
                            Text("Details").dateoText(.label)
                        }
                        .foregroundStyle(Theme.fgSubtle)
                        .frame(minHeight: Theme.targetTouch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(details ? "Expanded" : "Collapsed")
                    if details {
                        Text("\(m) · \(Format.number(Double(turn.tokensIn + turn.tokensOut))) tokens (\(Format.number(Double(turn.tokensIn))) in · \(Format.number(Double(turn.tokensOut))) out)")
                            .dateoText(.data).foregroundStyle(Theme.fgSubtle)
                    }
                }
            }
        }
    }
}

/// The steps an agent took, said in words: one collapsed trace line; open, each
/// step with its state and, as details, the tool's input and output.
private struct StepsView: View {
    var steps: [ChatView.Step]
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: Dateo.space2) {
            // A Disclosure opens in place, at once (Interface rules, Motion).
            Button { open.toggle() } label: {
                HStack(spacing: Dateo.space2) {
                    stateIcon(steps.last!)
                    Text(summary).dateoText(.table).foregroundStyle(Theme.fgMuted).lineLimit(1)
                    IconView(open ? .chevronDown : .chevronRight, size: 16).foregroundStyle(Theme.fgSubtle)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: Theme.targetTouch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Expanded" : "Collapsed")

            if open {
                VStack(alignment: .leading, spacing: Dateo.space3) {
                    ForEach(steps) { s in
                        VStack(alignment: .leading, spacing: Dateo.space1) {
                            HStack(spacing: Dateo.space2) {
                                stateIcon(s)
                                Text(s.tool.title ?? s.tool.name ?? "Step").dateoText(.table).foregroundStyle(Theme.fg)
                            }
                            if let r = s.result, r.error == true {
                                Text("This step did not succeed.").dateoText(.caption).foregroundStyle(Theme.danger)
                            }
                            if let d = s.tool.detail, !d.isEmpty { CodeBlock(code: d, language: s.tool.name ?? "") }
                            if let r = s.result?.text, !r.isEmpty { CodeBlock(code: r, language: "output") }
                        }
                    }
                }
                .padding(.leading, Dateo.space3)
                .overlay(alignment: .leading) { Rectangle().fill(Theme.border).frame(width: 1) }
            }
        }
    }

    private var summary: String {
        let titles = steps.compactMap { $0.tool.title ?? $0.tool.name }
        if titles.count <= 2 { return titles.joined(separator: " · ") }
        return "\(titles.count) steps · " + (titles.last ?? "")
    }

    @ViewBuilder private func stateIcon(_ s: ChatView.Step) -> some View {
        if let r = s.result {
            if r.error == true { IconView(.triangleAlert, size: 16).foregroundStyle(Theme.danger) }
            else { IconView(.check, size: 16).foregroundStyle(Theme.success) }
        } else {
            IconView(.loaderCircle, size: 16, spinning: true).foregroundStyle(Theme.brand)
        }
    }
}
