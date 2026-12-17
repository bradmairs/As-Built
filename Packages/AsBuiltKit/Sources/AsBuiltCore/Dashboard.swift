import Foundation

/// The Dashboard's figures (the Engineering Archive's /api/stats and /api/stats/activity).
public struct DashboardStats: Hashable, Sendable {
    public struct Day: Hashable, Identifiable, Sendable {
        public let date: Date
        public var media = 0
        public var files = 0
        public var drawings = 0
        public var id: Date { date }
        public var total: Int { media + files + drawings }
    }
    public struct TypeCount: Hashable, Identifiable, Sendable {
        public let id: ID?
        public let label: String
        public let color: String?
        public let count: Int
    }

    public var photos = 0
    public var videos = 0
    public var mediaToReview = 0
    public var mediaNotOnAsset = 0
    public var files = 0
    public var filesToReview = 0
    public var drawings = 0
    public var drawingSets = 0
    public var assets = 0
    public var overdueInspections = 0
    public var storageBytes = 0
    public var byType: [TypeCount] = []
    public var days: [Day] = []
    public var totalMedia: Int { photos + videos }

    // The Engineering Archive's dashboard widgets (stats/storage, organisation progress).
    public var mediaBytes = 0
    public var fileBytes = 0
    public var drawingsWithFile = 0
    public struct AssetStorage: Hashable, Identifiable, Sendable {
        public let id: ID
        public let name: String
        public let bytes: Int
    }
    /// The assets holding the most bytes (their own photos and files), largest first.
    public var topAssets: [AssetStorage] = []

    /// Added in the last seven days (the last seven entries of `days`).
    public func lastWeek(_ field: KeyPath<Day, Int>) -> Int { days.suffix(7).reduce(0) { $0 + $1[keyPath: field] } }
    public var addedThisWeek: Int { lastWeek(\.media) + lastWeek(\.files) + lastWeek(\.drawings) }
    public var totalItems: Int { totalMedia + files + drawings }

    /// Organisation progress, 0…1 (1 when there's nothing to organise, as the web app shows 100%).
    public static func fraction(_ part: Int, of whole: Int) -> Double { whole > 0 ? min(1, max(0, Double(part) / Double(whole))) : 1 }
    public var mediaReviewed: Double { Self.fraction(totalMedia - mediaToReview, of: totalMedia) }
    public var mediaOnAsset: Double { Self.fraction(totalMedia - mediaNotOnAsset, of: totalMedia) }
    public var filesReviewed: Double { Self.fraction(files - filesToReview, of: files) }
    public var drawingsWithSheet: Double { Self.fraction(drawingsWithFile, of: drawings) }
}

extension Archive {
    /// Totals, and what was added each day for the last `days` days in the calendar's time zone, oldest first.
    public func dashboard(now: Date = Date(), days: Int = 30, calendar: Calendar = .current) -> DashboardStats {
        var s = DashboardStats()
        let media = liveMedia, files = liveFiles, drawings = liveDrawings, assets = liveAssets
        s.photos = media.filter { $0.kind == .photo }.count
        s.videos = media.filter { $0.kind == .video }.count
        s.mediaToReview = media.filter(\.needsReview).count
        s.mediaNotOnAsset = media.filter { $0.assetID == nil }.count
        s.files = files.count
        s.filesToReview = files.filter(\.needsReview).count
        s.drawings = drawings.count
        s.drawingSets = drawingSets.values.filter { $0.deletedAt == nil }.count
        s.assets = assets.count
        s.overdueInspections = inspectionsDue(now: now).filter(\.overdue).count
        s.mediaBytes = media.reduce(0) { $0 + $1.fileSize }
        s.fileBytes = files.reduce(0) { $0 + $1.fileSize }
        s.storageBytes = s.mediaBytes + s.fileBytes
        s.drawingsWithFile = drawings.filter { $0.fileID.flatMap { self.files[$0] }?.deletedAt == nil && $0.fileID != nil }.count
        var perAsset: [ID: Int] = [:]
        for m in media { if let a = m.assetID { perAsset[a, default: 0] += m.fileSize } }
        for f in files { if let a = f.assetID { perAsset[a, default: 0] += f.fileSize } }
        s.topAssets = perAsset.compactMap { id, bytes in asset(id).map { DashboardStats.AssetStorage(id: id, name: $0.name, bytes: bytes) } }
            .sorted { ($0.bytes, $1.name) > ($1.bytes, $0.name) }
        s.topAssets = Array(s.topAssets.prefix(5))

        let counts = Dictionary(grouping: assets, by: \.typeID).mapValues(\.count)
        s.byType = counts.map { id, n in
            let t = id.flatMap { assetTypes[$0] }
            return DashboardStats.TypeCount(id: id, label: t?.label ?? "No type", color: t?.color, count: n)
        }
        .sorted { ($0.count, $1.label) > ($1.count, $0.label) }

        let today = calendar.startOfDay(for: now)
        let first = calendar.date(byAdding: .day, value: -(days - 1), to: today)!
        var byDay: [Date: DashboardStats.Day] = [:]
        for i in 0..<days {
            let d = calendar.date(byAdding: .day, value: i, to: first)!
            byDay[d] = DashboardStats.Day(date: d)
        }
        func bump(_ date: Date, _ field: WritableKeyPath<DashboardStats.Day, Int>) {
            let d = calendar.startOfDay(for: date)
            if byDay[d] != nil { byDay[d]![keyPath: field] += 1 }
        }
        media.forEach { bump($0.importedAt, \.media) }
        files.forEach { bump($0.importedAt, \.files) }
        drawings.forEach { bump($0.createdAt, \.drawings) }
        s.days = byDay.values.sorted { $0.date < $1.date }
        return s
    }
}

