import Foundation
import XCTest
@testable import AsBuiltCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class AssistantTests: XCTestCase {
    func consented(_ p: AssistantProvider) -> AssistantSettings {
        AssistantSettings(provider: p, ollamaURL: "192.168.1.20", consent: [p: AssistantConsent.version])
    }

    func testRequestsNeedKeyAndConsent() {
        XCTAssertThrowsError(try AssistantWire.request(consented(.claude), key: " ", system: "s", messages: [])) {
            XCTAssertEqual($0 as? AssistantError, .noKey(.claude))
        }
        XCTAssertThrowsError(try AssistantWire.request(AssistantSettings(provider: .claude), key: "k", system: "s", messages: [])) {
            XCTAssertEqual($0 as? AssistantError, .noConsent)
        }
        XCTAssertThrowsError(try AssistantWire.request(AssistantSettings(provider: .ollama, ollamaURL: "not a host", consent: [.ollama: 1]), key: nil, system: "s", messages: []))
    }

    func testClaudeRequest() throws {
        let r = try AssistantWire.request(consented(.claude), key: "sk-test", system: "sys", messages: [AssistantMessage(role: .user, text: "hi")])
        XCTAssertEqual(r.url, AssistantWire.anthropicURL)
        XCTAssertEqual(r.value(forHTTPHeaderField: "x-api-key"), "sk-test")
        let body = try JSONSerialization.jsonObject(with: r.httpBody!) as! [String: Any]
        XCTAssertEqual(body["system"] as? String, "sys")
        XCTAssertEqual(body["model"] as? String, "claude-opus-5-5")
        XCTAssertEqual((body["messages"] as? [[String: String]])?.first?["content"], "hi")
    }

    func testOpenAIAndOllamaRequests() throws {
        var s = consented(.openai)
        s.models[.openai] = "gpt-x"
        let o = try AssistantWire.request(s, key: "k", system: "sys", messages: [])
        XCTAssertEqual(o.value(forHTTPHeaderField: "Authorization"), "Bearer k")
        let ob = try JSONSerialization.jsonObject(with: o.httpBody!) as! [String: Any]
        XCTAssertEqual(ob["model"] as? String, "gpt-x")
        XCTAssertEqual((ob["messages"] as? [[String: String]])?.first?["role"], "system")
        let l = try AssistantWire.request(consented(.ollama), key: nil, system: "sys", messages: [])
        XCTAssertEqual(l.url?.absoluteString, "http://192.168.1.20:11434/api/chat")
    }

    func testReplies() throws {
        let claude = #"{"content":[{"type":"text","text":" Hello "}],"stop_reason":"end_turn"}"#
        XCTAssertEqual(try AssistantWire.reply(.claude, status: 200, data: Data(claude.utf8)), "Hello")
        let refused = #"{"content":[],"stop_reason":"refusal"}"#
        XCTAssertThrowsError(try AssistantWire.reply(.claude, status: 200, data: Data(refused.utf8))) { XCTAssertEqual($0 as? AssistantError, .refused) }
        let openai = #"{"choices":[{"message":{"content":"Hi"},"finish_reason":"stop"}]}"#
        XCTAssertEqual(try AssistantWire.reply(.openai, status: 200, data: Data(openai.utf8)), "Hi")
        let ollama = #"{"message":{"content":"Yo"},"done_reason":"stop"}"#
        XCTAssertEqual(try AssistantWire.reply(.ollama, status: 200, data: Data(ollama.utf8)), "Yo")
        let bad = #"{"error":{"message":"invalid x-api-key"}}"#
        XCTAssertThrowsError(try AssistantWire.reply(.claude, status: 401, data: Data(bad.utf8))) {
            XCTAssertEqual($0 as? AssistantError, .http(401, "invalid x-api-key"))
        }
        XCTAssertEqual(AssistantWire.ollamaModels(Data(#"{"models":[{"name":"b"},{"name":"a"}]}"#.utf8)), ["a", "b"])
    }

    func testOllamaBase() {
        XCTAssertEqual(AssistantSettings.ollamaBase("10.0.0.5/")?.absoluteString, "http://10.0.0.5:11434")
        XCTAssertEqual(AssistantSettings.ollamaBase("https://ollama.example.com")?.absoluteString, "https://ollama.example.com")
        XCTAssertNil(AssistantSettings.ollamaBase(""))
        XCTAssertNil(AssistantSettings.ollamaBase("ftp://x"))
    }

    func testSettingsDecodeLeniently() throws {
        let s = try JSONDecoder().decode(AssistantSettings.self, from: Data(#"{"provider":"ollama"}"#.utf8))
        XCTAssertEqual(s.provider, .ollama)
        XCTAssertFalse(s.hasConsent(.ollama))
        XCTAssertEqual(s.model, "llama3.1")
    }

    func testAskContextFindsMatchesWithoutCoordinates() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let a = Demo.archive(now: now)
        let (system, user) = AssistantContext.ask("When was the reservoir roof last inspected?", archive: a, now: now)
        XCTAssertTrue(system.contains("[asset:ID]"))
        XCTAssertTrue(user.contains("Matching assets:"), user)
        XCTAssertTrue(user.lowercased().contains("reservoir"))
        XCTAssertTrue(user.contains("[asset:demo-"))
        for m in a.media.values { if let la = m.latitude { XCTAssertFalse(user.contains(String(la)), "no coordinates") } }
        XCTAssertEqual(AssistantContext.keywords("Show me the photos of the valves"), ["valves"])
        XCTAssertEqual(AssistantContext.keywords("Which drawing shows \"WS-101\", the inlet valve?"), ["shows", "ws-101", "inlet", "valve"])
    }

    func testReportContext() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let a = Demo.archive(now: now)
        let assetID = try XCTUnwrap(a.media.values.first(where: { $0.assetID != nil })?.assetID)
        let r = try XCTUnwrap(AssistantContext.report(assetID: assetID, archive: a, from: now.addingTimeInterval(-365 * 86_400), to: now, now: now))
        XCTAssertTrue(r.user.contains("[media:demo-"), r.user)
        XCTAssertTrue(r.system.contains("Follow-up actions"))
        XCTAssertNil(AssistantContext.report(assetID: "nope", archive: a, from: now, to: now))
    }

    func testLinkPieces() {
        XCTAssertEqual(AssistantLinks.pieces("See [asset:demo-a1] and [drawing:X-2]."),
                       [.text("See "), .link(.asset, "demo-a1"), .text(" and "), .link(.drawing, "X-2"), .text(".")])
        XCTAssertEqual(AssistantLinks.pieces("plain [note:1]"), [.text("plain [note:1]")])
    }
}

final class ProTests: XCTestCase {
    func testProducts() {
        XCTAssertEqual(Pro.products, ["com.bradmairs.asbuilt.pro.monthly", "com.bradmairs.asbuilt.pro.lifetime"])
        XCTAssertEqual(Pro.Feature.allCases.count, 10)
        for f in Pro.Feature.allCases { XCTAssertFalse(f.title.isEmpty || f.detail.isEmpty || f.symbol.isEmpty) }
    }

    func testFolderWatch() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let old = now.addingTimeInterval(-3600)
        let listed = [
            FolderWatch.Entry(path: "Reservoir 2/IMG_2.JPG", size: 10, modified: old.addingTimeInterval(5)),
            FolderWatch.Entry(path: "Reservoir 2/IMG_1.JPG", size: 10, modified: old),
            FolderWatch.Entry(path: "Reservoir 2/report.pdf", size: 10, modified: old),
            FolderWatch.Entry(path: ".hidden/IMG_3.JPG", size: 10, modified: old),
            FolderWatch.Entry(path: "IMG_new.JPG", size: 10, modified: now.addingTimeInterval(-5)),
        ]
        let first = FolderWatch.toImport(listed, seen: [], includeFiles: false, now: now)
        XCTAssertEqual(first.map(\.path), ["Reservoir 2/IMG_1.JPG", "Reservoir 2/IMG_2.JPG"])
        XCTAssertEqual(first.first?.folder, "Reservoir 2")
        XCTAssertNil(listed[4].folder)
        XCTAssertEqual(FolderWatch.toImport(listed, seen: [], includeFiles: true, now: now).count, 3)
        let seen = FolderWatch.remembered(["gone|1|1"], imported: first, listed: listed)
        XCTAssertEqual(seen.count, 2)
        XCTAssertTrue(FolderWatch.toImport(listed, seen: seen, includeFiles: false, now: now).isEmpty)
        let replaced = FolderWatch.Entry(path: "Reservoir 2/IMG_1.JPG", size: 11, modified: old.addingTimeInterval(60))
        XCTAssertEqual(FolderWatch.toImport([replaced], seen: seen, includeFiles: false, now: now).count, 1)
    }
}
