import SwiftUI

/// A spool seen from the side, as it sits on a wall rack. The colored body's height
/// is the real wound diameter, so a nearly empty spool shows mostly bare hub.
struct SpoolSlab: View {
    let spool: Spool
    var low = false
    var showGrams = false

    static let width: CGFloat = 26
    static let gap: CGFloat = 4
    static let height: CGFloat = 112
    static var slot: CGFloat { width + gap }

    var body: some View {
        let h = Self.height
        let core = 0.36
        let bodyH = h * windRadius(fraction: spool.fraction, core: core)
        let hubH = h * core
        VStack(spacing: 3) {
            ZStack {
                // flange silhouette
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.primary.opacity(0.07))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.primary.opacity(0.18), lineWidth: 0.6))
                    .frame(width: Self.width, height: h)
                // hub
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(white: 0.55))
                    .frame(width: Self.width - 6, height: hubH)
                // wound filament
                if spool.remainingG > 0 {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(filamentStyle(spool))
                        .overlay(shading)
                        .frame(width: Self.width - 6, height: bodyH)
                }
                // flange edges
                HStack {
                    Capsule().fill(Color(white: 0.2).opacity(0.85)).frame(width: 2.5, height: h)
                    Spacer()
                    Capsule().fill(Color(white: 0.2).opacity(0.85)).frame(width: 2.5, height: h)
                }.frame(width: Self.width)
                if low {
                    Circle().fill(.red).frame(width: 7, height: 7)
                        .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1))
                        .offset(y: -h / 2 + 7)
                }
            }
            .frame(width: Self.width, height: h)
            if showGrams {
                Text("\(Int(spool.remainingG.rounded()))")
                    .font(.system(size: 8, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(width: Self.slot)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .frame(width: Self.slot)
        .accessibilityElement()
        .accessibilityLabel("\(spool.color) \(spool.title)")
        .accessibilityValue("\(Int(spool.remainingG)) grams left")
    }

    /// Soft cylinder shading: highlight in the middle, darker at the top and bottom edges.
    private var shading: some View {
        LinearGradient(stops: [
            .init(color: .black.opacity(0.35), location: 0),
            .init(color: .white.opacity(0.28), location: 0.3),
            .init(color: .clear, location: 0.55),
            .init(color: .black.opacity(0.4), location: 1),
        ], startPoint: .top, endPoint: .bottom)
        .clipShape(RoundedRectangle(cornerRadius: 2))
    }
}

/// Front view of a spool: flange ring, wound filament sized to what's left, and the hub hole.
struct SpoolDisc: View {
    let spool: Spool
    var size: CGFloat = 150

    var body: some View {
        let core = 0.36
        let wound = windRadius(fraction: spool.fraction, core: core)
        ZStack {
            Circle().fill(Color.primary.opacity(0.08))
            Circle().stroke(Color.primary.opacity(0.25), lineWidth: 2)
            if spool.remainingG > 0 {
                Circle().fill(filamentStyle(spool))
                    .overlay(Circle().fill(RadialGradient(colors: [.clear, .black.opacity(0.25)], center: .center, startRadius: size * core * 0.5, endRadius: size * wound * 0.5)))
                    .frame(width: size * wound, height: size * wound)
            }
            Circle().fill(Color(white: 0.5)).frame(width: size * core, height: size * core)
            Circle().fill(Color(.systemBackground)).frame(width: size * core * 0.55, height: size * core * 0.55)
        }
        .frame(width: size, height: size)
    }
}

/// The metal rod a row of spools hangs on, with wall brackets.
struct RackRod: View {
    var body: some View {
        ZStack {
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.45)], startPoint: .top, endPoint: .bottom))
                .frame(height: 6)
                .shadow(color: .black.opacity(0.3), radius: 3, y: 3)
        }
    }
}
