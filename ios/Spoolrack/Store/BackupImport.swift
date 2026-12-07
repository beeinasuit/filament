import Foundation

/// Reads backups from either this app ("spoolrack") or the original web app ("filament-inventory").
enum BackupImport {
    enum ImportError: LocalizedError {
        case unreadable
        var errorDescription: String? { "That file isn't a Spoolrack or Filament Inventory backup." }
    }

    static func snapshot(from data: Data) throws -> Snapshot {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ImportError.unreadable }
        if root["app"] as? String == "spoolrack" {
            return try Store.decoder.decode(Snapshot.self, from: data)
        }
        guard root["app"] as? String == "filament-inventory" || root["spools"] != nil else { throw ImportError.unreadable }
        return fromWeb(root)
    }

    // MARK: Web app format
    static func fromWeb(_ root: [String: Any]) -> Snapshot {
        var snap = Snapshot()
        var idMap: [String: UUID] = [:]
        func map(_ raw: Any?) -> UUID {
            let key = "\(raw ?? UUID().uuidString)"
            if let u = idMap[key] { return u }
            let u = UUID(uuidString: key) ?? UUID()
            idMap[key] = u
            return u
        }

        if let t = number(root["threshold"]) { snap.settings.lowThresholdG = t }
        if let ams = root["ams"] as? [String: Any], let u = number(ams["units"]) { snap.settings.amsUnits = min(4, max(1, Int(u))) }

        for o in (root["spools"] as? [[String: Any]]) ?? [] {
            var s = Spool()
            s.id = map(o["id"])
            s.brand = string(o["brand"]); s.line = string(o["line"])
            s.material = string(o["material"], default: "PLA")
            s.color = string(o["color"]); s.hex = string(o["hex"], default: "#888888")
            s.colorFamily = string(o["colorFamily"], default: "auto")
            s.sizeG = number(o["sizeG"]) ?? 1000
            s.remainingG = number(o["remainingG"]) ?? s.sizeG
            s.price = number(o["price"])
            s.location = string(o["location"]); s.notes = string(o["notes"]); s.drying = string(o["drying"])
            s.nozzleTemp = string(o["nozzleTemp"]); s.bedTemp = string(o["bedTemp"])
            let slot = string(o["amsSlot"]); s.amsSlot = slot.isEmpty ? nil : slot
            s.purchaseDate = date(o["purchaseDate"])
            s.createdAt = millis(o["createdAt"]) ?? Date()
            s.updatedAt = millis(o["updatedAt"]) ?? s.createdAt
            s.lastUsedAt = millis(o["lastUsedAt"])
            snap.spools.append(s)
        }
        for o in (root["prints"] as? [[String: Any]]) ?? [] {
            var p = PrintEntry()
            p.id = map(o["id"]); p.name = string(o["name"]); p.at = millis(o["at"]) ?? Date()
            p.cost = number(o["cost"]) ?? 0
            for it in (o["items"] as? [[String: Any]]) ?? [] {
                p.items.append(PrintItem(spoolID: map(it["spoolId"]), grams: number(it["g"]) ?? 0,
                                         label: string(it["label"]), hex: string(it["hex"], default: "#888888")))
            }
            snap.prints.append(p)
        }
        for o in (root["wishlist"] as? [[String: Any]]) ?? [] {
            var w = WishItem()
            w.id = map(o["id"]); w.color = string(o["color"]); w.hex = string(o["hex"], default: "#888888")
            w.material = string(o["material"], default: "Any"); w.brand = string(o["brand"])
            w.project = string(o["project"]); w.notes = string(o["notes"])
            w.createdAt = millis(o["createdAt"]) ?? Date()
            snap.wishlist.append(w)
        }
        return snap
    }

    private static func number(_ v: Any?) -> Double? {
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s.replacingOccurrences(of: ",", with: ".")) }
        return nil
    }
    private static func string(_ v: Any?, default d: String = "") -> String {
        let s = (v as? String) ?? (v as? NSNumber).map { "\($0)" } ?? ""
        return s.isEmpty ? d : s
    }
    private static func millis(_ v: Any?) -> Date? { number(v).map { Date(timeIntervalSince1970: $0 / 1000) } }
    private static func date(_ v: Any?) -> Date? {
        guard let s = v as? String, !s.isEmpty else { return nil }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        return f.date(from: s)
    }
}
