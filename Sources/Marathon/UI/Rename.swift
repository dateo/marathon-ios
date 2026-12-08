import SwiftUI

/// Renaming a session (`POST /api/session/rename`): the relay writes the name
/// into the session's transcript; an empty name brings back the session's own
/// title. The new name shows with the next activity report (a few seconds).
struct RenameModifier: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var target: RenameTarget?
    var onDone: () -> Void = {}

    @State private var name = ""
    @State private var error: String?

    func body(content: Content) -> some View {
        content
            .alert("Rename session", isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } })) {
                TextField("New name…", text: $name)
                    .textInputAutocapitalization(.sentences)
                Button("Save") { if let t = target { Task { await save(t) } } }
                Button("Cancel", role: .cancel) { target = nil }
            } message: {
                Text("Leave it empty to use the session's own title again.")
            }
            .alert("Not renamed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("Close", role: .cancel) { error = nil }
            } message: {
                Text(error ?? "")
            }
            .onChange(of: target) { _, t in name = t?.current ?? "" }
    }

    private func save(_ t: RenameTarget) async {
        target = nil
        do {
            try await model.client?.post("/api/session/rename", ["agent": t.agent, "session": t.session,
                                                                  "name": name.trimmingCharacters(in: .whitespacesAndNewlines)])
            Haptics.success()
            onDone()
        } catch {
            self.error = Problem.sentence(error.localizedDescription)
            Haptics.error()
        }
    }
}

struct RenameTarget: Hashable, Identifiable {
    var agent: String
    var session: String
    var current: String
    var id: String { agent + "/" + session }
}

extension View {
    func renameSession(_ target: Binding<RenameTarget?>, onDone: @escaping () -> Void = {}) -> some View {
        modifier(RenameModifier(target: target, onDone: onDone))
    }
}
