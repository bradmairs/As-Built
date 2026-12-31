import AsBuiltCore
import SwiftUI

/// Every photo and video, newest first, with filters; or (reviewOnly) the ones waiting to be checked, with the way to the
/// files that are.
/// Select several to file them on an asset, tag them, mark them reviewed or move them to the Trash.
struct GalleryView: View {
    /// 1 at the default text size, more at larger sizes: grid cells grow with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var gridScale: CGFloat = 1
    @Environment(Store.self) private var store
    let reviewOnly: Bool

    @State private var filter = MediaFilter()
    @State private var savingSearch = false
    @State private var searchName = ""
    @State private var viewing: ViewerRequest?
    @State private var selecting = false
    @State private var selected: Set<ID> = []
    @State private var picking = false
    @State private var tagging = false
    @State private var newTag = ""
    @State private var describing = false
    @State private var naming = false
    /// In Review: only what's on an asset already, and ready to be named or marked reviewed.
    @State private var filedOnly = false

    private var items: [MediaItem] { store.archive.media(matching: filter, reviewOnly: reviewOnly).filter { !filedOnly || $0.assetID != nil } }

    var body: some View {
        let items = self.items
        let files = reviewOnly ? store.archive.filesToReview.count : 0
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if files > 0 { filesWaiting(files) }
                quickFilters
                if filter.assetID != nil || filter.tag != nil || filter.from != nil || filter.to != nil { activeFilters }
                if !items.isEmpty {
                    Text("\(items.count.formatted()) item\(items.count == 1 ? "" : "s")").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.top, 6)
            if items.isEmpty && files > 0 {
                Text("No photos or videos to review.").font(.subheadline).foregroundStyle(.secondary).padding(.top, 40)
            } else if items.isEmpty {
                EmptyState(title: reviewOnly ? "All reviewed" : "No photos yet",
                           symbol: reviewOnly ? "checkmark.seal" : "photo.on.rectangle",
                           message: reviewOnly ? "New photos, videos and files land here until you mark them reviewed."
                                               : "Add photos and videos from Add, or try the demo archive in Settings.")
                    .padding(.top, 60)
            }
            LazyVGrid(columns: ScaledGrid.columns(150, scale: gridScale, spacing: 12), spacing: 12) {
                ForEach(items) { m in cell(m) }
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
        }
        .searchable(text: $filter.query, prompt: "Name, place, tag, asset")
        .viewer($viewing)
        .alert("Save this search", isPresented: $savingSearch) {
            TextField("Name", text: $searchName)
            Button("Save") {
                let name = searchName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                let saved = SavedSearch(name: name, filter: filter)
                store.change { $0.savedSearches[saved.id] = saved }
                searchName = ""
            }
            Button("Cancel", role: .cancel) {}
        }
        .archiveBackground()
        .navigationTitle(reviewOnly ? "Review" : "Gallery")
        .toolbar { toolbar(items) }
        .sheet(isPresented: $picking) {
            AssetPickerSheet(current: nil) { id in
                store.change { $0.file(media: selected, on: id) }
                // In Review they're still here, and still selected: the next thing is usually to name them.
                if !reviewOnly { selected = [] }
            }
        }
        .sheet(isPresented: $describing) { DescribePhotosSheet(ids: items.map(\.id).filter(selected.contains)) }
        .sheet(isPresented: $naming) { DescribePhotosSheet(ids: items.map(\.id).filter(selected.contains), naming: true) }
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
        if selecting {
            Button {
                if selected.contains(m.id) { selected.remove(m.id) } else { selected.insert(m.id) }
            } label: {
                MediaCard(item: m, showsReview: !reviewOnly, selected: selected.contains(m.id))
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink(value: MediaLink(id: m.id)) { MediaCard(item: m, showsReview: !reviewOnly) }
                .buttonStyle(.plain)
                .contextMenu {
                    OpenInWindowButton(link: RecordLink(.media, m.id))
                    Button { viewing = ViewerRequest(items.map { .media($0.id) }, start: .media(m.id)) } label: {
                        Label("View full screen", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                    if let url = store.fileURL(for: m.id, name: m.fileName) {
                        ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
                    }
                    Button(role: .destructive) { store.change { $0.trash(media: [m.id]) } } label: { Label("Move to Trash", systemImage: "trash") }
                }
        }
    }

    @ToolbarContentBuilder private func toolbar(_ items: [MediaItem]) -> some ToolbarContent {
        ToolbarItem {
            Menu {
                Picker("Kind", selection: $filter.kind) {
                    Text("Photos and videos").tag(MediaKind?.none)
                    Text("Photos").tag(MediaKind?.some(.photo))
                    Text("Videos").tag(MediaKind?.some(.video))
                }
                Picker("Asset", selection: $filter.assetID) {
                    Text("Any asset").tag(ID?.none)
                    ForEach(store.archive.liveAssets) { Text(store.archive.path(of: $0.id)).tag(ID?.some($0.id)) }
                }
                Picker("Tag", selection: $filter.tag) {
                    Text("Any tag").tag(String?.none)
                    ForEach(store.archive.tags, id: \.name) { Text("\($0.name) (\($0.count))").tag(String?.some($0.name)) }
                }
                Menu("Date taken") {
                    Button("Any time") { filter.from = nil; filter.to = nil }
                    Button("Last 7 days") { setRange(days: 7) }
                    Button("Last 30 days") { setRange(days: 30) }
                    Button("Last 90 days") { setRange(days: 90) }
                    Button("This year") {
                        filter.from = Calendar.current.date(from: Calendar.current.dateComponents([.year], from: Date())); filter.to = nil
                    }
                }
                Toggle("Not on an asset", isOn: $filter.unassignedOnly)
                Divider()
                if !filter.isEmpty {
                    Button { savingSearch = true } label: { Label("Save this search…", systemImage: "bookmark") }
                    Button("Clear filters", role: .destructive) { filter = MediaFilter(); filedOnly = false }
                }
            } label: {
                Label("Filter", systemImage: filter.hasFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
        }
        ToolbarItem {
            Menu {
                let saved = store.archive.savedSearches.values.sorted { $0.createdAt > $1.createdAt }
                if saved.isEmpty { Text("Set filters, then Filter → Save this search") }
                ForEach(saved) { s in
                    Button(s.name) { filter = s.filter }
                }
                if !saved.isEmpty {
                    Menu("Delete a saved search") {
                        ForEach(saved) { s in Button(s.name, role: .destructive) { store.change { $0.savedSearches[s.id] = nil } } }
                    }
                }
            } label: { Label("Saved searches", systemImage: "bookmark") }
        }
        ToolbarItem {
            Button(selecting ? "Done" : "Select") { selecting.toggle(); selected = [] }
        }
        if selecting {
            ToolbarItemGroup(placement: .bottomBarOrAutomatic) {
                Button("All") { selected = Set(items.map(\.id)) }
                Button { picking = true } label: { Label("File on asset", systemImage: "building.2") }.disabled(selected.isEmpty)
                Button { tagging = true } label: { Label("Tag", systemImage: "tag") }.disabled(selected.isEmpty)
                Button { naming = true } label: { Label("Name", systemImage: "character.cursor.ibeam") }.disabled(selected.isEmpty)
                if reviewOnly {
                    Button { store.change { $0.review(media: selected, done: true) }; selected = [] } label: {
                        Label("Mark reviewed", systemImage: "checkmark.seal")
                    }.disabled(selected.isEmpty)
                }
                Menu {
                    Button { describing = true } label: { Label(assistant: "Describe") }
                    if !reviewOnly {
                        Button { store.change { $0.review(media: selected, done: false) }; selected = [] } label: {
                            Label("Put back in Review", systemImage: "arrow.uturn.backward")
                        }
                    }
                    Button(role: .destructive) { store.change { $0.trash(media: Array(selected)) }; selected = [] } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: { Label("More", systemImage: "ellipsis.circle") }.disabled(selected.isEmpty)
            }
        }
    }

    private func setRange(days: Int) {
        filter.from = Calendar.current.date(byAdding: .day, value: -(days - 1), to: Date()); filter.to = nil
    }

    /// The filters used most, always in view as in the web app's gallery; the rest are in the toolbar's Filter menu.
    private var quickFilters: some View {
        FilterBar {
            FilterPill(text: "All", on: filter.kind == nil && !filter.unassignedOnly && !filedOnly) { filter.kind = nil; filter.unassignedOnly = false; filedOnly = false }
            FilterPill(text: "Photos", symbol: "photo", on: filter.kind == .photo) { filter.kind = filter.kind == .photo ? nil : .photo }
            FilterPill(text: "Videos", symbol: "video", on: filter.kind == .video) { filter.kind = filter.kind == .video ? nil : .video }
            FilterPill(text: "Not on an asset", symbol: "mappin.slash", on: filter.unassignedOnly) { filter.unassignedOnly.toggle(); filedOnly = false }
            if reviewOnly {
                FilterPill(text: "On an asset", symbol: "mappin", on: filedOnly) { filedOnly.toggle(); filter.unassignedOnly = false }
            }
        }
    }

    /// The number beside Review counts these too.
    private func filesWaiting(_ n: Int) -> some View {
        NavigationLink { FilesView(reviewOnly: true) } label: {
            HStack(spacing: 12) {
                IconTile(symbol: AppSection.files.symbol, color: AppSection.files.color, size: 34)
                Text("\(n) file\(n == 1 ? "" : "s") to review").fontWeight(.medium)
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(12)
            .contentShape(Rectangle())
            .glassCard(radius: 16)
        }
        .buttonStyle(.plain)
    }

    /// The other filters in use, as chips that clear themselves when tapped.
    private var activeFilters: some View {
        FlowLayout(spacing: 6) {
            if let a = filter.assetID { clear(store.archive.asset(a)?.name ?? "Asset", "mappin") { filter.assetID = nil } }
            if let t = filter.tag { clear(t, "tag") { filter.tag = nil } }
            if filter.from != nil || filter.to != nil {
                clear([filter.from.map { "From \(Format.day($0))" }, filter.to.map { "to \(Format.day($0))" }].compactMap { $0 }.joined(separator: " "),
                      "calendar") { filter.from = nil; filter.to = nil }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func clear(_ text: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) { Chip(text: text, symbol: symbol, tone: .info); Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
        }
        .buttonStyle(.plain)
    }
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
