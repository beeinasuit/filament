import SwiftUI

struct SpoolDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let spoolID: UUID
    @Binding var route: Route?

    @State private var usedText = ""
    @State private var showWeigh = false
    @State private var showEdit = false
    @State private var confirmDelete = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            if let s = store.spool(spoolID) {
                List {
                    Section {
                        VStack(spacing: 12) {
                            SpoolDisc(spool: s, size: 170)
                            Text(s.color.isEmpty ? "No color" : s.color).font(.title2.weight(.semibold))
                            Text("\(s.title) · \(s.material)").foregroundStyle(.secondary)
                            Text(Grams.format(s.remainingG)).font(.system(size: 40, weight: .bold, design: .rounded))
                            Text("of \(Int(s.sizeG)) g · \(Int(s.fraction * 100))% left\(store.isLow(s) ? " · low" : "")")
                                .font(.footnote).foregroundStyle(store.isLow(s) ? .red : .secondary)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .listRowBackground(Color.clear)

                    if s.remainingG <= 0 {
                        Section {
                            Button { store.retire(s.id); dismiss() } label: {
                                Label(store.settings.graveyardRetention == .none ? "Empty. Retire it (history isn't kept)" : "Empty. Lay it to rest in the graveyard", systemImage: "leaf")
                            }
                        } footer: { Text("Retired spools leave the rack but stay in Settings → Graveyard.") }
                    }
                    Section("Update amount") {
                        Button { showWeigh = true } label: { Label("Weigh it on a scale", systemImage: "scalemass") }
                        HStack {
                            TextField("Grams used", text: $usedText).keyboardType(.decimalPad)
                            Button("Use") { use(Double(usedText.replacingOccurrences(of: ",", with: ".")) ?? 0, s) }
                                .buttonStyle(.borderedProminent).disabled(Double(usedText.replacingOccurrences(of: ",", with: ".")) ?? 0 <= 0)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack { ForEach([10, 25, 50, 100], id: \.self) { g in
                                Button("−\(g) g") { use(Double(g), s) }.buttonStyle(.bordered)
                            } }
                        }
                    }

                    Section("Tag & printer") {
                        Button { writeTag(s) } label: {
                            Label(s.tagWritten ? "Rewrite NFC tag" : "Write NFC tag", systemImage: "wave.3.right")
                        }
                        Button { route = .labels(s.id) } label: { Label("QR label", systemImage: "qrcode") }
                        if let slot = s.amsSlot, store.amsSlots.contains(slot) {
                            Button("Loaded in AMS \(slot) · Change") { route = .slot(slot) }
                            Button("Unload from AMS", role: .destructive) { store.unload(s.id) }
                        } else {
                            Menu("Load into AMS") {
                                ForEach(store.amsSlots, id: \.self) { slot in
                                    Button(store.spool(inSlot: slot).map { "\(slot) — replaces \($0.color)" } ?? slot) { store.load(s.id, into: slot) }
                                }
                            }
                        }
                    }

                    Section("Details") {
                        row("Brand", s.brand); row("Product line", s.line); row("Material", s.material)
                        row("Color group", ColorFamily.of(s).rawValue)
                        row("Price paid", s.price.map { String(format: "$%.2f", $0) })
                        row("Value left", s.pricePerGram > 0 ? String(format: "$%.2f", s.pricePerGram * s.remainingG) : nil)
                        row("Empty spool", "\(Int(s.tareG)) g (\(s.emptyG == nil ? "estimated" : "measured"))")
                        row("Location", s.location)
                        row("Purchased", s.purchaseDate.map { $0.formatted(date: .abbreviated, time: .omitted) })
                        row("Drying", s.drying)
                        row("Nozzle", s.nozzleTemp.isEmpty ? nil : "\(s.nozzleTemp) °C")
                        row("Bed", s.bedTemp.isEmpty ? nil : "\(s.bedTemp) °C")
                        row("Notes", s.notes)
                    }

                    Section {
                        Button("Edit") { showEdit = true }
                        Button("Duplicate") {
                            var c = s; c.id = UUID(); c.remainingG = c.sizeG; c.amsSlot = nil; c.tagWritten = false; c.createdAt = Date()
                            store.upsert(c); dismiss()
                        }
                        Button(store.settings.graveyardRetention == .none ? "Retire (not kept)" : "Retire to graveyard") { store.retire(s.id); dismiss() }
                        Button("Delete spool", role: .destructive) { confirmDelete = true }
                    }
                }
                .navigationTitle("Spool").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
                .sheet(isPresented: $showWeigh) { WeighView(spool: s) }
                .sheet(isPresented: $showEdit) { SpoolFormView(spool: s, wishID: nil) }
                .confirmationDialog("Delete this spool?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) { store.delete(s.id); dismiss() }
                }
                .alert("Spoolrack", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                    Button("OK", role: .cancel) {}
                } message: { Text(message ?? "") }
            } else {
                ContentUnavailableView("Spool not found", systemImage: "questionmark.circle")
            }
        }
    }

    @ViewBuilder private func row(_ k: String, _ v: String?) -> some View {
        if let v, !v.isEmpty { LabeledContent(k, value: v) }
    }

    private func use(_ g: Double, _ s: Spool) {
        guard g > 0 else { return }
        store.logUsage(name: Store.quickUseName, items: [(s.id, g)])
        usedText = ""
    }

    private func writeTag(_ s: Spool) {
        guard let msg = SpoolTag.message(for: s) else { message = "Couldn't build the tag data."; return }
        store.nfc.begin(.write(msg), prompt: "Hold your iPhone near the tag you want to stick on this spool.") { result in
            switch result {
            case .success:
                if var c = store.spool(s.id) { c.tagWritten = true; store.upsert(c) }
                message = "Tag written. Stick it on the spool flange, away from metal."
            case .failure(let f): if let m = f.errorDescription { message = m }
            }
        }
    }
}
