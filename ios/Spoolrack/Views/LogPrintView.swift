import SwiftUI

struct LogPrintView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var lines: [FilamentLine] = [FilamentLine()]
    @State private var minutes = ""
    private let active: ActivePrint?

    /// Pass the running print to finish it: name, filament and time are filled in.
    init(active: ActivePrint? = nil) {
        self.active = active
        guard let a = active else { return }
        _name = State(initialValue: a.name)
        if !a.items.isEmpty {
            _lines = State(initialValue: a.items.map { FilamentLine(spoolID: $0.spoolID, grams: FilamentLine.fromAmount($0.grams)) })
        }
        _minutes = State(initialValue: String(max(1, Int((Date().timeIntervalSince(a.startedAt) / 60).rounded()))))
    }

    private var parsed: [(UUID, Double)] { FilamentLine.parsed(lines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Job name (optional)", text: $name)
                } footer: { Text("Named jobs are listed on a spool's headstone in the graveyard once it's retired.") }
                Section {
                    ScreenshotImportButton { r in
                        if let secs = r.seconds { minutes = String(max(1, (secs + 30) / 60)) }
                        let g = r.filamentGrams
                        if !g.isEmpty { lines = FilamentLine.merge(lines, adding: g) }
                    }
                    HStack {
                        Text("Print time (minutes)")
                        Spacer()
                        TextField("optional", text: $minutes).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 90)
                    }
                } footer: { Text(active == nil ? "Saved with the print in your history." : "Time since you started the print. Adjust it if you forgot to tap Finish.") }
                FilamentLinesSection(lines: $lines)
            }
            .navigationTitle(active == nil ? "Log a finished print" : "Finish print").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(active == nil ? "Apply" : "Finish") {
                        store.logUsage(name: name, items: parsed, seconds: Int(minutes).map { $0 * 60 })
                        if active != nil { store.endPrint() }
                        dismiss()
                    }.disabled(parsed.isEmpty)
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
                        if let sec = p.seconds, sec > 0 { Text("Print time \(PrintTime.words(sec))").font(.caption).foregroundStyle(.secondary) }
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
