import Foundation
import UserNotifications

/// Schedules local notifications for upcoming time-slots and due dates.
/// No-ops safely when run outside a proper app bundle (e.g. `swift run`).
@MainActor
enum NotificationManager {
    private static var available: Bool { Bundle.main.bundleIdentifier != nil }

    static func requestAuthorization() {
        guard available else { return }
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Clear and re-schedule all future reminders from current data.
    static func reschedule(from store: AppStore) {
        guard available else { return }
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        let now = Date()
        var requests: [UNNotificationRequest] = []

        for slot in store.timeSlots where slot.start > now {
            let label: String
            if let tid = slot.taskID {
                guard let task = store.task(tid) else { continue }
                label = task.title.isEmpty ? "Scheduled task" : task.title
            } else {
                label = (slot.title?.isEmpty == false) ? slot.title! : "Calendar event"
            }
            requests.append(make(id: "slot-\(slot.id.uuidString)",
                                 title: "Starting now",
                                 body: label,
                                 fireDate: slot.start))
        }

        for task in store.tasks {
            if let due = task.dueDate, due > now, !task.isCompleted {
                requests.append(make(id: "due-\(task.id.uuidString)",
                                     title: "Due now",
                                     body: task.title.isEmpty ? "Task due" : task.title,
                                     fireDate: due))
            }
        }

        for req in requests { center.add(req) }
    }

    private static func make(id: String, title: String, body: String, fireDate: Date) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}
