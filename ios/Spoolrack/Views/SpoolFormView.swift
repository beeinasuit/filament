import SwiftUI

struct SpoolFormView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let wishID: UUID?
    @State private var s: Spool
    @State private var priceText: String
    @State private var remainingText: String
    @State private var hasPurchaseDate: Bool
    @State private var qty = 1

    static let materials = ["PLA", "PLA+", "PLA Pro", "PLA Silk", "PLA Matte", "PETG", "ABS", "ASA", "TPU", "PC", "Nylon", "PVA", "HIPS", "CF Composite", "Other"]
    static let drying = ["", "Dry", "Needs drying", "Drying now", "Sealed / new"]

    init(spool: Spool?, wishID: UUID?) {
        // A spool already in the store is an edit; a prefilled one (OpenSpool tag, wish list) is new.
        let existing = spool
        self.wishID = wishID
        var base = existing ?? Spool()
        if existing == nil { base.purchaseDate = Date() }
        _s = State(initialValue: base)
        _priceText = State(initialValue: base.price.map { String($0) } ?? "")
        _remainingText = State(initialValue: existing == nil ? "" : String(Int(base.remainingG)))
        _hasPurchaseDate = State(initialValue: base.purchaseDate != nil)
    }

    private var editing: Bool { store.spool(s.id) != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section("Filament") {
                    TextField("Brand", text: $s.brand).textInputAutocapitalization(.words)
                    TextField("Product line (e.g. PolyLite PLA)", text: $s.line).textInputAutocapitalization(.words)
                    Picker("Material", selection: $s.material) {
                        ForEach(Array(Set(Self.materials + [s.material])).sorted(), id: \.self) { Text($0).tag($0) }
                    }
                }
                Section("Color") {
                    TextField("Color name", text: $s.color).textInputAutocapitalization(.words)
                    ColorPicker("Swatch", selection: Binding(get: { Color(hex: s.hex) }, set: { s.hex = $0.hexString }), supportsOpacity: false)
                    Picker("Rack group", selection: $s.colorFamily) {
                        Text("Auto (\(ColorFamily.of(autoSpool).rawValue))").tag("auto")
                        ForEach(ColorFamily.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                }
                Section("Amount") {
                    HStack { Text("Spool size"); Spacer(); TextField("1000", value: $s.sizeG, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90); Text("g") }
                    HStack { Text("Remaining"); Spacer(); TextField("full", text: $remainingText).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90); Text("g") }
                    HStack { Text("Price"); Spacer(); TextField("optional", text: $priceText).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90) }
                    Picker("Empty spool", selection: $s.spoolType) {
                        ForEach(SpoolType.allCases) { Text($0.label).tag($0) }
                    }
                    if !editing { Stepper("Quantity: \(qty)", value: $qty, in: 1...50) }
                }
                Section("Storage & print settings") {
                    TextField("Location (shelf, bin…)", text: $s.location)
                    Picker("Drying", selection: $s.drying) { ForEach(Self.drying, id: \.self) { Text($0.isEmpty ? "—" : $0).tag($0) } }
                    TextField("Nozzle °C", text: $s.nozzleTemp).keyboardType(.numberPad)
                    TextField("Bed °C", text: $s.bedTemp).keyboardType(.numberPad)
                    Toggle("Purchase date", isOn: $hasPurchaseDate)
                    if hasPurchaseDate {
                        DatePicker("Purchased", selection: Binding(get: { s.purchaseDate ?? Date() }, set: { s.purchaseDate = $0 }), displayedComponents: .date)
                    }
                    TextField("Notes", text: $s.notes, axis: .vertical).lineLimit(2...6)
                }
            }
            .navigationTitle(editing ? "Edit spool" : "Add spool")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
        }
    }

    private var autoSpool: Spool { var c = s; c.colorFamily = "auto"; return c }

    private func save() {
        var out = s
        out.sizeG = max(1, out.sizeG)
        out.price = Double(priceText.replacingOccurrences(of: ",", with: "."))
        out.remainingG = remainingText.isEmpty ? out.sizeG : max(0, Double(remainingText.replacingOccurrences(of: ",", with: ".")) ?? out.sizeG)
        if !hasPurchaseDate { out.purchaseDate = nil }
        if editing {
            store.upsert(out)
        } else {
            var t = Date()
            let list = (0..<qty).map { i -> Spool in
                var c = out; if i > 0 { c.id = UUID() }
                t = t.addingTimeInterval(0.001); c.createdAt = t; return c
            }
            store.add(list)
            if let wishID { store.removeWish(wishID) }
        }
        dismiss()
    }
}
