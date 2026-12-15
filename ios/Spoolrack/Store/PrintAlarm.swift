import Foundation
import UserNotifications

/// A local notification that goes off when a running print's estimated time is up.
enum PrintAlarm {
    static let id = "printTimeUp"

    /// Asks for permission the first time, then schedules the alert for the print's end time.
    static func schedule(for job: ActivePrint) {
        cancel()
        guard let end = job.endsAt else { return }
        let wait = end.timeIntervalSinceNow
        guard wait > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Print time is up"
        content.body = job.name.isEmpty
            ? "Your print should be done. Open Spoolrack to log the filament it used."
            : "\(job.name) should be done. Open Spoolrack to log the filament it used."
        content.sound = .default
        let request = UNNotificationRequest(identifier: id, content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false))
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            if granted { center.add(request) }
        }
    }

    static func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}

/// Shows the alert as a banner even when the app is open.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
