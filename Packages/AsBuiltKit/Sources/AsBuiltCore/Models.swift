import Foundation

// As-Built's records. The app saves each as JSON in a thin SwiftData record (synced through the person's private
// iCloud database), and the bytes of photos, videos and files separately. These mirror the Engineering Archive's
// tables (backend/prisma/schema.prisma there), without anything a server needs (users, sessions, API keys, scans).
// Every field has a default, so a record saved by an older or newer version still decodes.

public typealias ID = String

public func newID() -> ID { UUID().uuidString }

/// A saved record. Stored as JSON, and read back with `Records.decode`, which fills in any field the JSON lacks with its
/// default: a record saved by an older version (or synced from a newer one) still reads.
public protocol Record: Codable, Sendable {
    init()
}

public enum Records {
    public static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    public static func encode<T: Record>(_ value: T) throws -> Data { try encoder.encode(value) }

    public static func decode<T: Record>(_ type: T.Type, from data: Data) throws -> T {
        // As it is, nearly always. One from an older version has no value for a newer field: that gets its default.
        if let v = try? JSONDecoder().decode(T.self, from: data) { return v }
        let defaults = try JSONSerialization.jsonObject(with: encoder.encode(T())) as? [String: Any] ?? [:]
        guard let stored = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Not a JSON object"))
        }
        let merged = defaults.merging(stored) { _, new in new }
        return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: merged))
    }
}

public struct AssetType: Record, Hashable, Identifiable {
    public init() {}
    public var id: ID = newID()
    public var label: String = ""
    /// A CSS-style hex colour, e.g. "#1d4ed8".
    public var color: String?
    public var symbol: String?
    public var createdAt: Date = Date()

    public init(id: ID = newID(), label: String, color: String? = nil, symbol: String? = nil, createdAt: Date = Date()) {
        self.id = id; self.label = label; self.color = color; self.symbol = symbol; self.createdAt = createdAt
    }
}

public struct Asset: Record, Hashable, Identifiable {
    public init() {}
    public var id: ID = newID()
    public var name: String = ""
    public var typeID: ID?
    /// The asset this one is part of (a pump inside a pump station).
    public var parentID: ID?
    public var notes: String?
    public var address: String?
    public var latitude: Double?
    public var longitude: Double?
    /// Inspect every so many days; nil for no schedule.
    public var inspectionIntervalDays: Int?
    public var lastInspectedAt: Date?
    /// 0.6: the area it serves, as GeoJSON text (a Polygon, MultiPolygon or a Feature holding one), drawn on the map.
    public var serviceAreaGeoJSON: String?
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    /// While it's in the Trash: what was on it, so restoring it puts everything back (0.11).
    public var unlinked: Unlinked?

    public struct Unlinked: Codable, Hashable, Sendable {
        public init() {}
        public var parts: [ID] = []
        public var media: [ID] = []
        /// Those of the photos that had been reviewed.
        public var reviewed: [ID] = []
        public var files: [ID] = []
        public var drawings: [ID] = []
    }

    public init(id: ID = newID(), name: String, typeID: ID? = nil, parentID: ID? = nil, notes: String? = nil,
                address: String? = nil, latitude: Double? = nil, longitude: Double? = nil,
                inspectionIntervalDays: Int? = nil, lastInspectedAt: Date? = nil, createdAt: Date = Date()) {
        self.id = id; self.name = name; self.typeID = typeID; self.parentID = parentID; self.notes = notes
        self.address = address; self.latitude = latitude; self.longitude = longitude
        self.inspectionIntervalDays = inspectionIntervalDays; self.lastInspectedAt = lastInspectedAt
        self.createdAt = createdAt; self.updatedAt = createdAt
    }

    public var hasLocation: Bool { latitude != nil && longitude != nil }
}

public enum MediaKind: String, Codable, Hashable, Sendable { case photo, video }

public struct MediaItem: Record, Hashable, Identifiable {
    public init() {}
    public var id: ID = newID()
    public var fileName: String = ""
    public var kind: MediaKind = .photo
    public var fileSize: Int = 0
    /// SHA-256 of the bytes, for finding duplicates.
    public var checksum: String = ""
    public var capturedAt: Date?
    public var importedAt: Date = Date()
    public var width: Int?
    public var height: Int?
    public var durationSeconds: Double?
    public var cameraMake: String?
    public var cameraModel: String?
    public var lensModel: String?
    public var latitude: Double?
    public var longitude: Double?
    public var altitude: Double?
    /// A place name looked up from the location ("Shepparton VIC").
    public var placeName: String?
    /// Where it came from, as folders ("Site visits/Reservoir 2"), for matching an asset by folder name.
    public var sourceFolder: String?
    public var assetID: ID?
    public var needsReview: Bool = true
    public var tags: [String] = []
    public var caption: String?
    public var deletedAt: Date?
    /// 0.14: the photo this is a marked-up copy of.
    public var markupOf: ID?
    /// 0.15: the visit it was added on.
    public var visitID: ID?
    /// 0.16: when it was looked at for tags, so one that's taken off stays off.
    public var autoTaggedAt: Date?
    /// 0.17: what was measured in it with LiDAR, and whether that's shown in feet.
    public var measurements: [SiteMeasurement]?
    public var measuredImperial: Bool?

