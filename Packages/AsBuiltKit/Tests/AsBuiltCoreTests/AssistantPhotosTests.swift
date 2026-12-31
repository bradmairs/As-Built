import XCTest
@testable import AsBuiltCore

final class AssistantPhotosTests: XCTestCase {
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private let taken = Date(timeIntervalSince1970: 1_709_649_000)  // 2024-03-05 14:30:00 UTC

    private func photo(_ id: ID = "p", tags: [String] = []) -> MediaItem {
        var m = MediaItem(id: id, fileName: "IMG_1.HEIC", kind: .photo, capturedAt: taken)
        m.tags = tags
        return m
    }

    private func settings(_ p: AssistantProvider, pictures: Bool = true) -> AssistantSettings {
        AssistantSettings(provider: p, ollamaURL: "10.0.0.5", consent: [p: AssistantConsent.version],
                          pictureConsent: pictures ? [p: AssistantConsent.pictureVersion] : [:])
    }

    private func body(_ s: AssistantSettings) throws -> [String: Any] {
        let r = try AssistantWire.request(s, key: "k", system: "sys", messages: [AssistantMessage(role: .user, text: "what")],
                                          pictures: [Data("jpeg".utf8)])
        return try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(r.httpBody)) as? [String: Any])
    }

    func testPicturesNeedTheirOwnConsent() throws {
        for p in AssistantProvider.allCases {
            XCTAssertThrowsError(try body(settings(p, pictures: false))) { XCTAssertEqual($0 as? AssistantError, .noPictureConsent) }
            var allowed = settings(p)
            allowed.ollamaPictureModel = "llava"
            XCTAssertNoThrow(try body(allowed))
        }
        var s = settings(.claude)
        s.consent = [:]
        XCTAssertFalse(s.hasPictureConsent(.claude), "pictures alone aren't enough")
        s = settings(.claude)
        s.withdraw(.claude)
        XCTAssertNil(s.pictureConsent[.claude])
        // Settings saved by 0.6 have agreed to no pictures.
        let old = try JSONDecoder().decode(AssistantSettings.self, from: Data(#"{"provider":"claude","consent":["claude",2]}"#.utf8))
        XCTAssertEqual(old.consent[.claude], 2)
        XCTAssertFalse(old.hasConsent(.claude), "0.15 sends a visit's notes too, so it asks again")
        XCTAssertFalse(old.hasPictureConsent(.claude))
        // Pictures allowed before 0.16 are asked about again: new photos can go by themselves now, if that's turned on.
        var before = settings(.claude)
        before.pictureConsent = [.claude: 1]
        XCTAssertFalse(before.hasPictureConsent(.claude))
        XCTAssertFalse(old.tagsNewPhotos)
        var auto = settings(.claude)
        auto.tagsNewPhotos = true
        XCTAssertTrue(try JSONDecoder().decode(AssistantSettings.self, from: JSONEncoder().encode(auto)).tagsNewPhotos)
        auto.withdraw(.claude)
        XCTAssertFalse(auto.tagsNewPhotos)
        let kept = try JSONDecoder().decode(AssistantSettings.self, from: JSONEncoder().encode(settings(.openai)))
        XCTAssertEqual(kept, settings(.openai))
    }

    func testEachProvidersPictures() throws {
        let b64 = Data("jpeg".utf8).base64EncodedString()
        let claude = try XCTUnwrap((body(settings(.claude))["messages"] as? [[String: Any]])?.last?["content"] as? [[String: Any]])
        let source = try XCTUnwrap(claude.first?["source"] as? [String: String])
        XCTAssertEqual(source, ["type": "base64", "media_type": "image/jpeg", "data": b64])
        XCTAssertEqual(claude.last?["text"] as? String, "what")

        let openai = try XCTUnwrap((body(settings(.openai))["messages"] as? [[String: Any]])?.last?["content"] as? [[String: Any]])
        XCTAssertEqual((openai.first?["image_url"] as? [String: String])?["url"], "data:image/jpeg;base64," + b64)

        XCTAssertThrowsError(try body(settings(.ollama)), "never a guess, and never the text model") { XCTAssertEqual($0 as? AssistantError, .noPictureModel) }
        var named = settings(.ollama)
        named.ollamaPictureModel = " llava "
        let ollama = try body(named)
        XCTAssertEqual(ollama["model"] as? String, "llava")
        let turn = try XCTUnwrap((ollama["messages"] as? [[String: Any]])?.last)
        XCTAssertEqual(turn["images"] as? [String], [b64])
        XCTAssertEqual(turn["content"] as? String, "what")
    }

    func testSuggestion() throws {
        var a = Archive()
        let chamber = Asset(id: "a1", name: "Valve Chamber 3"), dam = Asset(id: "a2", name: "Dam")
        a.assets = ["a1": chamber, "a2": dam]
        a.media["other"] = photo("other", tags: ["Corrosion"])
        let reply = """
        ```json
        {"description": "Underground valve chamber with blue gate valve, open.", "tags": ["corrosion", "Valve", "valve", "rust", 4, "null"]}
        ```
        """
        let s = try XCTUnwrap(AssistantPhotos.suggestion(reply, for: photo(tags: ["Rust"]), archive: a, calendar: utc))
        XCTAssertEqual(s.caption, "Underground valve chamber with blue gate valve, open.")
        XCTAssertEqual(s.tags, ["Corrosion", "Valve", "Chamber"], "the archive's spelling, then the list's, no repeats, none it already has, and what the sentence names")
        XCTAssertEqual(s.name, "2024-03-05_143000_underground-valve-chamber-with-blue-gate")
        XCTAssertEqual(s.assetID, "a1")

        var filed = photo()
        filed.assetID = "a2"
        XCTAssertNil(AssistantPhotos.suggestion(reply, for: filed, archive: a)?.assetID)
    }

    func testPlainAndEmptyReplies() {
        let a = Archive()
        XCTAssertEqual(AssistantPhotos.suggestion("\n\"A concrete spillway.\"\nHope that helps", for: photo(), archive: a)?.caption, "A concrete spillway.")
        XCTAssertNil(AssistantPhotos.suggestion("{\"tags\": []}", for: photo(), archive: a))
        XCTAssertNil(AssistantPhotos.suggestion("{\"description\": \"broken", for: photo(), archive: a))
        XCTAssertNil(AssistantPhotos.suggestion("  ", for: photo(), archive: a))
    }

    func testRequestSendsTagsOnly() {
        var a = Archive()
        a.assets["a1"] = Asset(id: "a1", name: "Secret Reservoir")
        a.media["p"] = photo(tags: ["pump"])
        let r = AssistantPhotos.request(archive: a)
        XCTAssertTrue(r.user.contains("pump"))
        XCTAssertTrue(r.user.contains("Reservoir"), "the usual tags are suggested too")
        XCTAssertFalse((r.system + r.user).contains("Secret"))
        XCTAssertFalse((r.system + r.user).contains("IMG_1"))
    }

    func testKeep() {
        var a = Archive()
        var mine = photo("mine", tags: ["Pump"])
        mine.caption = "My words"
        a.media = ["p": photo(), "mine": mine]
        let s = AssistantPhotos.Suggestion(caption: "A pump.", tags: ["pump", "leak"], name: "n", assetID: "a1")
        a.keep(s, for: "p"); a.keep(s, for: "mine"); a.keep(s, for: "gone")
        XCTAssertEqual(a.media["p"]?.caption, "A pump.")
        XCTAssertNil(a.media["p"]?.assetID, "a guess is never filed by itself")
        XCTAssertEqual(a.media["mine"]?.caption, "My words")
        XCTAssertEqual(a.media["mine"]?.tags, ["Pump", "leak"])
        XCTAssertEqual(a.media.count, 2)
    }
}
