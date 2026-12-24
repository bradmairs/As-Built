import Foundation

/// 0.13: everything in an archive, written into its export so it can be put back: `archive.json` holds each record as the
/// app keeps it, and where in the zip its photo or file is.
public struct Backup: Sendable {
    public static let fileName = "archive.json"
    static let format = 1

    public var archive: Archive
    /// Where each photo's, video's and file's bytes are in the zip.
    public var names: [ID: String]
    public var made: Date?
    /// Records that couldn't be read.
    public private(set) var unreadable = 0

    /// What's in the Trash is left out, as it is from the rest of the export.
    public init(of archive: Archive, names: [ID: String], made: Date = Date()) {
        var a = archive
        a.assets = a.assets.filter { $0.value.deletedAt == nil }
        a.media = a.media.filter { $0.value.deletedAt == nil }
        a.files = a.files.filter { $0.value.deletedAt == nil }
        a.drawings = a.drawings.filter { $0.value.deletedAt == nil }
        a.pins = a.pins.filter { a.drawings[$0.value.drawingID] != nil }
        self.archive = a; self.names = names; self.made = made
    }

    private struct File: Encodable { let format: Int, made: Date, names: [ID: String], archive: Archive }

    public func data() throws -> Data { try Records.encoder.encode(File(format: Self.format, made: made ?? Date(), names: names, archive: archive)) }

    public enum Problem: Error { case notABackup, newerVersion }

    /// Reads a record at a time, so one from an older version, or one that's damaged, doesn't stop the rest.
    public init(_ data: Data) throws {
        guard let top = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let format = top["format"] as? Int,
              let kinds = top["archive"] as? [String: Any] else { throw Problem.notABackup }
        guard format <= Self.format else { throw Problem.newerVersion }
        var bad = 0
        func read<T: Record>(_ kind: Archive.CodingKeys) -> [ID: T] {
            var out: [ID: T] = [:]
            for (id, value) in kinds[kind.rawValue] as? [String: Any] ?? [:] {
                if JSONSerialization.isValidJSONObject(value), let d = try? JSONSerialization.data(withJSONObject: value), let r = try? Records.decode(T.self, from: d) { out[id] = r } else { bad += 1 }
            }
            return out
        }
        var a = Archive()
        a.assetTypes = read(.assetTypes); a.assets = read(.assets); a.media = read(.media); a.files = read(.files)
        a.drawings = read(.drawings); a.drawingSets = read(.drawingSets); a.notes = read(.notes); a.savedSearches = read(.savedSearches)
        a.checklists = read(.checklists); a.inspections = read(.inspections); a.pins = read(.pins)
        a.visits = read(.visits)
        if let s = kinds["settings"], JSONSerialization.isValidJSONObject(s), let d = try? JSONSerialization.data(withJSONObject: s) {
            a.settings = (try? Records.decode(ArchiveSettings.self, from: d)) ?? a.settings
        }
        archive = a
        names = top["names"] as? [ID: String] ?? [:]
        made = (top["made"] as? Double).map { Date(timeIntervalSinceReferenceDate: $0) }
        unreadable = bad
    }
}

/// What putting a backup back did.
public struct RestoreResult: Hashable, Sendable {
    public var assets = 0, photos = 0, files = 0, drawings = 0, other = 0
    public init() {}
    public var total: Int { assets + photos + files + drawings + other }
}

extension Archive {
    /// Puts back what a backup has and this archive hasn't, or has in the Trash. What's here is never changed, however
    /// old the backup, so it's safe to do twice.
    @discardableResult
    public mutating func restore(from backup: Backup) -> RestoreResult {
        let b = backup.archive
        var r = RestoreResult()
        if assets.isEmpty && media.isEmpty && files.isEmpty && drawings.isEmpty { settings = b.settings }

        // A type made again by hand, or by the demo, is the same type.
        var types: [ID: ID] = [:]
        let byLabel = Dictionary(assetTypes.values.sorted { $0.id < $1.id }.map { ($0.label.lowercased(), $0.id) }, uniquingKeysWith: { a, _ in a })
        for t in b.assetTypes.values where assetTypes[t.id] == nil {
            if let same = byLabel[t.label.lowercased()] { types[t.id] = same } else { assetTypes[t.id] = t; r.other += 1 }
        }
        func type(_ id: ID) -> ID { types[id] ?? id }

        for var a in b.assets.values {
            if let here = assets[a.id] {
                if here.deletedAt != nil { restore(a.id); r.assets += 1 }
            } else { a.typeID = a.typeID.map(type); assets[a.id] = a; r.assets += 1 }
        }
        for m in b.media.values {
            if let here = media[m.id] { if here.deletedAt != nil { restore(m.id); r.photos += 1 } } else { media[m.id] = m; r.photos += 1 }
        }
        for f in b.files.values {
            if let here = files[f.id] { if here.deletedAt != nil { restore(f.id); r.files += 1 } } else { files[f.id] = f; r.files += 1 }
        }
        for var d in b.drawings.values {
            if let here = drawings[d.id] {
                if here.deletedAt != nil { restore(d.id); r.drawings += 1 }
            } else { d.assetTypeIDs = d.assetTypeIDs.map(type); drawings[d.id] = d; r.drawings += 1 }
        }
        func add<T>(_ from: [ID: T], _ to: inout [ID: T]) { for (id, v) in from where to[id] == nil { to[id] = v; r.other += 1 } }
        add(b.drawingSets, &drawingSets); add(b.notes, &notes); add(b.savedSearches, &savedSearches)
        add(b.checklists.mapValues { var c = $0; c.typeID = c.typeID.map(type); return c }, &checklists)
        add(b.pins, &pins); add(b.visits, &visits)
        let before = inspections
        add(b.inspections, &inspections)
        for id in Set(inspections.values.filter { before[$0.id] == nil }.map(\.assetID)) { syncLastInspected(id) }
        return r
    }
}
