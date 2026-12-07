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
                            Button { selected = s } label: { Headstone(spool: s, printedG: printed(s), jobs: store.jobs(for: s.id)) }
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
        .sheet(item: $selected) { s in HeadstoneSheet(spool: s, printedG: printed(s)) }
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
    var jobs: [Store.Job] = []

    /// "Benchy · Phone stand +3"
    private var jobLine: String? {
        var seen = Set<String>()
        let unique = jobs.map(\.name).filter { seen.insert($0).inserted }
        guard !unique.isEmpty else { return nil }
        let names = unique.prefix(2).joined(separator: " · ")
        return unique.count > 2 ? "\(names) +\(unique.count - 2)" : names
    }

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
            if let jobLine {
                Text("Printed: \(jobLine)").font(.caption2.weight(.medium)).multilineTextAlignment(.center)
                    .lineLimit(2).padding(.top, 4).padding(.horizontal, 6)
            }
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

/// Everything about one retired spool, including the named jobs it printed.
struct HeadstoneSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let spool: Spool
    let printedG: Double
    @State private var confirmDelete = false

    var body: some View {
        let jobs = store.jobs(for: spool.id)
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 8) {
                        SpoolDisc(spool: spool, size: 90)
                        Text(spool.color.isEmpty ? spool.title : spool.color).font(.title3.weight(.semibold))
                        Text("\(spool.title) · \(spool.material)").font(.subheadline).foregroundStyle(.secondary)
                        Text("“\(GraveyardView.epitaph(for: spool))”").font(.footnote.italic()).foregroundStyle(.secondary)
                        Text("\(Grams.format(printedG)) printed\(spool.retiredAt.map { " · retired \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "")")
                            .font(.footnote)
                    }
                    .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)

                Section {
                    if jobs.isEmpty {
                        Text("No named prints. Add a name when you log a print and it will show up here.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(jobs) { j in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(j.name)
                                Text(j.at.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(Grams.format(j.grams)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                } header: { Text("Printed with this spool") }

                Section {
                    Button("Resurrect to the rack") { store.resurrect(spool.id); dismiss() }
                    Button("Delete forever", role: .destructive) { confirmDelete = true }
                }
            }
            .navigationTitle("Headstone").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .confirmationDialog("Delete this spool for good?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete forever", role: .destructive) { store.delete(spool.id); dismiss() }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
