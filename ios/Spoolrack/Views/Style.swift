import SwiftUI

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        let n = UInt32(s, radix: 16) ?? 0x888888
        self.init(.sRGB, red: Double((n >> 16) & 255) / 255, green: Double((n >> 8) & 255) / 255, blue: Double(n & 255) / 255, opacity: 1)
    }
    var hexString: String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02x%02x%02x", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }
}

extension SpoolStyle {
    var face: Color {
        switch self {
        case .white: return Color(white: 0.96)
        case .black: return Color(white: 0.14)
        case .cardboard: return Color(red: 0.80, green: 0.63, blue: 0.43)
        }
    }
    var edge: Color {
        switch self {
        case .white: return Color(white: 0.80)
        case .black: return Color(white: 0.06)
        case .cardboard: return Color(red: 0.62, green: 0.45, blue: 0.28)
        }
    }
    var hub: Color {
        switch self {
        case .white: return Color(white: 0.78)
        case .black: return Color(white: 0.22)
        case .cardboard: return Color(red: 0.68, green: 0.50, blue: 0.32)
        }
    }
}

enum Palette {
    static let rainbow: [Color] = ["#ff5a5a", "#ffbe46", "#f2e94e", "#5ad278", "#5096ff", "#aa6eff"].map { Color(hex: $0) }
}

/// Fill used for a spool's filament: its own color, or a rainbow for multicolor.
func filamentStyle(_ s: Spool) -> AnyShapeStyle {
    if ColorFamily.of(s) == .multi && (s.colorFamily == "auto" || s.colorFamily == ColorFamily.multi.rawValue) {
        return AnyShapeStyle(LinearGradient(colors: Palette.rainbow, startPoint: .top, endPoint: .bottom))
    }
    return AnyShapeStyle(Color(hex: s.hex))
}

/// Radius (0...1 of the flange radius) of the wound filament for a given fraction left.
/// Filament is wound area, so radius grows with the square root of the amount.
func windRadius(fraction f: Double, core: Double = 0.36) -> Double {
    sqrt(core * core + f * (1 - core * core))
}
