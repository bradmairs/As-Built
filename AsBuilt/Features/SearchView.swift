import SwiftUI

/// The web app's global search: assets, photos, files and drawings at once.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var result: SearchResponse?
    @State private var searching = false
    @State private var error: String?
    @State private var ask = false
    @State private var understood: [String] = []

    var body: some View {
        List {
            Picker("Mode", selection: $ask) {
                Text("Keywords").tag(false)
                Label("Ask", systemImage: "sparkles").tag(true)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            if ask && !understood.isEmpty {
                Text("Looked for: \(understood.joined(separator: ", "))").font(.caption).foregroundStyle(.secondary)
            }
            if let error { ErrorRow(message: error) }
            if let r = result {
                if r.assets.isEmpty && r.media.isEmpty && r.files.isEmpty && r.drawings.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
                if !r.assets.isEmpty {
                    Section("Assets") { ForEach(r.assets) { a in NavigationLink(value: a) { AssetRow(asset: a) } } }
                }
                if !r.drawings.isEmpty {
                    Section("Drawings") { ForEach(r.drawings) { d in NavigationLink(value: d) { DrawingRow(drawing: d) } } }
                }
                if !r.media.isEmpty {
                    Section("Photos & videos") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(r.media) { m in
                                    NavigationLink(value: m) {
                                        MediaThumb(id: m.id, kind: m.kind).frame(width: 100, height: 100).clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                if !r.files.isEmpty {
                    Section("Files") { ForEach(r.files) { f in NavigationLink(value: f) { FileRow(file: f) } } }
                }
            } else if !searching {
                if ask {
                    ContentUnavailableView("Ask the archive", systemImage: "sparkles",
                                           description: Text("Ask in your own words, like \u{201C}valve photos at the reservoir last March\u{201D}. The server's AI works out what to search for. Press Return to ask."))
                } else {
                    ContentUnavailableView("Search the archive", systemImage: "magnifyingglass",
                                           description: Text("Asset names, file names and paths, drawing numbers, tags, text inside documents."))
                }
            }
        }
        .overlay { if searching { ProgressView() } }
        .navigationTitle("Search")
        .searchable(text: $query, prompt: ask ? "Ask a question" : "Search everything")
        .onChange(of: ask) { result = nil; understood = []; if ask == false { Task { await run() } } }
        .onSubmit(of: .search) { Task { await run() } }
        .task(id: query) {
            // Search as you type, once typing pauses. Questions go to the AI only on Return.
            guard !ask else { return }
            guard query.count >= 2 else { if query.isEmpty { result = nil }; return }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await run()
        }
    }

    private func run() async {
        guard let c = model.client, !query.isEmpty else { return }
        searching = true
        defer { searching = false }
        do {
            if ask {
                let r = try await c.askSearch(query)
                result = r.plain
                understood = r.interpretation?.keywords ?? []
            } else {
                result = try await c.search(query)
            }
            error = nil
        } catch is CancellationError {
        } catch { self.error = error.localizedDescription }
    }
}
