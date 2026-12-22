import AsBuiltCore
import SwiftUI

/// The AI assistant's settings (Pro): provider, model, key (Keychain, this device only), Ollama's address, and the
/// consent to what's sent, asked before anything goes.
struct AssistantSettingsView: View {
    @Environment(AssistantModel.self) private var assistant
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var ollamaModels: [String] = []

    var body: some View {
        @Bindable var assistant = assistant
        let provider = assistant.settings.provider
        Form {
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
                              prompt: Text(AssistantSettings.defaultOllamaPictureModel))
                    Button("Find models") { Task { ollamaModels = await assistant.ollamaModels() } }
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
                Text("AI assistant")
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
                        .buttonStyle(.borderedProminent)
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
                        Button("Stop sending pictures", role: .destructive) { assistant.settings.pictureConsent[provider] = nil }
                    } else {
                        Button("Allow pictures for \(provider.label) when I ask") { assistant.agreeToPictures() }
                    }
                } header: {
                    Text("Pictures (optional)")
                } footer: {
                    Text("Lets it describe photos and suggest tags. Think about who is in a photo before you send it.")
                }
            }
        }
        .formStyle(.grouped)
        .archiveBackground()
        .navigationTitle("AI assistant")
        .inlineTitle()
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 560)
        #endif
    }
}
