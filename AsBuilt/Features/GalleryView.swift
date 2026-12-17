import AsBuiltCore
import SwiftUI

/// Every photo and video, newest first, with filters; or (reviewOnly) the ones waiting to be checked.
/// Select several to file them on an asset, tag them, mark them reviewed or move them to the Trash.
struct GalleryView: View {
    /// 1 at the default text size, more at larger sizes: grid cells grow with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var gridScale: CGFloat = 1
    @Environment(Store.self) private var store
    let reviewOnly: Bool

    @State private var query = ""
    @State private var assetFilter: ID?
    @State private var tagFilter: String?
    @State private var kindFilter: MediaKind?
    @State private var unassignedOnly = false
    @State private var selecting = false
    @State private var selected: Set<ID> = []
    @State private var picking = false
    @State private var tagging = false
    @State private var newTag = ""

    private var items: [MediaItem] {
        var list = store.archive.liveMedia
        if reviewOnly { list = list.filter(\.needsReview) }
        if let assetFilter {
            let ids = store.archive.subtree(of: assetFilter)
            list = list.filter { $0.assetID.map(ids.contains) ?? false }
        }
        if let tagFilter { list = list.filter { $0.tags.contains(tagFilter) } }
        if let kindFilter { list = list.filter { $0.kind == kindFilter } }
        if unassignedOnly { list = list.filter { $0.assetID == nil } }
        let words = Search.words(query)
        if !words.isEmpty {
            list = list.filter { m in
                Search.matches(words, in: [m.fileName, m.caption, m.placeName, m.sourceFolder, store.archive.asset(m.assetID)?.name] + m.tags)
            }
        }
        return list
    }

    var body: some View {
        let items = self.items
        ScrollView {
            if items.isEmpty {
                EmptyState(title: reviewOnly ? "All reviewed" : "No photos yet",
                           symbol: reviewOnly ? "checkmark.seal" : "photo.on.rectangle",
                           message: reviewOnly ? "New photos land here until you check the asset they were filed on."
                                               : "Add photos and videos from Add, or try the demo archive in Settings.")
                    .padding(.top, 60)
            }
            LazyVGrid(columns: ScaledGrid.columns(110, scale: gridScale), spacing: 4) {
                ForEach(items) { m in cell(m) }
            }
            .padding(4)
        }
        .searchable(text: $query, prompt: "Name, place, tag, asset")
        .navigationTitle(reviewOnly ? "Review" : "Gallery")
        .toolbar { toolbar(items) }
        .sheet(isPresented: $picking) {
            AssetPickerSheet(current: nil) { id in
                store.change { a in
                    for s in selected { a.media[s]?.assetID = id; a.media[s]?.needsReview = false }
                }
                selected = []
            }
        }
        .alert("Add a tag", isPresented: $tagging) {
            TextField("Tag", text: $newTag)
            Button("Add") {
                let tag = newTag.trimmingCharacters(in: .whitespaces)
                guard !tag.isEmpty else { return }
                store.change { a in
                    for s in selected where a.media[s]?.tags.contains(tag) == false { a.media[s]?.tags.append(tag) }
                }
                newTag = ""
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    @ViewBuilder private func cell(_ m: MediaItem) -> some View {
        let thumb = MediaThumb(item: m)
            .aspectRatio(1, contentMode: .fit)
            .overlay(alignment: .bottomTrailing) {
                if reviewOnly, let name = store.archive.asset(m.assetID)?.name {
                    Text(name).font(.caption2).padding(3).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 4)).padding(4)
                }
            }
        if selecting {
            Button {
                if selected.contains(m.id) { selected.remove(m.id) } else { selected.insert(m.id) }
            } label: {
                thumb.overlay(alignment: .topTrailing) {
                    Image(systemName: selected.contains(m.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title3).foregroundStyle(.white, Color.accentColor).shadow(radius: 2).padding(6)
                }
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink(value: MediaLink(id: m.id)) { thumb }.buttonStyle(.plain)
                .recordContextMenu(RecordLink(.media, m.id))
        }
    }

    @ToolbarContentBuilder private func toolbar(_ items: [MediaItem]) -> some ToolbarContent {
        ToolbarItem {
            Menu {
                Picker("Kind", selection: $kindFilter) {
                    Text("Photos and videos").tag(MediaKind?.none)
                    Text("Photos").tag(MediaKind?.some(.photo))
                    Text("Videos").tag(MediaKind?.some(.video))
                }
                Picker("Asset", selection: $assetFilter) {
                    Text("Any asset").tag(ID?.none)
                    ForEach(store.archive.liveAssets) { Text($0.name).tag(ID?.some($0.id)) }
                }
                Picker("Tag", selection: $tagFilter) {
                    Text("Any tag").tag(String?.none)
                    ForEach(store.archive.tags, id: \.name) { Text("\($0.name) (\($0.count))").tag(String?.some($0.name)) }
                }
                Toggle("Not on an asset", isOn: $unassignedOnly)
            } label: {
                Label("Filter", systemImage: filtering ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
        }
        ToolbarItem {
            Button(selecting ? "Done" : "Select") { selecting.toggle(); selected = [] }
        }
        if selecting {
            ToolbarItemGroup(placement: .bottomBarOrAutomatic) {
                Button("All") { selected = Set(items.map(\.id)) }
                Button { picking = true } label: { Label("File on asset", systemImage: "building.2") }.disabled(selected.isEmpty)
                Button { tagging = true } label: { Label("Tag", systemImage: "tag") }.disabled(selected.isEmpty)
                if reviewOnly {
                    Button { store.change { a in for s in selected { a.media[s]?.needsReview = false } }; selected = [] } label: {
                        Label("Mark reviewed", systemImage: "checkmark.seal")
                    }.disabled(selected.isEmpty)
                }
                Button(role: .destructive) { store.change { $0.trash(media: Array(selected)) }; selected = [] } label: {
                    Label("Delete", systemImage: "trash")
                }.disabled(selected.isEmpty)
            }
        }
    }

    private var filtering: Bool { assetFilter != nil || tagFilter != nil || kindFilter != nil || unassignedOnly }
}

extension ToolbarItemPlacement {
    static var bottomBarOrAutomatic: ToolbarItemPlacement {
        #if os(iOS)
        .bottomBar
        #else
        .automatic
        #endif
    }
}
