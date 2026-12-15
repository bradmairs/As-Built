import MapKit
import SwiftUI

/// The web app's Map page: assets with a location, and geotagged photos and videos.
struct ArchiveMapView: View {
    @Environment(AppModel.self) private var model
    enum Pin: Hashable { case asset(String), media(String) }

    @State private var assets: [Asset] = []
    @State private var media: [MediaGeoItem] = []
    @State private var showMedia = true
    @State private var selection: Pin?
    @State private var error: String?
    @State private var position: MapCameraPosition = .automatic

    private var placedAssets: [Asset] { assets.filter { $0.lat != nil && $0.lon != nil } }

    var body: some View {
        Map(position: $position, selection: $selection) {
            ForEach(placedAssets) { a in
                Marker(a.name, systemImage: "building.2", coordinate: CLLocationCoordinate2D(latitude: a.lat!, longitude: a.lon!))
                    .tint(Color(hex: a.assetType?.color, fallback: .blue))
                    .tag(Pin.asset(a.id))
            }
            if showMedia {
                ForEach(media) { m in
                    Annotation(m.fileName, coordinate: CLLocationCoordinate2D(latitude: m.gpsLat, longitude: m.gpsLon)) {
                        Image(systemName: m.kind == .VIDEO ? "video.circle.fill" : "camera.circle.fill")
                            .font(.title3).foregroundStyle(.white, .orange)
                    }
                    .annotationTitles(.hidden)
                    .tag(Pin.media(m.id))
                }
            }
            UserAnnotation()
        }
        .mapControls {
            MapUserLocationButton()
            MapCompass()
            MapScaleView()
        }
        .overlay(alignment: .top) { if let error { ErrorRow(message: error).background(.regularMaterial) } }
        .navigationTitle("Map")
        .inlineTitle()
        .toolbar {
            ToolbarItem { Toggle(isOn: $showMedia) { Label("Photos", systemImage: "camera") } }
        }
        .task(id: model.revision) { await load() }
        .navigationDestination(item: $selection) { pin in
            switch pin {
            case .asset(let id): AssetDetailView(assetId: id, title: assets.first { $0.id == id }?.name ?? "Asset")
            case .media(let id): MediaDetailView(mediaId: id)
            }
        }
    }

    private func load() async {
        guard let c = model.client else { return }
        do {
            async let a = c.assets()
            async let m = c.geo()
            (assets, media) = try await (a, m)
            error = nil
        } catch is CancellationError {
        } catch { self.error = error.localizedDescription }
    }
}
