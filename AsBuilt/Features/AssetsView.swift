import MapKit
import SwiftUI

struct AssetsView: View {
    @Environment(AppModel.self) private var model
    @State private var assets: [Asset] = []
    @State private var types: [AssetType] = []
    @State private var search = ""
    @State private var error: String?
    @State private var creating = false

    private var grouped: [(String, [Asset])] {
        let shown = search.isEmpty ? assets : assets.filter {
            $0.name.localizedCaseInsensitiveContains(search) || ($0.address ?? "").localizedCaseInsensitiveContains(search)
                || ($0.description ?? "").localizedCaseInsensitiveContains(search)
        }
        return Dictionary(grouping: shown) { $0.assetType?.label ?? "No type" }
            .map { ($0.key, $0.value.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) }
            .sorted { $0.0 < $1.0 }
    }

    var body: some View {
        List {
            if let error { ErrorRow(message: error) { Task { await load() } } }
            ForEach(grouped, id: \.0) { group in
                Section(group.0) {
                    ForEach(group.1) { asset in
                        NavigationLink(value: asset) { AssetRow(asset: asset) }
                    }
                }
            }
        }
        .navigationTitle("Assets")
        .searchable(text: $search)
        .refreshable { await load() }
        .task(id: model.revision) { await load() }
        .toolbar {
            if model.isAdmin {
                ToolbarItem { Button { creating = true } label: { Label("New asset", systemImage: "plus") } }
            }
        }
        .sheet(isPresented: $creating) { NewAssetSheet(types: types) }
    }

    private func load() async {
        guard let c = model.client else { return }
        do {
            async let a = c.assets()
            async let t = c.assetTypes()
            (assets, types) = try await (a, t)
            error = nil
        } catch is CancellationError {
        } catch { self.error = error.localizedDescription }
    }
}

struct AssetRow: View {
    let asset: Asset
    var body: some View {
        HStack {
            Circle().fill(Color(hex: asset.assetType?.color, fallback: .gray)).frame(width: 10, height: 10)
            VStack(alignment: .leading) {
                Text(asset.name)
                if let parent = asset.parent { Text("in \(parent.name)").font(.caption).foregroundStyle(.secondary) }
                else if let address = asset.address { Text(address).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer()
            if let n = asset._count?.mediaItems, n > 0 {
                Label("\(n)", systemImage: "photo").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct NewAssetSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let types: [AssetType]
    @State private var name = ""
    @State private var typeId: String?
    @State private var description = ""
    @State private var address = ""
    @State private var useLocation = false
    @State private var action = Action()
    @State private var locator = Locator()

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Picker("Type", selection: $typeId) {
                    Text("None").tag(String?.none)
                    ForEach(types) { Text($0.label).tag(String?.some($0.id)) }
                }
                TextField("Address", text: $address)
                TextField("Description", text: $description, axis: .vertical).lineLimit(3...6)
                Toggle("Use my current location", isOn: $useLocation)
            }
            .formStyle(.grouped)
            .navigationTitle("New asset")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        action.run {
                            var body: [String: Any] = ["name": name]
                            if let typeId { body["assetTypeId"] = typeId }
                            if !description.isEmpty { body["description"] = description }
                            if !address.isEmpty { body["address"] = address }
                            if useLocation, let here = try await locator.current() {
                                body["lat"] = here.coordinate.latitude
                                body["lon"] = here.coordinate.longitude
                            }
                            _ = try await model.client?.createAsset(body)
                            model.changed()
                            dismiss()
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || action.running)
                }
            }
            .errorAlert(action)
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 360)
        #endif
    }
}

struct AssetDetailView: View {
    @Environment(AppModel.self) private var model
    let assetId: String
    let title: String
    @State private var asset: Asset?
    @State private var feed = MediaFeed()
    @State private var files: [FileDocument] = []
    @State private var drawings: [Drawing] = []
    @State private var notes: [NoteLink] = []
    @State private var error: String?
    @State private var action = Action()
    @State private var editing = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let error { ErrorRow(message: error) { Task { await load() } } }
                if let asset { info(asset) }
                if !feed.items.isEmpty {
                    Text("Photos & videos (\(feed.total))").font(.headline)
                    MediaGrid(feed: feed)
                }
                if !drawings.isEmpty {
                    Text("Drawings (\(drawings.count))").font(.headline)
                    ForEach(drawings) { d in
                        NavigationLink(value: d) { DrawingRow(drawing: d).padding(.vertical, 4) }.buttonStyle(.plain)
                        Divider()
                    }
                }
                if !files.isEmpty {
                    Text("Files (\(files.count))").font(.headline)
                    ForEach(files) { f in
                        NavigationLink(value: f) { FileRow(file: f).padding(.vertical, 4) }.buttonStyle(.plain)
                        Divider()
                    }
                }
            }
            .padding()
        }
        .navigationTitle(asset?.name ?? title)
        .toolbar {
            if model.isAdmin, asset != nil {
                ToolbarItem { Button("Edit") { editing = true } }
            }
        }
        .sheet(isPresented: $editing) {
            if let asset {
                EditAssetSheet(asset: asset, onSaved: { saved in
                    // PATCH answers without children; keep the ones already shown.
                    self.asset = saved.children == nil ? Asset(copying: saved, children: asset.children) : saved
                }, onDeleted: { dismiss() })
            }
        }
        .refreshable { await load() }
        .task(id: model.revision) { await load() }
        .errorAlert(action)
    }

    private func load() async {
        guard let c = model.client else { return }
        feed.query.assetId = assetId
        do {
            async let a = c.asset(assetId)
            async let f = c.files(assetId: assetId)
            async let d = c.drawings(assetId: assetId)
            async let n = c.noteLinks(assetId: assetId)
            await feed.reload(c)
            let page = try await f
            (asset, drawings, notes) = try await (a, d, n)
            files = page.items
            error = nil
        } catch is CancellationError {
        } catch { self.error = error.localizedDescription }
    }

    @ViewBuilder private func info(_ asset: Asset) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                InfoRow("Type", asset.assetType?.label)
                if let parent = asset.parent {
                    NavigationLink(value: parent) { LabeledContent("Part of") { Text(parent.name).foregroundStyle(.tint) } }.buttonStyle(.plain)
                }
                InfoRow("Address", asset.address)
                if let d = asset.description, !d.isEmpty { Text(d).frame(maxWidth: .infinity, alignment: .leading) }
                if let interval = asset.inspectionIntervalDays {
                    LabeledContent("Inspection") {
                        Text("Every \(interval) days · last \(asset.lastInspectedAt.map { Format.day($0) } ?? "never")")
                    }
                    if model.isAdmin {
                        Button("Mark inspected today") {
                            action.run { self.asset = try await model.client?.markInspected(asset.id); model.changed() }
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        if let children = asset.children, !children.isEmpty {
            GroupBox("Contains") {
                ForEach(children) { child in
                    NavigationLink(value: child) { AssetRow(asset: child) }.buttonStyle(.plain)
                }
            }
        }
        if !notes.isEmpty || model.isAdmin {
            GroupBox("Notes") {
                NoteLinksSection(assetId: asset.id, notes: $notes).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        if let lat = asset.lat, let lon = asset.lon {
            let c = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            Map(initialPosition: .region(MKCoordinateRegion(center: c, latitudinalMeters: 800, longitudinalMeters: 800))) {
                Marker(asset.name, systemImage: "building.2", coordinate: c)
            }
            .frame(height: 200)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
}
