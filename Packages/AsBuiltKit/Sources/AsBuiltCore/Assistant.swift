import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// The AI assistant (Pro), SETSTRA's coach brought to As-Built: the person's own Claude, ChatGPT or Ollama, called
// straight from the device with their own key. No As-Built server in between, and no SDK: plain HTTPS, built and read
// here by tested rules, so the app only sends it.

public enum AssistantProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case claude, openai, ollama

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .claude: return "Claude"
        case .openai: return "ChatGPT"
        case .ollama: return "Ollama"
        }
    }

    /// Who runs it, for the consent screen.
    public var company: String {
        switch self {
        case .claude: return "Anthropic"
        case .openai: return "OpenAI"
        case .ollama: return "your own computer"
        }
    }

    /// The model asked for unless the person chooses another. Any model their account or computer has can be typed.
    public var defaultModel: String {
        switch self {
        case .claude: return "claude-opus-5-5"
        case .openai: return "gpt-5"
        case .ollama: return "llama3.1"
        }
    }

    public var needsKey: Bool { self != .ollama }

    public var keyHelp: String {
        switch self {
        case .claude: return "Make a key at console.anthropic.com (API keys). You pay Anthropic for what you use."
        case .openai: return "Make a key at platform.openai.com (API keys). You pay OpenAI for what you use."
        case .ollama: return "Run Ollama on a computer on your network, with OLLAMA_HOST=0.0.0.0 so this device can reach it."
        }
    }
}

/// What the assistant is set to. Kept on the device; the key itself is in the Keychain, never here.
public struct AssistantSettings: Codable, Equatable, Sendable {
    public var provider: AssistantProvider = .claude
    public var models: [AssistantProvider: String] = [:]
    /// Ollama's address, e.g. "http://192.168.1.20:11434".
    public var ollamaURL: String = ""
    /// The consent version agreed to, per provider (`AssistantConsent.version`).
    public var consent: [AssistantProvider: Int] = [:]
    /// 0.7: the pictures consent agreed to, per provider (`AssistantConsent.pictureVersion`). Asked for by itself.
    public var pictureConsent: [AssistantProvider: Int] = [:]
    /// Ollama's model for pictures: its usual text models can't see them.
    public var ollamaPictureModel: String = ""
    /// 0.16: describe and tag each new photo by itself, without being asked each time. Off until it's turned on.
    public var tagsNewPhotos = false

    public init(provider: AssistantProvider = .claude, models: [AssistantProvider: String] = [:], ollamaURL: String = "",
                consent: [AssistantProvider: Int] = [:], pictureConsent: [AssistantProvider: Int] = [:],
                ollamaPictureModel: String = "", tagsNewPhotos: Bool = false) {
        self.provider = provider; self.models = models; self.ollamaURL = ollamaURL; self.consent = consent
        self.pictureConsent = pictureConsent; self.ollamaPictureModel = ollamaPictureModel
        self.tagsNewPhotos = tagsNewPhotos
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        provider = (try? c.decode(AssistantProvider.self, forKey: .provider)) ?? .claude
        models = (try? c.decode([AssistantProvider: String].self, forKey: .models)) ?? [:]
        ollamaURL = (try? c.decode(String.self, forKey: .ollamaURL)) ?? ""
        consent = (try? c.decode([AssistantProvider: Int].self, forKey: .consent)) ?? [:]
        pictureConsent = (try? c.decode([AssistantProvider: Int].self, forKey: .pictureConsent)) ?? [:]
        ollamaPictureModel = (try? c.decode(String.self, forKey: .ollamaPictureModel)) ?? ""
        tagsNewPhotos = (try? c.decode(Bool.self, forKey: .tagsNewPhotos)) ?? false
    }

    public func model(for provider: AssistantProvider) -> String {
        let chosen = models[provider]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return chosen.isEmpty ? provider.defaultModel : chosen
    }

    public var model: String { model(for: provider) }

    /// The model a request with pictures goes to: the usual one, except Ollama's own model for pictures. nil when that
    /// hasn't been typed in, and has to be found (`AssistantWire.findPictureModel`).
    public var pictureModel: String? {
        guard provider == .ollama else { return model }
        let chosen = ollamaPictureModel.trimmingCharacters(in: .whitespacesAndNewlines)
        return chosen.isEmpty ? nil : chosen
    }

    /// Pictures need the usual consent and their own.
    public func hasPictureConsent(_ provider: AssistantProvider) -> Bool {
        hasConsent(provider) && (pictureConsent[provider] ?? 0) >= AssistantConsent.pictureVersion
    }

    /// Takes back everything agreed to for a provider, pictures included.
    public mutating func withdraw(_ provider: AssistantProvider) {
        consent[provider] = nil
        pictureConsent[provider] = nil
        if self.provider == provider { tagsNewPhotos = false }
    }

    public func hasConsent(_ provider: AssistantProvider) -> Bool { (consent[provider] ?? 0) >= AssistantConsent.version }

