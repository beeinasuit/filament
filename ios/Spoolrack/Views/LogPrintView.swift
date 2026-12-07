import SwiftUI

struct LogPrintView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    struct Line: Identifiable { var id = UUID(); var spoolID: UUID?; var grams = "" }
    @State private var name = ""
    @State private var lines: [Line] = [Line()]

    private var parsed: [(UUID, Double)] {
        lines.compactMap { l in
            guard let id = l.spoolID, let g = Double(l.grams.replacingOccurrences(of: ",", with: ".")), g > 0 else { return nil }
            return (id, g)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Job name (optional)", text: $name)
                } footer: { Text("Named jobs are listed on a spool's headstone in the graveyard once it's retired.") }
                Section {
                    ForEach($lines) { $l in
                        HStack {
                            Picker("Spool", selection: $l.spoolID) {
                                Text("Choose…").tag(UUID?.none)
                                ForEach(RackSort.rainbow.sorted(store.shelf)) { s in
                                    Text("\(s.color.isEmpty ? s.title : s.color) · \(s.title)").tag(UUID?.some(s.id))
                                }
                            }.labelsHidden()
                            TextField("g", text: $l.grams).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 64)
                        }
                        if let id = l.spoolID, let s = store.spool(id), let g = Double(l.grams), g > 0 {
                            let after = s.remainingG - g
                            Text("\(Grams.format(s.remainingG)) → \(Grams.format(max(0, after))) left\(after < 0 ? " (not enough!)" : "")")
                                .font(.caption).foregroundStyle(after < 0 ? .red : after <= store.settings.lowThresholdG ? .orange : .secondary)
                        }
                    }
                    .onDelete { lines.remove(atOffsets: $0); if lines.isEmpty { lines = [Line()] } }
                    Button("Add filament") { lines.append(Line()) }
                    if !store.amsSlots.compactMap({ store.spool(inSlot: $0) }).isEmpty {
                        Button("Fill from AMS") {
                            lines = store.amsSlots.compactMap { store.spool(inSlot: $0) }.map { Line(spoolID: $0.id) }
                        }
                    }
                } header: { Text("Filament used (grams from your slicer)") } footer: {
                    let est = parsed.reduce(0.0) { $0 + $1.1 * (store.spool($1.0)?.pricePerGram ?? 0) }
                    if est > 0 { Text("Estimated cost \(est.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD")))") }
                }
            }
            .navigationTitle("Log a print").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") { store.logUsage(name: name, items: parsed); dismiss() }.disabled(parsed.isEmpty)
                }
            }
        }
    }
}

struct HistoryView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if store.prints.isEmpty { ContentUnavailableView("No prints logged yet", systemImage: "clock", description: Text(store.settings.graveyardRetention == .none ? "History isn't kept. Change this in Settings." : "")) }
                ForEach(store.prints.sorted { $0.at > $1.at }) { p in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(p.name.isEmpty ? "Print" : p.name).font(.headline)
                            Spacer()
                            Text(p.at.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(p.items, id: \.self) { it in
                            HStack {
                                Circle().fill(Color(hex: it.hex)).frame(width: 14, height: 14)
                                Text(it.label).font(.subheadline)
                                Spacer()
                                Text(Grams.format(it.grams)).font(.subheadline.monospacedDigit())
                            }
                        }
                        if p.cost > 0 { Text(String(format: "Cost $%.2f", p.cost)).font(.caption).foregroundStyle(.secondary) }
                    }
                    .swipeActions { Button("Undo", role: .destructive) { store.undo(p) } }
                }
            }
            .navigationTitle("History").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
}
