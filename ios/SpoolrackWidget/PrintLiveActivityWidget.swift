import ActivityKit
import SwiftUI
import WidgetKit

/// The running print on the Lock Screen and in the Dynamic Island.
struct PrintLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrintActivityAttributes.self) { context in
            LockScreenPrintView(attributes: context.attributes, done: context.state.done || context.isStale)
                .activityBackgroundTint(Color(red: 0.20, green: 0.12, blue: 0.30).opacity(0.9))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "spoolrack://print"))
        } dynamicIsland: { context in
            let a = context.attributes
            let done = context.state.done || context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    WidgetHamster(running: !done).frame(width: 56, height: 56)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Group {
                        if done { Text("Done").foregroundStyle(WidgetPalette.green) }
                        else { PrintClock(startedAt: a.startedAt, endsAt: a.endsAt).foregroundStyle(WidgetPalette.orange) }
                    }
                    .font(.title3.monospacedDigit().weight(.semibold))
                    .frame(maxWidth: 90, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(a.name.isEmpty ? (done ? "Print done" : "Printing") : a.name).font(.headline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let end = a.endsAt {
                        PrintProgress(startedAt: a.startedAt, endsAt: end, done: done)
                    }
                }
            } compactLeading: {
                WidgetHamster(running: !done).frame(width: 24, height: 24)
            } compactTrailing: {
                Group {
                    if done { Image(systemName: "checkmark.circle.fill").foregroundStyle(WidgetPalette.green) }
                    else { PrintClock(startedAt: a.startedAt, endsAt: a.endsAt).foregroundStyle(WidgetPalette.orange) }
                }
                .monospacedDigit().frame(maxWidth: 56)
            } minimal: {
                WidgetHamster(running: !done).frame(width: 22, height: 22)
            }
            .keylineTint(WidgetPalette.orange)
            .widgetURL(URL(string: "spoolrack://print"))
        }
    }
}

struct LockScreenPrintView: View {
    let attributes: PrintActivityAttributes
    let done: Bool

    var body: some View {
        HStack(spacing: 14) {
            WidgetHamster(running: !done).frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(attributes.name.isEmpty ? (done ? "Print done" : "Printing") : attributes.name)
                        .font(.headline).lineLimit(1)
                    Spacer()
                    Group {
                        if done { Label("Done", systemImage: "checkmark.circle.fill").foregroundStyle(WidgetPalette.green) }
                        else { PrintClock(startedAt: attributes.startedAt, endsAt: attributes.endsAt).foregroundStyle(WidgetPalette.orange) }
                    }
                    .font(.headline.monospacedDigit())
                }
                if let end = attributes.endsAt {
                    PrintProgress(startedAt: attributes.startedAt, endsAt: end, done: done)
                    Text(done ? "Open Spoolrack to log the filament it used." : "Done around \(end, style: .time)")
                        .font(.caption).foregroundStyle(.white.opacity(0.75))
                } else {
                    Text("Running since \(attributes.startedAt, style: .time)").font(.caption).foregroundStyle(.white.opacity(0.75))
                }
            }
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}
