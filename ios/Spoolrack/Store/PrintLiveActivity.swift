import ActivityKit
import Foundation

/// Starts, updates and ends the Live Activity that shows a running print on the Lock Screen and in the Dynamic Island.
@MainActor
enum PrintLiveActivity {
    private static var activities: [Activity<PrintActivityAttributes>] { Activity<PrintActivityAttributes>.activities }

    static func start(_ print: ActivePrint) {
        end()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = PrintActivityAttributes(name: print.name, startedAt: print.startedAt, endsAt: print.endsAt)
        // The stale date makes the widget switch to "Done" on time, even if the app isn't running.
        let content = ActivityContent(state: PrintActivityAttributes.ContentState(done: false), staleDate: print.endsAt)
        _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
    }

    static func end() {
        for activity in activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// Makes the Live Activity match the running print, e.g. when the app comes back to the foreground.
    static func sync(_ print: ActivePrint?) {
        guard let print else { end(); return }
        if activities.isEmpty {
            if !print.isDone() { start(print) }
            return
        }
        guard print.isDone() else { return }
        for activity in activities where !activity.content.state.done {
            let done = ActivityContent(state: PrintActivityAttributes.ContentState(done: true), staleDate: nil)
            Task { await activity.update(done) }
        }
    }
}
