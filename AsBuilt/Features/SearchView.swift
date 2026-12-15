import SwiftUI

/// The web app's global search: assets, photos, files and drawings at once.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var result: SearchResponse?
    @State private var searching = false
    @State private var error: String?

    var body: some View {
        List {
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
                ContentUnavailableView("Search the archive", systemImage: "magnifyingglass",
                                       description: Text("Asset names, file names and paths, drawing numbers, tags, text inside documents."))
            }
        }
        .overlay { if searching { ProgressView() } }
        .navigationTitle("Search")
        .searchable(text: $query, prompt: "Search everything")
        .onSubmit(of: .search) { Task { await run() } }
        .task(id: query) {
            // Search as you type, once typing pauses.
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
        do { result = try await c.search(query); error = nil } catch is CancellationError {
        } catch { self.error = error.localizedDescription }
    }
}
