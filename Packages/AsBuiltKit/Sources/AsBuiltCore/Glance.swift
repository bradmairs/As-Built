import Foundation

/// What the widgets show (0.3): inspections due and what's waiting for review. The app writes it to the App Group
/// whenever the archive changes; the widget reads it. Only on the device: never iCloud.
public struct Glance: Codable, Equatable, Sendable {
    public struct Due: Codable, Equatable, Hashable, Sendable, Identifiable {
        public var id: ID
        public var name: String
        public var dueAt: Date
        public var overdue: Bool
        public init(id: ID, name: String, dueAt: Date, overdue: Bool) {
            self.id = id; self.name = name; self.dueAt = dueAt; self.overdue = overdue
        }
    }

    public var overdue: Int = 0
    /// Due in the next `soonDays` days, not yet overdue.
    public var dueSoon: Int = 0
    /// The most urgent first: overdue, then soonest.
    public var next: [Due] = []
    public var toReview: Int = 0
    public var assets: Int = 0
    public var updated: Date = Date.distantPast

    public init() {}

    public static let group = "group.com.bradmairs.asbuilt"
    public static let key = "glance"
    public static let soonDays = 14
    static let shown = 5

    public init(_ archive: Archive, now: Date = Date()) {
        let due = archive.inspectionsDue(now: now).sorted { ($0.dueAt, $0.name) < ($1.dueAt, $1.name) }
        let soon = now.addingTimeInterval(Double(Self.soonDays) * 86_400)
        overdue = due.filter(\.overdue).count
        dueSoon = due.filter { !$0.overdue && $0.dueAt <= soon }.count
        next = due.filter { $0.overdue || $0.dueAt <= soon }.prefix(Self.shown)
            .map { Due(id: $0.id, name: $0.name, dueAt: $0.dueAt, overdue: $0.overdue) }
        toReview = archive.liveMedia.filter(\.needsReview).count + archive.liveFiles.filter(\.needsReview).count
        assets = archive.liveAssets.count
        updated = now
    }

    public var data: Data? { try? JSONEncoder().encode(self) }

    public init?(data: Data?) {
        guard let data, let g = try? JSONDecoder().decode(Glance.self, from: data) else { return nil }
        self = g
    }

    /// A sample for the widget gallery.
    public static var sample: Glance {
        var g = Glance()
        let now = Date()
        g.overdue = 1
        g.dueSoon = 2
        g.next = [Due(id: "a", name: "Reservoir 2 roof", dueAt: now.addingTimeInterval(-3 * 86_400), overdue: true),
                  Due(id: "b", name: "Pump Station 4", dueAt: now.addingTimeInterval(4 * 86_400), overdue: false),
                  Due(id: "c", name: "Inlet valve chamber", dueAt: now.addingTimeInterval(9 * 86_400), overdue: false)]
        g.toReview = 6
        g.assets = 24
        g.updated = now
        return g
    }
}

/// A link to one record: `asbuilt://asset/<id>`. Used by the widget, Spotlight and the assistant's answers, and (0.4)
/// as the value of a record's own window, which the system saves and restores, hence Codable.
public struct RecordLink: Hashable, Codable, Sendable {
    public enum Kind: String, CaseIterable, Codable, Sendable { case asset, drawing, file, media }
    public let kind: Kind
    public let id: ID

    public init(_ kind: Kind, _ id: ID) { self.kind = kind; self.id = id }

    public static let scheme = "asbuilt"

    public init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme, let host = url.host, let kind = Kind(rawValue: host.lowercased()) else { return nil }
        let id = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !id.isEmpty, !id.contains("/") else { return nil }
        self.kind = kind; self.id = id
    }

    public var url: URL { URL(string: "\(Self.scheme)://\(kind.rawValue)/\(id)")! }

    /// Spotlight's identifier for it: "asset/<id>".
    public var identifier: String { "\(kind.rawValue)/\(id)" }

    public init?(identifier: String) {
        let parts = identifier.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2, let kind = Kind(rawValue: parts[0]), !parts[1].isEmpty else { return nil }
        self.kind = kind; self.id = parts[1]
    }
}

extension Archive {
    /// What a record's window is called: the asset's name, the drawing's number and revision (or its title), the file's
    /// or photo's name. Nil when the record is gone, so the window can say so.
    public func title(of link: RecordLink) -> String? {
        switch link.kind {
        case .asset: return assets[link.id]?.name
        case .drawing:
            guard let d = drawings[link.id] else { return nil }
            let number = [d.number, d.revision.map { "Rev \($0)" }].compactMap { $0 }.joined(separator: " ")
            return number.isEmpty ? d.title : number
        case .file: return files[link.id]?.fileName
        case .media: return media[link.id]?.fileName
        }
    }
}

/// What Spotlight indexes: assets and drawings (the Engineering Archive's most-searched records), with the words a
/// person would type. Photos and files stay out, so the index stays small and private.
public struct SpotlightEntry: Hashable, Sendable {
    public let link: RecordLink
    public let title: String
    public let detail: String
    public let keywords: [String]

    public static func entries(_ archive: Archive) -> [SpotlightEntry] {
        let assets = archive.liveAssets.map { a in
            SpotlightEntry(link: RecordLink(.asset, a.id), title: a.name,
                           detail: [archive.type(of: a)?.label, a.address, a.parentID.flatMap { archive.asset($0)?.name }.map { "Part of \($0)" }]
                               .compactMap { $0 }.joined(separator: " · "),
                           keywords: [archive.type(of: a)?.label].compactMap { $0 } + ["asset"])
        }
        let drawings = archive.liveDrawings.map { d in
            SpotlightEntry(link: RecordLink(.drawing, d.id), title: d.displayName,
                           detail: [d.discipline, d.status, d.assetIDs.compactMap { archive.asset($0)?.name }.joined(separator: ", ")]
                               .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                           keywords: [d.number, d.discipline].compactMap { $0 } + ["drawing"])
        }
        return assets + drawings
    }
}
