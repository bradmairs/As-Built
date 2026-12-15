import AVKit
import MapKit
import SwiftUI

struct MediaDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let mediaId: String
    @State private var item: MediaItem?
    @State private var error: String?
    @State private var action = Action()
    @State private var pickingAsset = false
    @State private var editingTags = false
    @State private var tagText = ""
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmDelete = false
    @State private var shareURL: URL?
    @State private var fullScreen = false

    var body: some View {
        ScrollView {
            if let error { ErrorRow(message: error) { Task { await load() } } }
            if let item {
                VStack(alignment: .leading, spacing: 16) {
                    preview(item)
                    details(item)
                }
                .padding()
            } else if error == nil {
                ProgressView().padding(40)
            }
        }
        .navigationTitle(item?.fileName ?? "Photo")
        .inlineTitle()
        .toolbar { toolbar }
        .task { await load() }
        .sheet(isPresented: $pickingAsset) {
            AssetPickerSheet(current: item?.assetId) { asset in
                update(["assetId": asset.map { $0.id as Any } ?? NSNull()])
            }
        }
        .alert("Tags", isPresented: $editingTags) {
            TextField("Comma-separated", text: $tagText)
            Button("Save") {
                update(["tagNames": tagText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }])
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Rename", isPresented: $renaming) {
            TextField("New name", text: $newName)
            Button("Rename") {
                let name = newName
                action.run {
                    item = try await model.client?.renameMedia(mediaId, name: name)
                    model.changed()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Renames the file on the NAS. The extension stays the same.")
        }
        .confirmationDialog("Move to Trash?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Move to Trash", role: .destructive) {
                action.run {
                    try await model.client?.deleteMedia(mediaId)
                    model.changed()
                    dismiss()
                }
            }
        } message: {
            Text("It can be restored from the Trash in the web app.")
        }
        .errorAlert(action)
        #if os(iOS)
        .fullScreenCover(isPresented: $fullScreen) { ZoomableImage(url: model.client?.mediaOriginalURL(mediaId)) }
        #else
        .sheet(isPresented: $fullScreen) { ZoomableImage(url: model.client?.mediaOriginalURL(mediaId)).frame(minWidth: 800, minHeight: 600) }
        #endif
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem {
            if let shareURL {
                ShareLink(item: shareURL)
            } else {
                Button { prepareShare() } label: { Label("Share", systemImage: "square.and.arrow.up") }
                    .disabled(item == nil || action.running)
            }
        }
        if model.isAdmin, let item {
            ToolbarItem {
                Menu {
                    Button("Assign to asset…", systemImage: "building.2") { pickingAsset = true }
                    Button("Edit tags…", systemImage: "tag") { tagText = item.tagNames.joined(separator: ", "); editingTags = true }
                    Button("Rename…", systemImage: "pencil") { newName = (item.fileName as NSString).deletingPathExtension; renaming = true }
                    Button(item.needsReview == true ? "Mark reviewed" : "Send back to review", systemImage: "checklist") {
                        update(["needsReview": !(item.needsReview ?? false)])
                    }
                    Divider()
                    Button("Describe with AI", systemImage: "sparkles") {
                        action.run { self.item = try await model.client?.analyzeMedia(mediaId) }
                    }
                    if item.aiSuggestedName != nil {
                        Button("Use AI name", systemImage: "textformat") {
                            action.run { self.item = try await model.client?.applySuggestedName(mediaId); model.changed() }
                        }
                    }
                    Divider()
                    Button("Move to Trash", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: {
                    Label("Edit", systemImage: "ellipsis.circle")
                }
            }
        }
    }

    private func load() async {
        do { item = try await model.client?.mediaItem(mediaId); error = nil } catch is CancellationError {
        } catch { self.error = error.localizedDescription }
    }

    private func update(_ body: [String: Any]) {
        action.run {
            item = try await model.client?.updateMedia(mediaId, body)
            model.changed()
        }
    }

    private func prepareShare() {
        guard let item, let client = model.client else { return }
        action.run { shareURL = try await client.download("/media/\(item.id)/original", fileName: item.fileName) }
    }

    @ViewBuilder private func preview(_ item: MediaItem) -> some View {
        if item.kind == .VIDEO, let client = model.client {
            VideoPlayer(player: AVPlayer(playerItem: AVPlayerItem(asset: AVURLAsset(
                url: client.mediaOriginalURL(item.id),
                options: [AVURLAssetHTTPCookiesKey: client.cookies]
            ))))
            .aspectRatio(CGFloat(item.width ?? 16) / CGFloat(max(item.height ?? 9, 1)), contentMode: .fit)
            .frame(maxHeight: 520)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        } else {
            RemoteImage(url: model.client?.mediaOriginalURL(item.id), contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: 560)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .onTapGesture { fullScreen = true }
        }
    }

    @ViewBuilder private func details(_ item: MediaItem) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                if let asset = item.asset {
                    NavigationLink(value: asset) { LabeledContent("Asset") { Text(asset.name).foregroundStyle(.tint) } }
                        .buttonStyle(.plain)
                } else {
                    LabeledContent("Asset", value: "Not assigned")
                }
                if item.needsReview == true { Label("Waiting for review", systemImage: "checklist").foregroundStyle(.orange) }
                InfoRow("Taken", item.capturedAt.map { Format.dateTime($0) })
                InfoRow("Added", Format.dateTime(item.importedAt))
                InfoRow("Place", item.locationName ?? item.address)
                InfoRow("Camera", [item.cameraMake, item.cameraModel].compactMap { $0 }.joined(separator: " "))
                InfoRow("Lens", item.lensModel)
                InfoRow("Size", item.width.flatMap { w in item.height.map { "\(w) × \($0)" } })
                InfoRow("Length", Format.duration(item.durationSec))
                InfoRow("File size", Format.bytes(item.fileSize))
                InfoRow("Path", item.relPath)
                if !item.tagNames.isEmpty {
                    LabeledContent("Tags") { Text(item.tagNames.joined(separator: ", ")) }
                }
            }
        }
        if let ai = item.aiDescription {
            GroupBox("AI description") {
                VStack(alignment: .leading, spacing: 6) {
                    Text(ai).frame(maxWidth: .infinity, alignment: .leading)
                    if let name = item.aiSuggestedName { Text("Suggested name: \(name)").font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
        if let lat = item.gpsLat, let lon = item.gpsLon {
            let coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 600, longitudinalMeters: 600))) {
                Marker(item.fileName, systemImage: item.kind == .VIDEO ? "video" : "camera", coordinate: coordinate)
            }
            .frame(height: 220)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
}

/// A full-size photo you can pinch to zoom.
struct ZoomableImage: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL?
    @State private var scale: CGFloat = 1
    @State private var last: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            RemoteImage(url: url, contentMode: .fit)
                .scaleEffect(scale)
                .gesture(MagnifyGesture()
                    .onChanged { scale = max(1, last * $0.magnification) }
                    .onEnded { _ in last = scale })
                .onTapGesture(count: 2) { withAnimation { scale = scale > 1 ? 1 : 2.5; last = scale } }
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill").font(.title).symbolRenderingMode(.hierarchical).foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .padding()
        }
    }
}
