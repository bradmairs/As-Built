import Foundation

// One function per Engineering Archive endpoint the native app uses, named after the web app's api client
// (frontend/src/api/client.ts) so a change there is easy to find here. Pass NSNull() to send JSON null.

extension APIClient {
    // Auth
    func me() async throws -> AuthUser { try await get("/auth/me") }
    func login(username: String, password: String) async throws -> LoginResult {
        try await post("/auth/login", body: ["username": username, "password": password])
    }
    func verifyTotp(challengeToken: String, code: String) async throws -> AuthUser {
        try await post("/auth/login/verify-totp", body: ["challengeToken": challengeToken, "code": code])
    }
    func logout() async throws { try await postVoid("/auth/logout") }
    func changePassword(current: String, new: String) async throws {
        try await postVoid("/auth/change-password", body: ["currentPassword": current, "newPassword": new])
    }
    func sessions() async throws -> [AuthSession] { try await get("/auth/sessions") }
    func revokeSession(_ id: String) async throws { try await delete("/auth/sessions/\(id)") }

    func totpStatus() async throws -> TotpStatus { try await get("/auth/2fa/status") }
    func totpSetup() async throws -> TotpSetup { try await post("/auth/2fa/setup") }
    func totpEnable(code: String) async throws { try await postVoid("/auth/2fa/enable", body: ["code": code]) }
    func totpDisable(password: String) async throws { try await postVoid("/auth/2fa/disable", body: ["password": password]) }

    // Stats
    func stats() async throws -> Stats { try await get("/stats") }
    func activity(days: Int = 30) async throws -> ActivityStats {
        try await get("/stats/activity", query: ["days": "\(days)", "tzOffset": "\(-TimeZone.current.secondsFromGMT() / 60)"])
    }
    func inspectionsDue() async throws -> [InspectionDue] { try await get("/assets/inspections-due") }

    // Search
    func search(_ q: String) async throws -> SearchResponse { try await get("/search", query: ["q": q]) }
    func askSearch(_ question: String) async throws -> AskSearchResponse { try await get("/search/ask", query: ["question": question]) }

    // Media
    struct MediaQuery: Hashable {
        var assetId: String?
        var kind: MediaKind?
        var tag: String?
        var q: String?
        var unassigned = false
        var needsReview = false
        var from: String?
        var to: String?
        var page = 1
        var pageSize = 60
    }
    func media(_ m: MediaQuery) async throws -> Paginated<MediaItem> {
        try await get("/media", query: [
            "assetId": m.assetId, "kind": m.kind?.rawValue, "tag": m.tag, "q": m.q,
            "unassigned": m.unassigned ? "true" : nil, "needsReview": m.needsReview ? "true" : nil,
            "from": m.from, "to": m.to, "page": "\(m.page)", "pageSize": "\(m.pageSize)",
        ])
    }
    func mediaItem(_ id: String) async throws -> MediaItem { try await get("/media/\(id)") }
    func updateMedia(_ id: String, _ body: [String: Any]) async throws -> MediaItem { try await patch("/media/\(id)", body: body) }
    func deleteMedia(_ id: String) async throws { try await delete("/media/\(id)") }
    func analyzeMedia(_ id: String) async throws -> MediaItem { try await post("/media/\(id)/analyze") }
    func applySuggestedName(_ id: String) async throws -> MediaItem { try await post("/media/\(id)/apply-suggested-name") }
    func renameMedia(_ id: String, name: String) async throws -> MediaItem { try await post("/media/\(id)/rename", body: ["name": name]) }
    func bulkAssign(_ ids: [String], assetId: String?) async throws -> CountResponse {
        try await post("/media/bulk-assign", body: ["ids": ids, "assetId": assetId.map { $0 as Any } ?? NSNull()])
    }
    func bulkTag(_ ids: [String], tagNames: [String]) async throws -> CountResponse {
        try await post("/media/bulk-tag", body: ["ids": ids, "tagNames": tagNames])
    }
    func bulkDelete(_ ids: [String]) async throws -> CountResponse { try await post("/media/bulk-delete", body: ["ids": ids]) }
    func duplicates() async throws -> DuplicatesResponse { try await get("/media/duplicates") }
    func tags() async throws -> [TagCount] { try await get("/tags") }
    func geo() async throws -> [MediaGeoItem] { (try await get("/media/geo") as GeoResponse).items }
    func uploadMedia(data: Data, fileName: String, mimeType: String, assetId: String?, latitude: Double?, longitude: Double?) async throws -> MediaItem {
        var fields: [String: String] = [:]
        if let assetId { fields["assetId"] = assetId }
        if let latitude, let longitude { fields["latitude"] = "\(latitude)"; fields["longitude"] = "\(longitude)" }
        return try await upload("/upload", fields: fields, fileName: fileName, mimeType: mimeType, file: data)
    }

