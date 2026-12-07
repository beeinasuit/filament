import SwiftUI

/// Finished spools, laid out as little headstones. Lives in Settings: nobody needs it day to day.
struct GraveyardView: View {
    @Environment(Store.self) private var store
    @State private var selected: Spool?

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        ScrollView {
            if store.graveyard.isEmpty {
                ContentUnavailableView("Nothing buried yet", systemImage: "leaf",
                    description: Text("When a spool runs out, open it and choose “Retire to graveyard”."))
                    .padding(.top, 60)
            } else {
                VStack(spacing: 18) {
                    Text(summary).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    LazyVGrid(columns: columns, spacing: 22) {
                        ForEach(store.graveyard) { s in
                            Button { selected = s } label: { Headstone(spool: s, printedG: printed(s)) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                .padding(20)
            }
        }
        .background(
            LinearGradient(colors: [Color(red: 0.16, green: 0.18, blue: 0.24), Color(red: 0.08, green: 0.09, blue: 0.12)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
        .navigationTitle("Graveyard")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .confirmationDialog(selected.map { "\($0.color.isEmpty ? $0.title : $0.color)" } ?? "", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }), titleVisibility: .visible) {
            if let s = selected {
                Button("Resurrect to the rack") { store.resurrect(s.id) }
                Button("Delete forever", role: .destructive) { store.delete(s.id) }
            }
        } message: { Text(selected.map { Self.epitaph(for: $0) } ?? "") }
    }

    private func printed(_ s: Spool) -> Double { max(store.printedG(s.id), s.sizeG - s.remainingG) }

    private var summary: String {
        let total = store.graveyard.reduce(0) { $0 + printed($1) }
        return "\(store.graveyard.count) spool\(store.graveyard.count == 1 ? "" : "s") laid to rest · \(Grams.format(total)) printed"
    }

    static let epitaphs = [
        "Printed to the last gram.", "Gave its all, layer by layer.", "Never clogged. Not even once.",
        "Finally off the rack.", "Retired with full honors.", "Gone, but not forgotten.",
        "It had a good run.", "Spooled down gracefully.", "Left nothing but benchies.",
    ]
    /// Stable per spool, so a headstone always carries the same line.
    static func epitaph(for s: Spool) -> String {
        let n = s.id.uuidString.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xffff }
        return epitaphs[n % epitaphs.count]
    }
}

struct Headstone: View {
    let spool: Spool
    let printedG: Double

    private var born: Date { spool.purchaseDate ?? spool.createdAt }
    private var died: Date { spool.retiredAt ?? Date() }
    private var days: Int { max(0, Calendar.current.dateComponents([.day], from: born, to: died).day ?? 0) }
    private func year(_ d: Date) -> String { d.formatted(.dateTime.month(.abbreviated).year()) }

    var body: some View {
        VStack(spacing: 6) {
            Circle().fill(filamentStyle(spool)).frame(width: 30, height: 30)
                .overlay(Circle().stroke(.white.opacity(0.5), lineWidth: 1.5))
                .overlay(Circle().fill(Color(white: 0.2)).frame(width: 9, height: 9))
                .padding(.top, 22)
            Text(spool.color.isEmpty ? spool.title : spool.color)
                .font(.subheadline.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2)
            Text(spool.title).font(.caption2).foregroundStyle(.black.opacity(0.6)).lineLimit(1)
            Text("\(year(born)) – \(year(died))").font(.caption2.weight(.medium)).padding(.top, 2)
            Text("\(days) days · \(Grams.format(printedG))").font(.caption2).foregroundStyle(.black.opacity(0.6))
            Text(GraveyardView.epitaph(for: spool)).font(.caption2.italic()).foregroundStyle(.black.opacity(0.55))
                .multilineTextAlignment(.center).padding(.top, 4).padding(.horizontal, 6)
            Spacer(minLength: 8)
        }
        .foregroundStyle(.black.opacity(0.85))
        .frame(maxWidth: .infinity, minHeight: 190)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 70, bottomLeadingRadius: 6, bottomTrailingRadius: 6, topTrailingRadius: 70)
                .fill(LinearGradient(colors: [Color(white: 0.86), Color(white: 0.66)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(alignment: .bottom) { Capsule().fill(Color(red: 0.22, green: 0.3, blue: 0.2)).frame(height: 8).offset(y: 6).padding(.horizontal, -6) }
        .accessibilityElement(children: .combine)
    }
}
