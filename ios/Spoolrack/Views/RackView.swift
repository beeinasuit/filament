import SwiftUI

enum Route: Identifiable, Hashable {
    case detail(UUID)
    case add(Spool?, wish: UUID?)
    case slot(String)
    case importPrint(PrintEstimate)
    case labels(UUID?)
    case scanQR
    case costs
    case log, history, wish, settings, weighGuide, startPrint, finishPrint
    var id: String {
        switch self {
        case .detail(let i): return "detail-\(i)"
        case .add(let s, let w): return "add-\(s?.id.uuidString ?? "new")-\(w?.uuidString ?? "")"
        case .slot(let s): return "slot-\(s)"
        case .importPrint(let e): return "import-\(e.id)"
        case .labels(let i): return "labels-\(i?.uuidString ?? "all")"
        case .scanQR: return "scanqr"
        case .costs: return "costs"
        case .log: return "log"
        case .history: return "history"
        case .wish: return "wish"
        case .settings: return "settings"
        case .weighGuide: return "weigh"
        case .startPrint: return "startprint"
        case .finishPrint: return "finishprint"
        }
    }
}

struct RackView: View {
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    @State private var material: String?
    @State private var brand: String?
    @State private var colorFamily: ColorFamily?
    @State private var sort: RackSort = .rainbow
    @State private var lowOnly = false
    @State private var route: Route?
    @State private var alertMessage: String?
    @State private var namingView = false
    @State private var newViewName = ""

