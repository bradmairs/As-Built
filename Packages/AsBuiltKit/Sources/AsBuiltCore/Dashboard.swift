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
        s.storageBytes = media.reduce(0) { $0 + $1.fileSize } + files.reduce(0) { $0 + $1.fileSize }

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
