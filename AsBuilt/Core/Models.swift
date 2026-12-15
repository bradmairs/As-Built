import Foundation

// Mirrors frontend/src/api/types.ts in the Engineering Archive (the web app). Dates stay as the server's ISO strings
// (see Formatting.swift) so a format change there can never stop a whole list from decoding. Most fields are optional
// for the same reason: the server may add or drop a field and the app should keep working.

enum Role: String, Codable, Hashable { case admin, viewer }
enum MediaKind: String, Codable, Hashable { case PHOTO, VIDEO }

struct AuthUser: Codable, Hashable {
    let username: String
    let role: Role
    var isAdmin: Bool { role == .admin }
}

/// POST /api/auth/login answers either a user (signed in) or a 2FA challenge.
struct LoginResult: Decodable {
    let username: String?
    let role: Role?
    let requiresTotp: Bool?
    let challengeToken: String?
}

struct AuthSession: Codable, Identifiable, Hashable {
    let id: String
    let createdAt: String
    let expiresAt: String
    let current: Bool
}

struct Paginated<T: Decodable>: Decodable {
    let items: [T]
    let total: Int
    let page: Int
    let pageSize: Int
}

struct AssetType: Codable, Identifiable, Hashable {
    let id: String
    let key: String
    let label: String
    let icon: String?
    let color: String?
}

struct AssetRef: Codable, Identifiable, Hashable {
    let id: String
    let name: String
}

struct AssetCounts: Codable, Hashable {
    let mediaItems: Int?
    let fileDocuments: Int?
    let children: Int?
}

struct Asset: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let assetTypeId: String?
    let assetType: AssetType?
    let description: String?
    let lat: Double?
    let lon: Double?
    let address: String?
    let parentId: String?
    let createdAt: String?
    let updatedAt: String?
    let inspectionIntervalDays: Int?
    let lastInspectedAt: String?
    let parent: AssetRef?
    let children: [Asset]?
    let _count: AssetCounts?
}

struct Tag: Codable, Identifiable, Hashable {
    let id: String
    let name: String
}

struct TagLink: Codable, Hashable { let tag: Tag }

struct MediaItem: Codable, Identifiable, Hashable {
    let id: String
    let relPath: String
    let fileName: String
    let kind: MediaKind
    let fileSize: Int?
    let capturedAt: String?
    let importedAt: String?
    let width: Int?
    let height: Int?
    let durationSec: Double?
    let cameraMake: String?
    let cameraModel: String?
    let lensModel: String?
    let gpsLat: Double?
    let gpsLon: Double?
    let gpsAltitude: Double?
    let locationName: String?
    let address: String?
    let thumbnailPath: String?
    let assetId: String?
    let asset: Asset?
    let needsReview: Bool?
    let tags: [TagLink]?
    let aiDescription: String?
    let aiSuggestedName: String?
    let aiSuggestedAsset: AssetRef?

    var tagNames: [String] { (tags ?? []).map(\.tag.name) }
}

struct MediaGeoItem: Codable, Identifiable, Hashable {
    let id: String
    let fileName: String
    let kind: MediaKind
    let gpsLat: Double
    let gpsLon: Double
    let capturedAt: String?
    let locationName: String?
    let asset: AssetRef?
}

struct GeoResponse: Decodable { let items: [MediaGeoItem] }

struct FileDocument: Codable, Identifiable, Hashable {
    let id: String
    let relPath: String
    let fileName: String
    let fileSize: Int?
    let category: String?
    let description: String?
    let importedAt: String?
    let modifiedAt: String?
    let assetId: String?
    let asset: Asset?
    let needsReview: Bool?
    let revisionLabel: String?
    let ocrText: String?
}

struct DrawingFileRef: Codable, Hashable {
    let id: String
    let fileName: String
    let relPath: String?
    let fileSize: Int?
}

struct DrawingSetRef: Codable, Hashable {
    let id: String
    let name: String
    let sheetCount: Int?
}

struct LabelRef: Codable, Identifiable, Hashable {
    let id: String
    let label: String
    let color: String?
}

struct DrawingRevision: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let revision: String?
    let status: String?
    let drawingDate: String?
}

