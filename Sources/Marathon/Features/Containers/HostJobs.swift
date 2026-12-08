import SwiftUI

/// Operations the host worker runs (container updates, session resume, MCP
/// saves): queued with one request, then followed until done or failed.
enum HostJobs {
    static func start(_ client: BrokerClient, _ body: JSONValue, path: String = "/api/containers/action") async throws -> HostJob {
        let r = try await client.post(path, body)
        let data = try JSONEncoder().encode(r)
        return try BrokerClient.decoder.decode(HostJob.self, from: data)
    }

    static func output(_ client: BrokerClient, _ id: String, from: Int = 0) async throws -> JobOutput {
        try await client.get("/api/containers/job", query: ["id": id, "from": String(from)])
    }

    /// Follows the job until it ends; throws its reason if it did not succeed.
    static func wait(_ client: BrokerClient, _ id: String, timeout: TimeInterval = 600) async throws -> HostJob {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            let o = try await output(client, id)
            if o.job.state == "failed" { throw BrokerError.http(500, o.job.error ?? "The operation stopped before it finished; its output is under More › Containers.") }
            if o.job.state == "done" { return o.job }
            try await Task.sleep(for: .milliseconds(800))
        }
        throw BrokerError.http(504, "The operation is still running after \(Int(timeout / 60)) min; follow it under More › Containers.")
    }
}

extension HostJob {
    var badge: KindBadge {
        switch state {
        case "done": return KindBadge(word: "Done", tone: .success, icon: .circleCheck)
        case "failed": return KindBadge(word: "Did not finish", tone: .danger, icon: .circleX)
        case "queued": return KindBadge(word: "Queued", tone: .neutral, icon: .clock)
        default: return KindBadge(word: "Running", tone: .info, icon: .loaderCircle)
        }
    }
}

struct JobStatusRow: View {
    var job: HostJob

    var body: some View {
        let b = job.badge
        VStack(alignment: .leading, spacing: Dateo.space1) {
            HStack(spacing: Dateo.space2) {
                StatusBadge(word: b.word, tone: b.tone, icon: b.icon, spinning: job.state == "running")
                Text(job.title).dateoText(.table).foregroundStyle(Theme.fg).lineLimit(1)
                Spacer(minLength: 0)
                Text(Format.relative(job.created)).dateoText(.caption).foregroundStyle(Theme.fgSubtle)
            }
            if let e = job.error, !e.isEmpty {
                Text(e).dateoText(.caption).foregroundStyle(Theme.danger)
            } else if let labels = job.labels, let step = job.step, labels.indices.contains(step), !job.finished {
                Text("Step \(step + 1) of \(labels.count): \(labels[step])…").dateoText(.caption).foregroundStyle(Theme.fgMuted)
            }
        }
        .padding(.vertical, Dateo.space1)
    }
}

/// An operation's output in IBM Plex Mono, following it while it runs.
struct JobLogView: View {
    @Environment(AppModel.self) private var model
    let jobId: String
    @State private var job: HostJob?
    @State private var lines: [String] = []
    @State private var total = 0
    @State private var error: String?
    @State private var attempt = 0

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                        Text(l).dateoText(.data).foregroundStyle(Theme.fg).textSelection(.enabled)
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(Dateo.space4)
            }
            .onChange(of: lines.count) { _, _ in proxy.scrollTo("end") }
        }
        .background(Theme.bgSunken)
        .safeAreaInset(edge: .top) {
            if let job {
                JobStatusRow(job: job).padding(Dateo.space4).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.bgSurface)
                    .overlay(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 1) }
            }
        }
        .overlay {
            if let error {
                EmptyState(errorTitle: "The output could not be loaded", error: error) { self.error = nil; attempt += 1 }
            }
        }
        .navigationTitle(job?.title ?? "Operation")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: lines.joined(separator: "\n")) { IconButtonLabel(icon: .share) }
                    .accessibilityLabel("Share the output")
            }.noGlass()
        }
        .dateoScreen()
        .task(id: attempt) {
            guard let client = model.client else { return }
            while !Task.isCancelled {
                do {
                    let o = try await HostJobs.output(client, jobId, from: total)
                    job = o.job
                    lines.append(contentsOf: o.lines)
                    if lines.count > 5000 { lines.removeFirst(lines.count - 5000) }
                    total = o.total
                    if o.job.finished { return }
                } catch {
                    self.error = error.localizedDescription
                    return
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
