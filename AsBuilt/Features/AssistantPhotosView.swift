import AsBuiltCore
import SwiftUI

/// On a photo or video (0.7, Pro): the assistant says what it shows, and suggests tags, a name and an asset. Each is
/// kept only when tapped.
struct PhotoAssistantSection: View {
    @Environment(Store.self) private var store
    @Environment(AssistantModel.self) private var assistant
    let id: ID
    /// The caption being edited on the screen this is in, which saves it.
    @Binding var caption: String
    @State private var suggestion: AssistantPhotos.Suggestion?

    var body: some View {
        if let m = store.archive.media[id] {
            Section {
                AssistantGate(pictures: true) {
                    ToolButton(title: "Describe this picture", symbol: "sparkles") {
                        suggestion = try await assistant.describe(m, store: store)
                    }
                    if let s = suggestion { suggested(s, m) }
                }
            } header: {
                Text("Assistant")
            } footer: {
                Text("Sends a smaller copy to \(assistant.settings.provider.label), without its name or location. Nothing changes until you choose.")
            }
        }
    }

    @ViewBuilder private func suggested(_ s: AssistantPhotos.Suggestion, _ m: MediaItem) -> some View {
        Text(s.caption).textSelection(.enabled)
        if caption != s.caption {
            Button(caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Use as the caption" : "Replace the caption") {
                caption = s.caption
                store.change { $0.media[id]?.caption = s.caption }
            }
        }
        ForEach(s.tags.filter { !m.tags.contains($0) }, id: \.self) { tag in
            Button { store.change { $0.media[id]?.tags.append(tag) } } label: { Label("Add tag: \(tag)", systemImage: "tag") }
        }
        if m.assetID == nil, let asset = store.archive.asset(s.assetID) {
            Button { store.change { $0.media[id]?.assetID = asset.id; $0.media[id]?.needsReview = false } } label: {
                Label("File on \(asset.name)", systemImage: "building.2")
            }
        }
        if let name = FileNames.rename(m.fileName, to: s.name), name != m.fileName {
            Button { store.change { $0.media[id]?.fileName = name } } label: { Label("Rename to \(name)", systemImage: "character.cursor.ibeam") }
        }
    }
}

/// Describes the photos selected in the Gallery or Review, one after another, then keeps the ones left ticked: a caption
/// where there's none, and new tags. Closing it stops.
struct DescribePhotosSheet: View {
    @Environment(Store.self) private var store
    @Environment(AssistantModel.self) private var assistant
    @Environment(\.dismiss) private var dismiss
    let ids: [ID]
    @State private var running = false
    @State private var results: [ID: AssistantPhotos.Suggestion] = [:]
    @State private var failed: [ID: String] = [:]
    @State private var skipped: Set<ID> = []
    @State private var problem: String?

    private var kept: [ID] { ids.filter { results[$0] != nil && !skipped.contains($0) } }

    var body: some View {
        NavigationStack {
            GlassForm {
                Section {
                    AssistantGate(pictures: true) {
                        if running {
                            ProgressView(value: Double(results.count + failed.count), total: Double(max(ids.count, 1))) {
                                Text("\(results.count + failed.count) of \(ids.count)")
                            }
                        } else if results.count < ids.count {
                            // Also carries on after a problem, or tries the ones that failed again.
                            Button { running = true } label: { Label("Describe \(ids.count - results.count) pictures", systemImage: "sparkles") }
                        }
                        if let problem { Text(problem).font(.caption).foregroundStyle(.red) }
                    }
                } footer: {
                    Text("Sends a smaller copy of each to \(assistant.settings.provider.label), one request per picture, without names or locations. Captions you've written are kept.")
                }
                if !results.isEmpty || !failed.isEmpty {
                    Section("Suggested") { ForEach(ids.filter { results[$0] != nil || failed[$0] != nil }, id: \.self) { id in row(id) } }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Describe pictures")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Keep \(kept.count)") {
                        let keep = kept.compactMap { id in results[id].map { (id, $0) } }
                        store.change { a in for (id, s) in keep { a.keep(s, for: id) } }
                        dismiss()
                    }
                    .disabled(kept.isEmpty || running)
                }
            }
        }
        .task(id: running) { if running { await run() } }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 520)
        #endif
    }

    @ViewBuilder private func row(_ id: ID) -> some View {
        if let m = store.archive.media[id] {
            HStack(alignment: .top) {
                MediaThumb(item: m).frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    if let s = results[id] {
                        Text(s.caption).font(.callout)
                        if !s.tags.isEmpty { Text(s.tags.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary) }
                    } else if let e = failed[id] {
                        Text(e).font(.caption).foregroundStyle(.red)
                    }
                }
                Spacer()
                if results[id] != nil {
                    Toggle("Keep", isOn: Binding(get: { !skipped.contains(id) },
                                                 set: { if $0 { skipped.remove(id) } else { skipped.insert(id) } }))
                        .labelsHidden()
                }
            }
        }
    }

    private func run() async {
        problem = nil
        failed = [:]
        for id in ids where results[id] == nil {
            guard !Task.isCancelled else { return }
            guard let m = store.archive.media[id] else { continue }
            do {
                results[id] = try await assistant.describe(m, store: store)
            } catch let e as AssistantError where [.refused, .unreadable, .empty, .cutOff].contains(e) {
                failed[id] = e.localizedDescription  // this picture only
            } catch let e as AssistantModel.PictureError {
                failed[id] = e.localizedDescription
            } catch {
                if Task.isCancelled { return }
                problem = error.localizedDescription  // the key, the network, the limit: the rest would fail too
                break
            }
        }
        running = false
    }
}