    public init(id: ID = newID(), fileName: String, kind: MediaKind, fileSize: Int = 0, checksum: String = "",
                capturedAt: Date? = nil, importedAt: Date = Date()) {
        self.id = id; self.fileName = fileName; self.kind = kind; self.fileSize = fileSize; self.checksum = checksum
        self.capturedAt = capturedAt; self.importedAt = importedAt
    }

    public var hasLocation: Bool { latitude != nil && longitude != nil }
    /// When it was taken, or else when it was added.
    public var date: Date { capturedAt ?? importedAt }
}

public struct FileDocument: Record, Hashable, Identifiable {
    public init() {}
    public var id: ID = newID()
    public var fileName: String = ""
    public var fileSize: Int = 0
    public var checksum: String = ""
    public var category: String?
    public var notes: String?
    public var importedAt: Date = Date()
    public var modifiedAt: Date = Date()
    public var assetID: ID?
    public var needsReview: Bool = true
    public var revisionLabel: String?
    /// The first file of a chain of revisions this one belongs to.
    public var revisionOfID: ID?
    /// Text read from the file on the device (a PDF's text, or OCR of a scan or picture).
    public var text: String?
    public var deletedAt: Date?
    /// 0.14: the file this is a marked-up copy of.
    public var markupOf: ID?
    /// 0.15: the visit it was added on.
    public var visitID: ID?

    public init(id: ID = newID(), fileName: String, fileSize: Int = 0, checksum: String = "", importedAt: Date = Date()) {
        self.id = id; self.fileName = fileName; self.fileSize = fileSize; self.checksum = checksum
        self.importedAt = importedAt; self.modifiedAt = importedAt
        self.category = FileCategory.guess(fileName)
    }

    public var fileExtension: String { (fileName as NSString).pathExtension.lowercased() }
}

public struct Drawing: Record, Hashable, Identifiable {
    public init() {}
    public var id: ID = newID()
    public var number: String?
    public var title: String = ""
    public var revision: String?
    public var discipline: String?
    public var status: String?
    public var drawingDate: Date?
    public var notes: String?
    public var latitude: Double?
    public var longitude: Double?
    public var address: String?
    public var fileID: ID?
    public var setID: ID?
    public var sheetNumber: Int?
    public var assetTypeIDs: [ID] = []
    public var assetIDs: [ID] = []
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    public init(id: ID = newID(), number: String? = nil, title: String, revision: String? = nil, createdAt: Date = Date()) {
        self.id = id; self.number = number; self.title = title; self.revision = revision
        self.createdAt = createdAt; self.updatedAt = createdAt
    }

    /// "WS-001 Rev B · Site plan"
    public var displayName: String {
        [number, revision.map { "Rev \($0)" }].compactMap { $0 }.joined(separator: " ") + (number == nil ? title : " · \(title)")
    }
}

public struct DrawingSet: Record, Hashable, Identifiable {
    public init() {}
    public var id: ID = newID()
    public var name: String = ""
    public var notes: String?
    /// The multi-sheet PDF it was split from.
    public var fileID: ID?
    public var createdAt: Date = Date()
    public var deletedAt: Date?

    public init(id: ID = newID(), name: String, fileID: ID? = nil, createdAt: Date = Date()) {
        self.id = id; self.name = name; self.fileID = fileID; self.createdAt = createdAt
    }
}

/// A link to a note in Obsidian (obsidian://…), or any web page, on an asset or a drawing.
public struct NoteLink: Record, Hashable, Identifiable {
    public init() {}
    public var id: ID = newID()
    public var url: String = ""
    public var label: String = ""
    public var assetID: ID?
    public var drawingID: ID?
    public var createdAt: Date = Date()

    public init(id: ID = newID(), url: String, label: String, assetID: ID? = nil, drawingID: ID? = nil) {
        self.id = id; self.url = url; self.label = label; self.assetID = assetID; self.drawingID = drawingID
    }
}

public struct ArchiveSettings: Record, Hashable {
    /// A new photo goes on the nearest asset within this distance (the Engineering Archive's ASSET_MATCH_RADIUS_METERS).
    public var matchRadiusMeters: Double = 200
    /// Days a deleted item stays in the Trash.
    public var trashRetentionDays: Int = 30
    public init() {}
}
