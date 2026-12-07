import Foundation

/// Merges two copies of the library (this device and iCloud) without losing either side's changes.
/// Spools: newest `updatedAt` wins. Deletions are remembered as tombstones. Everything else is a union.
enum SnapshotMerge {
    static func merge(_ local: Snapshot, _ remote: Snapshot) -> Snapshot {
        var out = local
        var tomb: [UUID: Date] = [:]
        for t in local.tombstones + remote.tombstones { tomb[t.id] = max(tomb[t.id] ?? .distantPast, t.at) }
        // Forget tombstones after a year so the list can't grow forever.
        let keepAfter = Calendar.current.date(byAdding: .year, value: -1, to: Date()) ?? .distantPast
        out.tombstones = tomb.filter { $0.value > keepAfter }.map { Tombstone(id: $0.key, at: $0.value) }.sorted { $0.id.uuidString < $1.id.uuidString }

        var spools: [UUID: Spool] = [:]
        for s in local.spools { spools[s.id] = s }
        for s in remote.spools {
            if let mine = spools[s.id], mine.updatedAt >= s.updatedAt { continue }
            spools[s.id] = s
        }
        // A deletion wins unless the spool was edited after it was deleted.
        out.spools = spools.values.filter { s in (tomb[s.id]).map { $0 < s.updatedAt } ?? true }.sorted { $0.id.uuidString < $1.id.uuidString }

        out.prints = union(local.prints, remote.prints, tomb)
        out.wishlist = union(local.wishlist, remote.wishlist, tomb)
        out.savedViews = union(local.savedViews, remote.savedViews, tomb)
        out.settings = remote.savedAt > local.savedAt ? remote.settings : local.settings
        out.savedAt = max(local.savedAt, remote.savedAt)
        return out
    }

    private static func union<T: Identifiable>(_ a: [T], _ b: [T], _ tomb: [UUID: Date]) -> [T] where T.ID == UUID {
        var d: [UUID: T] = [:]
        for x in b { d[x.id] = x }
        for x in a { d[x.id] = x }          // this device wins ties
        return d.values.filter { tomb[$0.id] == nil }.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    /// Same content, ignoring order and the save timestamp. Used to avoid sync ping-pong.
    static func sameContent(_ a: Snapshot, _ b: Snapshot) -> Bool {
        func norm(_ s: Snapshot) -> Data? {
            var s = s; s.savedAt = .distantPast
            s.spools.sort { $0.id.uuidString < $1.id.uuidString }
            s.prints.sort { $0.id.uuidString < $1.id.uuidString }
            s.wishlist.sort { $0.id.uuidString < $1.id.uuidString }
            s.savedViews.sort { $0.id.uuidString < $1.id.uuidString }
            s.tombstones.sort { $0.id.uuidString < $1.id.uuidString }
            return try? Store.encoder.encode(s)
        }
        return norm(a) == norm(b)
    }
}
