import Foundation

/// What the empty spool is made of. Used to suggest a tare weight when weighing.
/// Figures are typical community-reported values, not manufacturer specs.
enum SpoolType: String, Codable, CaseIterable, Identifiable {
    case plastic, bambuPlastic, prusament, cardboard, refillCore, custom
    var id: String { rawValue }

    var label: String {
        switch self {
        case .plastic: return "Plastic spool (1 kg)"
        case .bambuPlastic: return "Bambu Lab plastic spool"
        case .prusament: return "Prusament spool"
        case .cardboard: return "Cardboard spool"
        case .refillCore: return "Refill (cardboard core only)"
        case .custom: return "Custom"
        }
    }
    /// Typical empty weight in grams.
    var typicalEmptyG: Double {
        switch self {
        case .plastic: return 230
        case .bambuPlastic: return 250
        case .prusament: return 195
        case .cardboard: return 150
        case .refillCore: return 40
        case .custom: return 0
        }
    }
    var rangeNote: String {
        switch self {
        case .plastic: return "Most 1 kg plastic spools weigh 190–250 g."
        case .bambuPlastic: return "Bambu's clear plastic spool is about 250 g."
        case .prusament: return "A Prusament 1 kg spool is roughly 190–200 g."
        case .cardboard: return "Cardboard spools are usually 130–180 g."
        case .refillCore: return "Just the cardboard core: about 40 g."
        case .custom: return "Weigh your empty spool and enter it."
        }
    }
}

struct Spool: Identifiable, Codable, Hashable {
    var id = UUID()
    var brand = ""
    var line = ""
    var material = "PLA"
    var color = ""
    var hex = "#888888"
    var colorFamily = "auto"
    var sizeG: Double = 1000
    var price: Double? = nil
    var remainingG: Double = 1000
    var spoolType: SpoolType = .plastic
    /// Exact empty-spool weight if the user has measured it.
    var emptyG: Double? = nil
    var location = ""
    var purchaseDate: Date? = nil
    var notes = ""
    var drying = ""
    var nozzleTemp = ""
    var bedTemp = ""
    var amsSlot: String? = nil
    var tagWritten = false
    var createdAt = Date()
    var updatedAt = Date()
    var lastUsedAt: Date? = nil

    var title: String {
        let t = [brand, line].filter { !$0.isEmpty }.joined(separator: " ")
        return t.isEmpty ? "Unnamed spool" : t
    }
    var fraction: Double { min(1, max(0, remainingG / max(sizeG, 1))) }
    var pricePerGram: Double { guard let p = price else { return 0 }; return p / max(sizeG, 1) }
    var tareG: Double { emptyG ?? spoolType.typicalEmptyG }
}

struct PrintItem: Codable, Hashable {
    var spoolID: UUID
    var grams: Double
    var label: String
    var hex: String
}

struct PrintEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var at = Date()
    var name = ""
    var items: [PrintItem] = []
    var cost: Double = 0
}

struct WishItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var color = ""
    var hex = "#888888"
    var material = "Any"
    var brand = ""
    var project = ""
    var notes = ""
    var createdAt = Date()
}

struct Settings: Codable, Hashable {
    var lowThresholdG: Double = 150
    var amsUnits = 1
    var showGrams = false
}

/// Everything persisted to disk (and exported as a backup).
struct Snapshot: Codable {
    var app = "spoolrack"
    var version = 1
    var settings = Settings()
    var spools: [Spool] = []
    var prints: [PrintEntry] = []
    var wishlist: [WishItem] = []
}

enum Grams {
    /// Remaining filament from a scale reading of the whole spool.
    static func remaining(scale: Double, tare: Double, size: Double? = nil) -> Double {
        let r = max(0, scale - tare)
        if let size { return min(r, size) }
        return r
    }
    static func format(_ g: Double) -> String {
        if g >= 10_000 { return String(format: "%.1f kg", g / 1000) }
        let rounded = (g * 10).rounded() / 10
        return rounded == rounded.rounded() ? "\(Int(rounded)) g" : String(format: "%.1f g", rounded)
    }
}
