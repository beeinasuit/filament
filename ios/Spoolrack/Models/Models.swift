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

/// A named print this spool was used in. Stored on the spool so it's still there when the spool retires.
struct SpoolJob: Identifiable, Codable, Hashable {
    var id: UUID          // the PrintEntry it came from
    var name: String
    var at: Date
    var grams: Double
}

/// How long retired spools stay in the graveyard.
enum Retention: String, Codable, CaseIterable, Identifiable {
    case forever, year, sixMonths, threeMonths, none
    var id: String { rawValue }
    var label: String {
        switch self {
        case .forever: return "Forever"
        case .year: return "1 year"
        case .sixMonths: return "6 months"
        case .threeMonths: return "3 months"
        case .none: return "Don't keep"
        }
    }
    /// Retired before this date means expired. nil: nothing expires.
    func cutoff(from now: Date = Date()) -> Date? {
        let cal = Calendar.current
        switch self {
        case .forever: return nil
        case .year: return cal.date(byAdding: .year, value: -1, to: now)
        case .sixMonths: return cal.date(byAdding: .month, value: -6, to: now)
        case .threeMonths: return cal.date(byAdding: .month, value: -3, to: now)
        case .none: return .distantFuture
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
    /// Set when the spool is finished and moved to the graveyard.
    var retiredAt: Date? = nil
    /// Named prints made with this spool. Optional so older saved data still decodes.
    var jobs: [SpoolJob]? = nil
    /// Id of the matching spool in a Spoolman server, once synced.
    var spoolmanID: Int? = nil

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
    /// How long the print took (or the slicer's estimate), when known.
    var seconds: Int?
}

/// A filament line carried from an imported file into a running print.
struct ActiveItem: Codable, Hashable { var spoolID: UUID; var grams: Double }

/// A print the user has started in the app and not yet finished. Lives on this device only.
struct ActivePrint: Codable, Hashable {
    var id = UUID()
    var name = ""
    var startedAt = Date()
    var estimatedSeconds: Int?
    var items: [ActiveItem] = []

    /// When the slicer's estimate runs out. nil when there's no estimate.
    var endsAt: Date? { estimatedSeconds.flatMap { $0 > 0 ? startedAt.addingTimeInterval(TimeInterval($0)) : nil } }
    /// The timer stops once the estimated print time is up.
    func isDone(at now: Date = Date()) -> Bool { endsAt.map { now >= $0 } ?? false }
    /// Seconds on the timer: time since start, stopped at the estimate.
    func elapsed(at now: Date = Date()) -> Int {
        let s = max(0, Int(now.timeIntervalSince(startedAt)))
        guard let est = estimatedSeconds, est > 0 else { return s }
        return min(s, est)
    }
}

enum PrintTime {
    /// "1:05:09" or "5:09".
    static func string(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
    /// "1 h 5 min" or "12 min".
    static func words(_ seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60
        return h > 0 ? "\(h) h \(m) min" : "\(max(m, seconds > 0 ? 1 : 0)) min"
    }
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

/// Which spool the user owns / likes to see. Drives the rack artwork and the app icon.
enum SpoolStyle: String, Codable, CaseIterable, Identifiable {
    case white, black, cardboard
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    /// Name of the alternate app icon set; nil is the primary (white) icon.
    var alternateIconName: String? {
        switch self {
        case .white: return nil
        case .black: return "AppIconBlack"
        case .cardboard: return "AppIconCardboard"
        }
    }
}

extension Spool {
    /// Every word in the query must appear somewhere in the spool's brand, line, color, type, location or notes.
    func matches(search query: String) -> Bool {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let hay = [brand, line, color, material, location, notes].joined(separator: " ").lowercased()
        return words.allSatisfy { hay.contains($0) }
    }
}

/// Which app icon to show: the one matching the spool style, or the hamster.
enum AppIconChoice: String, Codable, CaseIterable, Identifiable {
    case spool, hamster
    var id: String { rawValue }
    var label: String { self == .spool ? "Match spool" : "Hamster" }
}

/// How the rack is split into separate racks.
enum RackGroup: String, Codable, CaseIterable, Identifiable {
    case single = "Single", color = "Color", type = "Type", brand = "Brand"
    var id: String { rawValue }
}

struct Settings: Codable, Hashable {
    var lowThresholdG: Double = 150
    var amsUnits = 1
    /// When spools are loaded in the AMS, the print screens offer only those.
    var amsOnlyForPrints = true
    var showGrams = false
    var spoolStyle: SpoolStyle = .white
    var appIcon: AppIconChoice = .spool
    var rackGroup: RackGroup = .single
    var graveyardRetention: Retention = .forever

    init() {}

    /// Name of the alternate icon set to use (nil is the primary icon).
    var iconName: String? { appIcon == .hamster ? "AppIconHamster" : spoolStyle.alternateIconName }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lowThresholdG = try c.decodeIfPresent(Double.self, forKey: .lowThresholdG) ?? 150
        amsUnits = try c.decodeIfPresent(Int.self, forKey: .amsUnits) ?? 1
        amsOnlyForPrints = try c.decodeIfPresent(Bool.self, forKey: .amsOnlyForPrints) ?? true
        showGrams = try c.decodeIfPresent(Bool.self, forKey: .showGrams) ?? false
        spoolStyle = try c.decodeIfPresent(SpoolStyle.self, forKey: .spoolStyle) ?? .white
        appIcon = try c.decodeIfPresent(AppIconChoice.self, forKey: .appIcon) ?? .spool
        rackGroup = try c.decodeIfPresent(RackGroup.self, forKey: .rackGroup) ?? .single
        graveyardRetention = try c.decodeIfPresent(Retention.self, forKey: .graveyardRetention) ?? .forever
    }
}

/// A favorite combination of filters, rack grouping and sort.
struct SavedView: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var material: String? = nil
    var brand: String? = nil
    var colorFamily: ColorFamily? = nil
    var lowOnly = false
    var group: RackGroup = .single
    var sort: RackSort = .rainbow

    /// True when the given live state is exactly this view.
    func matches(material: String?, brand: String?, colorFamily: ColorFamily?, lowOnly: Bool, group: RackGroup, sort: RackSort) -> Bool {
        self.material == material && self.brand == brand && self.colorFamily == colorFamily
            && self.lowOnly == lowOnly && self.group == group && self.sort == sort
    }

    /// A readable default name such as "PETG · Blue · by brand".
    static func suggestedName(material: String?, brand: String?, colorFamily: ColorFamily?, lowOnly: Bool, group: RackGroup) -> String {
        var parts = [material, brand, colorFamily?.rawValue].compactMap { $0 }
        if lowOnly { parts.append("Low stock") }
        if group != .single { parts.append("by \(group.rawValue.lowercased())") }
        return parts.isEmpty ? "My view" : parts.joined(separator: " · ")
    }
}

struct Tombstone: Codable, Hashable { var id: UUID; var at: Date }

/// Everything persisted to disk (and exported as a backup).
struct Snapshot: Codable {
    var app = "spoolrack"
    var version = 1
    var settings = Settings()
    var spools: [Spool] = []
    var prints: [PrintEntry] = []
    var wishlist: [WishItem] = []
    var savedViews: [SavedView] = []
    /// Deleted items, so a deletion on one device isn't undone by another during iCloud sync.
    var tombstones: [Tombstone] = []
    /// When this snapshot was last changed by the user. Newest snapshot wins for settings.
    var savedAt = Date.distantPast

    init(settings: Settings = Settings()) { self.settings = settings }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        app = try c.decodeIfPresent(String.self, forKey: .app) ?? "spoolrack"
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        settings = try c.decodeIfPresent(Settings.self, forKey: .settings) ?? Settings()
        spools = try c.decodeIfPresent([Spool].self, forKey: .spools) ?? []
        prints = try c.decodeIfPresent([PrintEntry].self, forKey: .prints) ?? []
        wishlist = try c.decodeIfPresent([WishItem].self, forKey: .wishlist) ?? []
        savedViews = try c.decodeIfPresent([SavedView].self, forKey: .savedViews) ?? []
        tombstones = try c.decodeIfPresent([Tombstone].self, forKey: .tombstones) ?? []
        savedAt = try c.decodeIfPresent(Date.self, forKey: .savedAt) ?? .distantPast
    }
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
