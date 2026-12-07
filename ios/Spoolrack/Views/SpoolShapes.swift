import SwiftUI

/// A spool seen from the side, as it sits on a wall rack. The colored body's height
/// is the real wound diameter, so a nearly empty spool shows mostly bare hub.
struct SpoolSlab: View {
    @Environment(Store.self) private var store
    let spool: Spool
    var low = false
    var showGrams = false

    /// Every rack row holds exactly this many spools; the width of each is derived from the screen.
    static let perRow = 10
    static let gap: CGFloat = 2
    static let height: CGFloat = 112
    /// Horizontal space one spool occupies, including the gap beside it.
    var slot: CGFloat = 35
    private var width: CGFloat { slot - Self.gap }

    var body: some View {
        let h = Self.height
        let core = 0.36
        let bodyH = h * windRadius(fraction: spool.fraction, core: core)
        let hubH = h * core
        let style = store.settings.spoolStyle
        VStack(spacing: 3) {
            ZStack {
                // flange silhouette
                RoundedRectangle(cornerRadius: 4)
                    .fill(style.face.opacity(style == .black ? 0.10 : 0.22))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.primary.opacity(0.18), lineWidth: 0.6))
                    .frame(width: width, height: h)
                // hub
                RoundedRectangle(cornerRadius: 2)
                    .fill(style.hub)
                    .frame(width: width - 6, height: hubH)
                // wound filament
                if spool.remainingG > 0 {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(filamentStyle(spool))
                        .overlay(shading)
                        .frame(width: width - 6, height: bodyH)
                }
                // flange edges
                HStack {
                    flange(style, h)
                    Spacer()
                    flange(style, h)
                }.frame(width: width)
                if low {
                    Circle().fill(.red).frame(width: 7, height: 7)
                        .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1))
                        .offset(y: -h / 2 + 7)
                }
            }
            .frame(width: width, height: h)
            if showGrams {
                Text("\(Int(spool.remainingG.rounded()))")
                    .font(.system(size: 8, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(width: slot)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .frame(width: slot)
        .accessibilityElement()
        .accessibilityLabel("\(spool.color) \(spool.title)")
        .accessibilityValue("\(Int(spool.remainingG)) grams left")
    }

    private func flange(_ style: SpoolStyle, _ h: CGFloat) -> some View {
        Capsule().fill(style.face)
            .overlay(Capsule().stroke(style.edge, lineWidth: 0.8))
            .shadow(color: .black.opacity(0.25), radius: 1, x: 0, y: 0.5)
            .frame(width: 3, height: h)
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
    @Environment(Store.self) private var store
    let spool: Spool
    var size: CGFloat = 150

    var body: some View {
        let core = 0.36
        let wound = windRadius(fraction: spool.fraction, core: core)
        let style = store.settings.spoolStyle
        ZStack {
            Circle().fill(style.face.opacity(0.35))
            Circle().stroke(style.edge, lineWidth: max(2, size * 0.025))
            if spool.remainingG > 0 {
                Circle().fill(filamentStyle(spool))
                    .overlay(Circle().fill(RadialGradient(colors: [.clear, .black.opacity(0.25)], center: .center, startRadius: size * core * 0.5, endRadius: size * wound * 0.5)))
                    .frame(width: size * wound, height: size * wound)
            }
            Circle().fill(style.hub).frame(width: size * core, height: size * core)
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
