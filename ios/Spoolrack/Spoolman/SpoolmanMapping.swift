import Foundation

/// Converts between Spoolrack spools and Spoolman's vendor / filament / spool records.
/// Field names follow Spoolman's REST API v1 (`color_hex` has no leading "#").
enum SpoolmanMapping {
    static let densities: [String: Double] = [
        "PLA": 1.24, "PLA+": 1.24, "PLA Pro": 1.24, "PLA Silk": 1.24, "PLA Matte": 1.24, "PETG": 1.27, "ABS": 1.04, "ASA": 1.07,
        "TPU": 1.21, "PC": 1.20, "Nylon": 1.14, "PVA": 1.23, "HIPS": 1.04, "CF Composite": 1.30,
    ]

    static func vendorName(_ s: Spool) -> String { s.brand.isEmpty ? "Unknown" : s.brand }
    static func filamentName(_ s: Spool) -> String {
        let n = [s.line, s.color].filter { !$0.isEmpty }.joined(separator: " ")
        return n.isEmpty ? s.material : n
    }
    static func hexNoHash(_ hex: String) -> String { hex.replacingOccurrences(of: "#", with: "").uppercased() }

    static func filamentBody(_ s: Spool, vendorID: Int) -> [String: Any] {
        var b: [String: Any] = [
            "name": filamentName(s), "vendor_id": vendorID, "material": s.material,
            "density": densities[s.material] ?? 1.24, "diameter": 1.75, "weight": s.sizeG,
            "color_hex": hexNoHash(s.hex), "spool_weight": s.tareG,
        ]
        if let p = s.price { b["price"] = p }
        if let n = Int(s.nozzleTemp) { b["settings_extruder_temp"] = n }
        if let n = Int(s.bedTemp) { b["settings_bed_temp"] = n }
        return b
    }

    static func spoolBody(_ s: Spool, filamentID: Int) -> [String: Any] {
        var b: [String: Any] = ["filament_id": filamentID, "remaining_weight": s.remainingG, "archived": s.retiredAt != nil]
        if let p = s.price { b["price"] = p }
        if !s.location.isEmpty { b["location"] = s.location }
        if !s.notes.isEmpty { b["comment"] = s.notes }
        return b
    }

    /// Fields that change as a spool is used; sent when the spool already exists on the server.
    static func spoolUpdateBody(_ s: Spool) -> [String: Any] {
        var b: [String: Any] = ["remaining_weight": s.remainingG, "archived": s.retiredAt != nil]
        if !s.location.isEmpty { b["location"] = s.location }
        return b
    }

    /// A local spool from a Spoolman spool record.
    static func spool(from r: [String: Any], now: Date = Date()) -> Spool? {
        guard let id = r["id"] as? Int, let f = r["filament"] as? [String: Any] else { return nil }
        var s = Spool()
        s.spoolmanID = id
        s.brand = (f["vendor"] as? [String: Any])?["name"] as? String ?? ""
        s.color = f["name"] as? String ?? ""
        s.material = (f["material"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "PLA"
        if let h = f["color_hex"] as? String, !h.isEmpty { s.hex = "#" + h.replacingOccurrences(of: "#", with: "") }
        let size = number(r["initial_weight"]) ?? number(f["weight"]) ?? 1000
        s.sizeG = size
        s.remainingG = max(0, number(r["remaining_weight"]) ?? (size - (number(r["used_weight"]) ?? 0)))
        s.price = number(r["price"]) ?? number(f["price"])
        if let w = number(r["spool_weight"]) ?? number(f["spool_weight"]), w > 0 { s.emptyG = w; s.spoolType = .custom }
        s.location = r["location"] as? String ?? ""
        s.notes = r["comment"] as? String ?? ""
        if let t = number(f["settings_extruder_temp"]) { s.nozzleTemp = String(Int(t)) }
        if let t = number(f["settings_bed_temp"]) { s.bedTemp = String(Int(t)) }
        s.createdAt = date(r["registered"]) ?? now
        s.updatedAt = date(r["last_used"]) ?? s.createdAt
        s.lastUsedAt = date(r["last_used"])
        if (r["archived"] as? Bool) == true { s.retiredAt = s.updatedAt }
        return s
    }

    static func number(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }

    static func date(_ v: Any?) -> Date? {
        guard let s = v as? String else { return nil }
        let a = ISO8601DateFormatter(); a.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = a.date(from: s) { return d }
        let b = ISO8601DateFormatter(); b.formatOptions = [.withInternetDateTime]
        if let d = b.date(from: s) { return d }
        // Spoolman can send UTC times without a zone suffix.
        let c = ISO8601DateFormatter(); c.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return c.date(from: s + "Z") ?? b.date(from: s + "Z")
    }

    /// Does an existing Spoolman filament describe the same product as this local spool?
    static func matches(filament f: [String: Any], spool s: Spool) -> Bool {
        let vendor = ((f["vendor"] as? [String: Any])?["name"] as? String ?? "").lowercased()
        let name = (f["name"] as? String ?? "").lowercased()
        let material = (f["material"] as? String ?? "").lowercased()
        let hex = (f["color_hex"] as? String ?? "").replacingOccurrences(of: "#", with: "").uppercased()
        return vendor == vendorName(s).lowercased() && name == filamentName(s).lowercased()
            && material == s.material.lowercased() && hex == hexNoHash(s.hex)
    }
}
