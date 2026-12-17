import AsBuiltCore
import SwiftUI

/// One search across assets, photos, files (and the text inside them) and drawings.
struct SearchView: View {
    /// 1 at the default text size, more at larger sizes: grid cells grow with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var gridScale: CGFloat = 1
    @Environment(Store.self) private var store
    @State private var query = ""

    var body: some View {
        let r = store.archive.search(query)
        List {
            if query.isEmpty {
                EmptyState(title: "Search the archive", symbol: "magnifyingglass",
                           message: "Every word must match: names, notes, places, tags, cameras, drawing title blocks and the text inside files.")
            } else if r.isEmpty {
                ContentUnavailableView.search(text: query)
            }
            if !r.assets.isEmpty {
                Section("Assets") { ForEach(r.assets) { a in NavigationLink(value: AssetLink(id: a.id)) { AssetRow(asset: a) } } }
            }
            if !r.drawings.isEmpty {
                Section("Drawings") { ForEach(r.drawings) { d in NavigationLink(value: DrawingLink(id: d.id)) { DrawingRow(drawing: d) } } }
            }
            if !r.files.isEmpty {
                Section("Files") { ForEach(r.files) { f in NavigationLink(value: FileLink(id: f.id)) { FileRow(file: f) } } }
            }
            if !r.media.isEmpty {
                Section("Photos and videos") {
                    LazyVGrid(columns: ScaledGrid.columns(80, scale: gridScale), spacing: 4) {
                        ForEach(r.media) { m in
                            NavigationLink(value: MediaLink(id: m.id)) { MediaThumb(item: m).aspectRatio(1, contentMode: .fit) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .searchable(text: $query)
        .archiveBackground()
        .navigationTitle("Search")
    }
}
