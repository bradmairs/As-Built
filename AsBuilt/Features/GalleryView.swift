import SwiftUI

/// Pages through /api/media with the web Gallery's filters.
@MainActor
@Observable
final class MediaFeed {
    var query = APIClient.MediaQuery()
    private(set) var items: [MediaItem] = []
    private(set) var total = 0
    private(set) var loading = false
    var error: String?

    var hasMore: Bool { items.count < total }

    func reload(_ client: APIClient?) async {
        query.page = 1
        await fetch(client, replacing: true)
    }

    func more(_ client: APIClient?) async {
        guard hasMore, !loading else { return }
        query.page += 1
        await fetch(client, replacing: false)
    }

    private func fetch(_ client: APIClient?, replacing: Bool) async {
        guard let client else { return }
        loading = true
        defer { loading = false }
        do {
            let page = try await client.media(query)
            items = replacing ? page.items : items + page.items.filter { n in !items.contains { $0.id == n.id } }
            total = page.total
            error = nil
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct MediaGrid: View {
    @Environment(AppModel.self) private var model
    let feed: MediaFeed
    /// When set, tapping selects instead of opening.
    var selection: Binding<Set<String>>?
    private let columns = [GridItem(.adaptive(minimum: 110, maximum: 220), spacing: 4)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(feed.items) { item in
                Group {
                    if let selection {
                        let on = selection.wrappedValue.contains(item.id)
                        Button {
                            if on { selection.wrappedValue.remove(item.id) } else { selection.wrappedValue.insert(item.id) }
                        } label: {
                            cell(item)
                                .opacity(on ? 0.75 : 1)
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                        .font(.title2).symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, on ? Color.accentColor : .black.opacity(0.3))
                                        .padding(6)
                                }
                        }
                    } else {
                        NavigationLink(value: item) { cell(item) }
                    }
                }
                .buttonStyle(.plain)
                .onAppear { if item.id == feed.items.last?.id { Task { await feed.more(model.client) } } }
            }
        }
        if feed.loading { ProgressView().padding() }
    }

    private func cell(_ item: MediaItem) -> some View {
        MediaThumb(id: item.id, kind: item.kind)
            .aspectRatio(1, contentMode: .fill)
            .frame(minWidth: 0, maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(alignment: .topTrailing) {
                if item.needsReview == true { Circle().fill(.orange).frame(width: 10, height: 10).padding(6) }
            }
    }
}

/// The Gallery's filters, as on the web Gallery.
struct GalleryFilters: Equatable {
    var kind: MediaKind?
    var tag: String?
    var unassigned = false
    var useDates = false
    var from = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    var to = Date.now

    var active: Bool { kind != nil || tag != nil || unassigned || useDates }

    func apply(to q: inout APIClient.MediaQuery) {
        q.kind = kind
        q.tag = tag
        q.unassigned = unassigned
        // Whole local days, sent as exact instants: the server compares capturedAt with new Date(from/to).
        let cal = Calendar.current
        let iso = ISO8601DateFormatter()
        let start = cal.startOfDay(for: from)
        let end = cal.date(byAdding: DateComponents(day: 1, second: -1), to: cal.startOfDay(for: to)) ?? to
        q.from = useDates ? iso.string(from: start) : nil
        q.to = useDates ? iso.string(from: end) : nil
    }
}

struct GalleryFilterSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Binding var filters: GalleryFilters
    @State private var tags: [TagCount] = []

