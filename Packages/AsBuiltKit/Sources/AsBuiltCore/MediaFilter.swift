import Foundation

/// The Gallery's filters (the web app's /gallery query string), which can be saved by name: a `SavedSearch`.
public struct MediaFilter: Codable, Hashable, Sendable {
    public var query = ""
    public var assetID: ID?
    public var tag: String?
    public var kind: MediaKind?
    public var unassignedOnly = false
    /// Taken (or else added) on or after `from`'s day and on or before `to`'s day.
    public var from: Date?
    public var to: Date?

    public init(query: String = "", assetID: ID? = nil, tag: String? = nil, kind: MediaKind? = nil, unassignedOnly: Bool = false,
                from: Date? = nil, to: Date? = nil) {
        self.query = query; self.assetID = assetID; self.tag = tag; self.kind = kind; self.unassignedOnly = unassignedOnly
        self.from = from; self.to = to
    }

    enum CodingKeys: String, CodingKey { case query, assetID, tag, kind, unassignedOnly, from, to }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        query = try c.decodeIfPresent(String.self, forKey: .query) ?? ""
        assetID = try c.decodeIfPresent(ID.self, forKey: .assetID)
        tag = try c.decodeIfPresent(String.self, forKey: .tag)
        kind = try? c.decodeIfPresent(MediaKind.self, forKey: .kind)
        unassignedOnly = try c.decodeIfPresent(Bool.self, forKey: .unassignedOnly) ?? false
        from = try c.decodeIfPresent(Date.self, forKey: .from)
        to = try c.decodeIfPresent(Date.self, forKey: .to)
    }

    public var isEmpty: Bool { self == MediaFilter() }
    /// Filters other than the search words (for the filter button's filled state).
    public var hasFilters: Bool { assetID != nil || tag != nil || kind != nil || unassignedOnly || from != nil || to != nil }
}

extension Archive {
    public func media(matching f: MediaFilter, reviewOnly: Bool = false, calendar: Calendar = .current) -> [MediaItem] {
        var list = liveMedia
        if reviewOnly { list = list.filter(\.needsReview) }
        if let a = f.assetID {
            let ids = subtree(of: a)
            list = list.filter { $0.assetID.map(ids.contains) ?? false }
        }
        if let t = f.tag { list = list.filter { $0.tags.contains(t) } }
        if let k = f.kind { list = list.filter { $0.kind == k } }
        if f.unassignedOnly { list = list.filter { $0.assetID == nil } }
        if let from = f.from {
            let start = calendar.startOfDay(for: from)
            list = list.filter { $0.date >= start }
        }
        if let to = f.to, let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: to)) {
            list = list.filter { $0.date < end }
        }
        let words = Search.words(f.query)
        if !words.isEmpty {
            list = list.filter { m in
                Search.matches(words, in: [m.fileName, m.caption, m.placeName, m.sourceFolder, asset(m.assetID)?.name] + m.tags)
            }
        }
        return list
    }
}

/// A named Gallery filter (the web app's saved searches, scope "media").
public struct SavedSearch: Record, Hashable, Identifiable {
    public init() {}
    public var id: ID = newID()
    public var name: String = ""
    public var scope: String = "media"
    public var filter = MediaFilter()
    public var createdAt: Date = Date()

    public init(id: ID = newID(), name: String, filter: MediaFilter, createdAt: Date = Date()) {
        self.id = id; self.name = name; self.filter = filter; self.createdAt = createdAt
    }
}