    private var visible: [Spool] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list = store.shelf.filter { s in
            (material == nil || s.material == material)
            && (brand == nil || s.brand == brand)
            && (colorFamily == nil || ColorFamily.of(s) == colorFamily)
            && (!lowOnly || store.isLow(s))
            && s.matches(search: q)
        }
        return list
    }
    private var activeViewID: UUID? {
        store.savedViews.first { $0.matches(material: material, brand: brand, colorFamily: colorFamily, lowOnly: lowOnly, group: store.settings.rackGroup, sort: sort) }?.id
    }
    private func applyView(_ v: SavedView) {
        material = v.material; brand = v.brand; colorFamily = v.colorFamily; lowOnly = v.lowOnly; sort = v.sort
        store.settings.rackGroup = v.group; store.save()
    }
    private func saveCurrentView() {
        store.saveView(SavedView(name: newViewName, material: material, brand: brand, colorFamily: colorFamily,
                                 lowOnly: lowOnly, group: store.settings.rackGroup, sort: sort))
        newViewName = ""
    }
    private var sections: [RackSection] { RackGrouping.sections(visible, by: store.settings.rackGroup, sort: sort) }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let perRow = SpoolSlab.perRow
                let slot = ((geo.size.width - 40) / CGFloat(perRow)).rounded(.down)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 26) {
                        StatsHeader(route: $route)
                        if let a = store.activePrint { PrintBanner(active: a, route: $route) }
                        RackControls(material: $material, brand: $brand, colorFamily: $colorFamily, lowOnly: $lowOnly, activeViewID: activeViewID, apply: applyView)
                        AMSStrip(route: $route)
                        if store.shelf.isEmpty {
                            EmptyRack(route: $route)
                        } else if visible.isEmpty {
                            Text("No spools match.").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 40)
                        } else {
                            ForEach(sections) { section in
                                VStack(alignment: .leading, spacing: 26) {
                                    if !section.title.isEmpty { RackHeader(section: section, group: store.settings.rackGroup) }
                                    ForEach(rows(section.spools, perRow: perRow)) { row in
                                        RackRow(spools: row.spools, slot: slot, route: $route)
                                    }
                                }
                            }
                        }
                        WishStrip(route: $route)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 110)
                }
            }
            .alert("Save this view", isPresented: $namingView) {
                TextField("Name", text: $newViewName)
                Button("Save") { saveCurrentView() }
                Button("Cancel", role: .cancel) { newViewName = "" }
            } message: { Text("Saves the filters, racks and sort you have now as a favorite.") }
            .background(wall.ignoresSafeArea())
            .navigationTitle("Spoolrack")
            .searchable(text: $query, prompt: "Brand, color, notes…")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Button { scan() } label: { Label("Scan NFC tag", systemImage: "wave.3.right") }
                        Button { route = .scanQR } label: { Label("Scan QR label", systemImage: "qrcode.viewfinder") }
                    } label: { Image(systemName: "wave.3.right.circle") }
                        .accessibilityLabel("Scan a spool")
                    Menu {
                        Picker("Sort", selection: $sort) { ForEach(RackSort.allCases) { Text($0.rawValue).tag($0) } }
                        Picker("Racks", selection: Binding(get: { store.settings.rackGroup }, set: { store.settings.rackGroup = $0; store.save() })) {
                            ForEach(RackGroup.allCases) { Text($0 == .single ? "One rack" : "Racks by \($0.rawValue.lowercased())").tag($0) }
                        }
                        Picker("Type", selection: $material) {
                            Text("All types").tag(String?.none)
                            ForEach(store.materials, id: \.self) { Text($0).tag(String?.some($0)) }
                        }
                        Picker("Color", selection: $colorFamily) {
                            Text("All colors").tag(ColorFamily?.none)
                            ForEach(store.colorFamilies) { Text($0.rawValue).tag(ColorFamily?.some($0)) }
                        }
                        Picker("Brand", selection: $brand) {
                            Text("All brands").tag(String?.none)
                            ForEach(store.brands, id: \.self) { Text($0).tag(String?.some($0)) }
                        }
                        Toggle("Low stock only", isOn: $lowOnly)
                        Menu {
                            ForEach(store.savedViews) { v in Button(v.name) { applyView(v) } }
                            if !store.savedViews.isEmpty { Divider() }
                            Button {
                                newViewName = SavedView.suggestedName(material: material, brand: brand, colorFamily: colorFamily, lowOnly: lowOnly, group: store.settings.rackGroup)
                                namingView = true
                            } label: { Label("Save current view…", systemImage: "star") }
                        } label: { Label("Favorite views", systemImage: "star") }
                        Toggle("Show grams", isOn: Binding(get: { store.settings.showGrams }, set: { store.settings.showGrams = $0; store.save() }))
                        Divider()
                        Button { route = .weighGuide } label: { Label("How to weigh a spool", systemImage: "scalemass") }
                        Button { route = .log } label: { Label("Log a finished print", systemImage: "printer") }
                        Button { route = .history } label: { Label("Print history", systemImage: "clock.arrow.circlepath") }
                        Button { route = .costs } label: { Label("Print costs", systemImage: "dollarsign.circle") }
                        Button { route = .labels(nil) } label: { Label("QR labels", systemImage: "qrcode") }
                        Button { route = .settings } label: { Label("Settings", systemImage: "gearshape") }
                    } label: { Image(systemName: "line.3.horizontal.decrease.circle") }
                }
            }
            .safeAreaInset(edge: .bottom) { bottomBar }
            .sheet(item: $route) { r in sheetContent(r) }
            .alert("Spoolrack", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(alertMessage ?? "") }
            .onOpenURL { url in
                if url.isFileURL { openFile(url) }
                else if url.scheme == "spoolrack", url.host == "print" {
                    // Tapped the widget or Live Activity: offer to log the print once its time is up.
                    if let a = store.activePrint, a.isDone() { route = .finishPrint }
                }
                else { open(code: url.absoluteString) }
            }
        }
    }

    // MARK: Pieces
    private struct Row: Identifiable { let id: UUID; let spools: [Spool] }
    private func rows(_ list: [Spool], perRow: Int) -> [Row] {
        return stride(from: 0, to: list.count, by: perRow).map { i in
            let chunk = Array(list[i..<min(i + perRow, list.count)])
            return Row(id: chunk[0].id, spools: chunk)
        }
    }

    private var wall: some View {
        LinearGradient(colors: scheme == .dark
                       ? [Color(red: 0.10, green: 0.11, blue: 0.14), Color(red: 0.06, green: 0.07, blue: 0.09)]
                       : [Color(red: 0.96, green: 0.95, blue: 0.93), Color(red: 0.90, green: 0.89, blue: 0.87)],
                       startPoint: .top, endPoint: .bottom)
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if store.activePrint == nil {
                Button { route = .startPrint } label: {
                    Label("Start print", systemImage: "play.fill").frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent)
            } else {
                Button { route = .finishPrint } label: {
                    Label("Finish print", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent)
            }
            Button { route = .add(nil, wish: nil) } label: {
                Label("Spool", systemImage: "plus")
            }.buttonStyle(.bordered)
        }
        .controlSize(.large)
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    @ViewBuilder private func sheetContent(_ r: Route) -> some View {
        switch r {
        case .detail(let id): SpoolDetailView(spoolID: id, route: $route)
        case .add(let prefill, let wish): SpoolFormView(spool: prefill, wishID: wish)
        case .slot(let slot): SlotView(slot: slot)
        case .importPrint(let e): ImportPrintView(estimate: e)
        case .labels(let id): LabelSheetView(preselected: id)
        case .scanQR: QRScanSheet { code in open(code: code) }
        case .costs: CostStatsView()
        case .log: LogPrintView()
        case .history: HistoryView()
        case .wish: WishListView(route: $route)
        case .settings: SettingsView()
        case .weighGuide: WeighView(spool: nil)
        case .startPrint: StartPrintView(logInstead: { route = .log })
        case .finishPrint: LogPrintView(active: store.activePrint)
        }
    }

    /// A spoolrack:// link from an NFC tag or a QR label.
    private func open(code: String) {
        guard let url = URL(string: code), let id = SpoolTag.spoolID(from: url) else { alertMessage = "That code isn't a Spoolrack label."; return }
        if store.spool(id) != nil { route = .detail(id) } else { alertMessage = "That label belongs to a spool that isn't in this app." }
    }

    /// A .3mf or .gcode shared to Spoolrack from MakerWorld, Files, a slicer, AirDrop…
    private func openFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            // Copy first: the shared file can disappear, and ZIP reading wants a stable path.
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
            try? FileManager.default.removeItem(at: tmp)
            try FileManager.default.copyItem(at: url, to: tmp)
            defer { try? FileManager.default.removeItem(at: tmp) }
            route = .importPrint(try PrintFileParser.parse(fileURL: tmp))
        } catch { alertMessage = error.localizedDescription }
    }

    private func scan() {
        store.nfc.begin(.read, prompt: "Hold your iPhone near a spool tag.") { result in
            switch result {
            case .failure(let f): if let m = f.errorDescription { alertMessage = m }
            case .success(let msg):
                switch SpoolTag.parse(msg) {
                case .spool(let id):
                    if store.spool(id) != nil { route = .detail(id) } else { alertMessage = "That tag belongs to a spool that isn't in this app." }
                case .openSpool(let info):
                    var s = Spool(); s.brand = info.brand; s.material = info.type; s.hex = info.colorHex
                    if let t = info.maxTemp.map({ $0 - 10 }) { s.nozzleTemp = String(t) }
                    route = .add(s, wish: nil)
                case .empty: alertMessage = "This tag is empty. Open a spool and choose “Write NFC tag”."
                case .unknown: alertMessage = "This tag isn't a spool tag."
                }
            }
        }
    }
}

