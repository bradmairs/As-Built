import AsBuiltCore
import CoreLocation
import Foundation
import UserNotifications

/// Notifications that inspections are due (0.12), and that they've arrived at an asset (0.17, iPhone and iPad): made on
/// this device, from this device's archive, and each off until turned on. What to tell, and when, is
/// `Archive.inspectionReminders` and `Archive.arrivalAlerts`.
@MainActor
final class Reminders: NSObject {
    static let shared = Reminders()
    static let enabledKey = "reminders.inspections"
    static let arrivalsKey = "reminders.arrivals"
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
        UserDefaults.standard.removeObject(forKey: Self.toldKey)
        clear(arrivals: false)
    }

    /// Takes back one kind of notification and leaves the other.
    private func clear(arrivals: Bool) {
        let before = working
        before?.cancel()
        working = Task {
            await before?.value
            await Self.removeWaiting(arrivals: arrivals)
        }
    }

    private static func removeWaiting(arrivals: Bool) async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(ArrivalAlert.prefix) == arrivals }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// Puts the notifications waiting in step with the archive.
    func refresh(_ archive: Archive) {
        refreshInspections(archive)
        #if os(iOS)
        refreshArrivals(archive)
        #endif
    }

    #if os(iOS)
    func turnOnArrivals(_ archive: Archive) async -> Bool {
        let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        if ok { refreshArrivals(archive) }
        return ok
    }

    func turnOffArrivals() { clear(arrivals: true) }

    /// The system watches the places and shows the notification; the app isn't woken or told. None while they're on a
    /// visit: they've arrived.
    private func refreshArrivals(_ archive: Archive) {
        guard UserDefaults.standard.bool(forKey: Self.arrivalsKey) else { return }
        let here = Locator.last?.coordinate
        let alerts = Locator.isAllowed && VisitSession.shared.current(in: archive) == nil
            ? archive.arrivalAlerts(latitude: here?.latitude, longitude: here?.longitude) : []
        let before = working
        working = Task {
            await before?.value
            guard !Task.isCancelled else { return }
            let center = UNUserNotificationCenter.current()
            guard await center.notificationSettings().authorizationStatus == .authorized, !Task.isCancelled else { return }
            // One that hasn't changed is left alone, so standing in a place doesn't keep starting its watch again.
            var waiting: [String: ArrivalAlert] = [:]
            for r in await center.pendingNotificationRequests() where r.identifier.hasPrefix(ArrivalAlert.prefix) {
                waiting[r.identifier] = alerts.first { a in
                    guard a.id == r.identifier, a.title == r.content.title, let c = (r.trigger as? UNLocationNotificationTrigger)?.region as? CLCircularRegion else { return false }
                    return c.center.latitude == a.latitude && c.center.longitude == a.longitude && c.radius == a.radius
                }
            }
            let stale = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(ArrivalAlert.prefix) && waiting[$0] == nil }
            center.removePendingNotificationRequests(withIdentifiers: stale)
            for a in alerts where waiting[a.id] == nil {
                guard !Task.isCancelled else { break }
                let content = UNMutableNotificationContent()
                content.title = a.title
                content.body = a.body
                content.sound = .default
                content.userInfo = ["link": RecordLink(.asset, a.assetID).identifier]
                let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: a.latitude, longitude: a.longitude), radius: a.radius, identifier: a.id)
                region.notifyOnEntry = true
                region.notifyOnExit = false
                try? await center.add(UNNotificationRequest(identifier: a.id, content: content, trigger: UNLocationNotificationTrigger(region: region, repeats: true)))
            }
        }
    }
    #endif

    private func refreshInspections(_ archive: Archive) {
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
            await Self.removeWaiting(arrivals: false)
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
