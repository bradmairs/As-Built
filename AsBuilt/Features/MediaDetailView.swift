import AVKit
import AsBuiltCore
import MapKit
import SwiftUI

struct MediaDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let id: ID
    @State private var full: Data?
    @State private var videoURL: URL?
    @State private var picking = false
    @State private var newTag = ""
    @State private var caption = ""
    @State private var viewing: ViewerRequest?
    @State private var placing = false
    /// The photos to page through in the viewer (the list this one was opened from, or every photo).
    var siblings: [ID]? = nil

    var body: some View {
        if let m = store.archive.media[id] {
            content(m)
        } else {
            EmptyState(title: "Gone", symbol: "photo", message: "This photo has been removed.")
        }
    }

    private func content(_ m: MediaItem) -> some View {
        GlassForm {
            Section {
                Group {
                    if m.kind == .video, let videoURL {
                        VideoPlayer(player: AVPlayer(url: videoURL)).frame(minHeight: 280)
                    } else if let image = Image(data: full ?? store.thumbnail(for: m.id)) {
                        Button { openViewer(m) } label: {
                            image.resizable().scaledToFit().frame(maxWidth: .infinity)
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                                        .font(.caption.bold()).padding(8).liquidGlass(in: Circle(), interactive: false, otherwise: Rectangle().fill(.ultraThinMaterial)).padding(10)
                                }
                        }
                        .buttonStyle(.plain)
                    } else {
                        Label("Waiting for iCloud…", systemImage: "icloud.and.arrow.down").frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .listRowInsets(EdgeInsets())
            }

            if m.kind == .photo { MarkupSection(target: MarkupTarget(kind: .photo, id: id)) }

            Section("Filed on") {
                Button {
                    picking = true
                } label: {
                    HStack {
                        Text(store.archive.asset(m.assetID).map { store.archive.path(of: $0.id) } ?? "No asset")
                            .foregroundStyle(m.assetID == nil ? Color.secondary : Color.primary)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                if let a = m.assetID, store.archive.asset(a) != nil {
                    NavigationLink("Open asset", value: AssetLink(id: a))
                }
                if m.needsReview {
                    Button("Looks right — mark reviewed") { store.change { $0.review(media: [id], done: true) } }
                } else {
                    Button("Put back in Review") { store.change { $0.review(media: [id], done: false) } }
                }
            }

            Section("Caption") {
                TextField("What it shows", text: $caption, axis: .vertical)
                    .onSubmit(saveCaption)
            }

            if let all = m.measurements, !all.isEmpty {
                Section {
                    ForEach(all) { MeasurementLine(measurement: $0, imperial: m.measuredImperial == true) }
                } header: {
                    Text("Measurements")
                } footer: {
                    Text("Measured with LiDAR. A guide only: check before setting out or ordering.")
                }
            }

            PhotoAssistantSection(id: id, caption: $caption)

            Section("Tags") {
                if !m.tags.isEmpty {
                    ForEach(m.tags, id: \.self) { tag in
                        Label(tag, systemImage: "tag")
                    }
                    .onDelete { offsets in store.change { $0.media[id]?.tags.remove(atOffsets: offsets) } }
                }
                HStack {
                    TextField("Add a tag", text: $newTag).onSubmit(addTag)
                    Button("Add", action: addTag).disabled(newTag.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            if let lat = m.latitude, let lon = m.longitude, Geo.isValid(latitude: lat, longitude: lon) {
                Section("Where") {
                    Map(initialPosition: .region(MKCoordinateRegion(center: .init(latitude: lat, longitude: lon),
                                                                    latitudinalMeters: 600, longitudinalMeters: 600))) {
                        Marker(m.placeName ?? m.fileName, coordinate: .init(latitude: lat, longitude: lon))
                    }
                    .frame(height: 200)
                    .listRowInsets(EdgeInsets())
                    InfoRow("Place", m.placeName)
                    InfoRow("Coordinates", Format.coordinate(lat, lon))
                    InfoRow("Altitude", m.altitude.map { String(format: "%.0f m", $0) })
                    Button("Move on the map") { placing = true }
                }
            } else {
                Section {
                    Button { placing = true } label: { Label("Set where it was taken", systemImage: "mappin.and.ellipse") }
                } header: {
                    Text("Where")
                } footer: {
                    Text("It has no location of its own. Place it on the map and, if it isn't filed yet, it's filed on the nearest asset.")
                }
            }

            Section("Details") {
                InfoRow("Name", m.fileName)
                InfoRow("Taken", Format.dateTime(m.capturedAt))
                InfoRow("Added", Format.dateTime(m.importedAt))
                InfoRow("Size", Format.bytes(m.fileSize))
                InfoRow("Pixels", m.width.flatMap { w in m.height.map { "\(w) × \($0)" } })
                InfoRow("Length", Format.duration(m.durationSeconds))
                InfoRow("Camera", [m.cameraMake, m.cameraModel].compactMap { $0 }.joined(separator: " "))
                InfoRow("Lens", m.lensModel)
                InfoRow("From folder", m.sourceFolder)
            }

            Section {
                Button("Rename to asset and date") {
                    let base = FileNames.capture(asset: store.archive.asset(m.assetID)?.name, date: m.date)
                    if let name = FileNames.rename(m.fileName, to: base) { store.change { $0.media[id]?.fileName = name } }
                }
                OpenFileButton(id: m.id, name: m.fileName)
                Button("Move to Trash", role: .destructive) {
                    store.change { $0.trash(media: [id]) }
                    dismiss()
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(m.fileName)
        .recordWindowButton(RecordLink(.media, id))
        .inlineTitle()
        .toolbar {
            Button { openViewer(m) } label: { Label("View full screen", systemImage: "arrow.up.left.and.arrow.down.right") }
        }
        .viewer($viewing)
        .sheet(isPresented: $placing) {
            LocationPickerSheet(title: "Where it was taken", latitude: m.latitude, longitude: m.longitude,
                                near: store.archive.asset(m.assetID).flatMap { a in a.latitude.flatMap { la in a.longitude.map { (la, $0) } } }) { lat, lon in
                store.change { archive in
                    archive.media[id]?.latitude = lat
                    archive.media[id]?.longitude = lon
                    archive.media[id]?.placeName = nil
                    // Unfiled: file it on the nearest asset, and leave it for review like any automatic match.
                    if archive.media[id]?.assetID == nil {
                        let match = archive.matchAsset(latitude: lat, longitude: lon, folder: nil)
                        archive.media[id]?.assetID = match
                    }
                }
            }
        }
        .sheet(isPresented: $picking) {
            AssetPickerSheet(current: m.assetID) { asset in
                store.change { $0.file(media: [id], on: asset) }
            }
        }
        .task(id: id) {
            caption = m.caption ?? ""
            if m.kind == .video { videoURL = store.fileURL(for: id, name: m.fileName) } else { full = store.data(for: id) }
        }
        .onDisappear(perform: saveCaption)
    }

    private func openViewer(_ m: MediaItem) {
        let ids = siblings ?? store.archive.liveMedia.map(\.id)
        viewing = ViewerRequest(ids.map { ViewerItem.media($0) }, start: .media(m.id))
    }

    private func saveCaption() {
        let c = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        store.change { $0.media[id]?.caption = c.isEmpty ? nil : c }
    }

    private func addTag() {
        let tag = newTag.trimmingCharacters(in: .whitespaces)
        guard !tag.isEmpty else { return }
        store.change { a in if a.media[id]?.tags.contains(tag) == false { a.media[id]?.tags.append(tag) } }
        newTag = ""
    }
}
