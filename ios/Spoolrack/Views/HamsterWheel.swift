import SwiftUI

/// The mascot: a hamster in a filament spool. Runs while a print is running.
struct HamsterWheel: View {
    enum Mood { case running, sleeping, happy }
    var mood: Mood = .running
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Where the hamster sits inside the spool picture, as fractions of its size.
    private let hamsterWidth = 0.34, centerX = 0.56, feetY = 0.76
    private let frameAspect = 208.0 / 305.0      // height / width of the running frames
    private let framesPerSecond = 10.0

    var body: some View {
        switch mood {
        case .running: running
        case .sleeping: Image("HamsterSleep").resizable().scaledToFit().accessibilityLabel("Sleeping hamster")
        case .happy: Image("HamsterHappy").resizable().scaledToFit().accessibilityLabel("Happy hamster")
        }
    }

    private var running: some View {
        TimelineView(.animation(minimumInterval: 1 / framesPerSecond, paused: reduceMotion)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let frame = reduceMotion ? 1 : Int(t * framesPerSecond) % 6
            let bob = reduceMotion ? 0 : sin(t * framesPerSecond * .pi / 3)
            Image("WheelSpool").resizable().scaledToFit()
                .overlay {
                    GeometryReader { geo in
                        let w = geo.size.width, h = geo.size.height
                        let hw = w * hamsterWidth, hh = hw * frameAspect
                        Image("HamsterRun\(frame)").resizable().scaledToFit()
                            .frame(width: hw, height: hh)
                            .position(x: w * centerX, y: h * feetY - hh / 2 + CGFloat(bob) * h * 0.006)
                    }
                }
        }
        .accessibilityElement()
        .accessibilityLabel("Hamster running in a spool")
    }
}

/// Shown on the rack while a print is running.
struct PrintBanner: View {
    @Environment(Store.self) private var store
    let active: ActivePrint
    @Binding var route: Route?
    @State private var confirmCancel = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let elapsed = active.elapsed(at: ctx.date)
            let done = active.isDone(at: ctx.date)
            HStack(spacing: 14) {
                HamsterWheel(mood: done ? .happy : .running).frame(width: 100, height: 100)
                VStack(alignment: .leading, spacing: 6) {
                    Text(active.name.isEmpty ? (done ? "Print done" : "Printing…") : active.name).font(.headline).lineLimit(1)
                    if let est = active.estimatedSeconds, est > 0 {
                        ProgressView(value: min(1, Double(elapsed) / Double(est)))
                        Text(done ? "Done · \(PrintTime.string(est))" : "\(PrintTime.string(elapsed)) of \(PrintTime.string(est))")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    } else {
                        Text(PrintTime.string(elapsed)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    HStack {
                        Button("Finish") { route = .finishPrint }.buttonStyle(.borderedProminent)
                        Button("Cancel", role: .destructive) { confirmCancel = true }.buttonStyle(.bordered)
                    }.controlSize(.small)
                }
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
        }
        .confirmationDialog("Cancel this print timer?", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("Cancel timer", role: .destructive) { store.endPrint() }
            Button("Keep running", role: .cancel) {}
        } message: { Text("Nothing is logged and no filament is deducted.") }
    }
}

/// Start the timer for a print you're about to run. The filament chosen here is carried to the log screen when you finish.
struct StartPrintView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var logInstead: () -> Void = {}
    @State private var name = ""
    @State private var hours = 0
    @State private var minutes = 0
    @State private var lines: [FilamentLine] = [FilamentLine()]

    private var seconds: Int { hours * 3600 + minutes * 60 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Job name (optional)", text: $name)
                    ScreenshotImportButton { r in
                        if let secs = r.seconds { hours = min(99, secs / 3600); minutes = min(55, ((secs % 3600) / 60 / 5) * 5) }
                        let g = r.filamentGrams
                        if !g.isEmpty { lines = FilamentLine.merge(lines, adding: g) }
                    }
                }
                Section {
                    Stepper("Hours: \(hours)", value: $hours, in: 0...99)
                    Stepper("Minutes: \(minutes)", value: $minutes, in: 0...55, step: 5)
                } header: { Text("Estimated print time") } footer: {
                    Text("Your slicer shows this. Leave it at zero if you don't know.")
                }
                FilamentLinesSection(lines: $lines)
                Section {
                    Button("Already finished? Log it instead") { logInstead() }
                }
            }
            .navigationTitle("Start a print").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        store.startPrint(name: name, estimatedSeconds: seconds > 0 ? seconds : nil,
                                         items: FilamentLine.parsed(lines).map { ActiveItem(spoolID: $0.0, grams: $0.1) })
                        dismiss()
                    }
                }
            }
        }
    }
}
