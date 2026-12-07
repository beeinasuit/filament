import SwiftUI

/// Weigh a spool to update what's left, plus a guide to subtracting the empty-spool weight.
/// With `spool == nil` it works as a standalone calculator and guide.
struct WeighView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let spool: Spool?

    @State private var scaleText = ""
    @State private var type: SpoolType = .plastic
    @State private var tareText = ""
    @State private var remember = true

    private var scale: Double? { Double(scaleText.replacingOccurrences(of: ",", with: ".")) }
    private var tare: Double { Double(tareText.replacingOccurrences(of: ",", with: ".")) ?? 0 }
    private var result: Double? { scale.map { Grams.remaining(scale: $0, tare: tare, size: spool?.sizeG) } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Scale reading", text: $scaleText).keyboardType(.decimalPad)
                        Text("g").foregroundStyle(.secondary)
                    }
                    Picker("Spool type", selection: $type) {
                        ForEach(SpoolType.allCases) { Text($0.label).tag($0) }
                    }
                    HStack {
                        Text("Empty spool weighs")
                        Spacer()
                        TextField("0", text: $tareText).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                        Text("g").foregroundStyle(.secondary)
                    }
                    Text(type.rangeNote).font(.footnote).foregroundStyle(.secondary)
                } header: { Text("Weigh the whole spool") } footer: {
                    if let r = result {
                        Text("\(Int(scale ?? 0)) g − \(Int(tare)) g = \(Int(r)) g of filament left").font(.callout.weight(.medium)).foregroundStyle(.primary)
                    }
                }

                if let spool {
                    Section {
                        Toggle("Remember this empty weight for this spool", isOn: $remember)
                        Button {
                            guard let r = result else { return }
                            var s = spool
                            s.remainingG = (r * 10).rounded() / 10
                            s.spoolType = type
                            if remember { s.emptyG = tare }
                            store.upsert(s); dismiss()
                        } label: {
                            Text(result.map { "Set remaining to \(Int($0)) g" } ?? "Enter a reading").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent).disabled(result == nil || tare <= 0 && type != .custom)
                    }
                }

                Section("How to weigh a spool") {
                    tip("1", "Use a kitchen scale", "Anything accurate to 1 g works. Put the whole spool on it, filament and all, and note the grams.")
                    tip("2", "Subtract the empty spool", "Remaining filament = scale reading − empty spool weight.")
                    example("Plastic spool", "Weigh your spool and subtract about 230 g. Bambu Lab plastic spools are closer to 250 g; Prusament is about 195 g. A reading of 780 g leaves roughly 550 g.")
                    example("Cardboard spool", "Subtract about 150 g (most are 130–180 g). A reading of 600 g leaves roughly 450 g.")
                    example("Refill with no spool", "If it's on a bare cardboard core or a reusable holder, subtract the core only, about 40 g.")
                }
                Section("Get an exact number") {
                    tip("★", "Weigh a brand-new spool once", "Unwrap it, weigh it, and subtract 1000 g (or whatever the label says). What's left is the empty spool plus any tape. Save it with “Remember this empty weight”.")
                    tip("★", "Or weigh one when it runs out", "A spool you've just finished is the empty weight, no guessing.")
                    tip("★", "Same brand, same spool", "Spools from one brand are usually identical, so one measurement covers the whole shelf.")
                    tip("!", "Keep the weight consistent", "Weigh with or without the NFC tag, the loose end clipped or not, but do it the same way each time. The tag adds under 1 g.")
                }
                Section {
                    Text("Empty-spool weights are typical figures reported by the printing community, not manufacturer specs, and vary by batch. Measure yours when accuracy matters.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(spool == nil ? "Weigh guide" : "Weigh spool")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } } }
            .onAppear {
                if let spool { type = spool.spoolType; tareText = format(spool.tareG) } else { tareText = format(type.typicalEmptyG) }
            }
            .onChange(of: type) { _, t in if t != .custom { tareText = format(t.typicalEmptyG) } else if spool?.emptyG == nil { tareText = "" } }
        }
    }

    private func format(_ v: Double) -> String { v == v.rounded() ? "\(Int(v))" : String(format: "%.1f", v) }

    private func tip(_ mark: String, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(mark).font(.subheadline.weight(.bold)).frame(width: 22, height: 22)
                .background(Color.accentColor.opacity(0.18), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(body).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
    private func example(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(body).font(.footnote).foregroundStyle(.secondary)
        }
    }
}
