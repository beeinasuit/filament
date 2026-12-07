import Foundation

/// Color groups, declared in rack order: the rainbow first, then neutrals.
enum ColorFamily: String, CaseIterable, Codable, Identifiable {
    case red = "Red", orange = "Orange", yellow = "Yellow", green = "Green", blue = "Blue"
    case purple = "Purple", pink = "Pink", white = "White", gray = "Gray", black = "Black"
    case brown = "Beige/Brown", clear = "Clear", multi = "Multi"
    var id: String { rawValue }
    var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    var swatchHex: String {
        switch self {
        case .red: return "#d93a3a"; case .orange: return "#f08a24"; case .yellow: return "#f2cc2e"
        case .green: return "#2f9e55"; case .blue: return "#2f6fe0"; case .purple: return "#8b5cf6"
        case .pink: return "#ec6fb0"; case .white: return "#f4f4f1"; case .gray: return "#8a8f98"
        case .black: return "#1b1b1d"; case .brown: return "#a7845a"; case .clear: return "#dfe9ee"
        case .multi: return "#ff5a5a"
        }
    }

    private static let hints: [(String, ColorFamily)] = [
        ("rainbow|gradient|multi|celestial|tri[- ]?colou?r|dual[- ]?colou?r|galaxy|aurora", .multi),
        ("clear|transparent|translucent|natural", .clear),
        ("beige|tan\\b|wood|brown|bronze|coffee|chocolate|khaki|sand|caramel", .brown),
        ("white|ivory|bone|snow", .white),
        ("black|onyx|charcoal|midnight", .black),
        ("gr[ae]y|silver|ash|slate|titan", .gray),
        ("pink|magenta|rose|fuchsia|sakura", .pink),
        ("purple|violet|lavender|lilac|plum", .purple),
        ("blue|navy|cyan|teal|turquoise|sky|cobalt|aqua", .blue),
        ("green|lime|olive|mint|emerald|jade", .green),
        ("yellow|gold|lemon|mustard", .yellow),
        ("orange|copper|amber|peach", .orange),
        ("red|crimson|scarlet|maroon|burgundy", .red),
    ]

    static func of(_ s: Spool) -> ColorFamily {
        if s.colorFamily != "auto", let f = ColorFamily(rawValue: s.colorFamily) { return f }
        let name = "\(s.color) \(s.line)".lowercased()
        for (pattern, fam) in hints where name.range(of: pattern, options: .regularExpression) != nil { return fam }
        return fromHex(s.hex)
    }

    static func fromHex(_ hex: String) -> ColorFamily {
        guard let (_, _, l, h, sat) = hsl(hex) else { return .gray }
        if l > 0.88 && sat < 0.35 { return .white }
        if l < 0.14 { return .black }
        if sat < 0.15 { return l > 0.75 ? .white : .gray }
        if h < 15 || h >= 345 { return l < 0.3 ? .brown : .red }
        if h < 45 { return (l < 0.45 || sat < 0.45) ? .brown : .orange }
        if h < 65 { return l < 0.35 ? .brown : .yellow }
        if h < 165 { return .green }
        if h < 255 { return .blue }
        if h < 290 { return .purple }
        return .pink
    }

    /// Red, green, blue as 0...255, or nil for a malformed hex.
    static func rgb(_ hex: String) -> (Double, Double, Double)? {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let n = UInt32(s, radix: 16) else { return nil }
        return (Double((n >> 16) & 255), Double((n >> 8) & 255), Double(n & 255))
    }

    /// Returns (r, g, lightness, hue°, saturation); r and g are 0...1; returned as (r, g, lightness, hue°, saturation) for sorting/grouping.
    static func hsl(_ hex: String) -> (Double, Double, Double, Double, Double)? {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let n = UInt32(s, radix: 16) else { return nil }
        let r = Double((n >> 16) & 255) / 255, g = Double((n >> 8) & 255) / 255, b = Double(n & 255) / 255
        let mx = max(r, g, b), mn = min(r, g, b), l = (mx + mn) / 2, d = mx - mn
        let sat = d == 0 ? 0 : d / (1 - abs(2 * l - 1))
        var h = 0.0
        if d != 0 {
            if mx == r { h = 60 * (((g - b) / d).truncatingRemainder(dividingBy: 6)) }
            else if mx == g { h = 60 * ((b - r) / d + 2) }
            else { h = 60 * ((r - g) / d + 4) }
        }
        if h < 0 { h += 360 }
        return (r, g, l, h, sat)
    }
}

enum RackSort: String, Codable, CaseIterable, Identifiable {
    case rainbow = "Rainbow", leastLeft = "Least left", mostLeft = "Most left", brand = "Brand", material = "Type", recent = "Recently added"
    var id: String { rawValue }

    func sorted(_ list: [Spool]) -> [Spool] {
        switch self {
        case .rainbow:
            return list.sorted {
                let a = ColorFamily.of($0), b = ColorFamily.of($1)
                if a != b { return a.order < b.order }
                let la = ColorFamily.hsl($0.hex), lb = ColorFamily.hsl($1.hex)
                if a == .white || a == .gray || a == .black || a == .brown { return (la?.2 ?? 0) > (lb?.2 ?? 0) }
                return (la?.3 ?? 0) < (lb?.3 ?? 0)
            }
        case .leastLeft: return list.sorted { $0.remainingG < $1.remainingG }
        case .mostLeft: return list.sorted { $0.remainingG > $1.remainingG }
        case .brand: return list.sorted { ($0.title, $0.color) < ($1.title, $1.color) }
        case .material: return list.sorted { ($0.material, $0.color) < ($1.material, $1.color) }
        case .recent: return list.sorted { $0.createdAt > $1.createdAt }
        }
    }
}