    /// Ollama's address made usable: a scheme added when missing, the default port when none, no trailing slash.
    public static func ollamaBase(_ text: String) -> URL? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains(" ") else { return nil }
        if !t.contains("://") { t = "http://" + t }
        while t.hasSuffix("/") { t.removeLast() }
        guard var parts = URLComponents(string: t), let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = parts.host, !host.isEmpty else { return nil }
        if parts.port == nil && scheme == "http" { parts.port = 11434 }
        return parts.url
    }
}

/// What the person agrees to before anything is sent, per provider (App Review guideline 5.1.2(i)).
public enum AssistantConsent {
    /// Raised when what's sent changes, so everyone is asked again.
    public static let version = 3  // 2 (0.6): a file's text, when you ask As-Built Assistant to read that file; 3 (0.15): a visit's notes and checks

    /// The same, for pictures: agreed to separately, and off until then.
    public static let pictureVersion = 2  // 2 (0.16): new photos by themselves, if that's turned on

    public static let pictureSends = [
        "A smaller copy (up to \(AssistantPhotos.maxPixels) pixels) of each photo you ask it to describe or name, or one still from a video",
        "The tags used in your archive, so it can suggest the same ones",
        "The same for each new photo and video, only if you turn that on",
    ]

    public static let pictureNever = [
        "The original photo or video, its file name, or its location and camera details",
        "Any other picture",
    ]

    public static let sends = [
        "The names, types, addresses and notes of your assets, and their inspection dates",
        "Your photos' and videos' file names, dates, place names, captions and tags (not the pictures, unless you also allow pictures)",
        "Your drawings' numbers, titles, revisions and statuses, and your files' names and categories",
        "Up to \(AssistantContext.fileTextLimit) characters of the text read from each file or drawing that matches your question",
        "Up to \(AssistantDocuments.textLimit) characters of a file's text, when you ask As-Built Assistant to name, summarise or read that file",
        "The notes, inspection results and file names from a site visit, when you ask As-Built Assistant to draft its report",
        "What you type to As-Built Assistant",
    ]

    public static let never = [
        "Your original photos, videos and files",
        "GPS coordinates",
        "Your name, Apple Account or anything else that says who you are",
    ]

    public static func whereItGoes(_ provider: AssistantProvider) -> String {
        switch provider {
        case .claude, .openai:
            return "It goes from this device straight to \(provider.company), under your own API key and their terms. As-Built never sees it, and has no server."
        case .ollama:
            return "It goes from this device straight to the Ollama address you set, on your own network. Nothing goes to As-Built or anyone else."
        }
    }
}

public struct AssistantMessage: Codable, Equatable, Identifiable, Sendable {
    public enum Role: String, Codable, Sendable { case user, assistant }
    public var id: String
    public var role: Role
    public var text: String

    public init(id: String = UUID().uuidString, role: Role, text: String) {
        self.id = id; self.role = role; self.text = text
    }
}

public enum AssistantError: Error, Equatable, LocalizedError {
    case noKey(AssistantProvider)
    case badAddress
    case noConsent
    case noPictureConsent
    case noPictureModel
    case http(Int, String)
    case refused
    case cutOff
    case empty
    case unreadable

    public var errorDescription: String? {
        switch self {
        case .noKey(let p): return "Add your \(p.label) API key in Settings, As-Built Assistant."
        case .badAddress: return "Set your Ollama address in Settings, As-Built Assistant, like http://192.168.1.20:11434."
        case .noConsent: return "Agree to what's sent first, in Settings, As-Built Assistant."
        case .noPictureConsent: return "Allow pictures first, in Settings, As-Built Assistant."
        case .noPictureModel: return "None of the models on your Ollama server can read pictures. Install one that can, like qwen3.5:4b, or type a model's name in Settings, As-Built Assistant."
        case .http(let code, let message):
            let extra = message.isEmpty ? "" : " \(message)"
            switch code {
            case 401, 403: return "Your key wasn't accepted (\(code)). Check it in Settings, As-Built Assistant." + extra
            case 404: return "The model or address wasn't found (404). Check the model name in Settings, As-Built Assistant." + extra
            case 429: return "Too many requests, or your account is out of credit (429). Try again in a minute." + extra
            default: return "As-Built Assistant couldn't answer (\(code))." + extra
            }
        case .refused: return "The model declined to answer that one. Try asking another way."
        case .cutOff: return "The answer was too long and got cut off. Try asking for less."
        case .empty: return "As-Built Assistant sent back nothing. Try again."
        case .unreadable: return "Its answer couldn't be read. Try again, or another model."
        }
    }
}

/// The HTTPS each provider takes: Claude's Messages API, OpenAI's Chat Completions and Ollama's chat, each called directly.
public enum AssistantWire {
    public static let anthropicURL = URL(string: "https://api.anthropic.com/v1/messages")!
    public static let anthropicVersion = "2026-10-21"   // as SETSTRA's coach
    public static let openAIURL = URL(string: "https://api.openai.com/v1/chat/completions")!
    public static let timeout: TimeInterval = 300
    public static let maxTokens = 8000
    /// Ollama's context window, asked for: its default is shorter than a prompt with the archive's matches in it.
    public static let ollamaContext = 16384

