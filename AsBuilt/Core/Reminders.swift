import AsBuiltCore
import Foundation
import UserNotifications

/// Notifications that inspections are due (0.12): made on this device, from this device's archive, and off until turned
/// on in Settings. What to tell, and when, is `Archive.inspectionReminders`.
@MainActor
final class Reminders: NSObject {
    static let shared = Reminders()
    static let enabledKey = "reminders.inspections"
    private static let toldKey = "reminders.told"

    /// Opens what a tapped notification is about. One tapped before the window was ready waits here.
    var open: (@MainActor (RecordLink) -> Void)? { didSet { if let waiting, let open { self.waiting = nil; open(waiting) } } }
    private var waiting: RecordLink?
    private var working: Task<Void, Never>?

    /// Asks the person, the first time. Returns whether notifications may be shown.
    func turnOn(_ archive: Archive) async -> Bool {
        let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        if ok { refresh(archive) }
        return ok
    }

    func turnOff() {
        working?.cancel()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UserDefaults.standard.removeObject(forKey: Self.toldKey)
    }

    /// Puts the notifications waiting in step with the archive.
    func refresh(_ archive: Archive) {
        guard UserDefaults.standard.bool(forKey: Self.enabledKey) else { return }
        let before = working
        working = Task {
            await before?.value // one at a time
            guard !Task.isCancelled else { return }
            let center = UNUserNotificationCenter.current()
            guard await center.notificationSettings().authorizationStatus == .authorized, !Task.isCancelled else { return }
            let told = (UserDefaults.standard.dictionary(forKey: Self.toldKey) as? [String: Date]) ?? [:]
            let plan = archive.inspectionReminders(told: told)
            UserDefaults.standard.set(plan.told, forKey: Self.toldKey)
            center.removeAllPendingNotificationRequests()
            for r in plan.reminders {
                guard !Task.isCancelled else { break }
                let content = UNMutableNotificationContent()
                content.title = r.title
                content.body = r.body
                content.sound = .default
                if let id = r.assetID { content.userInfo = ["link": RecordLink(.asset, id).identifier] }
                let trigger = r.at.map {
                    UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: $0), repeats: false)
                }
                try? await center.add(UNNotificationRequest(identifier: r.id, content: content, trigger: trigger))
            }
        }
    }

    private func tapped(_ link: RecordLink) {
        if let open { open(link) } else { waiting = link }
    }
}

// With completion handlers, not async: the async ones can finish off the main thread, which the system doesn't allow.
extension Reminders: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler done: @escaping () -> Void) {
        let text = response.notification.request.content.userInfo["link"] as? String
        if let link = text.flatMap({ RecordLink(identifier: $0) }) { Task { @MainActor in Reminders.shared.tapped(link) } }
        done()
    }
}
