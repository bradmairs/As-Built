import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// 0.17.1: which of the models on someone's Ollama server looks at pictures, when they haven't named one.
public struct OllamaModel: Equatable, Sendable {
    public let name: String
    public let size: Int
    /// It runs on ollama.com and is only listed here. It takes no space, so it would always be the smallest, and a picture
    /// given to it would leave the person's network.
    public let isRemote: Bool

    public init(name: String, size: Int, isRemote: Bool = false) { self.name = name; self.size = size; self.isRemote = isRemote }

    /// "qwen3.5" is "qwen3.5:latest".
    static func full(_ name: String) -> String { name.contains(":") ? name : name + ":latest" }
}

extension AssistantWire {
    public static func ollamaInstalled(_ data: Data) -> [OllamaModel] {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        return (json?["models"] as? [[String: Any]] ?? []).compactMap { m in
            guard let name = m["name"] as? String else { return nil }
            let elsewhere = ["remote_host", "remote_model"].contains { (m[$0] as? String)?.isEmpty == false }
            return OllamaModel(name: name, size: (m["size"] as? NSNumber)?.intValue ?? .max, isRemote: elsewhere || name.hasSuffix("cloud"))
        }
    }

    static func ollamaShowRequest(_ address: String, model: String) throws -> URLRequest {
        guard let base = AssistantSettings.ollamaBase(address) else { throw AssistantError.badAddress }
        var r = URLRequest(url: base.appendingPathComponent("api/show"))
        r.httpMethod = "POST"
        r.timeoutInterval = 10
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: ["model": model])
        return r
    }

    /// Whether /api/show says a model can look at a picture and answer. Older servers don't list what a model can do, but
    /// say when it has a part for pictures.
    static func ollamaReadsPictures(_ data: Data) -> Bool {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return false }
        if ["remote_host", "remote_model"].contains(where: { (json[$0] as? String)?.isEmpty == false }) { return false }
        if let can = json["capabilities"] as? [String] { return can.contains("vision") && can.contains("completion") }
        let families = (json["details"] as? [String: Any])?["families"] as? [String] ?? []
        return (json["projector_info"] as? [String: Any])?.isEmpty == false || families.contains { ["clip", "mllama"].contains($0) }
    }

    /// The order to try them in: the assistant's own model, then the smallest first, as the quickest. Never one that runs
    /// somewhere else.
    static func ollamaOrder(_ installed: [OllamaModel], main: String) -> [OllamaModel] {
        let main = OllamaModel.full(main)
        func own(_ m: OllamaModel) -> Int { OllamaModel.full(m.name) == main ? 0 : 1 }
        return installed.filter { !$0.isRemote }.sorted { (own($0), $0.size, $0.name) < (own($1), $1.size, $1.name) }
    }

    /// The model for pictures: the one typed in, else the first installed one that reads them. `fetch` sends a request and
    /// gives back its status and body. Only model names are sent.
    public static func findPictureModel(_ settings: AssistantSettings, fetch: (URLRequest) async throws -> (status: Int, data: Data)) async throws -> String {
        if let named = settings.pictureModel { return named }
        let list = try await fetch(try ollamaModelsRequest(settings.ollamaURL))
        guard (200..<300).contains(list.status) else { throw AssistantError.http(list.status, "") }
        for m in ollamaOrder(ollamaInstalled(list.data), main: settings.model(for: .ollama)) {
            let shown = try await fetch(try ollamaShowRequest(settings.ollamaURL, model: m.name))
            if (200..<300).contains(shown.status), ollamaReadsPictures(shown.data) { return m.name }
        }
        throw AssistantError.noPictureModel
    }
}