// MARK: - Rack controls and headers
/// "Racks by" picker plus chips for any filter that's on.
struct RackControls: View {
    @Environment(Store.self) private var store
    @Binding var material: String?
    @Binding var brand: String?
    @Binding var colorFamily: ColorFamily?
    @Binding var lowOnly: Bool
    var activeViewID: UUID?
    var apply: (SavedView) -> Void

    var body: some View {
        VStack(spacing: 10) {
            if !store.savedViews.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.savedViews) { v in
                            Button { apply(v) } label: {
                                Label(v.name, systemImage: v.id == activeViewID ? "star.fill" : "star")
                                    .font(.footnote.weight(.medium)).padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(v.id == activeViewID ? AnyShapeStyle(Color.accentColor.opacity(0.35)) : AnyShapeStyle(.thinMaterial), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .contextMenu { Button("Delete favorite", role: .destructive) { store.deleteView(v.id) } }
                        }
                    }
                }
            }
            Picker("Racks", selection: Binding(get: { store.settings.rackGroup }, set: { store.settings.rackGroup = $0; store.save() })) {
                ForEach(RackGroup.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            if material != nil || brand != nil || colorFamily != nil || lowOnly {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if let m = material { chip(m) { material = nil } }
                        if let b = brand { chip(b) { brand = nil } }
                        if let c = colorFamily { chip(c.rawValue, swatch: c.swatchHex) { colorFamily = nil } }
                        if lowOnly { chip("Low stock") { lowOnly = false } }
                    }
                }
            }
        }
    }
    private func chip(_ t: String, swatch: String? = nil, clear: @escaping () -> Void) -> some View {
        Button(action: clear) {
            HStack(spacing: 4) {
                if let swatch { Circle().fill(Color(hex: swatch)).frame(width: 10, height: 10).overlay(Circle().stroke(.primary.opacity(0.25), lineWidth: 0.5)) }
                Text(t); Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                .font(.footnote.weight(.medium)).padding(.horizontal, 10).padding(.vertical, 6)
                .background(.thinMaterial, in: Capsule())
        }.buttonStyle(.plain)
    }
}

