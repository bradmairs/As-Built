import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import AsBuiltCore

/// 0.17.1: the picture model is one that's really on the server.
final class OllamaPicturesTests: XCTestCase {
    /// A stand-in server: its models, with what each can do.
    private final class Server: @unchecked Sendable {
        var tags: String
        var can: [String: String]
        var status = 200
        var asked: [String] = []
        init(_ tags: String, _ can: [String: String]) { self.tags = tags; self.can = can }

        func answer(_ r: URLRequest) throws -> (status: Int, data: Data) {
            if r.url?.path == "/api/tags" { asked.append("tags"); return (status, Data(tags.utf8)) }
            XCTAssertEqual(r.url?.absoluteString, "http://10.0.0.5:11434/api/show"); XCTAssertEqual(r.httpMethod, "POST")
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(r.httpBody)) as? [String: String])
            XCTAssertEqual(Array(body.keys), ["model"], "only a name is sent")
            let name = try XCTUnwrap(body["model"])
            asked.append(name)
            return can[name].map { (200, Data($0.utf8)) } ?? (404, Data())
        }
    }

    private let sees = #"{"capabilities":["completion","vision","tools"]}"#, reads = #"{"capabilities":["completion"]}"#

    private func find(_ s: Server, main: String = "", named: String = "") async throws -> String {
        let settings = AssistantSettings(provider: .ollama, models: [.ollama: main], ollamaURL: "10.0.0.5", ollamaPictureModel: named)
        return try await AssistantWire.findPictureModel(settings) { try s.answer($0) }
    }

    private func fails(_ s: Server, _ want: AssistantError) async {
        do { let m = try await find(s); XCTFail("picked \(m)") } catch { XCTAssertEqual(error as? AssistantError, want) }
    }

    func testTheSmallestThatReadsPictures() async throws {
        let s = Server(#"{"models":[{"name":"big","size":9000},{"name":"qwen3.5:latest","size":6600},{"name":"qwen3.5:4b","size":3400},{"name":"tiny","size":10}]}"#,
                       ["big": sees, "qwen3.5:latest": sees, "qwen3.5:4b": sees, "tiny": reads])
        let picked = try await find(s)
        XCTAssertEqual(picked, "qwen3.5:4b"); XCTAssertEqual(s.asked, ["tags", "tiny", "qwen3.5:4b"], "and it stops there")
        let own = try await find(s, main: "qwen3.5")
        XCTAssertEqual(own, "qwen3.5:latest", "the assistant's own model, if it can")
        let other = try await find(s, main: "tiny")
        XCTAssertEqual(other, "qwen3.5:4b", "its own can't")
    }

    func testOneTypedInIsUsed() async throws {
        let s = Server("{}", [:]), named = try await find(s, named: " my-model ")
        XCTAssertEqual(named, "my-model"); XCTAssertEqual(s.asked, [])
    }

    func testNeverOneThatRunsElsewhere() async throws {
        let tags = #"{"models":[{"name":"a:cloud","size":300},{"name":"b","size":300,"remote_host":"https://ollama.com:443"},{"name":"c:20b-cloud","size":1},{"name":"home","size":5000}]}"#
        let s = Server(tags, ["a:cloud": sees, "b": sees, "c:20b-cloud": sees, "home": sees])
        for main in ["", "a:cloud", "b"] { let m = try await find(s, main: main); XCTAssertEqual(m, "home", "pictures stay on their network") }
        s.can["home"] = #"{"capabilities":["completion","vision"],"remote_model":"x"}"#
        await fails(s, .noPictureModel)
    }

    func testNoneAndProblems() async {
        await fails(Server(#"{"models":[]}"#, [:]), .noPictureModel)
        await fails(Server(#"{"models":[{"name":"t","size":1},{"name":"gone","size":2},{"name":"embed","size":3}]}"#, ["t": reads, "embed": #"{"capabilities":["embedding","vision"]}"#]), .noPictureModel)
        let down = Server("", [:]); down.status = 502
        await fails(down, .http(502, ""))
        XCTAssertTrue(AssistantError.noPictureModel.localizedDescription.contains("Install one"))
    }

    func testOlderServers() {
        XCTAssertTrue(AssistantWire.ollamaReadsPictures(Data(#"{"details":{"families":["llama","clip"]}}"#.utf8)))
        XCTAssertTrue(AssistantWire.ollamaReadsPictures(Data(#"{"projector_info":{"clip.has_vision_encoder":true}}"#.utf8)))
        XCTAssertFalse(AssistantWire.ollamaReadsPictures(Data(#"{"details":{"families":["llama"]}}"#.utf8))); XCTAssertFalse(AssistantWire.ollamaReadsPictures(Data()))
    }
}
