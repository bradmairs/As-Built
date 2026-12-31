import AsBuiltCore
import Foundation
import Observation

/// The visit this device is on (0.15). It's the device's own: a visit syncs, but the Mac at the office doesn't start
/// filing things on it because a phone is on site.
@MainActor @Observable
final class VisitSession {
    static let shared = VisitSession()
    private static let key = "activeVisit"

    private(set) var id: ID? = UserDefaults.standard.string(forKey: VisitSession.key)

    /// Starts one and makes it this device's. The visitor is whoever it was last time.
    func start(on asset: ID, in store: Store) -> ID? {
        var new: ID?
        store.change { new = try? $0.startVisit(on: asset, by: UserDefaults.standard.string(forKey: "inspectorName") ?? "") }
        if let new { begin(new) }
        return new
    }

    func begin(_ visit: ID) { set(visit) }
    func end() { set(nil) }

    private func set(_ new: ID?) {
        id = new
        UserDefaults.standard.set(new, forKey: Self.key)
    }

    /// nil once it's finished, here or on another device, or its asset has been deleted.
    func current(in archive: Archive) -> Visit? {
        archive.place(of: id) == nil ? nil : id.flatMap { archive.visits[$0] }
    }
}
