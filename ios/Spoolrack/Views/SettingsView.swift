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
    @State private var pendingRetention: Retention?
    @AppStorage(CloudSync.enabledKey) private var icloudOn = false
    @AppStorage("spoolmanURL") private var spoolmanURL = ""
    @AppStorage(Store.spoolmanAutoKey) private var spoolmanAuto = false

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
                    Text("Sets the flange on the rack. The app icon follows it unless you pick the hamster below.")
                }
                Section {
                    Picker("App icon", selection: $store.settings.appIcon) {
                        ForEach(AppIconChoice.allCases) { Text($0.label).tag($0) }
                    }.pickerStyle(.segmented)
                    HStack(spacing: 14) {
                        Image("HamsterIconPreview").resizable().scaledToFit().frame(width: 60, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.accentColor, lineWidth: store.settings.appIcon == .hamster ? 3 : 0).padding(-3))
                            .onTapGesture { store.settings.appIcon = .hamster }
                            .accessibilityLabel("Hamster icon")
                        Text("A hamster running in a spool. iOS will tell you when the icon changes.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } header: { Text("App icon") }
                Section("Stock") {
                    Stepper("Low-stock at \(Int(store.settings.lowThresholdG)) g", value: $store.settings.lowThresholdG, in: 0...1000, step: 25)
                    Toggle("Show grams under each spool", isOn: $store.settings.showGrams)
                }
                Section {
                    Picker("AMS units", selection: $store.settings.amsUnits) {
                        ForEach(1...4, id: \.self) { Text("\($0) unit\($0 > 1 ? "s" : "") (\($0 * 4) slots)").tag($0) }
                    }
                    Toggle("Only offer AMS spools when printing", isOn: $store.settings.amsOnlyForPrints)
                } header: { Text("Bambu AMS") } footer: {
                    Text("When spools are loaded in the AMS, the print screens list just those. With nothing loaded, every spool is listed.")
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
                    Picker("Keep history for", selection: Binding(
                        get: { store.settings.graveyardRetention },
                        set: { new in
                            if store.graveyardLoss(under: new) + store.printLoss(under: new) > 0 { pendingRetention = new }
                            else { store.settings.graveyardRetention = new; store.pruneHistory(); store.save() }
                        })) {
                        ForEach(Retention.allCases) { Text($0.label).tag($0) }
                    }
                } footer: {
                    Text(store.settings.graveyardRetention == .none
                         ? "Retired spools and print log entries are deleted right away. Nothing is kept."
                         : "Applies to the graveyard and the print log. Older entries are removed after this long. Job names live on each spool, so they're kept for as long as it is.")
                }
                Section {
                    Toggle("Sync with iCloud", isOn: $icloudOn)
                    if icloudOn {
                        LabeledContent("Status", value: store.cloud.status)
                        if let t = store.cloud.lastSync { LabeledContent("Last sync", value: t.formatted(date: .omitted, time: .shortened)) }
                    }
                } header: { Text("iCloud") } footer: {
                    Text("Keeps your spools, prints, wish list and favorites in step across your devices. Changes on two devices are merged, and the newest edit to a spool wins.")
                }
                Section {
                    TextField("Server, e.g. http://192.168.1.20:7912", text: $spoolmanURL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    Toggle("Sync automatically", isOn: $spoolmanAuto).disabled(spoolmanURL.isEmpty)
                    Button { testSpoolman() } label: { Text("Test connection") }.disabled(spoolmanURL.isEmpty || store.spoolmanBusy)
                    Button { Task { await store.syncSpoolman() } } label: {
                        HStack { Text("Sync now"); if store.spoolmanBusy { Spacer(); ProgressView() } }
                    }.disabled(spoolmanURL.isEmpty || store.spoolmanBusy)
                    if !store.spoolmanStatus.isEmpty { Text(store.spoolmanStatus).font(.footnote).foregroundStyle(.secondary) }
                    if let t = store.spoolmanLast { LabeledContent("Last sync", value: t.formatted(date: .omitted, time: .shortened)) }
                } header: { Text("Spoolman") } footer: {
                    Text("Two-way sync with a Spoolman server. With automatic sync on, it runs a few seconds after you log, retire or weigh a spool, and when you open the app. Spools only on one side are copied across. For spools on both, the most recent change wins. Spoolman's archived spools are your graveyard.")
                }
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
            .onChange(of: icloudOn) { _, on in store.setCloudSync(on) }
            .onChange(of: store.settings.iconName) { _, name in
                UIApplication.shared.setAlternateIconName(name)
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
            .confirmationDialog(
                pendingTitle,
                isPresented: Binding(get: { pendingRetention != nil }, set: { if !$0 { pendingRetention = nil } }),
                titleVisibility: .visible) {
                Button("Delete and keep \(pendingRetention?.label.lowercased() ?? "")", role: .destructive) {
                    if let r = pendingRetention { store.settings.graveyardRetention = r; store.pruneHistory(); store.save() }
                    pendingRetention = nil
                }
                Button("Cancel", role: .cancel) { pendingRetention = nil }
            } message: { Text("Anything older than that is removed for good. This can't be undone.") }
            .confirmationDialog("Delete every spool, print and wish?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Delete all", role: .destructive) { store.apply(Snapshot(settings: store.settings)); store.save() }
            }
            .alert("Spoolrack", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(message ?? "") }
        }
    }

    private func testSpoolman() {
        store.spoolmanStatus = "Connecting…"
        Task {
            do { store.spoolmanStatus = "Connected to " + (try await SpoolmanClient(address: spoolmanURL).ping()) }
            catch { store.spoolmanStatus = error.localizedDescription }
        }
    }

    private var pendingSpools: Int { pendingRetention.map { store.graveyardLoss(under: $0) } ?? 0 }
    private var pendingPrints: Int { pendingRetention.map { store.printLoss(under: $0) } ?? 0 }
    private var pendingTitle: String {
        var parts: [String] = []
        if pendingSpools > 0 { parts.append("\(pendingSpools) graveyard spool\(pendingSpools == 1 ? "" : "s")") }
        if pendingPrints > 0 { parts.append("\(pendingPrints) logged print\(pendingPrints == 1 ? "" : "s")") }
        return "Delete " + parts.joined(separator: " and ") + "?"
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
