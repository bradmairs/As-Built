import Foundation

/// 0.12: a notification that an inspection is due.
public struct InspectionReminder: Hashable, Sendable {
    public let id: String
    /// The asset to open; nil when it's about several.
    public let assetID: ID?
    public let title: String
    public let body: String
    /// Nil: straight away.
    public let at: Date?
}

public struct ReminderPlan: Hashable, Sendable {
    public var reminders: [InspectionReminder] = []
    /// Each due date and when it was, or will be, told: kept for next time, so each is told once.
    public var told: [String: Date] = [:]
}

extension Archive {
    /// The notifications to have waiting now, replacing any that were: at 9 in the morning of the day each inspection
    /// falls due, and at once for any already overdue that haven't been told (together, when there are several).
    /// Doing the inspection, or changing the interval, makes a new due date, told again when it comes.
    public func inspectionReminders(told: [String: Date], now: Date = Date(), calendar: Calendar = .current, limit: Int = 50) -> ReminderPlan {
        var plan = ReminderPlan()
        var late: [InspectionDue] = []
        for due in inspectionsDue(now: now) where !Demo.isDemo(due.id) {
            let key = "\(due.id)|\(Int(due.dueAt.timeIntervalSince1970 / 86_400))"
            let morning = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: due.dueAt) ?? due.dueAt
            if morning > now {
                guard plan.reminders.count < limit else { continue } // a later look schedules the rest
                plan.reminders.append(.init(id: key, assetID: due.id, title: due.name, body: "Its inspection is due today.", at: morning))
                plan.told[key] = morning
            } else if let when = told[key], when <= now {
                plan.told[key] = when
            } else {
                late.append(due)
                plan.told[key] = now
            }
        }
        if late.count == 1 {
            plan.reminders.append(.init(id: "late", assetID: late[0].id, title: late[0].name, body: "Its inspection is due.", at: nil))
        } else if late.count > 1 {
            let names = late.prefix(3).map(\.name).joined(separator: ", ")
            plan.reminders.append(.init(id: "late", assetID: nil, title: "\(late.count) inspections are due",
                                        body: names + (late.count > 3 ? " and \(late.count - 3) more" : ""), at: nil))
        }
        return plan
    }
}
