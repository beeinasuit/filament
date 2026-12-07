import Foundation

struct SpoolmanReport: Equatable {
    var imported = 0, created = 0, pulled = 0, pushed = 0
    var summary: String {
        let parts = [imported > 0 ? "\(imported) imported" : nil, created > 0 ? "\(created) added to Spoolman" : nil,
                     pulled > 0 ? "\(pulled) updated here" : nil, pushed > 0 ? "\(pushed) updated in Spoolman" : nil].compactMap { $0 }
        return parts.isEmpty ? "Already in sync" : parts.joined(separator: ", ")
    }
}

/// Two-way sync with a Spoolman server.
/// - Spools only on the server are imported; spools only here are created there.
/// - For linked spools the most recently changed side wins (remaining grams, archived, location).
/// - Spoolman's "archived" maps to Spoolrack's graveyard.
@MainActor
enum SpoolmanSync {
    static func run(store: Store, address: String) async throws -> SpoolmanReport {
        let client = try SpoolmanClient(address: address)
        var report = SpoolmanReport()

        var vendors = try await client.get("/vendor") as? [[String: Any]] ?? []
        var filaments = try await client.get("/filament") as? [[String: Any]] ?? []
        let remote = try await client.get("/spool", query: ["allow_archived": "true"]) as? [[String: Any]] ?? []

        var remoteByID: [Int: [String: Any]] = [:]
        for r in remote { if let id = r["id"] as? Int { remoteByID[id] = r } }

        // 1) Remote → here
        for r in remote {
            guard let id = r["id"] as? Int, let incoming = SpoolmanMapping.spool(from: r) else { continue }
            if let i = store.spools.firstIndex(where: { $0.spoolmanID == id }) {
                let local = store.spools[i]
                let remoteStamp = SpoolmanMapping.date(r["last_used"]) ?? incoming.createdAt
                if remoteStamp > local.updatedAt, abs(local.remainingG - incoming.remainingG) > 0.05 || (local.retiredAt != nil) != (incoming.retiredAt != nil) {
                    var u = local
                    u.remainingG = incoming.remainingG
                    u.retiredAt = incoming.retiredAt
                    u.updatedAt = remoteStamp
                    store.spools[i] = u
                    report.pulled += 1
                }
            } else {
                store.spools.append(incoming)
                report.imported += 1
            }
        }

        // 2) Here → remote
        for i in store.spools.indices {
            let s = store.spools[i]
            if let id = s.spoolmanID, let r = remoteByID[id] {
                let remoteStamp = SpoolmanMapping.date(r["last_used"]) ?? .distantPast
                let remoteRemaining = SpoolmanMapping.number(r["remaining_weight"]) ?? -1
                let remoteArchived = (r["archived"] as? Bool) ?? false
                let differs = abs(remoteRemaining - s.remainingG) > 0.05 || remoteArchived != (s.retiredAt != nil)
                if differs && s.updatedAt > remoteStamp {
                    try await client.send("PATCH", "/spool/\(id)", body: SpoolmanMapping.spoolUpdateBody(s))
                    report.pushed += 1
                }
            } else if s.spoolmanID == nil {
                let vendorID = try await vendorID(for: s, client: client, vendors: &vendors)
                let filamentID = try await filamentID(for: s, vendorID: vendorID, client: client, filaments: &filaments)
                let made = try await client.send("POST", "/spool", body: SpoolmanMapping.spoolBody(s, filamentID: filamentID))
                if let newID = made["id"] as? Int { store.spools[i].spoolmanID = newID; report.created += 1 }
            }
        }
        store.save()
        return report
    }

    private static func vendorID(for s: Spool, client: SpoolmanClient, vendors: inout [[String: Any]]) async throws -> Int {
        let name = SpoolmanMapping.vendorName(s)
        if let v = vendors.first(where: { ($0["name"] as? String ?? "").lowercased() == name.lowercased() }), let id = v["id"] as? Int { return id }
        let made = try await client.send("POST", "/vendor", body: ["name": name])
        vendors.append(made)
        return made["id"] as? Int ?? 0
    }

    private static func filamentID(for s: Spool, vendorID: Int, client: SpoolmanClient, filaments: inout [[String: Any]]) async throws -> Int {
        if let f = filaments.first(where: { SpoolmanMapping.matches(filament: $0, spool: s) }), let id = f["id"] as? Int { return id }
        let made = try await client.send("POST", "/filament", body: SpoolmanMapping.filamentBody(s, vendorID: vendorID))
        filaments.append(made)
        return made["id"] as? Int ?? 0
    }
}
