import AsBuiltCore
import Foundation
import Observation

/// The AI assistant's settings and calls (Pro). The rules (what's sent, the HTTPS, reading the reply) are AsBuiltKit's
/// `AssistantWire` and `AssistantContext`; this only keeps the settings, reads the key from the Keychain and sends.
@MainActor @Observable
final class AssistantModel {
    var settings: AssistantSettings {
        didSet { if let data = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(data, forKey: Self.key) } }
    }
    /// The conversation in Ask, this session only.
    var messages: [AssistantMessage] = []
    private(set) var working = false
    var error: String?

    private static let key = "assistant.settings"

    init() {
        settings = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(AssistantSettings.self, from: $0) }
            ?? AssistantSettings()
    }

    func key(for provider: AssistantProvider) -> String? { Keychain.read(provider.rawValue) }
    func setKey(_ key: String, for provider: AssistantProvider) {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if k.isEmpty { Keychain.delete(provider.rawValue) } else { Keychain.save(k, for: provider.rawValue) }
    }

    var ready: Bool {
        settings.hasConsent(settings.provider) && (!settings.provider.needsKey || key(for: settings.provider) != nil)
            && (settings.provider != .ollama || AssistantSettings.ollamaBase(settings.ollamaURL) != nil)
    }

    func agree() { settings.consent[settings.provider] = AssistantConsent.version }

    var picturesReady: Bool { ready && settings.hasPictureConsent(settings.provider) }
    func agreeToPictures() { settings.pictureConsent[settings.provider] = AssistantConsent.pictureVersion }

    /// One call: the system prompt and the turns, the reply's text back.
    func send(system: String, messages: [AssistantMessage], pictures: [Data] = []) async throws -> String {
        // As they are now, all the way through: they can be changed while it waits.
        let settings = self.settings, choosing = !pictures.isEmpty && settings.pictureModel == nil
        func attempt() async throws -> String {
            let model = choosing ? try await pictureModel(for: settings) : nil
            let request = try AssistantWire.request(settings, key: key(for: settings.provider), system: system, messages: messages,
                                                    pictures: pictures, pictureModel: model)
            let answer = try await Self.fetch(request)
            return try AssistantWire.reply(settings.provider, status: answer.status, data: answer.data)
        }
        do { return try await attempt() } catch AssistantError.http(404, _) where choosing {
            // The model it had picked has been removed since: look once more.
            found = nil
            return try await attempt()
        }
    }

    private nonisolated static func fetch(_ request: URLRequest) async throws -> (status: Int, data: Data) {
        let (data, response) = try await URLSession.shared.data(for: request)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
    }

    /// The picture model found on the person's Ollama server, kept while the app is open so it isn't asked for every photo.
    private struct Found { let address: String; let main: String; let model: String }
    @ObservationIgnored private var found: Found?

    /// Finds the model for pictures, or says why there isn't one. `again` looks even if it knows.
    func pictureModel(for settings: AssistantSettings, again: Bool = false) async throws -> String {
        let address = settings.ollamaURL, main = settings.model(for: .ollama)
        if !again, let found, found.address == address, found.main == main { return found.model }
        found = nil
        let model = try await AssistantWire.findPictureModel(settings, fetch: Self.fetch)
        if settings.pictureModel == nil { found = Found(address: address, main: main, model: model) }
        return model
    }

    /// Ask the archive: the question goes with the archive's matching records (this turn's only; earlier turns go as
    /// they were asked).
    func ask(_ question: String, archive: Archive) async {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !working else { return }
        working = true
        error = nil
        defer { working = false }
        let prompt = AssistantContext.ask(q, archive: archive)
        let history = messages.suffix(8)
        messages.append(AssistantMessage(role: .user, text: q))
        do {
            let reply = try await send(system: prompt.system, messages: Array(history) + [AssistantMessage(role: .user, text: prompt.user)])
            messages.append(AssistantMessage(role: .assistant, text: reply))
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// A draft site visit report for an asset, from what was captured between two days.
    func draftReport(assetID: ID, archive: Archive, from: Date, to: Date, visit: Visit? = nil) async throws -> String {
        guard let prompt = AssistantContext.report(assetID: assetID, archive: archive, from: from, to: to, visit: visit) else { throw AssistantError.empty }
        working = true
        defer { working = false }
        return try await send(system: prompt.system, messages: [AssistantMessage(role: .user, text: prompt.user)])
    }

    /// One of the document tools (AssistantDocuments): its prompt sent, the reply's text back.
    func run(_ prompt: (system: String, user: String)) async throws -> String {
        working = true
        defer { working = false }
        return try await send(system: prompt.system, messages: [AssistantMessage(role: .user, text: prompt.user)])
    }

    /// What a photo (or a video's still) shows, with tags, a name and maybe its asset. A smaller JPEG is made for it, with
    /// none of the original's metadata (no location, no camera).
    func describe(_ item: MediaItem, store: Store) async throws -> AssistantPhotos.Suggestion {
        // Before anything is prepared: no consent, no picture.
        guard settings.hasPictureConsent(settings.provider) else { throw AssistantError.noPictureConsent }
        let original = item.kind == .photo ? store.data(for: item.id) : nil
        let small = store.thumbnail(for: item.id)
        let picture = await Task.detached(priority: .userInitiated) { () -> Data? in
            (original ?? small).flatMap { Thumbnails.jpeg(fromImageData: $0, maxPixels: AssistantPhotos.maxPixels) }
        }.value
        guard let picture else { throw PictureError.missing }
        let prompt = AssistantPhotos.request(archive: store.archive)
        working = true
        defer { working = false }
        let reply = try await send(system: prompt.system, messages: [AssistantMessage(role: .user, text: prompt.user)], pictures: [picture])
        guard let suggestion = AssistantPhotos.suggestion(reply, for: item, archive: store.archive) else { throw AssistantError.unreadable }
        return suggestion
    }

    enum PictureError: LocalizedError {
        case missing
        var errorDescription: String? { String(localized: "This picture isn't on this device yet. Try again once iCloud has brought it in.") }
    }

    func ollamaModels() async -> [String] {
        guard let r = try? AssistantWire.ollamaModelsRequest(settings.ollamaURL),
              let result = try? await URLSession.shared.data(for: r) else { return [] }
        return AssistantWire.ollamaModels(result.0)
    }
}
