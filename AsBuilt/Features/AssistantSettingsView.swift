import AsBuiltCore
import SwiftUI

/// As-Built Assistant's settings (Pro): provider, model, key (Keychain, this device only), Ollama's address, and the
/// consent to what's sent, asked before anything goes.
struct AssistantSettingsView: View {
    @Environment(AssistantModel.self) private var assistant
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var ollamaModels: [String] = []
    /// The model it picked for pictures, or why it couldn't.
    @State private var picked: Result<String, any Error>?
    @State private var looks = 0
    private struct Looking: Hashable { let on: Bool; let address: String; let main: String; let looks: Int }

    var body: some View {
        @Bindable var assistant = assistant
        let provider = assistant.settings.provider
        GlassForm {
            Section {
                Picker("Provider", selection: $assistant.settings.provider) {
                    ForEach(AssistantProvider.allCases) { Text($0.label).tag($0) }
                }
                TextField("Model", text: Binding(get: { assistant.settings.models[provider] ?? "" },
                                                  set: { assistant.settings.models[provider] = $0 }),
                          prompt: Text(provider.defaultModel))
                if provider == .ollama {
                    TextField("Address", text: $assistant.settings.ollamaURL, prompt: Text("http://192.168.1.20:11434"))
                    if !ollamaModels.isEmpty {
                        Picker("Installed models", selection: Binding(get: { assistant.settings.models[.ollama] ?? "" },
                                                                       set: { assistant.settings.models[.ollama] = $0 })) {
                            Text("Default").tag("")
                            ForEach(ollamaModels, id: \.self) { Text($0).tag($0) }
                        }
                    }
                    TextField("Model for pictures", text: $assistant.settings.ollamaPictureModel,
                              prompt: Text("Chosen for you"))
                        .autocorrectionDisabled()
                    if choosing { pickedRow }
                    Button("Find models") { looks += 1; Task { ollamaModels = await assistant.ollamaModels() } }
                } else {
                    SecureField("API key", text: $key)
                        .onSubmit { assistant.setKey(key, for: provider) }
                    Button(assistant.key(for: provider) == nil ? "Save key" : "Replace key") { assistant.setKey(key, for: provider); key = "" }
                        .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
                    if assistant.key(for: provider) != nil {
                        Button("Remove key", role: .destructive) { assistant.setKey("", for: provider) }
                    }
                }
            } header: {
                Text("As-Built Assistant")
            } footer: {
                Text(provider.keyHelp + (provider.needsKey ? " The key stays in this device's Keychain, never in iCloud." : ""))
            }

            Section {
                ForEach(AssistantConsent.sends, id: \.self) { Label($0, systemImage: "arrow.up.circle") }
                ForEach(AssistantConsent.never, id: \.self) { Label("Never: \($0)", systemImage: "nosign") }
                Text(AssistantConsent.whereItGoes(provider)).font(.footnote).foregroundStyle(.secondary)
                if assistant.settings.hasConsent(provider) {
                    Label("You agreed to this for \(provider.label)", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    Button("Withdraw", role: .destructive) { assistant.settings.withdraw(provider) }
                } else {
                    Button("I agree: send this to \(provider.label) when I ask") { assistant.agree() }
                        .buttonStyle(.primaryPill)
                }
            } header: {
                Text("What's sent, only when you ask")
            }

            if assistant.settings.hasConsent(provider) {
                Section {
                    ForEach(AssistantConsent.pictureSends, id: \.self) { Label($0, systemImage: "arrow.up.circle") }
                    ForEach(AssistantConsent.pictureNever, id: \.self) { Label("Never: \($0)", systemImage: "nosign") }
                    if assistant.settings.hasPictureConsent(provider) {
                        Label("Pictures are allowed for \(provider.label)", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                        Toggle("Describe and tag new photos automatically", isOn: $assistant.settings.tagsNewPhotos)
                        if let problem = AutoTagger.shared.problem, assistant.settings.tagsNewPhotos {
                            Text(problem).font(.caption).foregroundStyle(.red)
                        }
                        Button("Stop sending pictures", role: .destructive) {
                            assistant.settings.pictureConsent[provider] = nil
                            assistant.settings.tagsNewPhotos = false
                        }
                    } else {
                        Button("Allow pictures for \(provider.label) when I ask") { assistant.agreeToPictures() }
                    }
                } header: {
                    Text("Pictures (optional)")
                } footer: {
                    Text("Lets it describe and name photos and suggest tags. With automatic on, a smaller copy of every photo and video you add on this device is sent to \(provider.label), one request each, and may cost you there. Think about who is in a photo before you send it.")
                }
            }
        }
        .formStyle(.grouped)
        // A moment after the last change, so an address isn't tried while it's being typed.
        .task(id: Looking(on: choosing, address: assistant.settings.ollamaURL, main: assistant.settings.model(for: .ollama), looks: looks)) {
            picked = nil
            guard choosing else { return }
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            let answer: Result<String, any Error>
            do { answer = .success(try await assistant.pictureModel(for: assistant.settings, again: true)) } catch { answer = .failure(error) }
            if !Task.isCancelled { picked = answer }
        }
        .navigationTitle("As-Built Assistant")
        .inlineTitle()
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 560)
        #endif
    }

    /// Ollama, with an address, and no model named for pictures.
    private var choosing: Bool {
        assistant.settings.provider == .ollama && assistant.settings.pictureModel == nil && AssistantSettings.ollamaBase(assistant.settings.ollamaURL) != nil
    }

    @ViewBuilder private var pickedRow: some View {
        switch picked {
        case .success(let model): LabeledContent("Using for pictures", value: model)
        case .failure(let e): Label(e.localizedDescription, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
        case nil: HStack { ProgressView().controlSize(.small); Text("Looking for a model that reads pictures…").font(.caption).foregroundStyle(.secondary) }
        }
    }
}
