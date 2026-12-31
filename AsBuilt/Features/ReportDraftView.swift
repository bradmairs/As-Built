import AsBuiltCore
import SwiftUI

/// A site visit report drafted by the person's own AI (Pro), from an asset's photos, captions, tags, inspections and
/// notes over a few days, for them to edit and keep with the asset as a file.
struct ReportDraftView: View {
    @Environment(Store.self) private var store
    @Environment(AssistantModel.self) private var assistant
    @Environment(\.dismiss) private var dismiss
    let assetID: ID
    @State private var from = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
    @State private var to = Date()
    @State private var draft = ""
    @State private var error: String?
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            GlassForm {
                Section {
                    DatePicker("From", selection: $from, displayedComponents: .date)
                    DatePicker("To", selection: $to, in: from..., displayedComponents: .date)
                    if assistant.ready {
                        Button(assistant.working ? "Drafting…" : (draft.isEmpty ? "Draft the report" : "Draft again"), action: generate)
                            .disabled(assistant.working)
                    } else {
                        Button("Set up As-Built Assistant") { showingSettings = true }
                    }
                } footer: {
                    Text("Sends this asset's details and the captions, tags and dates of its photos from these days to \(assistant.settings.provider.label). Never the photos themselves.")
                }
                if let error { Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) } }
                if !draft.isEmpty {
                    Section("Draft: check and edit before saving") {
                        TextEditor(text: $draft).frame(minHeight: 320).font(.body.monospaced())
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Site visit report")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save to asset", action: save).disabled(draft.isEmpty) }
            }
            .sheet(isPresented: $showingSettings) { NavigationStack { AssistantSettingsView() } }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 640)
        #endif
    }

    private func generate() {
        error = nil
        let start = Calendar.current.startOfDay(for: from)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: to)) ?? to
        Task {
            do { draft = try await assistant.draftReport(assetID: assetID, archive: store.archive, from: start, to: end) }
            catch { self.error = error.localizedDescription }
        }
    }

    private func save() {
        let name = store.archive.asset(assetID)?.name ?? "Asset"
        let base = FileNames.sanitize("Site visit \(name) \(Self.day.string(from: to))") ?? "Site visit"
        let data = Data(draft.utf8)
        var file = FileDocument(fileName: base + ".md", fileSize: data.count, checksum: Checksum.sha256(data))
        file.category = "Report"
        file.assetID = assetID
        file.needsReview = false
        file.text = draft
        store.saveBlob(id: file.id, data: data, thumbnail: nil)
        store.change { $0.files[file.id] = file }
        dismiss()
    }

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}
