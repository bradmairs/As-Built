import AsBuiltCore
import SwiftUI

/// One search across assets, photos, files (and the text inside them) and drawings.
struct SearchView: View {
    /// 1 at the default text size, more at larger sizes: grid cells grow with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var gridScale: CGFloat = 1
    @Environment(Store.self) private var store
    @State private var query = ""
    /// The last search finished, and what for: it runs off the main thread, so typing never waits for long documents.
    @State private var r = Archive.SearchResults()
    @State private var searched = ""

    private struct Wanted: Hashable { let query: String; let revision: Int }

    var body: some View {
        GlassList {
            if Search.words(query).isEmpty {
                EmptyState(title: "Search the archive", symbol: "magnifyingglass",
                           message: "Every word must match: names, notes, places, tags, cameras, drawing title blocks and the text inside files.")
            } else if searched != query && r.isEmpty {
                ProgressView().frame(maxWidth: .infinity)
            } else if r.isEmpty {
                ContentUnavailableView.search(text: query)
            }
            if !r.assets.isEmpty {
                Section("Assets") { ForEach(r.assets) { a in NavigationLink(value: AssetLink(id: a.id)) { AssetRow(asset: a) } } }
            }
            if !r.drawings.isEmpty {
                Section("Drawings") {
                    ForEach(r.drawings) { d in NavigationLink(value: DrawingLink(id: d.id)) { found(d.id) { DrawingRow(drawing: d) } } }
                }
            }
            if !r.files.isEmpty {
                Section("Files") {
                    ForEach(r.files) { f in NavigationLink(value: FileLink(id: f.id)) { found(f.id) { FileRow(file: f) } } }
                }
            }
            if !r.media.isEmpty {
                Section("Photos and videos") {
                    LazyVGrid(columns: ScaledGrid.columns(130, scale: gridScale, spacing: 10), spacing: 10) {
                        ForEach(r.media) { m in
                            NavigationLink(value: MediaLink(id: m.id)) { MediaCard(item: m) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .searchable(text: $query)
        .navigationTitle("Search")
        #if os(iOS)
        .toolbar { ToolbarItem { ScanLabelButton() } }
        #endif
        .task(id: Wanted(query: query, revision: store.revision)) {
            guard !Search.words(query).isEmpty else { r = .init(); searched = query; return }
            try? await Task.sleep(for: .milliseconds(200)) // until they stop typing
            guard !Task.isCancelled else { return }
            let archive = store.archive, wanted = query
            let results = await Task.detached(priority: .userInitiated) { archive.search(wanted) }.value
            guard !Task.isCancelled else { return }
            r = results
            searched = wanted
        }
    }

    /// A result with the words around the match under it, when its own details don't show why it was found.
    private func found<Row: View>(_ id: ID, @ViewBuilder row: () -> Row) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            row()
            if let s = r.snippets[id] { Text(s).font(.caption).foregroundStyle(.secondary).lineLimit(3) }
        }
    }
}
