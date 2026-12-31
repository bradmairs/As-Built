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
                    ToolButton(title: "Describe this picture", symbol: TypeSymbol.assistant) {
                        suggestion = try await assistant.describe(m, store: store)
                    }
                    if let s = suggestion { suggested(s, m) }
                }
            } header: {
                Text("As-Built Assistant")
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
            Button { store.change { $0.file(media: [id], on: asset.id) } } label: {
                Label("File on \(asset.name)", systemImage: "building.2")
            }
        }
        if let name = FileNames.rename(m.fileName, to: s.name), name != m.fileName {
            Button { store.change { $0.media[id]?.fileName = name } } label: { Label("Rename to \(name)", systemImage: "character.cursor.ibeam") }
        }
    }
}

/// Describes the photos selected in the Gallery or Review, or everything on an asset (0.16), one after another, then keeps
/// the ones left ticked: a new name when naming, a caption where there's none, and new tags. Closing it stops.
struct DescribePhotosSheet: View {
    @Environment(Store.self) private var store
    @Environment(AssistantModel.self) private var assistant
    @Environment(\.dismiss) private var dismiss
    let all: [ID]
    @State private var naming: Bool
    /// Leaves alone names somebody chose.
    @State private var cameraNamesOnly: Bool
    @State private var captions = true
    @State private var running = false
    @State private var results: [ID: AssistantPhotos.Suggestion] = [:]
    @State private var failed: [ID: String] = [:]
    @State private var skipped: Set<ID> = []
    @State private var problem: String?

    init(ids: [ID], naming: Bool = false) {
        all = ids
        _naming = State(initialValue: naming)
        _cameraNamesOnly = State(initialValue: naming)
    }

    private var ids: [ID] {
        guard naming && cameraNamesOnly else { return all }
        return all.filter { id in results[id] != nil || store.archive.media[id].map { FileNames.isAutomatic($0.fileName) } ?? false }
    }
    private var names: [ID: String] {
        naming ? store.archive.newNames(kept.compactMap { id in results[id].map { (id, $0.name) } }) : [:]
    }
    private var kept: [ID] { ids.filter { results[$0] != nil && !skipped.contains($0) } }

    var body: some View {
        NavigationStack {
            GlassForm {
                Section {
                    Toggle("Give them new names", isOn: $naming)
                    if naming { Toggle("Only ones with a camera's name", isOn: $cameraNamesOnly) }
                    Toggle("Add captions and tags", isOn: $captions)
                } footer: {
                    if naming { Text("A name is when it was taken and what it shows, like 2026-10-02_093000_blue-gate-valve.") }
                }
                .disabled(running)
                Section {
                    AssistantGate(pictures: true) {
                        if ids.isEmpty {
                            Text("None of these have a camera's name. Turn that off to name them all.").foregroundStyle(.secondary)
                        } else if running {
                            ProgressView(value: Double(results.count + failed.count), total: Double(max(ids.count, 1))) {
                                Text("\(results.count + failed.count) of \(ids.count)")
                            }
                        } else if left > 0 {
                            // Also carries on after a problem, or tries the ones that failed again.
                            Button { running = true } label: { Label(assistant: naming ? "Name \(left) photos and videos" : "Describe \(left) photos and videos") }
                        }
                        if let problem { Text(problem).font(.caption).foregroundStyle(.red) }
                    }
                } footer: {
                    Text("Sends a smaller copy of each to \(assistant.settings.provider.label), one request per picture, without names or locations. Captions you've written are kept.")
                }
                if !results.isEmpty || !failed.isEmpty {
                    let names = self.names
                    Section("Suggested") { ForEach(ids.filter { results[$0] != nil || failed[$0] != nil }, id: \.self) { id in row(id, names[id]) } }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(naming ? "Name photos and videos" : "Describe pictures")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Keep \(kept.count)") {
                        let keep = kept.compactMap { id in results[id].map { (id, $0) } }
                        let names = self.names, captions = self.captions
                        store.change { a in
                            if captions { for (id, s) in keep { a.keep(s, for: id) } }
                            a.rename(media: names)
                        }
                        dismiss()
                    }
                    .disabled(kept.isEmpty || running || !(naming || captions))
                }
            }
        }
        .task(id: running) { if running { await run() } }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 520)
        #endif
    }

    private var left: Int { ids.filter { results[$0] == nil }.count }

    @ViewBuilder private func row(_ id: ID, _ name: String?) -> some View {
        if let m = store.archive.media[id] {
            HStack(alignment: .top) {
                MediaThumb(item: m).frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    if let s = results[id] {
                        if let name { Text(name).font(.callout.weight(.medium)); Text("Was \(m.fileName)").font(.caption2).foregroundStyle(.secondary) }
                        Text(s.caption).font(name == nil ? .callout : .caption)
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
