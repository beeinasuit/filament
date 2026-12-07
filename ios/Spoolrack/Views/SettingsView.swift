import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var exportURL: URL?
    @State private var importing = false
    @State private var pendingImport: Snapshot?
    @State private var message: String?
    @State private var confirmClear = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section {
                    Picker("Spool", selection: $store.settings.spoolStyle) {
                        ForEach(SpoolStyle.allCases) { Text($0.label).tag($0) }
                    }.pickerStyle(.segmented)
                    HStack(spacing: 14) {
                        ForEach(SpoolStyle.allCases) { st in
                            VStack(spacing: 4) {
                                ZStack {
                                    Circle().fill(st.face)
                                    Circle().stroke(st.edge, lineWidth: 3)
                                    Circle().fill(st.hub).frame(width: 18, height: 18)
                                    Circle().fill(Color(.systemBackground)).frame(width: 9, height: 9)
                                }
                                .frame(width: 52, height: 52)
                                .overlay(Circle().stroke(Color.accentColor, lineWidth: store.settings.spoolStyle == st ? 3 : 0).padding(-4))
                                Text(st.label).font(.caption2)
                            }
                            .onTapGesture { store.settings.spoolStyle = st }
                        }
                    }.frame(maxWidth: .infinity)
                } header: { Text("Spool style") } footer: {
                    Text("Sets the flange on the rack and swaps the app icon to match. iOS will tell you the icon changed.")
                }
                Section("Stock") {
                    Stepper("Low-stock at \(Int(store.settings.lowThresholdG)) g", value: $store.settings.lowThresholdG, in: 0...1000, step: 25)
                    Toggle("Show grams under each spool", isOn: $store.settings.showGrams)
                }
                Section("Bambu AMS") {
                    Picker("AMS units", selection: $store.settings.amsUnits) {
                        ForEach(1...4, id: \.self) { Text("\($0) unit\($0 > 1 ? "s" : "") (\($0 * 4) slots)").tag($0) }
                    }
                }
                Section("NFC tags") {
                    Label(NFCManager.isAvailable ? "NFC is available on this iPhone" : "NFC isn't available here", systemImage: "wave.3.right")
                    Text("Use NTAG215 or NTAG216 stickers. Open a spool and choose Write NFC tag, then tap the sticker to the spool to open it later. Bambu Lab's built-in RFID tags can't be read by iPhones.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    NavigationLink {
                        GraveyardView()
                    } label: {
                        HStack {
                            Label("Graveyard", systemImage: "leaf")
                            Spacer()
                            Text("\(store.graveyard.count)").foregroundStyle(.secondary)
                        }
                    }
                } footer: { Text("Finished spools rest here. They're out of your stock and your rack.") }
                Section("Backup") {
                    if let exportURL { ShareLink("Export backup", item: exportURL) }
                    Button("Import backup…") { importing = true }
                    Text("Imports a Spoolrack backup, or the JSON export from the Filament Inventory web app.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Button("Delete all data", role: .destructive) { confirmClear = true }
                }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .onAppear { exportURL = store.exportFileURL() }
            .onChange(of: store.settings) { _, _ in store.save() }
            .onChange(of: store.settings.spoolStyle) { _, style in
                UIApplication.shared.setAlternateIconName(style.alternateIconName)
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    pendingImport = try BackupImport.snapshot(from: Data(contentsOf: url))
                } catch { message = error.localizedDescription }
            }
            .confirmationDialog("Import \(pendingImport?.spools.count ?? 0) spools?", isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }), titleVisibility: .visible) {
                Button("Replace everything", role: .destructive) { if let p = pendingImport { store.apply(p); store.save() }; pendingImport = nil }
                Button("Merge with what I have") {
                    if let p = pendingImport { merge(p) }
                    pendingImport = nil
                }
            }
            .confirmationDialog("Delete every spool, print and wish?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Delete all", role: .destructive) { store.apply(Snapshot(settings: store.settings)); store.save() }
            }
            .alert("Spoolrack", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(message ?? "") }
        }
    }

    private func merge(_ p: Snapshot) {
        func mergeByID<T: Identifiable>(_ old: [T], _ new: [T]) -> [T] where T.ID == UUID {
            let ids = Set(new.map(\.id)); return old.filter { !ids.contains($0.id) } + new
        }
        store.spools = mergeByID(store.spools, p.spools)
        store.prints = mergeByID(store.prints, p.prints)
        store.wishlist = mergeByID(store.wishlist, p.wishlist)
        store.savedViews = mergeByID(store.savedViews, p.savedViews)
        store.save()
    }
}
