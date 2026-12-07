import SwiftUI

struct LogPrintView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    struct Line: Identifiable { var id = UUID(); var spoolID: UUID?; var grams = "" }
    @State private var name = ""
    @State private var lines: [Line] = [Line()]
    @State private var minutes = ""
    @FocusState private var focused: UUID?
    private let active: ActivePrint?

    /// Pass the running print to finish it: name, filament and time are filled in.
    init(active: ActivePrint? = nil) {
        self.active = active
        guard let a = active else { return }
        _name = State(initialValue: a.name)
        if !a.items.isEmpty {
            _lines = State(initialValue: a.items.map { Line(spoolID: $0.spoolID, grams: String(format: "%g", ($0.grams * 10).rounded() / 10)) })
        }
        _minutes = State(initialValue: String(max(1, Int((Date().timeIntervalSince(a.startedAt) / 60).rounded()))))
    }

    /// The spools to offer for a line: AMS spools when any are loaded, plus whatever the line already has.
    private func choices(for line: Line) -> [Spool] {
        var list = store.printSpools
        if let id = line.spoolID, !list.contains(where: { $0.id == id }), let s = store.spool(id) { list.append(s) }
        return RackSort.rainbow.sorted(list)
    }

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
                    ScreenshotImportButton { r in
                        if let secs = r.seconds { minutes = String(max(1, (secs + 30) / 60)) }
                        let g = r.filamentGrams
                        if !g.isEmpty {
                            let new = g.map { Line(spoolID: nil, grams: String(format: "%g", ($0 * 10).rounded() / 10)) }
                            if lines.allSatisfy({ $0.spoolID == nil && $0.grams.isEmpty }) { lines = new } else { lines += new }
                        }
                    }
                    HStack {
                        Text("Print time (minutes)")
                        Spacer()
                        TextField("optional", text: $minutes).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 90)
                    }
                } footer: { Text(active == nil ? "Saved with the print in your history." : "Time since you started the print. Adjust it if you forgot to tap Finish.") }
                Section {
                    ForEach($lines) { $l in
                        HStack {
                            Picker("Spool", selection: $l.spoolID) {
                                Text("Choose…").tag(UUID?.none)
                                ForEach(choices(for: l)) { s in
                                    Text("\(s.amsSlot.map { $0 + " · " } ?? "")\(s.color.isEmpty ? s.title : s.color) · \(s.title)").tag(UUID?.some(s.id))
                                }
                            }.labelsHidden()
                            HStack(spacing: 4) {
                                TextField("0", text: $l.grams)
                                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                    .focused($focused, equals: l.id)
                                    .frame(width: 56)
                                Text("g").foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color(.tertiarySystemFill)))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.accentColor.opacity(0.7), lineWidth: 1))
                            .contentShape(Rectangle())
                            .onTapGesture { focused = l.id }
                            .accessibilityLabel("Grams used")
                        }
                        if let id = l.spoolID, let s = store.spool(id), let g = Double(l.grams), g > 0 {
                            let after = s.remainingG - g
                            Text("\(Grams.format(s.remainingG)) → \(Grams.format(max(0, after))) left\(after < 0 ? " (not enough!)" : "")")
                                .font(.caption).foregroundStyle(after < 0 ? .red : after <= store.settings.lowThresholdG ? .orange : .secondary)
                        }
                    }
                    .onDelete { lines.remove(atOffsets: $0); if lines.isEmpty { lines = [Line()] } }
                    Button("Add filament") { lines.append(Line()) }
                    if !store.loadedSpools.isEmpty {
                        Button("Fill from AMS") {
                            lines = store.amsSlots.compactMap { store.spool(inSlot: $0) }.map { Line(spoolID: $0.id) }
                        }
                    }
                } header: { Text("Filament used: pick the spool, then tap the box to enter grams") } footer: {
                    let est = parsed.reduce(0.0) { $0 + $1.1 * (store.spool($1.0)?.pricePerGram ?? 0) }
                    if est > 0 { Text("Estimated cost \(est.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD")))") }
                }
            }
            .navigationTitle("Log a print").navigationBarTitleDisplayMode(.inline)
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
