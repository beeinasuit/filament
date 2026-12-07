import SwiftUI

struct AMSStrip: View {
    @Environment(Store.self) private var store
    @Binding var route: Route?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("AMS").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.amsSlots, id: \.self) { slot in
                        Button { route = .slot(slot) } label: { slotCell(slot) }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func slotCell(_ slot: String) -> some View {
        let s = store.spool(inSlot: slot)
        return VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(s == nil ? Color.secondary.opacity(0.5) : Color.clear, style: StrokeStyle(lineWidth: 1, dash: [4]))
                    .background(RoundedRectangle(cornerRadius: 10).fill(.thinMaterial))
                if let s { SpoolDisc(spool: s, size: 38) } else { Image(systemName: "plus").foregroundStyle(.secondary) }
            }
            .frame(width: 54, height: 54)
            Text(slot).font(.caption2.weight(.medium))
        }
    }
}

struct SlotView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let slot: String

    var body: some View {
        NavigationStack {
            List {
                if let s = store.spool(inSlot: slot) {
                    Section("Loaded") {
                        HStack(spacing: 12) {
                            SpoolDisc(spool: s, size: 44)
                            VStack(alignment: .leading) {
                                Text(s.color).font(.headline)
                                Text("\(s.title) · \(Grams.format(s.remainingG)) left").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        Button("Unload", role: .destructive) { store.unload(s.id); dismiss() }
                    }
                }
                Section("Load a spool into \(slot)") {
                    ForEach(RackSort.rainbow.sorted(store.spools.filter { $0.amsSlot == nil || !store.amsSlots.contains($0.amsSlot!) })) { s in
                        Button {
                            store.load(s.id, into: slot); dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Circle().fill(filamentStyle(s)).frame(width: 26, height: 26)
                                VStack(alignment: .leading) {
                                    Text(s.color.isEmpty ? s.title : s.color).foregroundStyle(.primary)
                                    Text("\(s.title) · \(s.material)").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(Grams.format(s.remainingG)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("AMS \(slot)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
