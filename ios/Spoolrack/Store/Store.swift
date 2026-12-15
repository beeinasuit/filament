import Foundation
import Observation
import WidgetKit

@MainActor @Observable
final class Store {
    var spools: [Spool] = []
    var prints: [PrintEntry] = []
    var wishlist: [WishItem] = []
    var settings = Settings()
    var savedViews: [SavedView] = []
    /// The print currently running (started in the app). Kept per device, not synced.
    var activePrint: ActivePrint?
    static let activePrintKey = "activePrint"

    let nfc = NFCManager()
    let cloud = CloudSync()
    var tombstones: [Tombstone] = []
    private var savedAt = Date.distantPast

    // Spoolman auto-sync state (the server address and the on/off switch live in UserDefaults, per device)
    var spoolmanStatus = ""
    var spoolmanBusy = false
    var spoolmanLast: Date?
    private var spoolmanTask: Task<Void, Never>?
    private var spoolmanPending = false
    static let spoolmanURLKey = "spoolmanURL"
    static let spoolmanAutoKey = "spoolmanAuto"
    private let fileURL: URL

    init(fileURL: URL? = nil) {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = fileURL ?? dir.appendingPathComponent("spoolrack.json")
        load()
        if let d = UserDefaults.standard.data(forKey: Self.activePrintKey) { activePrint = try? Self.decoder.decode(ActivePrint.self, from: d) }
        cloud.onRemote = { [weak self] in self?.mergeRemote($0) }
        if UserDefaults.standard.bool(forKey: CloudSync.enabledKey) { cloud.start() }
    }

    // MARK: Running print
    func startPrint(name: String, estimatedSeconds: Int?, items: [ActiveItem] = []) {
        let started = ActivePrint(name: name.trimmingCharacters(in: .whitespaces), estimatedSeconds: estimatedSeconds, items: items)
        activePrint = started
        persistActivePrint()
        PrintAlarm.schedule(for: started)
        PrintLiveActivity.start(started)
        updateWidgets()
    }
    /// Ends the running print without logging it (either after logging, or cancelled).
    func endPrint() {
        activePrint = nil; persistActivePrint(); PrintAlarm.cancel()
        PrintLiveActivity.end()
        updateWidgets()
    }
    private func persistActivePrint() {
        if let a = activePrint, let d = try? Self.encoder.encode(a) { UserDefaults.standard.set(d, forKey: Self.activePrintKey) }
        else { UserDefaults.standard.removeObject(forKey: Self.activePrintKey) }
    }

    // MARK: Spoolman
    var spoolmanAddress: String { (UserDefaults.standard.string(forKey: Self.spoolmanURLKey) ?? "").trimmingCharacters(in: .whitespaces) }
    var spoolmanAutoOn: Bool { UserDefaults.standard.bool(forKey: Self.spoolmanAutoKey) && !spoolmanAddress.isEmpty }

