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
    private let columns = [GridItem(.adaptive(minimum: 110, maximum: 220), spacing: 4)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(feed.items) { item in
                NavigationLink(value: item) {
                    MediaThumb(id: item.id, kind: item.kind)
                        .aspectRatio(1, contentMode: .fill)
                        .frame(minWidth: 0, maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(alignment: .topTrailing) {
                            if item.needsReview == true {
                                Circle().fill(.orange).frame(width: 10, height: 10).padding(6)
                            }
                        }
                }
                .buttonStyle(.plain)
                .onAppear { if item.id == feed.items.last?.id { Task { await feed.more(model.client) } } }
            }
        }
        if feed.loading { ProgressView().padding() }
    }
}

struct GalleryView: View {
    @Environment(AppModel.self) private var model
    @State private var feed = MediaFeed()
    @State private var search = ""
    @State private var kind: MediaKind?
    @State private var onlyUnassigned = false

    var body: some View {
        ScrollView {
            if let error = feed.error { ErrorRow(message: error) { Task { await feed.reload(model.client) } } }
            if !feed.loading && feed.items.isEmpty && feed.error == nil {
                ContentUnavailableView("No photos or videos", systemImage: "photo.on.rectangle", description: Text("Nothing matches these filters."))
            }
            MediaGrid(feed: feed).padding(4)
        }
        .navigationTitle("Gallery")
        .searchable(text: $search, prompt: "File name, place, notes")
        .onSubmit(of: .search) { apply() }
        .onChange(of: search) { if search.isEmpty { apply() } }
        .toolbar {
            ToolbarItem {
                Menu {
                    Picker("Kind", selection: $kind) {
                        Text("Photos & videos").tag(MediaKind?.none)
                        Text("Photos").tag(MediaKind?.some(.PHOTO))
                        Text("Videos").tag(MediaKind?.some(.VIDEO))
                    }
                    Toggle("Not on an asset", isOn: $onlyUnassigned)
                } label: {
                    Label("Filter", systemImage: kind == nil && !onlyUnassigned ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
            }
            ToolbarItem { Text("\(feed.total)").foregroundStyle(.secondary).monospacedDigit() }
        }
        .onChange(of: kind) { apply() }
        .onChange(of: onlyUnassigned) { apply() }
        .refreshable { await feed.reload(model.client) }
        .task(id: model.revision) { await feed.reload(model.client) }
    }

    private func apply() {
        feed.query.q = search.isEmpty ? nil : search
        feed.query.kind = kind
        feed.query.unassigned = onlyUnassigned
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
