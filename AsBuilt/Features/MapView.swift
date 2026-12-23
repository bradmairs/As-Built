import AsBuiltCore
import MapKit
import SwiftUI

/// Assets and photos on a map. Tap a pin to open it.
struct ArchiveMapView: View {
    @Environment(Store.self) private var store
    @State private var showPhotos = true
    @State private var selection: String?

    var body: some View {
        let assets = store.archive.liveAssets.filter { a in
            a.latitude.flatMap { la in a.longitude.map { Geo.isValid(latitude: la, longitude: $0) } } ?? false
        }
        let photos = showPhotos ? store.archive.liveMedia.filter { m in
            m.latitude.flatMap { la in m.longitude.map { Geo.isValid(latitude: la, longitude: $0) } } ?? false
        }.prefix(500) : []
        Map(selection: $selection) {
            // 0.6: service areas, in the asset's type colour, under the pins.
            ForEach(store.archive.serviceAreas) { area in
                let color = Color(hex: store.archive.type(of: area.asset)?.color)
                ForEach(Array(area.rings.enumerated()), id: \.offset) { _, ring in
                    MapPolygon(coordinates: ring.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) })
                        .foregroundStyle(color.opacity(0.18))
                        .stroke(color, lineWidth: 2)
                }
            }
            ForEach(assets) { a in
                Marker(coordinate: .init(latitude: a.latitude!, longitude: a.longitude!)) {
                    Label(a.name, glyph: store.archive.type(of: a)?.glyph ?? TypeSymbol.fallback)
                }
                    .tint(Color(hex: store.archive.type(of: a)?.color))
                    .tag("a:" + a.id)
            }
            ForEach(Array(photos)) { m in
                Annotation(m.fileName, coordinate: .init(latitude: m.latitude!, longitude: m.longitude!)) {
                    MediaThumb(item: m).frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.white, lineWidth: 2))
                }
                .annotationTitles(.hidden)
                .tag("m:" + m.id)
            }
        }
        .mapControls { MapUserLocationButton(); MapCompass(); MapScaleView() }
        .safeAreaInset(edge: .bottom) {
            if let selection { card(selection) }
        }
        .navigationTitle("Map")
        .toolbar { Toggle(isOn: $showPhotos) { Label("Photos", systemImage: "photo") } }
    }

    @ViewBuilder private func card(_ tag: String) -> some View {
        let id = String(tag.dropFirst(2))
        Group {
            if tag.hasPrefix("a:"), let a = store.archive.asset(id) {
                NavigationLink(value: AssetLink(id: id)) { AssetRow(asset: a).frame(maxWidth: .infinity, alignment: .leading) }
            } else if let m = store.archive.media[id] {
                NavigationLink(value: MediaLink(id: id)) {
                    HStack {
                        MediaThumb(item: m).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading) {
                            Text(m.fileName)
                            Text(Format.dateTime(m.capturedAt)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .padding()
    }
}
