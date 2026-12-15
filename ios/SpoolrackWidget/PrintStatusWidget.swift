import SwiftUI
import WidgetKit

/// Home Screen widget: the running print with a live progress bar, or the rack's totals when nothing is printing.
struct PrintStatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrintStatus", provider: PrintStatusProvider()) { entry in
            PrintStatusView(entry: entry)
        }
        .configurationDisplayName("Print status")
        .description("Watch the hamster run while your print is going, and see when it's done.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct PrintStatusEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    var done: Bool { snapshot.print?.endsAt.map { date >= $0 } ?? false }
}

struct PrintStatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrintStatusEntry {
        PrintStatusEntry(date: .now, snapshot: .preview)
    }
    func getSnapshot(in context: Context, completion: @escaping (PrintStatusEntry) -> Void) {
        let s = WidgetSnapshot.load()
        completion(PrintStatusEntry(date: .now, snapshot: context.isPreview && s.print == nil && s.spoolCount == 0 ? .preview : s))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<PrintStatusEntry>) -> Void) {
        let s = WidgetSnapshot.load()
        var entries = [PrintStatusEntry(date: .now, snapshot: s)]
        // One more entry at the end time flips the widget to "Done". The app reloads it when anything else changes.
        if let end = s.print?.endsAt, end > .now { entries.append(PrintStatusEntry(date: end, snapshot: s)) }
        completion(Timeline(entries: entries, policy: .never))
    }
}

extension WidgetSnapshot {
    static var preview: WidgetSnapshot {
        WidgetSnapshot(print: Print(name: "Benchy", startedAt: .now.addingTimeInterval(-1500), endsAt: .now.addingTimeInterval(2100)),
                       spoolCount: 24, lowCount: 2, kgLeft: 13.4)
    }
}

struct PrintStatusView: View {
    let entry: PrintStatusEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if let p = entry.snapshot.print { printing(p) } else { idle }
        }
        .foregroundStyle(WidgetPalette.text(scheme))
        .containerBackground(for: .widget) { WidgetPalette.background(scheme) }
        .widgetURL(URL(string: "spoolrack://print"))
    }

    // MARK: Printing
    @ViewBuilder private func printing(_ p: WidgetSnapshot.Print) -> some View {
        let done = entry.done
        if family == .systemSmall {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top) {
                    WidgetHamster(running: !done).frame(width: 58, height: 58)
                    Spacer(minLength: 0)
                    if done { Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(WidgetPalette.green) }
                }
                Spacer(minLength: 0)
                Text(title(p, done: done)).font(.headline).lineLimit(1)
                status(p, done: done).font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(done ? WidgetPalette.green : WidgetPalette.orange)
                if let end = p.endsAt { PrintProgress(startedAt: p.startedAt, endsAt: end, done: done) }
            }
        } else {
            HStack(spacing: 14) {
                WidgetHamster(running: !done).frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Text(done ? "PRINT DONE" : "PRINTING").font(.caption2.weight(.bold)).kerning(1)
                        .foregroundStyle(done ? WidgetPalette.green : WidgetPalette.orange)
                    Text(p.name.isEmpty ? "Your print" : p.name).font(.title3.weight(.semibold)).lineLimit(2)
                    if let end = p.endsAt {
                        PrintProgress(startedAt: p.startedAt, endsAt: end, done: done)
                        if done {
                            Text("Tap to log the filament").font(.caption).opacity(0.8)
                        } else {
                            HStack(spacing: 4) {
                                PrintClock(startedAt: p.startedAt, endsAt: end).monospacedDigit().fontWeight(.semibold)
                                Text("left · done \(end, style: .time)")
                            }.font(.caption)
                        }
                    } else {
                        HStack(spacing: 4) {
                            PrintClock(startedAt: p.startedAt, endsAt: nil).monospacedDigit().fontWeight(.semibold)
                            Text("so far")
                        }.font(.caption)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func title(_ p: WidgetSnapshot.Print, done: Bool) -> String {
        p.name.isEmpty ? (done ? "Print done" : "Printing") : p.name
    }
    @ViewBuilder private func status(_ p: WidgetSnapshot.Print, done: Bool) -> some View {
        if done { Text("Done!") } else { PrintClock(startedAt: p.startedAt, endsAt: p.endsAt) }
    }

    // MARK: Idle
    private var idle: some View {
        let s = entry.snapshot
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                WidgetHamster(running: false).frame(width: family == .systemSmall ? 56 : 90, height: family == .systemSmall ? 56 : 90)
                if family == .systemSmall { Spacer(minLength: 0) }
                Text("Ready to print").font(.headline).lineLimit(1)
                if family == .systemSmall { totals(s).font(.caption) }
            }
            if family != .systemSmall {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 8) {
                    stat("\(s.spoolCount)", "spools", WidgetPalette.text(scheme))
                    stat(String(format: "%.1f kg", s.kgLeft), "left", WidgetPalette.text(scheme))
                    if s.lowCount > 0 { stat("\(s.lowCount)", "low", .red) }
                }
                Spacer(minLength: 0)
            }
        }
    }
    private func totals(_ s: WidgetSnapshot) -> some View {
        HStack(spacing: 6) {
            Text("\(s.spoolCount) spools")
            if s.lowCount > 0 { Text("\(s.lowCount) low").foregroundStyle(.red) }
        }
    }
    private func stat(_ value: String, _ label: String, _ tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(value).font(.title3.weight(.bold).monospacedDigit()).foregroundStyle(tint)
            Text(label).font(.caption).opacity(0.75)
        }
    }
}
