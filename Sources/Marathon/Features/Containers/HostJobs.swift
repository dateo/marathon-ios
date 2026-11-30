import SwiftUI

/// Operations the host worker runs (container updates, session resume, MCP
/// saves): queued with one request, then polled until done or failed.
enum HostJobs {
    static func start(_ client: BrokerClient, _ body: JSONValue, path: String = "/api/containers/action") async throws -> HostJob {
        let r = try await client.post(path, body)
        let data = try JSONEncoder().encode(r)
        return try BrokerClient.decoder.decode(HostJob.self, from: data)
    }

    static func output(_ client: BrokerClient, _ id: String, from: Int = 0) async throws -> JobOutput {
        try await client.get("/api/containers/job", query: ["id": id, "from": String(from)])
    }

    /// Polls until the job ends; throws its error if it failed.
    static func wait(_ client: BrokerClient, _ id: String, timeout: TimeInterval = 600) async throws -> HostJob {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            let o = try await output(client, id)
            if o.job.state == "failed" { throw BrokerError.http(500, o.job.error ?? "The operation failed.") }
            if o.job.state == "done" { return o.job }
            try await Task.sleep(for: .milliseconds(800))
        }
        throw BrokerError.http(504, "The operation did not finish in time; see Containers.")
    }
}

struct JobStatusRow: View {
    var job: HostJob

    var body: some View {
        HStack {
            switch job.state {
            case "done": Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case "failed": Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
            default: ProgressView()
            }
            VStack(alignment: .leading) {
                Text(job.title).font(.subheadline)
                if let e = job.error, !e.isEmpty { Text(e).font(.caption).foregroundStyle(.red) }
                else if let labels = job.labels, let step = job.step, labels.indices.contains(step), !job.finished {
                    Text(labels[step]).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// An operation's output, following it while it runs.
struct JobLogView: View {
    @Environment(AppModel.self) private var model
    let jobId: String
    @State private var job: HostJob?
    @State private var lines: [String] = []
    @State private var total = 0
    @State private var error: String?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                        Text(l).font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding()
            }
            .onChange(of: lines.count) { _, _ in proxy.scrollTo("end") }
        }
        .safeAreaInset(edge: .top) {
            if let job { JobStatusRow(job: job).padding().frame(maxWidth: .infinity, alignment: .leading).background(.bar) }
        }
        .overlay { if let error { Notice(title: "No output", message: error) } }
        .navigationTitle(job?.title ?? "Operation")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: lines.joined(separator: "\n")) { Image(systemName: "square.and.arrow.up") }
            }
        }
        .task {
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
