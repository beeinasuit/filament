import SwiftUI

struct WishStrip: View {
    @Environment(Store.self) private var store
    @Binding var route: Route?
    var body: some View {
        Button { route = .wish } label: {
            HStack {
                Image(systemName: "heart.fill").foregroundStyle(.pink)
                Text("Wish list").font(.subheadline.weight(.semibold))
                Spacer()
                HStack(spacing: -4) {
                    ForEach(store.wishlist.prefix(8)) { w in
                        Circle().fill(Color(hex: w.hex)).frame(width: 16, height: 16).overlay(Circle().stroke(.background, lineWidth: 1.5))
                    }
                }
                Text("\(store.wishlist.count)").foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain)
    }
}

struct WishListView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Binding var route: Route?
    @State private var editing: WishItem?

    var body: some View {
        NavigationStack {
            List {
                if store.wishlist.isEmpty { ContentUnavailableView("Nothing on the list", systemImage: "heart", description: Text("Add colors a project needs that you don't own yet.")) }
                ForEach(store.wishlist.sorted { $0.createdAt > $1.createdAt }) { w in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 12) {
                            Circle().fill(Color(hex: w.hex)).frame(width: 28, height: 28)
                            VStack(alignment: .leading) {
                                Text(w.color).font(.headline)
                                Text([w.material, w.brand, w.project].filter { !$0.isEmpty && $0 != "Any" }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        if let match = similar(to: w) {
                            Label("You may already have \(match.color) (\(match.title))", systemImage: "exclamationmark.circle")
                                .font(.caption).foregroundStyle(.orange)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button("Got it") {
                            var s = Spool(); s.color = w.color; s.hex = w.hex; s.brand = w.brand
                            if w.material != "Any" { s.material = w.material }
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { route = .add(s, wish: w.id) }
                        }.tint(.green)
                    }
                    .swipeActions { Button("Delete", role: .destructive) { store.removeWish(w.id) } }
                    .contentShape(Rectangle())
                    .onTapGesture { editing = w }
                }
            }
            .navigationTitle("Wish list").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button { editing = WishItem() } label: { Image(systemName: "plus") } }
            }
            .sheet(item: $editing) { w in WishForm(item: w) }
        }
    }

    /// An owned spool in the same color group and type, if any.
    private func similar(to w: WishItem) -> Spool? {
        var probe = Spool(); probe.hex = w.hex; probe.color = w.color
        let fam = ColorFamily.of(probe)
        return store.spools.first { ColorFamily.of($0) == fam && (w.material == "Any" || $0.material == w.material) && $0.remainingG > 100 }
    }
}

struct WishForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var item: WishItem

    var body: some View {
        NavigationStack {
            Form {
                TextField("Color name (e.g. Silk Gold)", text: $item.color).textInputAutocapitalization(.words)
                ColorPicker("Swatch", selection: Binding(get: { Color(hex: item.hex) }, set: { item.hex = $0.hexString }), supportsOpacity: false)
                Picker("Type", selection: $item.material) {
                    ForEach(["Any"] + SpoolFormView.materials, id: \.self) { Text($0).tag($0) }
                }
                TextField("Brand (optional)", text: $item.brand)
                TextField("Needed for (project)", text: $item.project)
                TextField("Notes", text: $item.notes, axis: .vertical).lineLimit(2...5)
            }
            .navigationTitle("Wish").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { store.upsert(item); dismiss() }.disabled(item.color.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