/// What changed in the archive, newest first: the dashboard's "Recent activity" (the web app reads its audit log; with
/// no server, As-Built works it out from the records' own dates).
public struct ActivityEvent: Hashable, Identifiable, Sendable {
    public enum Kind: String, Hashable, Sendable { case photoAdded, videoAdded, fileAdded, drawingAdded, setAdded, assetAdded, inspected, trashed }
    public enum Target: Hashable, Sendable { case media(ID), file(ID), drawing(ID), set(ID), asset(ID), trash }
    public let kind: Kind
    public let title: String
    public let date: Date
    public let target: Target
    public var id: String { "\(kind.rawValue)-\(target)-\(date.timeIntervalSince1970)" }

    public var verb: String {
        switch kind {
        case .photoAdded: "Added photo"
        case .videoAdded: "Added video"
        case .fileAdded: "Added file"
        case .drawingAdded: "Added drawing"
        case .setAdded: "Imported drawing set"
        case .assetAdded: "Created asset"
        case .inspected: "Inspected"
        case .trashed: "Moved to Trash"
        }
    }
}

extension Archive {
    /// The newest `limit` changes. Photos added together (one import) count once each; a burst is still readable
    /// because the feed is short.
    public func activity(limit: Int = 8) -> [ActivityEvent] {
        var e: [ActivityEvent] = []
        for m in media.values {
            e.append(.init(kind: m.kind == .video ? .videoAdded : .photoAdded, title: m.fileName, date: m.importedAt, target: .media(m.id)))
            if let d = m.deletedAt { e.append(.init(kind: .trashed, title: m.fileName, date: d, target: .trash)) }
        }
        for f in files.values {
            if f.deletedAt == nil, !drawingSets.values.contains(where: { $0.fileID == f.id }) {
                e.append(.init(kind: .fileAdded, title: f.fileName, date: f.importedAt, target: .file(f.id)))
            }
            if let d = f.deletedAt { e.append(.init(kind: .trashed, title: f.fileName, date: d, target: .trash)) }
        }
        for d in drawings.values where d.setID == nil {
            e.append(.init(kind: .drawingAdded, title: d.displayName, date: d.createdAt, target: .drawing(d.id)))
        }
        for s in drawingSets.values where s.deletedAt == nil {
            e.append(.init(kind: .setAdded, title: s.name, date: s.createdAt, target: .set(s.id)))
        }
        for a in assets.values {
            e.append(.init(kind: .assetAdded, title: a.name, date: a.createdAt, target: .asset(a.id)))
            if let i = a.lastInspectedAt { e.append(.init(kind: .inspected, title: a.name, date: i, target: .asset(a.id))) }
            if let d = a.deletedAt { e.append(.init(kind: .trashed, title: a.name, date: d, target: .trash)) }
        }
        // Something in the Trash links to the Trash, not to itself.
        e = e.filter { ev in
            switch ev.target {
            case .media(let id): media[id]?.deletedAt == nil
            case .file(let id): files[id]?.deletedAt == nil
            case .drawing(let id): drawings[id]?.deletedAt == nil
            case .asset(let id): assets[id]?.deletedAt == nil
            default: true
            }
        }
        return Array(e.sorted { ($0.date, $0.title) > ($1.date, $1.title) }.prefix(limit))
    }

    /// The newest drawings, for the dashboard.
    public func recentDrawings(limit: Int = 5) -> [Drawing] {
        Array(liveDrawings.sorted { $0.createdAt > $1.createdAt }.prefix(limit))
    }
}