struct Drawing: Codable, Identifiable, Hashable {
    let id: String
    let drawingNumber: String?
    let title: String
    let revision: String?
    let discipline: String?
    let status: String?
    let drawingDate: String?
    let description: String?
    let lat: Double?
    let lon: Double?
    let address: String?
    let fileId: String?
    let file: DrawingFileRef?
    let sheetNumber: Int?
    let set: DrawingSetRef?
    let assetTypes: [LabelRef]?
    let assets: [AssetRef]?
    let revisions: [DrawingRevision]?
}

struct DrawingFacets: Codable, Hashable {
    let disciplines: [String]
    let statuses: [String]
}

struct DrawingSet: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let description: String?
    let status: String
    let sheetCount: Int?
    let progress: Double?
    let error: String?
    let drawings: [Drawing]?
}

struct NoteLink: Codable, Identifiable, Hashable {
    let id: String
    let url: String
    let label: String
}

struct InspectionDue: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let inspectionIntervalDays: Int
    let lastInspectedAt: String?
    let dueAt: String
    let overdue: Bool
}

struct TypeCount: Codable, Hashable { let assets: Int }
struct StatsByType: Codable, Identifiable, Hashable {
    let id: String
    let label: String
    let color: String?
    let _count: TypeCount
}

struct Stats: Codable, Hashable {
    let totalMedia: Int
    let totalPhotos: Int
    let totalVideos: Int
    let unassignedMedia: Int
    let needsReview: Int
    let totalFiles: Int
    let filesNeedReview: Int
    let totalAssets: Int
    let byAssetType: [StatsByType]
    let aiEnabled: Bool?
    let ocrEnabled: Bool?
    let totalDrawings: Int?
    let totalDrawingSets: Int?
}

struct ActivityDay: Codable, Hashable, Identifiable {
    let date: String
    let media: Int
    let files: Int
    let drawings: Int
    var id: String { date }
}

struct RecentMedia: Codable, Identifiable, Hashable {
    let id: String
    let fileName: String
    let kind: MediaKind
    let capturedAt: String?
    let importedAt: String?
    let asset: AssetRef?
}

struct RecentDrawing: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let drawingNumber: String?
    let revision: String?
}

struct ActivityStats: Codable, Hashable {
    let days: [ActivityDay]
    let recentMedia: [RecentMedia]
    let recentDrawings: [RecentDrawing]
}

struct SearchResponse: Decodable {
    let query: String?
    let assets: [Asset]
    let media: [MediaItem]
    let files: [FileDocument]
    let drawings: [Drawing]
}

struct AskSearchResponse: Decodable {
    struct Interpretation: Decodable { let keywords: [String]; let from: String?; let to: String? }
    let assets: [Asset]
    let media: [MediaItem]
    let files: [FileDocument]
    let drawings: [Drawing]
    let interpretation: Interpretation?
    var plain: SearchResponse { SearchResponse(query: nil, assets: assets, media: media, files: files, drawings: drawings) }
}

struct TagCount: Decodable, Identifiable, Hashable {
    struct Count: Decodable, Hashable { let media: Int }
    let id: String
    let name: String
    let _count: Count?
}

struct DuplicateGroup: Decodable, Identifiable, Hashable {
    let checksum: String
    let count: Int
    let items: [MediaItem]
    var id: String { checksum }
}

struct DuplicatesResponse: Decodable {
    let groups: [DuplicateGroup]
    let totalDuplicateFiles: Int
    let wastedBytes: Int
}

struct TotpStatus: Decodable { let enabled: Bool }
struct TotpSetup: Decodable { let secret: String; let otpauthUrl: String }

struct ScanRun: Codable, Identifiable, Hashable {
    let id: String
    let target: String
    let status: String
    let startedAt: String
    let finishedAt: String?
    let filesScanned: Int
    let filesAdded: Int
}

struct IDResponse: Decodable { let id: String }
struct CountResponse: Decodable { let count: Int }

/// The server's `{ "error": "..." }` body.
struct ServerError: Decodable { let error: String }

extension Asset {
    /// The same asset with other children (an edit's answer doesn't carry them).
    init(copying a: Asset, children: [Asset]?) {
        self.init(id: a.id, name: a.name, assetTypeId: a.assetTypeId, assetType: a.assetType, description: a.description,
                  lat: a.lat, lon: a.lon, address: a.address, parentId: a.parentId, createdAt: a.createdAt,
                  updatedAt: a.updatedAt, inspectionIntervalDays: a.inspectionIntervalDays, lastInspectedAt: a.lastInspectedAt,
                  parent: a.parent, children: children, _count: a._count)
    }
}
