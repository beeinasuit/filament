import Foundation

struct RackSection: Identifiable {
    let title: String
    let spools: [Spool]
    var id: String { title }
}

enum RackGrouping {
    static let materialOrder = ["PLA", "PLA+", "PLA Pro", "PLA Silk", "PLA Matte", "PETG", "ABS", "ASA", "TPU", "PC", "Nylon", "PVA", "HIPS", "CF Composite", "Other"]

    /// Splits spools into separate racks. Spools inside each rack keep the order of `sort`.
    static func sections(_ spools: [Spool], by group: RackGroup, sort: RackSort) -> [RackSection] {
        let sorted = sort.sorted(spools)
        switch group {
        case .single:
            return [RackSection(title: "", spools: sorted)]
        case .color:
            let d = Dictionary(grouping: sorted, by: { ColorFamily.of($0) })
            return d.keys.sorted { $0.order < $1.order }.map { RackSection(title: $0.rawValue, spools: d[$0]!) }
        case .brand:
            let d = Dictionary(grouping: sorted, by: { $0.brand.isEmpty ? "No brand" : $0.brand })
            return d.keys.sorted { a, b in
                if a == "No brand" { return false }
                if b == "No brand" { return true }
                return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
            }.map { RackSection(title: $0, spools: d[$0]!) }
        case .type:
            let d = Dictionary(grouping: sorted, by: { $0.material.isEmpty ? "Other" : $0.material })
            func rank(_ m: String) -> Int { materialOrder.firstIndex(of: m) ?? materialOrder.count }
            return d.keys.sorted { (rank($0), $0) < (rank($1), $1) }.map { RackSection(title: $0, spools: d[$0]!) }
        }
    }
}
