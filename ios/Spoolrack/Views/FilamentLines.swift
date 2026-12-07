import SwiftUI

/// One "this spool, this many grams" row on the start and log screens.
struct FilamentLine: Identifiable {
    var id = UUID()
    var spoolID: UUID?
    var grams = ""

    static func fromAmount(_ g: Double) -> String { String(format: "%g", (g * 10).rounded() / 10) }

    /// The rows that have both a spool and a positive amount.
    static func parsed(_ lines: [FilamentLine]) -> [(UUID, Double)] {
        lines.compactMap { l in
            guard let id = l.spoolID, let g = Double(l.grams.replacingOccurrences(of: ",", with: ".")), g > 0 else { return nil }
            return (id, g)
        }
    }

    /// Fills empty rows with new figures, or adds them below rows the user already filled in.
    static func merge(_ lines: [FilamentLine], adding grams: [Double]) -> [FilamentLine] {
        let new = grams.map { FilamentLine(spoolID: nil, grams: fromAmount($0)) }
        return lines.allSatisfy({ $0.spoolID == nil && $0.grams.isEmpty }) ? new : lines + new
    }
}

/// The filament section: pick a spool (AMS spools when any are loaded) and tap the outlined box to enter grams.
struct FilamentLinesSection: View {
    @Environment(Store.self) private var store
    @Binding var lines: [FilamentLine]
    @FocusState private var focused: UUID?

    /// The spools to offer for a row: AMS spools when any are loaded, plus whatever the row already has.
    private func choices(for line: FilamentLine) -> [Spool] {
        var list = store.printSpools
        if let id = line.spoolID, !list.contains(where: { $0.id == id }), let s = store.spool(id) { list.append(s) }
        return RackSort.rainbow.sorted(list)
    }

    var body: some View {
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
            .onDelete { lines.remove(atOffsets: $0); if lines.isEmpty { lines = [FilamentLine()] } }
            Button("Add filament") { lines.append(FilamentLine()) }
            if !store.loadedSpools.isEmpty {
                Button("Fill from AMS") { lines = store.loadedSpools.map { FilamentLine(spoolID: $0.id) } }
            }
        } header: { Text("Filament: pick the spool, then tap the box to enter grams") } footer: {
            let est = FilamentLine.parsed(lines).reduce(0.0) { $0 + $1.1 * (store.spool($1.0)?.pricePerGram ?? 0) }
            if est > 0 { Text("Estimated cost \(est.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD")))") }
        }
    }
}
