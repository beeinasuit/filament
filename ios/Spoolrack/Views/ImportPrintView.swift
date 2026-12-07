import SwiftUI

/// Shown when a sliced file is shared to Spoolrack: pick plate and spools, then log the print.
struct ImportPrintView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let estimate: PrintEstimate

    @State private var name: String
    @State private var plateIndex = 0
    @State private var copies = 1
    @State private var picks: [Int: UUID] = [:]      // filament id -> chosen spool
    @State private var manualGrams: [Int: String] = [:]

    init(estimate: PrintEstimate) {
        self.estimate = estimate
        _name = State(initialValue: estimate.name)
    }

    private var plate: PlateEstimate { estimate.plates[min(plateIndex, estimate.plates.count - 1)] }
    private func grams(_ f: FilamentUse) -> Double {
        (estimate.needsSlicing ? Double((manualGrams[f.id] ?? "").replacingOccurrences(of: ",", with: ".")) ?? 0 : f.grams) * Double(copies)
    }
    private var loaded: Set<UUID> { Set(store.amsSlots.compactMap { store.spool(inSlot: $0)?.id }) }
    private func chosen(_ f: FilamentUse) -> Spool? {
        if let id = picks[f.id], let s = store.spool(id) { return s }
        return SpoolMatcher.best(for: f, copies: copies, in: store.printSpools, loaded: loaded)
    }
    private var items: [(UUID, Double)] { plate.filaments.compactMap { f in chosen(f).map { ($0.id, grams(f)) } }.filter { $0.1 > 0 } }
    private var cost: Double { items.reduce(0) { $0 + $1.1 * (store.spool($1.0)?.pricePerGram ?? 0) } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Job name", text: $name)
                    if estimate.plates.count > 1 {
                        Picker("Plate", selection: $plateIndex) {
                            ForEach(Array(estimate.plates.enumerated()), id: \.offset) { i, p in
                                Text("Plate \(p.id) · \(Grams.format(p.totalGrams))").tag(i)
                            }
                        }
                    }
                    Stepper("Copies: \(copies)", value: $copies, in: 1...200)
                    if let s = plate.seconds { LabeledContent("Print time", value: duration(s * copies)) }
                } footer: {
                    if estimate.needsSlicing {
                        Text("This file hasn't been sliced, so it has no gram figures. Enter them from your slicer, or slice it first and share the .gcode.3mf.")
                    }
                }

                Section("Filament") {
                    ForEach(plate.filaments) { f in
                        let s = chosen(f)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Circle().fill(Color(hex: f.colorHex)).frame(width: 22, height: 22).overlay(Circle().stroke(.primary.opacity(0.2), lineWidth: 0.5))
                                Text(f.type).font(.headline)
                                Spacer()
                                if estimate.needsSlicing {
                                    HStack(spacing: 4) {
                                        TextField("0", text: Binding(get: { manualGrams[f.id] ?? "" }, set: { manualGrams[f.id] = $0 }))
                                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 56)
                                        Text("g").foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 10).padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(Color(.tertiarySystemFill)))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.accentColor.opacity(0.7), lineWidth: 1))
                                    .accessibilityLabel("Grams used")
                                } else {
                                    Text(Grams.format(grams(f))).font(.headline.monospacedDigit())
                                }
                            }
                            Menu {
                                ForEach(candidates(for: f)) { c in Button("\(c.color.isEmpty ? c.title : c.color) · \(c.title) · \(Grams.format(c.remainingG))") { picks[f.id] = c.id } }
                            } label: {
                                HStack {
                                    if let s { Circle().fill(filamentStyle(s)).frame(width: 14, height: 14); Text("\(s.color.isEmpty ? s.title : s.color) · \(s.title)").lineLimit(1) }
                                    else { Text("Choose a spool") }
                                    Spacer(); Image(systemName: "chevron.up.chevron.down").font(.caption)
                                }
                            }
                            if let s {
                                let after = s.remainingG - grams(f)
                                Text("\(Grams.format(s.remainingG)) → \(Grams.format(max(0, after))) left\(after < 0 ? " · not enough" : "")")
                                    .font(.caption).foregroundStyle(after < 0 ? .red : after <= store.settings.lowThresholdG ? .orange : .secondary)
                                if SpoolMatcher.colorDistance(f.colorHex, s.hex) > 90 || !SpoolMatcher.sameFamily(f.type, s.material) {
                                    Text("Not a close match. Check the spool.").font(.caption).foregroundStyle(.orange)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                if cost > 0 {
                    Section { LabeledContent("Estimated cost", value: String(format: "$%.2f", cost)) }
                }
            }
            .navigationTitle("Log this print").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") { store.logUsage(name: name, items: items, seconds: plate.seconds.map { $0 * copies }); dismiss() }.disabled(items.isEmpty)
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        store.startPrint(name: name, estimatedSeconds: plate.seconds.map { $0 * copies },
                                         items: items.map { ActiveItem(spoolID: $0.0, grams: $0.1) })
                        dismiss()
                    } label: { Label("Start print timer", systemImage: "play.fill") }.disabled(items.isEmpty)
                }
            }
        }
    }

    private func candidates(for f: FilamentUse) -> [Spool] {
        store.printSpools.sorted { SpoolMatcher.colorDistance(f.colorHex, $0.hex) < SpoolMatcher.colorDistance(f.colorHex, $1.hex) }
            .sorted { SpoolMatcher.sameFamily(f.type, $0.material) && !SpoolMatcher.sameFamily(f.type, $1.material) }
    }

    private func duration(_ s: Int) -> String { PrintTime.words(s) }
}
