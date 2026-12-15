import Foundation
import ActivityKit

// Compiled into both the app and the widget extension.

/// What the Home Screen widget shows. The app writes it to the shared App Group; the widget reads it.
struct WidgetSnapshot: Codable, Equatable {
    struct Print: Codable, Equatable {
        var name: String
        var startedAt: Date
        /// When the slicer's estimate runs out. nil when there's no estimate.
        var endsAt: Date?
    }
    var print: Print?
    var spoolCount = 0
    var lowCount = 0
    var kgLeft = 0.0

    static let appGroup = "group.com.beeinasuit.spoolrack"
    static let key = "widgetSnapshot"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    static func load() -> WidgetSnapshot {
        guard let d = defaults?.data(forKey: key), let s = try? JSONDecoder().decode(WidgetSnapshot.self, from: d) else { return WidgetSnapshot() }
        return s
    }
    /// Saves it, and says whether anything changed (so the widget is only reloaded when needed).
    @discardableResult func save() -> Bool {
        guard self != Self.load(), let d = try? JSONEncoder().encode(self) else { return false }
        Self.defaults?.set(d, forKey: Self.key)
        return true
    }
}

/// The Live Activity for a running print (Lock Screen and Dynamic Island).
struct PrintActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Set by the app once the estimated time is up. The widget also treats a stale activity as done.
        var done: Bool
    }
    var name: String
    var startedAt: Date
    var endsAt: Date?
}
