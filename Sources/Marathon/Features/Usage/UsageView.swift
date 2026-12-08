import Charts
import SwiftUI

/// Usage (dateo OverviewPage on a phone): one range filter scoping everything,
/// four KPI tiles, cost per day stacked by agent in its chart colour, plan
/// limits as meters, models and the most expensive sessions.
struct UsageView: View {
    @Environment(AppModel.self) private var model
    @State private var data: UsageResponse?
    @State private var error: String?
    @State private var span = 7
    /// The day tapped in the chart, for its readout.
    @State private var selectedDay: String?
    @State private var asTable = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Dateo.space4) {
                if let error, data != nil { Banner.error("Usage could not be updated.", error) { await load() } }
                if let d = data {
                    Segmented(label: "Range", selection: $span, options: [(1, "Today"), (7, "7 days"), (30, "30 days")])
                    kpis(d)
                    Card {
                        HStack {
                            Text("Cost per day").panelTitle()
                            Spacer(minLength: 0)
                            Button(asTable ? "View as chart" : "View as table") { asTable.toggle() }
                                .dateoText(.label)
                                .frame(minHeight: Theme.targetTouch)
                        }
                        if asTable { costTable(d) } else {
                            readout(d)
                            chart(d).frame(height: 200)
                        }
                        Text("Estimate at API list prices\(d.pricesAsOf.map { " as of \($0)" } ?? "").")
                            .dateoText(.caption).foregroundStyle(Theme.fgSubtle)
                    }
                    limits(d)
                    byModel(d)
                    topSessions(d)
                }
            }
            .padding(Dateo.space4)
        }
        .background(Theme.bgPage)
        .overlay {
            if data == nil, let error {
                EmptyState(errorTitle: "Usage could not be loaded", error: error) { await load() }
            } else if data == nil {
                LoadingSkeleton()
            }
        }
        .navigationTitle("Usage")
        .refreshable { await load() }
        .polling(every: 60) { await load() }
        .dateoScreen()
    }

    private func rows(_ d: UsageResponse, previous: Bool = false) -> [UsageResponse.Daily] {
        let from = d.days.count - span
        return (d.daily ?? []).filter { previous ? ($0.d >= from - span && $0.d < from) : $0.d >= from }
    }

    // MARK: KPIs

    @ViewBuilder private func kpis(_ d: UsageResponse) -> some View {
        let r = rows(d)
        let cost = r.map(\.cost).reduce(0, +)
        let before = rows(d, previous: true).map(\.cost).reduce(0, +)
        let input = r.map(\.input).reduce(0, +)
        let cached = r.map(\.cr).reduce(0, +)
        let busiest = (d.agents ?? []).compactMap { $0.limits?["five_hour"]?.utilization }.max()
        // Both tiles of a row start at the top and share the row's height.
        Grid(horizontalSpacing: Dateo.space3, verticalSpacing: Dateo.space3) {
            GridRow(alignment: .top) {
                KpiTile(icon: .coins, label: "Cost at API prices", value: Format.cost(cost),
                        note: before > 0 ? delta(cost, before) : nil)
                KpiTile(icon: .arrowUp, label: "Output tokens", value: Format.tokens(r.map(\.out).reduce(0, +)))
            }
            GridRow(alignment: .top) {
                KpiTile(icon: .databaseZap, label: "Input from the cache", value: input > 0 ? Format.percent(cached / input) : "—")
                KpiTile(icon: .gauge, label: "Highest 5-hour plan use", value: busiest.map { Format.percent($0 / 100) } ?? "—")
            }
        }
    }

    private func delta(_ now: Double, _ before: Double) -> String {
        let change = (now - before) / before
        return (change >= 0 ? "+" : "−") + Format.percent(abs(change)) + " against the period before"
    }

    // MARK: Chart

    private struct Bar: Identifiable { var day: String; var agent: String; var cost: Double; var id: String { day + agent } }

    private func bars(_ d: UsageResponse) -> [Bar] {
        let from = max(d.days.count - max(span, 7), 0)
        var sums: [String: Double] = [:]
        for r in d.daily ?? [] where r.d >= from && d.days.indices.contains(r.d) {
            sums[d.days[r.d] + "|" + r.agent, default: 0] += r.cost
        }
        return sums.map { k, v -> Bar in
            let p = k.split(separator: "|", maxSplits: 1).map(String.init)
            return Bar(day: String(p[0].suffix(5)), agent: p.count > 1 ? p[1] : "", cost: v)
        }.sorted { $0.day < $1.day }
    }

    /// The tapped day's figures (no hover on a phone): total and per agent.
    @ViewBuilder private func readout(_ d: UsageResponse) -> some View {
        let day = selectedDay ?? bars(d).last?.day
        let on = bars(d).filter { $0.day == day }
        Text(day.map { day in
            let parts = on.map { "\(model.agentName($0.agent)) \(Format.cost($0.cost))" }.joined(separator: " · ")
            return "\(day): \(Format.cost(on.map(\.cost).reduce(0, +)))" + (parts.isEmpty ? "" : " (\(parts))")
        } ?? "No cost in this range")
            .dateoText(.caption).foregroundStyle(Theme.fgMuted).monospacedDigit()
            .accessibilityAddTraits(.updatesFrequently)
    }

    /// The chart's data as a table: one row per day, the agents' costs and the total.
    @ViewBuilder private func costTable(_ d: UsageResponse) -> some View {
        let all = bars(d)
        let days = Array(Set(all.map(\.day))).sorted()
        if days.isEmpty {
            Text("No cost in this range").dateoText(.table).foregroundStyle(Theme.fgMuted)
        }
        ForEach(days, id: \.self) { day in
            let on = all.filter { $0.day == day }
            HStack(alignment: .firstTextBaseline, spacing: Dateo.space3) {
                Text(day).dateoText(.data).foregroundStyle(Theme.fg)
                Text(on.map { "\(model.agentName($0.agent)) \(Format.cost($0.cost))" }.joined(separator: " · "))
                    .dateoText(.caption).foregroundStyle(Theme.fgMuted)
                Spacer(minLength: 0)
                Text(Format.cost(on.map(\.cost).reduce(0, +))).dateoText(.table).foregroundStyle(Theme.fg).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func chart(_ d: UsageResponse) -> some View {
        let bars = bars(d)
        let agents = Array(Set(bars.map(\.agent))).sorted()
        return Chart(bars) { b in
            BarMark(x: .value("Day", b.day), y: .value("Cost", b.cost), width: .fixed(span == 30 ? 6 : 18))
                .foregroundStyle(by: .value("Agent", b.agent))
        }
        .chartForegroundStyleScale(domain: agents, range: agents.map { Theme.agentColor($0) })
        .chartXSelection(value: $selectedDay)
        .chartYAxis {
            AxisMarks { v in
                AxisGridLine().foregroundStyle(Theme.chartGrid)
                AxisValueLabel { if let c = v.as(Double.self) { Text(Format.cost(c)).font(.dateo(.caption)).monospacedDigit().foregroundStyle(Theme.fgSubtle) } }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                AxisValueLabel().font(.dateo(.caption)).foregroundStyle(Theme.fgSubtle)
            }
        }
        .chartLegend(position: .bottom, alignment: .leading)
        .accessibilityLabel("Cost per day by agent")
        .accessibilityHint("Tap a day to read its cost above the chart, or choose View as table.")
    }

    // MARK: Plan limits

    @ViewBuilder private func limits(_ d: UsageResponse) -> some View {
        let agents = (d.agents ?? []).filter { !($0.limits ?? [:]).isEmpty || !($0.limitsError ?? "").isEmpty }
        if !agents.isEmpty {
            Card {
                Text("Plan limits").panelTitle()
                ForEach(agents) { a in
                    VStack(alignment: .leading, spacing: Dateo.space2) {
                        HStack(spacing: Dateo.space2) {
                            AgentChip(agent: a.agent)
                            Text(a.identity?["email"] ?? a.identity?["label"] ?? "").dateoText(.caption).foregroundStyle(Theme.fgSubtle).lineLimit(1)
                            Spacer(minLength: 0)
                            if let p = a.plan?["subscriptionType"], !p.isEmpty { StatusBadge(word: p.capitalized, tone: .neutral) }
                        }
                        if let e = a.limitsError, !e.isEmpty { Text("The plan limits could not be read. \(Problem.plain(e))").dateoText(.caption).foregroundStyle(Theme.danger) }
                        ForEach((a.limits ?? [:]).sorted(by: { $0.key < $1.key }), id: \.key) { key, l in
                            if let u = l.utilization { Meter(label: Self.limitName(key), share: u / 100, resets: l.resets_at.flatMap(BrokerClient.parseDate)) }
                        }
                    }
                    if a.id != agents.last?.id { Rectangle().fill(Theme.border).frame(height: 1) }
                }
            }
        }
    }

    static func limitName(_ key: String) -> String {
        switch key {
        case "five_hour": return "5 hours"
        case "seven_day": return "7 days"
        default:
            // Per-model limits (seven_day_<model>): the model's name as the stack reports it.
            if key.hasPrefix("seven_day_") { return "7 days, " + key.dropFirst("seven_day_".count).capitalized }
            return key.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    // MARK: Models and sessions

    private func modelTotals(_ d: UsageResponse) -> [(String, Double, Double)] {
        var m: [String: (cost: Double, out: Double)] = [:]
        for r in rows(d) { m[r.model, default: (0, 0)].cost += r.cost; m[r.model, default: (0, 0)].out += r.out }
        return m.map { ($0.key, $0.value.cost, $0.value.out) }.sorted { $0.1 > $1.1 }
    }

    @ViewBuilder private func byModel(_ d: UsageResponse) -> some View {
        let m = modelTotals(d)
        if !m.isEmpty {
            let top = m.first?.1 ?? 1
            Card {
                Text("Models").panelTitle()
                ForEach(m, id: \.0) { name, cost, out in
                    VStack(alignment: .leading, spacing: Dateo.space1) {
                        HStack {
                            Text(name).dateoText(.table).foregroundStyle(Theme.fg)
                            Spacer()
                            Text("\(Format.cost(cost)) · \(Format.tokens(out)) out").dateoText(.caption).foregroundStyle(Theme.fgMuted).monospacedDigit()
                        }
                        GeometryReader { g in
                            Capsule().fill(Theme.chart[7])
                                .frame(width: max(2, g.size.width * (top > 0 ? cost / top : 0)), height: 6)
                        }
                        .frame(height: 6)
                    }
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
            Card(padding: 0) {
                Text("Most expensive sessions").panelTitle().padding([.horizontal, .top], Dateo.space4)
                ForEach(Array(list), id: \.0.id) { s, cost in
                    NavigationLink {
                        ChatView(agent: s.agent, session: s.id, title: s.title ?? "Session")
                    } label: {
                        HStack(spacing: Dateo.space3) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(s.title?.isEmpty == false ? s.title! : "Session").dateoText(.table).foregroundStyle(Theme.fg).lineLimit(1)
                                HStack(spacing: Dateo.space2) {
                                    AgentChip(agent: s.agent)
                                    if let m = s.model { Text(m).dateoText(.caption).foregroundStyle(Theme.fgSubtle) }
                                }
                            }
                            Spacer(minLength: 0)
                            Text(Format.cost(cost)).dateoText(.table).foregroundStyle(Theme.fg).monospacedDigit()
                            IconView(.chevronRight, size: 16).foregroundStyle(Theme.fgSubtle)
                        }
                        .padding(.horizontal, Dateo.space4)
                        .frame(minHeight: Theme.rowHTouch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, Dateo.space2)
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
            if (error as? BrokerError)?.isUnauthorized == true { model.sessionEnded(); return }
            self.error = error.localizedDescription
        }
    }
}

/// A headline figure with its label (KpiTile).
struct KpiTile: View {
    var icon: Lucide
    var label: String
    var value: String
    var note: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Dateo.space1) {
            HStack(spacing: Dateo.space2) {
                IconView(icon, size: 16).foregroundStyle(Theme.fgMuted)
                Text(label).dateoText(.caption).foregroundStyle(Theme.fgMuted).lineLimit(2)
            }
            Text(value).dateoText(.kpi).foregroundStyle(Theme.fg).monospacedDigit().fixedSize(horizontal: false, vertical: true)
            if let note { Text(note).dateoText(.caption).foregroundStyle(Theme.fgSubtle).lineLimit(2) }
        }
        .padding(Dateo.space3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.bgSurface, in: RoundedRectangle(cornerRadius: Theme.radiusLg))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusLg).stroke(Theme.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// A plan limit: `brand`, `warning` from 75 %, `danger` from 90 %, the share always printed.
struct Meter: View {
    var label: String
    var share: Double
    var resets: Date?

    var body: some View {
        let color = share >= 0.9 ? Theme.danger : share >= 0.75 ? Theme.warning : Theme.brand
        VStack(alignment: .leading, spacing: Dateo.space1) {
            HStack {
                Text(label).dateoText(.table).foregroundStyle(Theme.fg)
                Spacer()
                Text(Format.percent(share)).dateoText(.table, weight: 500).foregroundStyle(Theme.fg).monospacedDigit()
            }
            // Meter track: 6 pt, `bg-subtle`, `radius-pill`; the fill's ends clipped by the track.
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Theme.bgSubtle
                    color.frame(width: g.size.width * min(max(share, 0), 1))
                }
                .clipShape(Capsule())
            }
            .frame(height: 6)
            if let resets, resets > Date() {
                Text("Resets \(resets.formatted(.relative(presentation: .named)))").dateoText(.caption).foregroundStyle(Theme.fgSubtle)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
