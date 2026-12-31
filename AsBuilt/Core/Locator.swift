import CoreLocation

/// One-shot "where am I", for tagging uploads and new assets.
@MainActor
final class Locator: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<CLLocation?, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    /// Whether they've already said yes, without asking.
    static var isAllowed: Bool {
        let s = CLLocationManager().authorizationStatus
        #if os(iOS)
        return s == .authorizedWhenInUse || s == .authorizedAlways
        #else
        return s == .authorizedAlways
        #endif
    }

    /// Where the device last was, if it's allowed and knows. Doesn't look again.
    static var last: CLLocation? { isAllowed ? CLLocationManager().location : nil }

    /// nil when location is off or not allowed.
    func current() async throws -> CLLocation? {
        switch manager.authorizationStatus {
        case .denied, .restricted: return nil
        case .notDetermined: manager.requestWhenInUseAuthorization()
        default: break
        }
        return await withCheckedContinuation { c in
            waiting.append(c)
            manager.requestLocation()
        }
    }

    private func finish(_ location: CLLocation?) {
        let w = waiting
        waiting = []
        w.forEach { $0.resume(returning: location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in self.finish(last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            if status == .denied || status == .restricted { self.finish(nil) }
            else if !self.waiting.isEmpty { self.manager.requestLocation() }
        }
    }
}