struct RackHeader: View {
    let section: RackSection
    let group: RackGroup
    var body: some View {
        HStack(spacing: 8) {
            if group == .color, let f = ColorFamily(rawValue: section.title) {
                Circle().fill(Color(hex: f.swatchHex)).frame(width: 12, height: 12).overlay(Circle().stroke(.primary.opacity(0.25), lineWidth: 0.5))
            }
            Text(section.title).font(.headline)
            Text("\(section.spools.count) · \(Grams.format(section.spools.reduce(0) { $0 + $1.remainingG }))")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Rack row
struct RackRow: View {
    @Environment(Store.self) private var store
    let spools: [Spool]
    let slot: CGFloat
    @Binding var route: Route?

    var body: some View {
        ZStack(alignment: .topLeading) {
            RackRod().offset(y: SpoolSlab.height / 2 - 3)
            HStack(alignment: .top, spacing: 0) {
                ForEach(spools) { s in
                    Button { route = .detail(s.id) } label: {
                        SpoolSlab(spool: s, low: store.isLow(s), showGrams: store.settings.showGrams, slot: slot)
                    }.buttonStyle(.plain)
                }
            }
        }
        .padding(.bottom, store.settings.showGrams ? 14 : 0)
    }
}

// MARK: - Stats
struct StatsHeader: View {
    @Environment(Store.self) private var store
    @Binding var route: Route?

    var body: some View {
        HStack(spacing: 10) {
            Button { if store.activePrint == nil { route = .startPrint } } label: {
                // Runs while a print is running; once its time is up (or when idle) it sits there smiling.
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let running = store.activePrint.map { !$0.isDone(at: ctx.date) } ?? false
                    HamsterWheel(mood: running ? .running : .happy).frame(width: 56, height: 56)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.activePrint == nil ? "Start a print" : "Print running")
            stat("\(store.shelf.count)", "spools")
            stat(String(format: "%.1f kg", store.totalRemainingG / 1000), "left")
            if store.valueLeft > 0 { stat(String(format: "$%.0f", store.valueLeft), "value") }
            if store.lowCount > 0 { stat("\(store.lowCount)", "low", tint: .red) }
        }
    }
    private func stat(_ v: String, _ l: String, tint: Color = .primary) -> some View {
        VStack(spacing: 0) {
            Text(v).font(.title3.weight(.semibold).monospacedDigit()).foregroundStyle(tint)
            Text(l).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct EmptyRack: View {
    @Environment(Store.self) private var store
    @Binding var route: Route?
    var body: some View {
        VStack(spacing: 14) {
            HamsterWheel(mood: .sleeping).frame(height: 130)
            Text("Your rack is empty").font(.headline)
            Text("Add a spool, or fill the rack with a few samples to see how it looks.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Add a spool") { route = .add(nil, wish: nil) }.buttonStyle(.borderedProminent)
            Button("Add sample spools") { store.addSampleRack() }
            Button("Import a backup") { route = .settings }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 30)
    }
}
