import AsBuiltCore
import MapKit
import SwiftUI

/// Pick a place on a map (0.6), as the web app's LocationPicker: tap (or click) to drop the pin, tap again to move it.
/// For an asset's location, or where a photo with no GPS was taken.
struct LocationPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    let onPick: (Double, Double) -> Void
    @State private var pin: CLLocationCoordinate2D?
    @State private var position: MapCameraPosition
    @State private var locating = false

    init(title: LocalizedStringKey, latitude: Double?, longitude: Double?, near: (Double, Double)? = nil,
         onPick: @escaping (Double, Double) -> Void) {
        self.title = title
        self.onPick = onPick
        if let latitude, let longitude, Geo.isValid(latitude: latitude, longitude: longitude) {
            let c = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            _pin = State(initialValue: c)
            _position = State(initialValue: .region(MKCoordinateRegion(center: c, latitudinalMeters: 800, longitudinalMeters: 800)))
        } else if let near {
            _position = State(initialValue: .region(MKCoordinateRegion(center: .init(latitude: near.0, longitude: near.1),
                                                                     latitudinalMeters: 5_000, longitudinalMeters: 5_000)))
        } else {
            _position = State(initialValue: .automatic)
        }
    }

    var body: some View {
        NavigationStack {
            MapReader { proxy in
                Map(position: $position) {
                    if let pin { Marker("", coordinate: pin) }
                    UserAnnotation()
                }
                .mapControls { MapUserLocationButton(); MapCompass(); MapScaleView() }
                .onTapGesture(coordinateSpace: .local) { point in
                    if let c = proxy.convert(point, from: .local) { pin = c }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Text(pin.flatMap { Format.coordinate($0.latitude, $0.longitude) } ?? String(localized: "Tap the map to place the pin."))
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(pin == nil ? .secondary : .primary)
                    Spacer()
                    Button(locating ? "Finding you…" : "Where I am") {
                        locating = true
                        Task {
                            if let here = try? await Locator().current() {
                                pin = here.coordinate
                                position = .region(MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 800, longitudinalMeters: 800))
                            }
                            locating = false
                        }
                    }
                    .disabled(locating)
                }
                .padding(12)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                .padding()
            }
            .navigationTitle(title)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use this place") {
                        if let pin { onPick(pin.latitude, pin.longitude) }
                        dismiss()
                    }
                    .disabled(pin == nil)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 520)
        #endif
    }
}