    /// Syncs a few seconds after the latest change, so logging several prints in a row is one round trip.
    func scheduleSpoolmanSync() {
        guard spoolmanAutoOn else { return }
        spoolmanTask?.cancel()
        spoolmanTask = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled { await syncSpoolman(quiet: true) }
        }
    }

    func syncSpoolman(quiet: Bool = false) async {
        if spoolmanBusy { spoolmanPending = true; return }   // run again when this one finishes
        let address = spoolmanAddress
        guard !address.isEmpty else { return }
        spoolmanBusy = true
        if !quiet { spoolmanStatus = "Syncing…" }
        do {
            let r = try await SpoolmanSync.run(store: self, address: address)
            spoolmanLast = Date()
            spoolmanStatus = r.summary
        } catch {
            spoolmanStatus = "Last sync failed: " + error.localizedDescription
        }
        spoolmanBusy = false
        if spoolmanPending { spoolmanPending = false; await syncSpoolman(quiet: true) }
    }

    // MARK: iCloud
    func setCloudSync(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: CloudSync.enabledKey)
        if on { cloud.start(); cloud.push(snapshot) } else { cloud.stop() }
    }
    private func mergeRemote(_ remote: Snapshot) {
        let local = snapshot
        let merged = SnapshotMerge.merge(local, remote)
        guard !SnapshotMerge.sameContent(merged, local) else { return }
        apply(merged); pruneHistory()
        writeLocal()
        if !SnapshotMerge.sameContent(merged, remote) { cloud.push(snapshot) }   // we have changes iCloud lacks
    }

    // MARK: Persistence
    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let snap = try? Self.decoder.decode(Snapshot.self, from: data) else { return }
        apply(snap)
        backfillJobs()
        pruneHistory()
    }
    /// Saves to disk, and to iCloud when sync is on.
    func save() {
        savedAt = Date()
        writeLocal()
        if cloud.isRunning { cloud.push(snapshot) }
    }
    private func writeLocal() {
        guard let data = try? Self.encoder.encode(snapshot) else { return }
        try? data.write(to: fileURL, options: .atomic)
        updateWidgets()
    }

    /// Hands the running print and rack totals to the Home Screen widget, and refreshes it if anything changed.
    func updateWidgets() {
        let p = activePrint.map { WidgetSnapshot.Print(name: $0.name, startedAt: $0.startedAt, endsAt: $0.endsAt) }
        let snap = WidgetSnapshot(print: p, spoolCount: shelf.count, lowCount: lowCount, kgLeft: totalRemainingG / 1000)
        if snap.save() { WidgetCenter.shared.reloadAllTimelines() }
    }
    var snapshot: Snapshot {
        var s = Snapshot(settings: settings)
        s.spools = spools; s.prints = prints; s.wishlist = wishlist; s.savedViews = savedViews
        s.tombstones = tombstones; s.savedAt = savedAt
        return s
    }
    func apply(_ s: Snapshot) { settings = s.settings; spools = s.spools; prints = s.prints; wishlist = s.wishlist; savedViews = s.savedViews; tombstones = s.tombstones; savedAt = s.savedAt }

    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e }()
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    func exportFileURL() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Spoolrack-backup.json")
        guard let data = try? Self.encoder.encode(snapshot) else { return nil }
        try? data.write(to: url, options: .atomic)
        return url
    }

    // MARK: Queries
    /// Spools still on the rack (not retired).
    var shelf: [Spool] { spools.filter { $0.retiredAt == nil } }
    /// Retired spools, most recently retired first.
    var graveyard: [Spool] { spools.filter { $0.retiredAt != nil }.sorted { ($0.retiredAt ?? .distantPast) > ($1.retiredAt ?? .distantPast) } }
    /// Name given to prints logged with the quick "used X g" buttons; never shown as a job.
    static let quickUseName = "Quick use"

    /// Named prints this spool was used in, newest first. Read from the spool itself, so they outlive the print log.
    func jobs(for spoolID: UUID) -> [SpoolJob] {
        (spool(spoolID)?.jobs ?? []).sorted { $0.at > $1.at }
    }
    /// Fills in jobs for prints logged before jobs were stored on spools. Safe to run repeatedly.
    private func backfillJobs() {
        var changed = false
        for p in prints {
            let name = p.name.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, name != Self.quickUseName else { continue }
            for it in p.items {
                guard let i = spools.firstIndex(where: { $0.id == it.spoolID }) else { continue }
                if (spools[i].jobs ?? []).contains(where: { $0.id == p.id }) { continue }
                spools[i].jobs = (spools[i].jobs ?? []) + [SpoolJob(id: p.id, name: name, at: p.at, grams: it.grams)]
                changed = true
            }
        }
        if changed { save() }
    }
    func printedG(_ id: UUID) -> Double { prints.flatMap(\.items).filter { $0.spoolID == id }.reduce(0) { $0 + $1.grams } }
    func spool(_ id: UUID) -> Spool? { spools.first { $0.id == id } }
    func isLow(_ s: Spool) -> Bool { s.remainingG <= settings.lowThresholdG }
    var totalRemainingG: Double { shelf.reduce(0) { $0 + $1.remainingG } }
    var valueLeft: Double { shelf.reduce(0) { $0 + $1.pricePerGram * $1.remainingG } }
    var lowCount: Int { shelf.filter(isLow).count }
    var brands: [String] { Array(Set(shelf.map(\.brand).filter { !$0.isEmpty })).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending } }
    /// Color groups that at least one spool belongs to, in rack order.
    var colorFamilies: [ColorFamily] { Array(Set(shelf.map { ColorFamily.of($0) })).sorted { $0.order < $1.order } }
    var materials: [String] { Array(Set(shelf.map(\.material).filter { !$0.isEmpty })).sorted() }

    // MARK: Graveyard
    func retire(_ id: UUID) {
        guard let i = spools.firstIndex(where: { $0.id == id }) else { return }
        spools[i].retiredAt = Date(); spools[i].amsSlot = nil; spools[i].updatedAt = Date()
        save()
        pruneGraveyard()   // with "Don't keep", the spool goes straight away
        scheduleSpoolmanSync()
    }

    /// Deletes retired spools that have been in the graveyard longer than the retention setting allows.
    @discardableResult
    func pruneGraveyard(now: Date = Date()) -> Int {
        guard let cutoff = settings.graveyardRetention.cutoff(from: now) else { return 0 }
        let before = spools.count
        let expired = spools.filter { s in (s.retiredAt).map { $0 < cutoff } ?? false }
        tombstones += expired.map { Tombstone(id: $0.id, at: now) }
        spools.removeAll { s in (s.retiredAt).map { $0 < cutoff } ?? false }
        if spools.count != before { save() }
        return before - spools.count
    }
    /// Deletes logged prints older than the retention setting allows. Job names stay on their spools.
    @discardableResult
    func prunePrints(now: Date = Date()) -> Int {
        guard let cutoff = settings.graveyardRetention.cutoff(from: now) else { return 0 }
        let before = prints.count
        prints.removeAll { $0.at < cutoff }
        if prints.count != before { save() }
        return before - prints.count
    }
    /// Applies the retention setting to both the graveyard and the print log.
    func pruneHistory(now: Date = Date()) { pruneGraveyard(now: now); prunePrints(now: now) }
    /// How many logged prints a different retention setting would delete.
    func printLoss(under retention: Retention, now: Date = Date()) -> Int {
        guard let cutoff = retention.cutoff(from: now) else { return 0 }
        return prints.filter { $0.at < cutoff }.count
    }
    /// How many graveyard spools a different retention setting would delete.
    func graveyardLoss(under retention: Retention, now: Date = Date()) -> Int {
        guard let cutoff = retention.cutoff(from: now) else { return 0 }
        return graveyard.filter { ($0.retiredAt ?? now) < cutoff }.count
    }
    /// Bring a spool back to the rack, e.g. after refilling it or finding it behind the printer.
    func resurrect(_ id: UUID) {
        guard let i = spools.firstIndex(where: { $0.id == id }) else { return }
        spools[i].retiredAt = nil; spools[i].updatedAt = Date()
        save()
    }

    // MARK: Spool edits
    func upsert(_ spool: Spool) {
        var s = spool; s.updatedAt = Date()
        if let i = spools.firstIndex(where: { $0.id == s.id }) { spools[i] = s } else { spools.append(s) }
        save()
    }
    func add(_ list: [Spool]) { spools.append(contentsOf: list); save() }
    func delete(_ id: UUID) { spools.removeAll { $0.id == id }; tombstones.append(Tombstone(id: id, at: Date())); save() }

    func setRemaining(_ id: UUID, grams: Double) {
        guard let i = spools.firstIndex(where: { $0.id == id }) else { return }
        spools[i].remainingG = max(0, (grams * 10).rounded() / 10)
        spools[i].updatedAt = Date()
        save()
        scheduleSpoolmanSync()
    }

    // MARK: Usage log
    @discardableResult
    func logUsage(name: String, items: [(UUID, Double)], seconds: Int? = nil) -> PrintEntry? {
        var merged: [UUID: Double] = [:]
        for (id, g) in items where g > 0 { merged[id, default: 0] += g }
        var entry = PrintEntry(name: name)
        entry.seconds = seconds
        let jobName = name.trimmingCharacters(in: .whitespaces)
        for (id, g) in merged {
            guard let i = spools.firstIndex(where: { $0.id == id }) else { continue }
            let used = g
            spools[i].remainingG = max(0, ((spools[i].remainingG - used) * 10).rounded() / 10)
            spools[i].updatedAt = Date(); spools[i].lastUsedAt = Date()
            if !jobName.isEmpty && jobName != Self.quickUseName {
                spools[i].jobs = (spools[i].jobs ?? []) + [SpoolJob(id: entry.id, name: jobName, at: entry.at, grams: used)]
            }
            entry.cost += used * spools[i].pricePerGram
            entry.items.append(PrintItem(spoolID: id, grams: used,
                                         label: "\(spools[i].color) · \(spools[i].title)", hex: spools[i].hex))
        }
        guard !entry.items.isEmpty else { return nil }
        entry.cost = (entry.cost * 100).rounded() / 100
        prints.append(entry)
        save()
        prunePrints()   // with "Don't keep", the log entry goes right after the spools are updated
        scheduleSpoolmanSync()
        return entry
    }

    func undo(_ entry: PrintEntry) {
        for it in entry.items {
            if let i = spools.firstIndex(where: { $0.id == it.spoolID }) {
                spools[i].remainingG = ((spools[i].remainingG + it.grams) * 10).rounded() / 10
                spools[i].jobs?.removeAll { $0.id == entry.id }
                spools[i].updatedAt = Date()
            }
        }
        prints.removeAll { $0.id == entry.id }
        save()
        scheduleSpoolmanSync()
    }

    /// Changes a logged print. `grams[k]` is the new amount for the entry's k-th filament; zero removes that filament.
    /// The spools get the difference back (or lose more), and the job names kept on the spools are updated.
    func editPrint(id: UUID, name: String, at: Date, seconds: Int?, grams: [Double]) {
        guard let pi = prints.firstIndex(where: { $0.id == id }) else { return }
        var entry = prints[pi]
        let jobName = name.trimmingCharacters(in: .whitespaces)
        var kept: [PrintItem] = []
        var cost = 0.0
        for (k, item) in entry.items.enumerated() {
            let newG = k < grams.count ? max(0, (grams[k] * 10).rounded() / 10) : item.grams
            if let i = spools.firstIndex(where: { $0.id == item.spoolID }) {
                spools[i].remainingG = max(0, ((spools[i].remainingG + item.grams - newG) * 10).rounded() / 10)
                spools[i].updatedAt = Date()
                spools[i].jobs?.removeAll { $0.id == id }
                if newG > 0, !jobName.isEmpty, jobName != Self.quickUseName {
                    spools[i].jobs = (spools[i].jobs ?? []) + [SpoolJob(id: id, name: jobName, at: at, grams: newG)]
                }
                if newG > 0 { cost += newG * spools[i].pricePerGram }
            }
            if newG > 0 { var it = item; it.grams = newG; kept.append(it) }
        }
        if kept.isEmpty {
            prints.remove(at: pi)
        } else {
            entry.name = name
            entry.at = at
            entry.seconds = seconds
            entry.items = kept
            entry.cost = (cost * 100).rounded() / 100
            prints[pi] = entry
        }
        save()
        prunePrints()
        scheduleSpoolmanSync()
    }

    // MARK: AMS
    var amsSlots: [String] {
        let letters = ["A", "B", "C", "D"]
        return (0..<min(4, max(1, settings.amsUnits))).flatMap { u in (1...4).map { "\(letters[u])\($0)" } }
    }
    func spool(inSlot slot: String) -> Spool? { spools.first { $0.amsSlot == slot } }
    /// Spools currently sitting in an AMS slot.
    var loadedSpools: [Spool] { amsSlots.compactMap { spool(inSlot: $0) } }
    /// What to offer when choosing filament for a print: just the AMS spools when any are loaded (and the setting is on), otherwise the whole shelf.
    var printSpools: [Spool] { settings.amsOnlyForPrints && !loadedSpools.isEmpty ? loadedSpools : shelf }
    func load(_ id: UUID, into slot: String) {
        for i in spools.indices where spools[i].amsSlot == slot { spools[i].amsSlot = nil }
        if let i = spools.firstIndex(where: { $0.id == id }) { spools[i].amsSlot = slot }
        save()
    }
    func unload(_ id: UUID) {
        if let i = spools.firstIndex(where: { $0.id == id }) { spools[i].amsSlot = nil }
        save()
    }

    // MARK: Wish list
    func upsert(_ w: WishItem) {
        if let i = wishlist.firstIndex(where: { $0.id == w.id }) { wishlist[i] = w } else { wishlist.append(w) }
        save()
    }
    func removeWish(_ id: UUID) { wishlist.removeAll { $0.id == id }; tombstones.append(Tombstone(id: id, at: Date())); save() }

    // MARK: Saved views
    func saveView(_ v: SavedView) {
        var v = v
        v.name = v.name.trimmingCharacters(in: .whitespaces)
        if v.name.isEmpty { v.name = "My view" }
        // Saving under an existing name replaces that view.
        if let i = savedViews.firstIndex(where: { $0.name.caseInsensitiveCompare(v.name) == .orderedSame }) {
            v.id = savedViews[i].id; savedViews[i] = v
        } else { savedViews.append(v) }
        save()
    }
    func deleteView(_ id: UUID) { savedViews.removeAll { $0.id == id }; tombstones.append(Tombstone(id: id, at: Date())); save() }

    // MARK: Samples
    func addSampleRack() {
        let samples: [(String, String, String, String)] = [
            ("Polymaker", "PolyLite PLA", "Red", "#d93a3a"), ("Polymaker", "PolyLite PLA", "Orange", "#f08a24"),
            ("Prusament", "PLA", "Lipstick Red", "#c1272d"), ("Hatchbox", "PLA", "Yellow", "#f2cc2e"),
            ("Bambu Lab", "PLA Basic", "Bambu Green", "#3f8e43"), ("Elegoo", "PLA", "Lime", "#9bd13f"),
            ("Bambu Lab", "PLA Basic", "Cyan", "#00a6d6"), ("Sunlu", "PETG", "Blue", "#2f6fe0"),
            ("Polymaker", "PolyTerra", "Lavender Purple", "#9b7fd4"), ("Elegoo", "PLA", "Pink", "#ec6fb0"),
            ("Anycubic", "PLA", "White", "#f4f4f1"), ("Prusament", "PETG", "Galaxy Silver", "#9ea3aa"),
            ("Anycubic", "PLA", "Black", "#1b1b1d"), ("Polymaker", "Panchroma Matte", "Pastel Beige", "#e2d3b8"),
        ]
        let fractions: [Double] = [1, 0.8, 0.45, 0.9, 0.2, 0.65, 1, 0.5, 0.33, 0.12, 0.75, 1, 0.4, 0.95]
        var t = Date()
        let list = zip(samples, fractions).map { (s, f) -> Spool in
            t = t.addingTimeInterval(1)
            var sp = Spool(); sp.brand = s.0; sp.line = s.1; sp.color = s.2; sp.hex = s.3
            sp.material = s.1.contains("PETG") ? "PETG" : "PLA"
            sp.remainingG = (1000 * f).rounded(); sp.createdAt = t
            return sp
        }
        add(list)
    }
}
