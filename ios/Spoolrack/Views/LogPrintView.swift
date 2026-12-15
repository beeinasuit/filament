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
        _minutes = State(initialValue: String(max(1, Int((Double(a.elapsed()) / 60).rounded()))))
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
                } footer: { Text(active == nil ? "Saved with the print in your history." : "Time since you started the print, up to the slicer's estimate. Adjust it if the print ran longer or shorter.") }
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
    @State private var editing: PrintEntry?

    var body: some View {
        NavigationStack {
            List {
                if store.prints.isEmpty { ContentUnavailableView("No prints logged yet", systemImage: "clock", description: Text(store.settings.graveyardRetention == .none ? "History isn't kept. Change this in Settings." : "")) }
                ForEach(store.prints.sorted { $0.at > $1.at }) { p in
                    Button { editing = p } label: {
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
                    .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .swipeActions { Button("Delete", role: .destructive) { store.undo(p) } }
                }
            }
            .navigationTitle("History").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $editing) { EditPrintView(entry: $0) }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
}

/// Change a logged print: its name, date, time and how many grams each spool gave.
struct EditPrintView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let entry: PrintEntry
    @State private var name: String
    @State private var date: Date
    @State private var minutes: String
    @State private var grams: [String]
    @FocusState private var focused: Int?
    @State private var confirmDelete = false

    init(entry: PrintEntry) {
        self.entry = entry
        _name = State(initialValue: entry.name)
        _date = State(initialValue: entry.at)
        _minutes = State(initialValue: entry.seconds.map { String(max(1, ($0 + 30) / 60)) } ?? "")
        _grams = State(initialValue: entry.items.map { FilamentLine.fromAmount($0.grams) })
    }

    private var newGrams: [Double] { grams.map { Double($0.replacingOccurrences(of: ",", with: ".")) ?? 0 } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Job name (optional)", text: $name)
                    DatePicker("Date", selection: $date)
                    HStack {
                        Text("Print time (minutes)")
                        Spacer()
                        TextField("optional", text: $minutes).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 90)
                    }
                }
                Section {
                    ForEach(Array(entry.items.enumerated()), id: \.offset) { k, item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 10) {
                                Circle().fill(Color(hex: item.hex)).frame(width: 18, height: 18)
                                Text(item.label).lineLimit(1)
                                Spacer()
                                HStack(spacing: 4) {
                                    TextField("0", text: $grams[k]).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                        .focused($focused, equals: k).frame(width: 56)
                                    Text("g").foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 10).padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color(.tertiarySystemFill)))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.accentColor.opacity(0.7), lineWidth: 1))
                                .contentShape(Rectangle())
                                .onTapGesture { focused = k }
                            }
                            if let s = store.spool(item.spoolID) {
                                let after = s.remainingG + item.grams - newGrams[k]
                                Text("\(Grams.format(s.remainingG)) now → \(Grams.format(max(0, after))) left")
                                    .font(.caption).foregroundStyle(after < 0 ? .red : .secondary)
                            }
                        }
                    }
                } header: { Text("Filament used") } footer: {
                    Text("Changing the grams gives filament back to the spool, or takes more from it. Set a filament to 0 to remove it from this print.")
                }
                Section {
                    Button("Delete this print", role: .destructive) { confirmDelete = true }
                } footer: { Text("Deleting puts all of its filament back on the spools.") }
            }
            .navigationTitle("Edit print").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.editPrint(id: entry.id, name: name, at: date, seconds: Int(minutes).map { $0 * 60 }, grams: newGrams)
                        dismiss()
                    }
                }
            }
            .confirmationDialog("Delete this print?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete and restore filament", role: .destructive) { store.undo(entry); dismiss() }
                Button("Keep", role: .cancel) {}
            }
        }
    }
}
