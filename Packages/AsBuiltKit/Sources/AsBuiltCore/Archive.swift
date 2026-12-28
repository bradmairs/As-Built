import Foundation

/// Everything in one archive, and what's worked out from it. The app keeps one, saves its records, and asks it
/// questions; all the rules live here, where they're tested.
public struct Archive: Codable, Hashable, Sendable {
    public var assetTypes: [ID: AssetType] = [:]
    public var assets: [ID: Asset] = [:]
    public var media: [ID: MediaItem] = [:]
    public var files: [ID: FileDocument] = [:]
    public var drawings: [ID: Drawing] = [:]
    public var drawingSets: [ID: DrawingSet] = [:]
    public var notes: [ID: NoteLink] = [:]
    public var savedSearches: [ID: SavedSearch] = [:]
    public var checklists: [ID: Checklist] = [:]
    public var inspections: [ID: Inspection] = [:]
    public var pins: [ID: DrawingPin] = [:]
    public var visits: [ID: Visit] = [:]
    public var settings = ArchiveSettings()

    public init() {}

    enum CodingKeys: String, CodingKey { case assetTypes, assets, media, files, drawings, drawingSets, notes, savedSearches, checklists, inspections, pins, visits, settings }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        assetTypes = try c.decodeIfPresent([ID: AssetType].self, forKey: .assetTypes) ?? [:]
        assets = try c.decodeIfPresent([ID: Asset].self, forKey: .assets) ?? [:]
        media = try c.decodeIfPresent([ID: MediaItem].self, forKey: .media) ?? [:]
        files = try c.decodeIfPresent([ID: FileDocument].self, forKey: .files) ?? [:]
        drawings = try c.decodeIfPresent([ID: Drawing].self, forKey: .drawings) ?? [:]
        drawingSets = try c.decodeIfPresent([ID: DrawingSet].self, forKey: .drawingSets) ?? [:]
        notes = try c.decodeIfPresent([ID: NoteLink].self, forKey: .notes) ?? [:]
        savedSearches = try c.decodeIfPresent([ID: SavedSearch].self, forKey: .savedSearches) ?? [:]
        checklists = try c.decodeIfPresent([ID: Checklist].self, forKey: .checklists) ?? [:]
        inspections = try c.decodeIfPresent([ID: Inspection].self, forKey: .inspections) ?? [:]
        pins = try c.decodeIfPresent([ID: DrawingPin].self, forKey: .pins) ?? [:]
        visits = try c.decodeIfPresent([ID: Visit].self, forKey: .visits) ?? [:]
        settings = try c.decodeIfPresent(ArchiveSettings.self, forKey: .settings) ?? ArchiveSettings()
    }

    // MARK: Live records (not in the Trash)

    public var liveAssets: [Asset] {
        NameOrder.assets.sorted(assets.values.filter { $0.deletedAt == nil }) { $0.name }
    }
    public var liveMedia: [MediaItem] { media.values.filter { $0.deletedAt == nil }.sorted { $0.date > $1.date } }
    public var liveFiles: [FileDocument] { files.values.filter { $0.deletedAt == nil }.sorted { $0.modifiedAt > $1.modifiedAt } }
    public var liveDrawings: [Drawing] {
        NameOrder.drawings.sorted(drawings.values.filter { $0.deletedAt == nil }) { $0.number ?? $0.title }
    }
    public var sortedTypes: [AssetType] { assetTypes.values.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending } }

    public func type(of asset: Asset) -> AssetType? { asset.typeID.flatMap { assetTypes[$0] } }
    public func asset(_ id: ID?) -> Asset? { id.flatMap { assets[$0] }.flatMap { $0.deletedAt == nil ? $0 : nil } }

    // MARK: Asset tree

    public func children(of id: ID) -> [Asset] {
        assets.values.filter { $0.parentID == id && $0.deletedAt == nil }.sorted { NameOrder.before(($0.name, $0.id), ($1.name, $1.id)) }
    }

    /// The asset and every asset under it.
    public func subtree(of id: ID) -> Set<ID> {
        var found: Set<ID> = [id]
        var queue = [id]
        while let next = queue.popLast() {
            for child in assets.values where child.parentID == next && child.deletedAt == nil && !found.contains(child.id) {
                found.insert(child.id); queue.append(child.id)
            }
        }
        return found
    }

    /// Whether making `parent` the parent of `asset` would put it inside itself.
    public func wouldLoop(asset: ID, parent: ID?) -> Bool {
        var cursor = parent, seen: Set<ID> = []
        while let id = cursor, seen.insert(id).inserted {
            if id == asset { return true }
            cursor = self.asset(id)?.parentID
        }
        return false
    }

    /// "Reservoir 2 › Inlet valve chamber"
    public func path(of id: ID) -> String {
        var names: [String] = []
        var seen: Set<ID> = []
        var cursor = assets[id]
        while let a = cursor, !seen.contains(a.id) {
            names.insert(a.name, at: 0); seen.insert(a.id)
            cursor = a.parentID.flatMap { assets[$0] }
        }
        return names.joined(separator: " › ")
    }

    public func media(on assetID: ID, includingChildren: Bool = false) -> [MediaItem] {
        let ids = includingChildren ? subtree(of: assetID) : [assetID]
        return liveMedia.filter { $0.assetID.map(ids.contains) ?? false }
    }
    public func files(on assetID: ID) -> [FileDocument] { liveFiles.filter { $0.assetID == assetID } }
    /// Drawings linked to the asset, or to its type.
    public func drawings(for assetID: ID) -> [Drawing] {
        let typeID = assets[assetID]?.typeID
        return drawings.values.filter { $0.deletedAt == nil && ($0.assetIDs.contains(assetID) || (typeID.map($0.assetTypeIDs.contains) ?? false)) }
            .sorted { NameOrder.before(($0.number ?? $0.title, $0.id), ($1.number ?? $1.title, $1.id)) }
    }
    public func notes(assetID: ID? = nil, drawingID: ID? = nil) -> [NoteLink] {
        notes.values.filter { ($0.assetID != nil && $0.assetID == assetID) || ($0.drawingID != nil && $0.drawingID == drawingID) }
            .sorted { $0.createdAt < $1.createdAt }
    }

    // MARK: Matching a new photo to an asset (the Engineering Archive's resolveAsset)

    /// The nearest asset within the match radius, if the photo has a location; otherwise an asset named like one of
    /// the folders it came from, deepest folder first.
    public func matchAsset(latitude: Double?, longitude: Double?, folder: String?) -> ID? {
        if let latitude, let longitude {
            var best: (id: ID, distance: Double)?
            for asset in liveAssets {
                guard let aLat = asset.latitude, let aLon = asset.longitude else { continue }
                let d = Geo.distance(latitude, longitude, aLat, aLon)
                if d <= settings.matchRadiusMeters && d < (best?.distance ?? .infinity) { best = (asset.id, d) }
            }
            if let best { return best.id }
        }
        guard let folder else { return nil }
        let segments = folder.split(whereSeparator: { $0 == "/" || $0 == "\\" }).map { $0.trimmingCharacters(in: .whitespaces) }
        for segment in segments.reversed() where !segment.isEmpty {
            if let hit = liveAssets.first(where: { $0.name.compare(segment, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
                return hit.id
            }
        }
        return nil
    }

    /// Adds a newly imported photo or video: matched to an asset unless one is given. One filed on an asset by the
    /// person skips the review queue; one matched automatically or not at all waits for review.
    @discardableResult
    public mutating func add(_ item: MediaItem, onto assetID: ID? = nil) -> MediaItem {
        var item = item
        if let assetID, asset(assetID) != nil {
            item.assetID = assetID
            item.needsReview = false
        } else {
            item.assetID = matchAsset(latitude: item.latitude, longitude: item.longitude, folder: item.sourceFolder)
            item.needsReview = true
        }
        media[item.id] = item
        return item
    }

    // MARK: Inspections (the Engineering Archive's inspectionsDue)

    public struct InspectionDue: Hashable, Identifiable, Sendable {
        public let id: ID
        public let name: String
        public let intervalDays: Int
        public let lastInspectedAt: Date?
        public let dueAt: Date
        public let overdue: Bool
        public func daysLeft(from now: Date) -> Int { Int((dueAt.timeIntervalSince(now) / 86_400).rounded(.down)) }
    }

    /// Assets with an inspection interval, soonest due first. Due = the last inspection (or when the asset was added)
    /// plus the interval.
    public func inspectionsDue(now: Date = Date()) -> [InspectionDue] {
        liveAssets.compactMap { inspectionDue(for: $0, now: now) }.sorted { $0.dueAt < $1.dueAt }
    }

    /// One asset's, or nil when it has no interval.
    public func inspectionDue(for a: Asset, now: Date = Date()) -> InspectionDue? {
        guard a.deletedAt == nil, let days = a.inspectionIntervalDays, days > 0 else { return nil }
        let due = (a.lastInspectedAt ?? a.createdAt).addingTimeInterval(Double(days) * 86_400)
        return InspectionDue(id: a.id, name: a.name, intervalDays: days, lastInspectedAt: a.lastInspectedAt, dueAt: due, overdue: due < now)
    }

    public mutating func markInspected(_ id: ID, at date: Date = Date()) {
        // An entry in its history, as the Engineering Archive does.
        _ = try? recordInspection(on: id, at: date, now: max(date, Date()))
    }

    // MARK: Search (the Engineering Archive's runSearch)

    public struct SearchResults: Hashable, Sendable {
        public var assets: [Asset] = []
        public var media: [MediaItem] = []
        public var files: [FileDocument] = []
        public var drawings: [Drawing] = []
        /// The words around the match, for a file or drawing whose own details don't show why it was found (0.12).
        public var snippets: [ID: String] = [:]
        public init() {}
        public var isEmpty: Bool { assets.isEmpty && media.isEmpty && files.isEmpty && drawings.isEmpty }
    }

    /// Every word must appear somewhere in a record (names, notes, places, camera, tags, the asset it's on, text read
    /// from a file, a drawing's title block), case and accents ignored.
    public func search(_ query: String, limit: Int = 50) -> SearchResults {
        let words = Search.words(query)
        guard !words.isEmpty else { return SearchResults() }
        let pinText = Dictionary(grouping: pins.values, by: \.drawingID).mapValues { $0.compactMap(\.text) }
        func hit(_ fields: [String?]) -> Bool { Search.matches(words, in: fields) }
        let assetName = { (id: ID?) in self.asset(id)?.name }
        var r = SearchResults()
        r.assets = Array(liveAssets.filter { a in hit([a.name, a.notes, a.address, type(of: a)?.label, a.parentID.flatMap { assets[$0]?.name }]) }.prefix(limit))
        r.media = Array(liveMedia.filter { m in
            hit([m.fileName, m.caption, m.placeName, m.cameraMake, m.cameraModel, m.lensModel, m.sourceFolder, assetName(m.assetID)] + m.tags)
        }.prefix(limit))
        r.files = Array(liveFiles.filter { f in hit([f.fileName, f.category, f.notes, f.revisionLabel, f.text, assetName(f.assetID)]) }.prefix(limit))
        r.drawings = Array(liveDrawings.filter { d in
            hit([d.number, d.title, d.revision, d.discipline, d.status, d.notes, d.address, d.fileID.flatMap { files[$0]?.text }]
                + d.assetIDs.map { assetName($0) } + d.assetTypeIDs.map { assetTypes[$0]?.label } + (pinText[d.id] ?? []))
        }.prefix(limit))
        for f in r.files where !hit([f.fileName, f.category, f.revisionLabel, assetName(f.assetID)]) {
            r.snippets[f.id] = Search.snippet([f.text, f.notes], query)
        }
        for d in r.drawings where !hit([d.number, d.title, d.revision, d.discipline, d.status]) {
            r.snippets[d.id] = Search.snippet((pinText[d.id] ?? []) + [d.notes, d.fileID.flatMap { files[$0]?.text }], query)
        }
        return r
    }

    // MARK: Duplicates

    public struct DuplicateGroup: Hashable, Identifiable, Sendable {
        public let checksum: String
        /// Oldest first: the one to keep.
        public let items: [MediaItem]
        public var id: String { checksum }
        public var wastedBytes: Int { items.dropFirst().reduce(0) { $0 + $1.fileSize } }
    }

    /// Photos and videos stored more than once (the same bytes), biggest waste first.
    public func duplicates() -> [DuplicateGroup] {
        Dictionary(grouping: liveMedia.filter { !$0.checksum.isEmpty }, by: \.checksum)
            .filter { $0.value.count > 1 }
            .map { DuplicateGroup(checksum: $0.key, items: $0.value.sorted { ($0.importedAt, $0.id) < ($1.importedAt, $1.id) }) }
            .sorted { ($0.wastedBytes, $0.checksum) > ($1.wastedBytes, $1.checksum) }
    }

    /// An item already in the archive with the same bytes, to warn before importing it again.
    public func existing(checksum: String) -> MediaItem? {
        liveMedia.first { !checksum.isEmpty && $0.checksum == checksum }
    }

    // MARK: Trash

    public mutating func trash(media ids: [ID], at date: Date = Date()) { for id in ids { media[id]?.deletedAt = date } }
    public mutating func trash(file id: ID, at date: Date = Date()) { files[id]?.deletedAt = date }
    public mutating func trash(drawing id: ID, at date: Date = Date()) { drawings[id]?.deletedAt = date }

    /// Deleting an asset: it goes to the Trash; what's on it stays in the archive, unassigned; its sub-assets move up
    /// to its parent. Restoring it puts them back.
    public mutating func trash(asset id: ID, at date: Date = Date()) {
        guard let a = assets[id], a.deletedAt == nil else { return }
        var was = Asset.Unlinked()
        was.parts = assets.values.filter { $0.parentID == id }.map(\.id).sorted()
        was.media = media.values.filter { $0.assetID == id }.map(\.id).sorted()
        was.reviewed = was.media.filter { media[$0]?.needsReview == false }
        was.files = files.values.filter { $0.assetID == id }.map(\.id).sorted()
        was.drawings = drawings.values.filter { $0.assetIDs.contains(id) }.map(\.id).sorted()
        assets[id]?.unlinked = was
        assets[id]?.deletedAt = date
        for child in assets.values where child.parentID == id { assets[child.id]?.parentID = a.parentID }
        for m in media.values where m.assetID == id { media[m.id]?.assetID = nil; media[m.id]?.needsReview = true }
        for f in files.values where f.assetID == id { files[f.id]?.assetID = nil }
        for d in drawings.values where d.assetIDs.contains(id) { drawings[d.id]?.assetIDs.removeAll { $0 == id } }
    }

    public struct TrashContents: Hashable, Sendable {
        public var assets: [Asset] = []
        public var media: [MediaItem] = []
        public var files: [FileDocument] = []
        public var drawings: [Drawing] = []
        public var isEmpty: Bool { assets.isEmpty && media.isEmpty && files.isEmpty && drawings.isEmpty }
    }

    public var trashContents: TrashContents {
        TrashContents(assets: assets.values.filter { $0.deletedAt != nil }.sorted { $0.deletedAt! > $1.deletedAt! },
                      media: media.values.filter { $0.deletedAt != nil }.sorted { $0.deletedAt! > $1.deletedAt! },
                      files: files.values.filter { $0.deletedAt != nil }.sorted { $0.deletedAt! > $1.deletedAt! },
                      drawings: drawings.values.filter { $0.deletedAt != nil }.sorted { $0.deletedAt! > $1.deletedAt! })
    }

    public mutating func restore(_ id: ID) {
        if let a = assets[id], a.deletedAt != nil { relink(a) }
        assets[id]?.deletedAt = nil
        media[id]?.deletedAt = nil
        files[id]?.deletedAt = nil
        drawings[id]?.deletedAt = nil
    }

    /// Puts back what was on a deleted asset, leaving alone anything filed somewhere else since.
    private mutating func relink(_ a: Asset) {
        guard let was = a.unlinked else { return }
        let reviewed = Set(was.reviewed)
        for p in was.parts where assets[p]?.parentID == a.parentID && assets[p] != nil { assets[p]?.parentID = a.id }
        for m in was.media where media[m] != nil && media[m]?.assetID == nil {
            media[m]?.assetID = a.id
            if reviewed.contains(m) { media[m]?.needsReview = false }
        }
        for f in was.files where files[f] != nil && files[f]?.assetID == nil { files[f]?.assetID = a.id }
        for d in was.drawings where drawings[d]?.assetIDs.contains(a.id) == false { drawings[d]?.assetIDs.append(a.id) }
        assets[a.id]?.unlinked = nil
    }

    /// Removes for good everything in the Trash longer than the retention period (all of it with `everything`), and
    /// returns the ids whose stored bytes the app should delete too.
    @discardableResult
    public mutating func purge(now: Date = Date(), everything: Bool = false) -> Set<ID> {
        let cutoff = now.addingTimeInterval(-Double(settings.trashRetentionDays) * 86_400)
        let old = { (d: Date?) in d.map { everything || $0 < cutoff } ?? false }
        var gone: Set<ID> = []
        for (id, a) in assets where old(a.deletedAt) {
            assets[id] = nil; gone.insert(id)
            for n in notes.values where n.assetID == id { notes[n.id] = nil }
            for i in inspections.values where i.assetID == id { inspections[i.id] = nil }
            for v in visits.values where v.assetID == id { deleteVisit(v.id) }
        }
        for (id, m) in media where old(m.deletedAt) { media[id] = nil; gone.insert(id) }
        for (id, f) in files where old(f.deletedAt) {
            files[id] = nil; gone.insert(id)
            for d in drawings.values where d.fileID == id { drawings[d.id]?.fileID = nil }
        }
        for (id, d) in drawings where old(d.deletedAt) {
            drawings[id] = nil; gone.insert(id)
            for n in notes.values where n.drawingID == id { notes[n.id] = nil }
            for p in pins.values where p.drawingID == id { pins[p.id] = nil }
        }
        return gone
    }

    // MARK: Drawings

    /// Other revisions of the same drawing number, newest revision first.
    public func revisions(of drawing: Drawing) -> [Drawing] {
        guard let number = drawing.number?.trimmingCharacters(in: .whitespaces), !number.isEmpty else { return [] }
        return liveDrawings.filter { $0.id != drawing.id && $0.number?.caseInsensitiveCompare(number) == .orderedSame }
            .sorted { Revision.order($0.revision, $1.revision) == .orderedDescending }
    }

    public func sheets(of setID: ID) -> [Drawing] {
        liveDrawings.filter { $0.setID == setID }.sorted { ($0.sheetNumber ?? 0) < ($1.sheetNumber ?? 0) }
    }

    public var disciplines: [String] { Array(Set(liveDrawings.compactMap(\.discipline))).sorted() }
    public var statuses: [String] { Array(Set(liveDrawings.compactMap(\.status))).sorted() }
    public var tags: [(name: String, count: Int)] {
        Dictionary(grouping: liveMedia.flatMap(\.tags), by: { $0 }).map { ($0.key, $0.value.count) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The revisions of a file, oldest first, including itself.
    public func fileRevisions(of id: ID) -> [FileDocument] {
        guard let f = files[id] else { return [] }
        let root = f.revisionOfID ?? f.id
        return liveFiles.filter { $0.id == root || $0.revisionOfID == root }.sorted { $0.importedAt < $1.importedAt }
    }
}

public enum Search {
    /// Lower-cased, accent-free words of a query.
    public static func words(_ query: String) -> [String] {
        fold(query).split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    public static func matches(_ words: [String], in fields: [String?]) -> Bool {
        var short: [String] = [], long: [Data] = []
        for case let f? in fields { if f.utf8.count > FoldedTexts.long { long.append(FoldedTexts.shared.folded(f)) } else { short.append(f) } }
        let text = fold(short.joined(separator: " "))
        return words.allSatisfy { w in text.contains(w) || (!long.isEmpty && { let b = Data(w.utf8); return long.contains { $0.range(of: b) != nil } }()) }
    }

    /// The words around a match, for showing why something was found: the whole phrase if one of the texts has it, else
    /// its longest word. Line breaks and runs of spaces show as one space.
    public static func snippet(_ texts: [String?], _ query: String, around: Int = 70) -> String? {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let longest = words.max(by: { $0.count < $1.count }) else { return nil }
        let texts = texts.compactMap { $0 }
        func at(_ find: (String) -> Range<String.Index>?) -> String? {
            for t in texts {
                guard let r = find(t) else { continue }
                let from = t.index(r.lowerBound, offsetBy: -around, limitedBy: t.startIndex) ?? t.startIndex
                let to = t.index(r.upperBound, offsetBy: around, limitedBy: t.endIndex) ?? t.endIndex
                let shown = t[from..<to].split(whereSeparator: \.isWhitespace).joined(separator: " ")
                return (from > t.startIndex ? "…" : "") + shown + (to < t.endIndex ? "…" : "")
            }
            return nil
        }
        let phrase = words.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "\\s+")
        return at { $0.range(of: phrase, options: [.regularExpression, .caseInsensitive]) }
            ?? at { $0.range(of: longest, options: [.caseInsensitive, .diacriticInsensitive]) }
    }

    static func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")) }
}

/// Sorts by name the way people expect ("Pump 2" before "Pump 10"), which is slow, so the order is remembered: a list
/// whose names haven't changed since is put back in it without comparing them again.
final class NameOrder: @unchecked Sendable {
    static let assets = NameOrder(), drawings = NameOrder()
    private let lock = NSLock()
    private var known: [ID: (name: String, place: Int)] = [:]

    /// By name, and by ID when the names are the same, so the order never changes by itself.
    static func before(_ a: (name: String, id: ID), _ b: (name: String, id: ID)) -> Bool {
        switch a.name.localizedStandardCompare(b.name) {
        case .orderedAscending: return true
        case .orderedDescending: return false
        case .orderedSame: return a.id < b.id
        }
    }

    func sorted<T: Identifiable>(_ items: [T], name: (T) -> String) -> [T] where T.ID == ID {
        lock.lock()
        let known = self.known
        lock.unlock()
        var places: [(place: Int, item: T)] = []
        places.reserveCapacity(items.count)
        for item in items {
            guard let k = known[item.id], k.name == name(item) else { places = []; break }
            places.append((k.place, item))
        }
        if places.count == items.count { return places.sorted { $0.place < $1.place }.map(\.item) }
        let named = items.map { (key: (name: name($0), id: $0.id), item: $0) }.sorted { Self.before($0.key, $1.key) }
        var next: [ID: (name: String, place: Int)] = [:]
        for (i, n) in named.enumerated() { next[n.key.id] = (n.key.name, i) }
        lock.lock()
        self.known = next
        lock.unlock()
        return named.map(\.item)
    }
}

/// Documents' text made ready to search and kept, so typing a search doesn't fold every long document again at each letter.
final class FoldedTexts: @unchecked Sendable {
    static let shared = FoldedTexts()
    /// Shorter ones are quicker to fold than to look up.
    static let long = 2_000
    /// Bytes kept before starting again.
    static let most = 60_000_000
    private let lock = NSLock()
    private var kept: [String: Data] = [:]
    private(set) var size = 0

    func folded(_ text: String) -> Data {
        lock.lock()
        if let d = kept[text] { lock.unlock(); return d }
        lock.unlock()
        let d = Data(Search.fold(text).utf8)
        lock.lock()
        defer { lock.unlock() }
        if size + d.count > Self.most { kept = [:]; size = 0 }
        if kept.updateValue(d, forKey: text) == nil { size += d.count }
        return d
    }
}

public enum Revision {
    /// Orders revision labels the way drawing registers do: numbers numerically, letters alphabetically, P1 < P2,
    /// and letters after preliminary "P" revisions (A after P3).
    public static func order(_ a: String?, _ b: String?) -> ComparisonResult {
        func key(_ s: String?) -> (Int, Int, String) {
            let t = (s ?? "").trimmingCharacters(in: .whitespaces).uppercased()
            if t.isEmpty { return (0, 0, "") }
            if let n = Int(t) { return (2, n, "") }
            if t.hasPrefix("P"), let n = Int(t.dropFirst()) { return (1, n, "") }
            return (3, 0, t)
        }
        let ka = key(a), kb = key(b)
        if ka == kb { return .orderedSame }
        return (ka.0, ka.1, ka.2) < (kb.0, kb.1, kb.2) ? .orderedAscending : .orderedDescending
    }
}
