import SwiftUI
import Charts

/// What your prints cost: totals, a monthly chart, and the priciest jobs.
/// Based on the print log, so it only reaches back as far as "Keep history for" allows.
struct CostStatsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var range: Range = .all

    enum Range: String, CaseIterable, Identifiable {
        case month = "30 days", quarter = "90 days", year = "1 year", all = "All"
        var id: String { rawValue }
        var cutoff: Date? {
            let c = Calendar.current
            switch self {
            case .month: return c.date(byAdding: .day, value: -30, to: Date())
            case .quarter: return c.date(byAdding: .day, value: -90, to: Date())
            case .year: return c.date(byAdding: .year, value: -1, to: Date())
            case .all: return nil
            }
        }
    }

    private var prints: [PrintEntry] {
        store.prints.filter { p in range.cutoff.map { p.at >= $0 } ?? true }
    }
    private var total: Double { prints.reduce(0) { $0 + $1.cost } }
    private var grams: Double { prints.reduce(0) { $0 + $1.items.reduce(0) { $0 + $1.grams } } }
    private var priced: [PrintEntry] { prints.filter { $0.cost > 0 } }
    private var unpriced: Int { prints.filter { $0.cost == 0 && !$0.items.isEmpty }.count }

    struct Month: Identifiable { let id: Date; let cost: Double }
    private var months: [Month] {
        let cal = Calendar.current
        let d = Dictionary(grouping: prints) { cal.date(from: cal.dateComponents([.year, .month], from: $0.at)) ?? $0.at }
        return d.map { Month(id: $0.key, cost: $0.value.reduce(0) { $0 + $1.cost }) }.sorted { $0.id < $1.id }
    }
    struct Slice: Identifiable { let id: String; let cost: Double }
    private var byMaterial: [Slice] {
        var d: [String: Double] = [:]
        for p in prints { for it in p.items { if let s = store.spool(it.spoolID) { d[s.material, default: 0] += it.grams * s.pricePerGram } } }
        return d.filter { $0.value > 0 }.map { Slice(id: $0.key, cost: $0.value) }.sorted { $0.cost > $1.cost }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Range", selection: $range) { ForEach(Range.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                }
                .listRowBackground(Color.clear)

                Section {
                    HStack {
                        tile(money(total), "spent")
                        tile(priced.isEmpty ? "—" : money(total / Double(priced.count)), "per print")
                        tile(grams > 0 ? String(format: "%.1f¢", total / grams * 100) : "—", "per gram")
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                if months.count > 1 {
                    Section("By month") {
                        Chart(months) { m in
                            BarMark(x: .value("Month", m.id, unit: .month), y: .value("Cost", m.cost))
                                .foregroundStyle(Color.accentColor)
                        }
                        .chartYAxis { AxisMarks(format: .currency(code: Locale.current.currency?.identifier ?? "USD")) }
                        .frame(height: 160)
                    }
                }

                if !byMaterial.isEmpty {
                    Section("By material") {
                        ForEach(byMaterial) { s in
                            HStack { Text(s.id); Spacer(); Text(money(s.cost)).monospacedDigit().foregroundStyle(.secondary) }
                        }
                    }
                }

                Section("Priciest prints") {
                    if priced.isEmpty { Text("Nothing priced yet.").foregroundStyle(.secondary) }
                    ForEach(priced.sorted { $0.cost > $1.cost }.prefix(8)) { p in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(p.name.isEmpty ? "Print" : p.name)
                                Text("\(p.at.formatted(date: .abbreviated, time: .omitted)) · \(Grams.format(p.items.reduce(0) { $0 + $1.grams }))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(money(p.cost)).monospacedDigit()
                        }
                    }
                }

                Section {
                    if unpriced > 0 {
                        Text("\(unpriced) print\(unpriced == 1 ? "" : "s") used spools with no price, so they count as $0. Add prices to those spools for fuller numbers.")
                    }
                    Text("Costs use what you paid per gram for each spool at the time you logged the print. Older prints are only here if “Keep history for” allows.")
                }
                .font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Print costs").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }

    private func money(_ v: Double) -> String { v.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD")) }
    private func tile(_ v: String, _ l: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.title3.weight(.semibold).monospacedDigit()).minimumScaleFactor(0.6).lineLimit(1)
            Text(l).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 4)
    }
}
