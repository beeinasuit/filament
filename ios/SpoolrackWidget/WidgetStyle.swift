import SwiftUI

/// Colors and small pieces shared by the Home Screen widget and the Live Activity.
enum WidgetPalette {
    static let orange = Color(red: 0.97, green: 0.56, blue: 0.24)
    static let ink = Color(red: 0.36, green: 0.20, blue: 0.44)
    static let green = Color(red: 0.30, green: 0.72, blue: 0.45)

    /// Lavender to pink, like the hamster app icon; deep plum in dark mode.
    static func background(_ scheme: ColorScheme) -> LinearGradient {
        let colors: [Color] = scheme == .dark
            ? [Color(red: 0.20, green: 0.12, blue: 0.30), Color(red: 0.33, green: 0.14, blue: 0.30)]
            : [Color(red: 0.91, green: 0.87, blue: 1.00), Color(red: 1.00, green: 0.86, blue: 0.90)]
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static func text(_ scheme: ColorScheme) -> Color { scheme == .dark ? .white : ink }
}

/// The hamster: running in its spool while printing, smiling when done or idle.
struct WidgetHamster: View {
    var running: Bool
    var body: some View {
        Image(running ? "WidgetHamsterRunning" : "WidgetHamsterHappy")
            .resizable().scaledToFit()
            .accessibilityLabel(running ? "Hamster running in a spool" : "Happy hamster")
    }
}

/// Time left (counting down and stopping at zero), or time so far when there's no estimate.
struct PrintClock: View {
    var startedAt: Date
    var endsAt: Date?
    var body: some View {
        if let endsAt {
            Text(timerInterval: startedAt...endsAt, countsDown: true)
        } else {
            Text(startedAt, style: .timer)
        }
    }
}

/// A progress bar that fills by itself until the estimated time is up.
struct PrintProgress: View {
    var startedAt: Date
    var endsAt: Date
    var done: Bool
    var body: some View {
        Group {
            if done {
                ProgressView(value: 1)
            } else {
                ProgressView(timerInterval: startedAt...endsAt, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
            }
        }
        .tint(done ? WidgetPalette.green : WidgetPalette.orange)
    }
}
