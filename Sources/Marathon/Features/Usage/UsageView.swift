import Charts
import SwiftUI

/// Token use and the API-price estimate per day, agent and model, plan limits
/// per account, and the most expensive sessions.
struct UsageView: View {
    @Environment(AppModel.self) private var model
    @State private var data: UsageResponse?
    @State private var error: String?
    @State private var span = 7

    var body: some View {
        List {
            if let error { Section { Text(error).foregroundStyle(.red).font(.callout) } }
            if let d = data {
                Section {
                    Picker("Range", selection: $span) {
                        Text("Today").tag(1)
                        Text("7 days").tag(7)
                        Text("30 days").tag(30)
                    }
                    .pickerStyle(.segmented)
                    totals(d)
                }
                Section("Cost per day") { chart(d).frame(height: 180) }
                limits(d)
                byModel(d)
                topSessions(d)
                if let p = d.pricesAsOf { Section { Text("Estimate at API list prices as of \(p).").font(.caption).foregroundStyle(.secondary) } }
            }
        }
        .overlay { if data == nil, error == nil { ProgressView() } }
        .navigationTitle("Usage")
        .refreshable { await load() }
        .polling(every: 60) { await load() }
    }

    private func rows(_ d: UsageResponse) -> [UsageResponse.Daily] {
        let from = d.days.count - span
        return (d.daily ?? []).filter { $0.d >= from }
    }

    @ViewBuilder private func totals(_ d: UsageResponse) -> some View {
        let r = rows(d)
        HStack {
            stat("Cost", Format.cost(r.map(\.cost).reduce(0, +)))
            stat("Output", Format.tokens(r.map(\.out).reduce(0, +)))
            stat("Input", Format.tokens(r.map(\.input).reduce(0, +)))
            stat("Messages", Format.tokens(r.map(\.n).reduce(0, +)))
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct Bar: Identifiable { var day: String; var agent: String; var cost: Double; var id: String { day + agent } }

    private func chart(_ d: UsageResponse) -> some View {
        let from = max(d.days.count - max(span, 7), 0)
        var sums: [String: Double] = [:]
        for r in d.daily ?? [] where r.d >= from && d.days.indices.contains(r.d) {
            sums[d.days[r.d] + "|" + r.agent, default: 0] += r.cost
        }
        let bars = sums.map { k, v -> Bar in
            let p = k.split(separator: "|", maxSplits: 1).map(String.init)
            return Bar(day: String(p[0].suffix(5)), agent: p.count > 1 ? p[1] : "", cost: v)
        }.sorted { $0.day < $1.day }
        return Chart(bars) { b in
            BarMark(x: .value("Day", b.day), y: .value("Cost", b.cost))
                .foregroundStyle(by: .value("Agent", b.agent))
        }
        .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let c = v.as(Double.self) { Text(Format.cost(c)) } } } }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 6)) }
    }

    @ViewBuilder private func limits(_ d: UsageResponse) -> some View {
        let agents = (d.agents ?? []).filter { !($0.limits ?? [:]).isEmpty || !($0.limitsError ?? "").isEmpty }
        if !agents.isEmpty {
            Section("Plan limits") {
                ForEach(agents) { a in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(a.identity?["email"] ?? a.identity?["label"] ?? a.agent).font(.subheadline.weight(.medium))
                            Spacer()
                            if let p = a.plan?["subscriptionType"] { Badge(text: p.capitalized, color: .indigo) }
                        }
                        if let e = a.limitsError, !e.isEmpty { Text(e).font(.caption).foregroundStyle(.red) }
                        ForEach((a.limits ?? [:]).sorted(by: { $0.key < $1.key }), id: \.key) { key, l in
                            if let u = l.utilization {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(Self.limitName(key)).font(.caption)
                                        Spacer()
                                        Text("\(Int(u.rounded()))%").font(.caption.monospacedDigit())
                                        if let r = l.resets_at.flatMap(BrokerClient.parseDate) {
                                            Text("resets \(Format.relative(r))").font(.caption2).foregroundStyle(.secondary)
                                        }
                                    }
                                    ProgressView(value: min(u, 100), total: 100)
                                        .tint(u >= 90 ? .red : u >= 70 ? .orange : .accentColor)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    static func limitName(_ key: String) -> String {
        switch key {
        case "five_hour": return "5 hours"
        case "seven_day": return "7 days"
        case "seven_day_opus": return "7 days, Opus"
        case "seven_day_sonnet": return "7 days, Sonnet"
        default: return key.replacingOccurrences(of: "_", with: " ")
        }
    }

    private func modelTotals(_ d: UsageResponse) -> [String: (cost: Double, out: Double)] {
        var m: [String: (cost: Double, out: Double)] = [:]
        for r in rows(d) { m[r.model, default: (0, 0)].cost += r.cost; m[r.model, default: (0, 0)].out += r.out }
        return m
    }

    @ViewBuilder private func byModel(_ d: UsageResponse) -> some View {
        let m = modelTotals(d)
        if !m.isEmpty {
            Section("By model") {
                ForEach(m.sorted { $0.value.cost > $1.value.cost }, id: \.key) { k, v in
                    LabeledContent(k) { Text("\(Format.cost(v.cost)) · \(Format.tokens(v.out)) out").monospacedDigit() }
                }
            }
        }
    }

    @ViewBuilder private func topSessions(_ d: UsageResponse) -> some View {
        let from = Double(d.days.count - span)
        let list = (d.sessions ?? []).compactMap { s -> (UsageResponse.Session, Double)? in
            let cost = (s.days ?? []).filter { ($0.first ?? -1) >= from }.map { $0.count > 1 ? $0[1] : 0 }.reduce(0, +)
            return cost > 0 ? (s, cost) : nil
        }
        .sorted { $0.1 > $1.1 }
        .prefix(10)
        if !list.isEmpty {
            Section("Top sessions") {
                ForEach(Array(list), id: \.0.id) { s, cost in
                    NavigationLink {
                        ChatView(agent: s.agent, session: s.id, title: s.title ?? "Session")
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(s.title?.isEmpty == false ? s.title! : "Session").font(.subheadline).lineLimit(1)
                                Text([s.agent, s.model].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(Format.cost(cost)).monospacedDigit()
                        }
                    }
                }
            }
        }
    }

    private func load() async {
        guard let client = model.client else { return }
        let tz = TimeZone.current.secondsFromGMT() / 60
        do {
            data = try await client.get("/api/usage", query: ["tz": String(tz)], as: UsageResponse.self)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