    public static func request(_ settings: AssistantSettings, key: String?, system: String,
                               messages: [AssistantMessage], pictures: [Data] = [], pictureModel: String? = nil) throws -> URLRequest {
        let provider = settings.provider
        let trimmedKey = key?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if provider.needsKey && trimmedKey.isEmpty { throw AssistantError.noKey(provider) }
        guard settings.hasConsent(provider) else { throw AssistantError.noConsent }
        guard pictures.isEmpty || settings.hasPictureConsent(provider) else { throw AssistantError.noPictureConsent }
        guard let model = pictures.isEmpty ? settings.model : settings.pictureModel ?? pictureModel else { throw AssistantError.noPictureModel }
        var turns: [[String: Any]] = messages.map { ["role": $0.role.rawValue, "content": $0.text] }
        if !pictures.isEmpty, let last = messages.last {
            turns[turns.count - 1] = pictureTurn(provider, last, pictures.map { $0.base64EncodedString() })
        }
        var body: [String: Any]
        var request: URLRequest
        switch provider {
        case .claude:
            request = URLRequest(url: anthropicURL)
            request.setValue(trimmedKey, forHTTPHeaderField: "x-api-key")
            request.setValue(anthropicVersion, forHTTPHeaderField: "anthropic-version")
            body = ["model": model, "max_tokens": maxTokens, "system": system, "messages": turns]
        case .openai:
            request = URLRequest(url: openAIURL)
            request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
            body = ["model": model, "messages": [["role": "system", "content": system] as [String: Any]] + turns]
        case .ollama:
            guard let base = AssistantSettings.ollamaBase(settings.ollamaURL) else { throw AssistantError.badAddress }
            request = URLRequest(url: base.appendingPathComponent("api/chat"))
            body = ["model": model, "stream": false, "messages": [["role": "system", "content": system] as [String: Any]] + turns,
                    "options": ["num_ctx": ollamaContext]]
        }
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return request
    }

    /// A turn with JPEGs before its text, as each provider takes them.
    static func pictureTurn(_ provider: AssistantProvider, _ message: AssistantMessage, _ jpegs: [String]) -> [String: Any] {
        let text: [String: Any] = ["type": "text", "text": message.text]
        switch provider {
        case .claude:
            let images: [[String: Any]] = jpegs.map {
                let source: [String: Any] = ["type": "base64", "media_type": "image/jpeg", "data": $0]
                return ["type": "image", "source": source]
            }
            return ["role": message.role.rawValue, "content": images + [text]]
        case .openai:
            let images: [[String: Any]] = jpegs.map {
                let link: [String: Any] = ["url": "data:image/jpeg;base64," + $0]
                return ["type": "image_url", "image_url": link]
            }
            return ["role": message.role.rawValue, "content": images + [text]]
        case .ollama:
            return ["role": message.role.rawValue, "content": message.text, "images": jpegs]
        }
    }

    /// The reply's text, or why there isn't one.
    public static func reply(_ provider: AssistantProvider, status: Int, data: Data) throws -> String {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard (200..<300).contains(status) else { throw AssistantError.http(status, errorMessage(json)) }
        guard let json else { throw AssistantError.unreadable }
        let text: String
        switch provider {
        case .claude:
            if json["stop_reason"] as? String == "refusal" { throw AssistantError.refused }
            let blocks = json["content"] as? [[String: Any]] ?? []
            text = blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined()
            if json["stop_reason"] as? String == "max_tokens" { throw AssistantError.cutOff }
        case .openai:
            guard let choice = (json["choices"] as? [[String: Any]])?.first,
                  let message = choice["message"] as? [String: Any] else { throw AssistantError.unreadable }
            if let refusal = message["refusal"] as? String, !refusal.isEmpty { throw AssistantError.refused }
            if choice["finish_reason"] as? String == "length" { throw AssistantError.cutOff }
            text = message["content"] as? String ?? ""
        case .ollama:
            if let e = json["error"] as? String { throw AssistantError.http(status, e) }
            if json["done_reason"] as? String == "length" { throw AssistantError.cutOff }
            text = (json["message"] as? [String: Any])?["content"] as? String ?? ""
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AssistantError.empty }
        return trimmed
    }

    static func errorMessage(_ json: [String: Any]?) -> String {
        if let e = json?["error"] as? [String: Any], let m = e["message"] as? String { return String(m.prefix(200)) }
        if let e = json?["error"] as? String { return String(e.prefix(200)) }
        return ""
    }

    public static func ollamaModelsRequest(_ address: String) throws -> URLRequest {
        guard let base = AssistantSettings.ollamaBase(address) else { throw AssistantError.badAddress }
        var r = URLRequest(url: base.appendingPathComponent("api/tags"))
        r.timeoutInterval = 10
        return r
    }

    public static func ollamaModels(_ data: Data) -> [String] {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        return (json?["models"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }.sorted()
    }
}
