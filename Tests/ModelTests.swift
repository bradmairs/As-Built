import XCTest

/// The app's models must decode what the Engineering Archive server sends. These fixtures are trimmed from real
/// responses; when the server changes a response shape, add a fixture here.
final class ModelTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    func testMediaPage() throws {
        let page = try decode(Paginated<MediaItem>.self, """
        {"items":[{"id":"m1","relPath":"Mobile Uploads/2026-12-01/a.jpg","fileName":"a.jpg","kind":"PHOTO","fileSize":1234,
        "checksum":"x","capturedAt":"2026-12-01T03:04:05.000Z","importedAt":"2026-12-01T03:05:00.000Z","modifiedAt":"2026-12-01T03:05:00.000Z",
        "width":4032,"height":3024,"durationSec":null,"cameraMake":"Apple","cameraModel":"iPhone","lensModel":null,"gpsLat":-33.8,"gpsLon":151.2,
        "gpsAltitude":null,"locationName":"Pump Station 4","address":null,"thumbnailPath":"t.jpg","assetId":"a1",
        "asset":{"id":"a1","name":"Pump Station 4","assetTypeId":null,"description":null,"lat":null,"lon":null,"address":null,"parentId":null,
        "createdAt":"2026-01-01T00:00:00.000Z","updatedAt":"2026-01-01T00:00:00.000Z","deletedAt":null,"inspectionIntervalDays":null,
        "lastInspectedAt":null,"serviceAreaGeoJson":null},
        "needsReview":false,"tags":[{"tag":{"id":"t1","name":"valve"}}],"aiDescription":null,"aiSuggestedName":null,
        "aiSuggestedAssetId":null,"aiAnalyzedAt":null,"someNewField":42}],"total":1,"page":1,"pageSize":60}
        """)
        XCTAssertEqual(page.items.first?.tagNames, ["valve"])
        XCTAssertEqual(page.items.first?.asset?.name, "Pump Station 4")
    }

    func testLoginNeedsCode() throws {
        let r = try decode(LoginResult.self, #"{"requiresTotp":true,"challengeToken":"abc"}"#)
        XCTAssertEqual(r.requiresTotp, true)
        XCTAssertNil(r.username)
        let ok = try decode(LoginResult.self, #"{"username":"brad","role":"admin"}"#)
        XCTAssertEqual(ok.role, .admin)
    }

    func testDrawing() throws {
        let d = try decode(Drawing.self, """
        {"id":"d1","drawingNumber":"WS-001","title":"Site plan","revision":"B","discipline":"Civil","status":"Issued",
        "drawingDate":"2026-03-01","description":null,"lat":null,"lon":null,"address":null,"fileId":"f1",
        "file":{"id":"f1","fileName":"WS-001.pdf","relPath":"Drawings/WS-001.pdf","fileSize":10},"setId":null,"sheetNumber":null,"set":null,
        "assetTypes":[{"id":"t","label":"Reservoir","color":"#336699"}],"assets":[{"id":"a","name":"Res 1"}],
        "createdAt":"2026-03-01T00:00:00.000Z","updatedAt":"2026-03-01T00:00:00.000Z","revisions":[]}
        """)
        XCTAssertEqual(d.file?.fileName, "WS-001.pdf")
        XCTAssertEqual(d.assetTypes?.first?.label, "Reservoir")
    }

    func testStats() throws {
        let s = try decode(Stats.self, """
        {"totalMedia":3,"totalPhotos":2,"totalVideos":1,"unassignedMedia":0,"needsReview":1,"totalFiles":4,"filesNeedReview":0,
        "totalAssets":2,"byAssetType":[{"id":"t","label":"Pump","color":null,"_count":{"assets":2}}],"aiEnabled":false,"aiAnalyzed":0,
        "aiSuggestionsPending":0,"ocrEnabled":false,"totalDrawings":5,"totalDrawingSets":1}
        """)
        XCTAssertEqual(s.byAssetType.first?._count.assets, 2)
    }

    func testDates() {
        XCTAssertNotNil(Format.date("2026-12-01T03:04:05.000Z"))
        XCTAssertNotNil(Format.date("2026-12-01T03:04:05Z"))
        XCTAssertNotNil(Format.date("2026-12-01"))
        XCTAssertNil(Format.date("not a date"))
    }

    func testColours() {
        XCTAssertEqual(Format.rgb(hex: "#ffffff")?.r, 1)
        XCTAssertEqual(Format.rgb(hex: "#000")?.g, 0)
        XCTAssertNil(Format.rgb(hex: "blue"))
    }

    func testServerAddress() {
        XCTAssertEqual(APIClient.normalise("nas.local:8080")?.absoluteString, "http://nas.local:8080")
        XCTAssertEqual(APIClient.normalise("10.0.0.5:8080/")?.absoluteString, "http://10.0.0.5:8080")
        XCTAssertEqual(APIClient.normalise("archive.example.com")?.absoluteString, "https://archive.example.com")
        XCTAssertEqual(APIClient.normalise("http://archive.example.com")?.absoluteString, "http://archive.example.com")
        XCTAssertNil(APIClient.normalise("  "))
    }

    func testURLBuilding() {
        let c = APIClient(baseURL: URL(string: "http://nas.local:8080")!)
        XCTAssertEqual(c.url("/media", query: ["q": "pump 4", "kind": nil, "page": "2"]).absoluteString,
                       "http://nas.local:8080/api/media?page=2&q=pump%204")
    }

    func testAskSearch() throws {
        let r = try decode(AskSearchResponse.self, """
        {"query":"valves","assets":[],"media":[],"files":[],"drawings":[],
        "interpretation":{"keywords":["valve","reservoir"],"from":"2026-03-01T00:00:00.000Z"}}
        """)
        XCTAssertEqual(r.interpretation?.keywords, ["valve", "reservoir"])
        XCTAssertTrue(r.plain.media.isEmpty)
    }

    func testDuplicatesAndTags() throws {
        let d = try decode(DuplicatesResponse.self, #"{"groups":[{"checksum":"abc","count":2,"items":[]}],"totalDuplicateFiles":1,"wastedBytes":2048}"#)
        XCTAssertEqual(d.groups.first?.id, "abc")
        let t = try decode([TagCount].self, #"[{"id":"t","name":"valve","_count":{"media":4}}]"#)
        XCTAssertEqual(t.first?._count?.media, 4)
        let s = try decode(TotpSetup.self, #"{"secret":"JBSWY3DP","otpauthUrl":"otpauth://totp/x?secret=JBSWY3DP"}"#)
        XCTAssertEqual(s.secret, "JBSWY3DP")
    }
}
