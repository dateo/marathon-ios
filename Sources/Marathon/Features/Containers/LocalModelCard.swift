import SwiftUI

/// The model the local agents use, served by the stack's own
/// vLLM through the broker (`GET /api/llm/models`, `PUT /api/llm/model`).
/// The choice persists and applies to the next request.
struct LocalModelCard: View {
    @Environment(AppModel.self) private var model
    @State private var state: JSONValue?
    @State private var error: String?
    @State private var choosing: String?

    var body: some View {
        Group {
            if let s = state, s["configured"]?.bool == true || error != nil {
                card(s)
            }
        }
        .task { await load() }
    }

    private func card(_ s: JSONValue) -> some View {
        let models = s["models"]?.array ?? []
        let inUse = s["model"]?.string ?? ""
        let stale = s["stale"]?.bool == true
        return Card {
            HStack(spacing: Dateo.space2) {
                IconView(.cpu, size: 16).foregroundStyle(Theme.fgMuted)
                Text("Local model").panelTitle()
            }
            Text("The model of the local agents, served by our vLLM through the broker.")
                .dateoText(.caption).foregroundStyle(Theme.fgMuted)
            if stale {
                Text("The chosen model is no longer served; local agents use \(inUse) until you choose.")
                    .dateoText(.caption).foregroundStyle(Theme.warning)
            }
            if let e = s["error"]?.string, !e.isEmpty {
                Text("The model server did not answer: \(e)").dateoText(.caption).foregroundStyle(Theme.danger)
            }
            if let error { Text(Problem.sentence(error)).dateoText(.caption).foregroundStyle(Theme.danger) }
            ForEach(Array(models.enumerated()), id: \.offset) { _, m in
                let id = m["id"]?.string ?? ""
                let selected = !stale && id == inUse
                Button { Task { await choose(id) } } label: {
                    HStack(spacing: Dateo.space3) {
                        ZStack {
                            Circle().stroke(selected ? Theme.brand : Theme.controlBorder, lineWidth: 1.5)
                            if selected { Circle().fill(Theme.brand).padding(Dateo.space1) }
                        }
                        .frame(width: 20, height: 20)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(id).dateoText(.data).foregroundStyle(Theme.fg).lineLimit(1)
                            if let n = m["maxModelLen"]?.double {
                                Text("\(Format.number(n)) tokens").dateoText(.caption).foregroundStyle(Theme.fgSubtle)
                            }
                        }
                        Spacer(minLength: 0)
                        if choosing == id { IconView(.loaderCircle, size: 16, spinning: true).foregroundStyle(Theme.brand) }
                        else if id == inUse && !stale { StatusBadge(word: "in use", tone: .success) }
                    }
                    .frame(minHeight: Theme.targetTouch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(choosing != nil)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            state = try await client.get("/api/llm/models", as: JSONValue.self)
            error = nil
        } catch let e as BrokerError where e == .http(404, "") {
            state = nil // a broker without local models
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func choose(_ id: String) async {
        guard let client = model.client else { return }
        choosing = id
        defer { choosing = nil }
        do {
            _ = try await client.data("PUT", "/api/llm/model", body: try JSONEncoder().encode(["model": id]))
            Haptics.success()
            await load()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }
}
