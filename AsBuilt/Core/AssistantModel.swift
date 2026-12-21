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

    /// One call: the system prompt and the turns, the reply's text back.
    func send(system: String, messages: [AssistantMessage]) async throws -> String {
        let request = try AssistantWire.request(settings, key: key(for: settings.provider), system: system, messages: messages)
        let (data, response) = try await URLSession.shared.data(for: request)
        return try AssistantWire.reply(settings.provider, status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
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
    func draftReport(assetID: ID, archive: Archive, from: Date, to: Date) async throws -> String {
        guard let prompt = AssistantContext.report(assetID: assetID, archive: archive, from: from, to: to) else { throw AssistantError.empty }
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

    func ollamaModels() async -> [String] {
        guard let r = try? AssistantWire.ollamaModelsRequest(settings.ollamaURL),
              let result = try? await URLSession.shared.data(for: r) else { return [] }
        return AssistantWire.ollamaModels(result.0)
    }
}
