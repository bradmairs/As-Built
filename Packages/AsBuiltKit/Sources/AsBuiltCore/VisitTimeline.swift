import Foundation

/// 0.17: what happened on a visit, in one line of time; every visit in one place; and the assets close by.
public struct VisitMoment: Identifiable, Hashable, Sendable {
    public enum What: Hashable, Sendable { case note(Visit.Note), media(ID), file(ID), inspection(ID) }
    public let at: Date
    public let what: What
    /// The part it was at, when it wasn't the asset itself.
    public let place: String?

    public var id: String {
        switch what {
        case .note(let n): return "note-" + n.id
        case .media(let i): return "media-" + i
        case .file(let i): return "file-" + i
        case .inspection(let i): return "inspection-" + i
        }
    }
}

/// How much was done on a visit.
public struct VisitCounts: Hashable, Sendable {
    public var photos = 0, videos = 0, notes = 0, inspections = 0, failed = 0, files = 0, measurements = 0
    public var isEmpty: Bool { photos + videos + notes + inspections + files + measurements == 0 }

    /// "4 photos · 2 notes", the first few.
    public func summary(_ most: Int = 4) -> String {
        let all: [(Int, String, String)] = [(photos, "photo", "photos"), (videos, "video", "videos"), (measurements, "measurement", "measurements"),
                                            (notes, "note", "notes"), (inspections, "inspection", "inspections"), (files, "file", "files")]
        return all.filter { $0.0 > 0 }.prefix(most).map { "\($0.0) \($0.0 == 1 ? $0.1 : $0.2)" }.joined(separator: " · ")
    }
}

public struct NearbyAsset: Identifiable, Hashable, Sendable {
    public let asset: Asset
    public let distance: Double
    public var id: ID { asset.id }

    /// "40 m", "1.2 km". Closer than a phone can tell is "here".
    public var text: String {
        distance < 20 ? "Here" : distance < 1000 ? "\(Int((distance / 10).rounded()) * 10) m" : distance < 10_000 ? String(format: "%.1f km", distance / 1000) : "\(Int((distance / 1000).rounded())) km"
    }
}

/// A place to say something at, when the person gets there.
public struct ArrivalAlert: Hashable, Sendable {
    public static let prefix = "arrival-"
    public let id: String
    public let assetID: ID
    public let title: String
    public let body: String
    public let latitude, longitude, radius: Double
}

extension Archive {
    /// Every visit: ones under way first, then the newest.
    public var allVisits: [Visit] {
        visits.values.sorted { $0.isFinished == $1.isFinished ? ($0.startedAt, $0.id) > ($1.startedAt, $1.id) : !$0.isFinished }
    }

    /// Finished, with a report that hasn't been saved as a PDF yet (or whose PDF has been deleted).
    public func needsReport(_ v: Visit) -> Bool { v.isFinished && (v.reportFileID.flatMap { files[$0] }.map { $0.deletedAt != nil } ?? true) }

    /// Newest first.
    public func moments(of v: Visit) -> [VisitMoment] {
        func place(_ id: ID?) -> String? { id.flatMap { $0 == v.assetID ? nil : assets[$0]?.name } }
        var out = v.notes.map { VisitMoment(at: $0.at, what: .note($0), place: place($0.assetID)) }
        out += media(of: v.id).map { VisitMoment(at: $0.date, what: .media($0.id), place: place($0.assetID)) }
        out += files(of: v.id).map { VisitMoment(at: $0.importedAt, what: .file($0.id), place: place($0.assetID)) }
        out += inspections(of: v).map { VisitMoment(at: $0.finishedAt ?? $0.startedAt, what: .inspection($0.id), place: place($0.assetID)) }
        return out.sorted { ($0.at, $0.id) > ($1.at, $1.id) }
    }

    public func counts(of v: Visit) -> VisitCounts {
        var c = VisitCounts()
        for m in media(of: v.id) {
            if m.kind == .photo { c.photos += 1 } else { c.videos += 1 }
            c.measurements += m.measurements?.count ?? 0
        }
        c.notes = v.notes.count; c.files = files(of: v.id).count
        let checks = inspections(of: v)
        c.inspections = checks.count
        c.failed = checks.reduce(0) { $0 + $1.items.filter { $0.result == .fail }.count }
        return c
    }

    /// Assets near a place, nearest first. A part at the same spot as what it's part of is left to that.
    public func nearby(latitude: Double, longitude: Double, within meters: Double = 25_000, limit: Int = 5) -> [NearbyAsset] {
        guard Geo.isValid(latitude: latitude, longitude: longitude) else { return [] }
        return places(limit: .max).compactMap { a in
            let d = Geo.distance(latitude, longitude, a.latitude!, a.longitude!)
            return d <= meters ? NearbyAsset(asset: a, distance: d) : nil
        }.sorted { ($0.distance, $0.asset.name) < ($1.distance, $1.asset.name) }.prefix(limit).map { $0 }
    }

    /// Assets with a place of their own.
    private func places(limit: Int) -> [Asset] {
        liveAssets.filter { a in
            guard let la = a.latitude, let lo = a.longitude, Geo.isValid(latitude: la, longitude: lo) else { return false }
            guard let whole = asset(a.parentID), let wla = whole.latitude, let wlo = whole.longitude else { return true }
            return Geo.distance(la, lo, wla, wlo) > 50
        }
    }

    /// The alerts to have waiting: the nearest assets to where they were last, or the ones visited most lately when that
    /// isn't known. A phone watches at most 20 places for an app.
    public func arrivalAlerts(latitude: Double? = nil, longitude: Double? = nil, limit: Int = 20) -> [ArrivalAlert] {
        let known = places(limit: .max).filter { !Demo.isDemo($0.id) }
        let last = Dictionary(visits.values.map { ($0.assetID, $0.startedAt) }, uniquingKeysWith: max)
        let order: [Asset]
        if let latitude, let longitude, Geo.isValid(latitude: latitude, longitude: longitude) {
            order = known.map { ($0, Geo.distance(latitude, longitude, $0.latitude!, $0.longitude!)) }.sorted { ($0.1, $0.0.id) < ($1.1, $1.0.id) }.map(\.0)
        } else {
            order = known.sorted { (last[$0.id] ?? .distantPast, $1.name) > (last[$1.id] ?? .distantPast, $0.name) }
        }
        return order.prefix(limit).map {
            ArrivalAlert(id: ArrivalAlert.prefix + $0.id, assetID: $0.id, title: "You're at \($0.name)", body: "Tap to open it and start a site visit.",
                         latitude: $0.latitude!, longitude: $0.longitude!, radius: min(max(settings.matchRadiusMeters, 100), 500))
        }
    }
}