    var body: some View {
        NavigationStack {
            Form {
                Picker("Kind", selection: $filters.kind) {
                    Text("Photos & videos").tag(MediaKind?.none)
                    Text("Photos").tag(MediaKind?.some(.PHOTO))
                    Text("Videos").tag(MediaKind?.some(.VIDEO))
                }
                Picker("Tag", selection: $filters.tag) {
                    Text("Any tag").tag(String?.none)
                    ForEach(tags) { t in Text("\(t.name) (\(t._count?.media ?? 0))").tag(String?.some(t.name)) }
                }
                Toggle("Not on an asset", isOn: $filters.unassigned)
                Section("Taken") {
                    Toggle("Between dates", isOn: $filters.useDates)
                    if filters.useDates {
                        DatePicker("From", selection: $filters.from, displayedComponents: .date)
                        DatePicker("To", selection: $filters.to, in: filters.from..., displayedComponents: .date)
                    }
                }
                if filters.active {
                    Button("Clear filters", role: .destructive) { filters = GalleryFilters() }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Filters")
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { tags = (try? await model.client?.tags()) ?? [] }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 420)
        #endif
    }
}

struct GalleryView: View {
    @Environment(AppModel.self) private var model
    @State private var feed = MediaFeed()
    @State private var search = ""
    @State private var filters = GalleryFilters()
    @State private var showFilters = false
    @State private var selecting = false
    @State private var selected: Set<String> = []
    @State private var action = Action()
    @State private var assigning = false
    @State private var tagging = false
    @State private var tagText = ""
    @State private var confirmTrash = false

    var body: some View {
        ScrollView {
            if let error = feed.error { ErrorRow(message: error) { Task { await feed.reload(model.client) } } }
            if !feed.loading && feed.items.isEmpty && feed.error == nil {
                ContentUnavailableView("No photos or videos", systemImage: "photo.on.rectangle", description: Text("Nothing matches these filters."))
            }
            MediaGrid(feed: feed, selection: selecting ? $selected : nil).padding(4)
        }
        .navigationTitle(selecting ? "\(selected.count) selected" : "Gallery")
        .searchable(text: $search, prompt: "File name, place, notes")
        .onSubmit(of: .search) { apply() }
        .onChange(of: search) { if search.isEmpty { apply() } }
        .toolbar {
            ToolbarItem {
                Button { showFilters = true } label: {
                    Label("Filters", systemImage: filters.active ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
            }
            if model.isAdmin {
                ToolbarItem {
                    Button(selecting ? "Done" : "Select") { selecting.toggle(); selected = [] }
                }
            }
            if !selecting { ToolbarItem { Text("\(feed.total)").foregroundStyle(.secondary).monospacedDigit() } }
        }
        .safeAreaInset(edge: .bottom) { if selecting { bulkBar } }
        .sheet(isPresented: $showFilters) { GalleryFilterSheet(filters: $filters) }
        .onChange(of: filters) { apply() }
        .sheet(isPresented: $assigning) {
            AssetPickerSheet(current: nil) { asset in
                bulk { c, ids in _ = try await c.bulkAssign(ids, assetId: asset?.id) }
            }
        }
        .alert("Add tags", isPresented: $tagging) {
            TextField("Comma-separated", text: $tagText)
            Button("Add") {
                let names = tagText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                guard !names.isEmpty else { return }
                bulk { c, ids in _ = try await c.bulkTag(ids, tagNames: names) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Move \(selected.count) to Trash?", isPresented: $confirmTrash, titleVisibility: .visible) {
            Button("Move to Trash", role: .destructive) { bulk { c, ids in _ = try await c.bulkDelete(ids) } }
        }
        .errorAlert(action)
        .refreshable { await feed.reload(model.client) }
        .task(id: model.revision) { await feed.reload(model.client) }
    }

    private var bulkBar: some View {
        HStack(spacing: 16) {
            Button { selected = Set(feed.items.map(\.id)) } label: { Text("All") }
            Spacer()
            Group {
                Button { assigning = true } label: { Label("Asset", systemImage: "building.2") }
                Button { tagText = ""; tagging = true } label: { Label("Tag", systemImage: "tag") }
                Button(role: .destructive) { confirmTrash = true } label: { Label("Trash", systemImage: "trash") }
            }
            .disabled(selected.isEmpty || action.running)
        }
        .padding()
        .background(.bar)
    }

    private func bulk(_ work: @escaping @MainActor (APIClient, [String]) async throws -> Void) {
        let ids = Array(selected)
        guard let c = model.client, !ids.isEmpty else { return }
        action.run {
            try await work(c, ids)
            selected = []
            selecting = false
            model.changed()
        }
    }

    private func apply() {
        feed.query.q = search.isEmpty ? nil : search
        filters.apply(to: &feed.query)
        Task { await feed.reload(model.client) }
    }
}

struct ReviewView: View {
    @Environment(AppModel.self) private var model
    @State private var feed: MediaFeed = {
        let f = MediaFeed()
        f.query.needsReview = true
        f.query.pageSize = 30
        return f
    }()
    @State private var action = Action()
    @State private var picking: MediaItem?

    var body: some View {
        List {
            if let error = feed.error { ErrorRow(message: error) }
            if !feed.loading && feed.items.isEmpty && feed.error == nil {
                ContentUnavailableView("All caught up", systemImage: "checkmark.seal", description: Text("No new photos or videos waiting for review."))
            }
            ForEach(feed.items) { item in
                HStack(alignment: .top, spacing: 12) {
                    NavigationLink(value: item) {
                        MediaThumb(id: item.id, kind: item.kind).frame(width: 96, height: 96).clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.fileName).font(.headline).lineLimit(1)
                        Text(Format.dateTime(item.capturedAt ?? item.importedAt)).font(.caption).foregroundStyle(.secondary)
                        if let place = item.locationName ?? item.address { Text(place).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        if let ai = item.aiDescription { Text(ai).font(.caption).lineLimit(2) }
                        HStack {
                            Button(item.asset?.name ?? "Choose asset…") { picking = item }
                                .buttonStyle(.bordered).controlSize(.small)
                            if let suggested = item.aiSuggestedAsset, item.assetId == nil {
                                Button("AI: \(suggested.name)") { done(item, assetId: suggested.id) }
                                    .buttonStyle(.bordered).controlSize(.small).tint(.purple)
                            }
                            Spacer()
                            Button("Done") { done(item, assetId: item.assetId) }
                                .buttonStyle(.borderedProminent).controlSize(.small)
                        }
                    }
                }
                .padding(.vertical, 4)
                .onAppear { if item.id == feed.items.last?.id { Task { await feed.more(model.client) } } }
            }
        }
        .navigationTitle("Review (\(feed.total))")
        .refreshable { await feed.reload(model.client) }
        .task(id: model.revision) { await feed.reload(model.client) }
        .sheet(item: $picking) { item in
            AssetPickerSheet(current: item.assetId) { asset in done(item, assetId: asset?.id) }
        }
        .errorAlert(action)
    }

    /// Files the photo on an asset and takes it out of the review queue.
    private func done(_ item: MediaItem, assetId: String?) {
        action.run {
            _ = try await model.client?.updateMedia(item.id, ["needsReview": false, "assetId": assetId.map { $0 as Any } ?? NSNull()])
            model.changed()
        }
    }
}