    // Assets
    func assets(assetTypeId: String? = nil) async throws -> [Asset] { try await get("/assets", query: ["assetTypeId": assetTypeId]) }
    func asset(_ id: String) async throws -> Asset { try await get("/assets/\(id)") }
    func createAsset(_ body: [String: Any]) async throws -> Asset { try await post("/assets", body: body) }
    func updateAsset(_ id: String, _ body: [String: Any]) async throws -> Asset { try await patch("/assets/\(id)", body: body) }
    func deleteAsset(_ id: String) async throws { try await delete("/assets/\(id)") }
    func markInspected(_ id: String) async throws -> Asset { try await post("/assets/\(id)/mark-inspected") }
    func assetTypes() async throws -> [AssetType] { try await get("/asset-types") }
    func noteLinks(assetId: String? = nil, drawingId: String? = nil) async throws -> [NoteLink] {
        try await get("/note-links", query: ["assetId": assetId, "drawingId": drawingId])
    }

    func createNoteLink(assetId: String? = nil, drawingId: String? = nil, url: String, label: String?) async throws -> NoteLink {
        var body: [String: Any] = ["url": url]
        if let assetId { body["assetId"] = assetId }
        if let drawingId { body["drawingId"] = drawingId }
        if let label, !label.isEmpty { body["label"] = label }
        return try await post("/note-links", body: body)
    }
    func deleteNoteLink(_ id: String) async throws { try await delete("/note-links/\(id)") }

    // Files
    func files(q: String? = nil, assetId: String? = nil, category: String? = nil, needsReview: Bool = false, page: Int = 1) async throws -> Paginated<FileDocument> {
        try await get("/files", query: ["q": q, "assetId": assetId, "category": category,
                                         "needsReview": needsReview ? "true" : nil, "page": "\(page)", "pageSize": "50"])
    }
    func updateFile(_ id: String, _ body: [String: Any]) async throws -> FileDocument { try await patch("/files/\(id)", body: body) }
    func fileRevisions(_ id: String) async throws -> [FileDocument] { try await get("/files/\(id)/revisions") }
    func fileSummary(_ id: String) async throws -> String {
        struct R: Decodable { let summary: String }
        return (try await post("/files/\(id)/ai/summary") as R).summary
    }
    func downloadFile(_ id: String, fileName: String) async throws -> URL { try await download("/files/\(id)/download", fileName: fileName) }
    func uploadFile(data: Data, fileName: String, mimeType: String, assetId: String?, category: String?, description: String?) async throws -> FileDocument {
        var fields: [String: String] = [:]
        if let assetId { fields["assetId"] = assetId }
        if let category, !category.isEmpty { fields["category"] = category }
        if let description, !description.isEmpty { fields["description"] = description }
        return try await upload("/files/upload", fields: fields, fileName: fileName, mimeType: mimeType, file: data)
    }

    // Drawings
    func drawings(q: String? = nil, assetId: String? = nil, discipline: String? = nil, status: String? = nil) async throws -> [Drawing] {
        try await get("/drawings", query: ["q": q, "assetId": assetId, "discipline": discipline, "status": status])
    }
    func drawing(_ id: String) async throws -> Drawing { try await get("/drawings/\(id)") }
    func drawingFacets() async throws -> DrawingFacets { try await get("/drawings/facets") }
    func drawingSets() async throws -> [DrawingSet] { try await get("/drawing-sets") }
    func drawingSet(_ id: String) async throws -> DrawingSet { try await get("/drawing-sets/\(id)") }

    // Scans (admin)
    func startScan(_ target: String) async throws -> IDResponse { try await post("/scan", body: ["target": target]) }
    func scans() async throws -> [ScanRun] { try await get("/scan") }
}
