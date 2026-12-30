import AsBuiltCore
import CoreLocation
import MapKit
import SwiftUI

/// The asset tree: sites, structures and the equipment in them.
struct AssetsView: View {
    @Environment(Store.self) private var store
    @State private var query = ""
    @State private var typeFilter: ID?
    @State private var editing: Asset?
    @State private var showingTypes = false

    var body: some View {
        let words = Search.words(query)
        let counts = store.archive.assetCounts()
        let types = store.archive.sortedTypes
        GlassList {
            if !store.archive.liveAssets.isEmpty && !types.isEmpty {
                FilterBar {
                    FilterPill(text: "All", on: typeFilter == nil) { typeFilter = nil }
                    ForEach(types) { t in
                        FilterPill(text: t.label, symbol: t.glyph, on: typeFilter == t.id) { typeFilter = typeFilter == t.id ? nil : t.id }
                    }
                }
                .filterRow()
            }
            if store.archive.liveAssets.isEmpty {
                EmptyState(title: "No assets yet", symbol: "building.2", message: "Add the sites and structures you look after; photos taken near them file themselves.")
            }
            if words.isEmpty && typeFilter == nil {
                ForEach(store.archive.liveAssets.filter { $0.parentID == nil || store.archive.asset($0.parentID) == nil }) { a in
                    AssetTreeRow(asset: a, counts: counts)
                }
            } else {
                ForEach(store.archive.liveAssets.filter { a in
                    (typeFilter == nil || a.typeID == typeFilter)
                        && (words.isEmpty || Search.matches(words, in: [a.name, a.address, a.notes, store.archive.type(of: a)?.label]))
                }) { a in
                    NavigationLink(value: AssetLink(id: a.id)) { AssetRow(asset: a, counts: counts[a.id]) }
                }
            }
        }
        .searchable(text: $query)
        .navigationTitle("Assets")
        .toolbar {
            #if os(iOS)
            ToolbarItem { ScanLabelButton() }
            #endif
            ToolbarItem { LabelsButton(title: "Print QR labels") }
            ToolbarItem {
                Button { showingTypes = true } label: { Label("Edit types", systemImage: "tag") }
            }
            ToolbarItem { Button { editing = Asset(name: "") } label: { Label("New asset", systemImage: "plus") } }
        }
        .sheet(item: $editing) { AssetEditor(asset: $0) }
        .sheet(isPresented: $showingTypes) { AssetTypesView() }
    }
}

struct AssetTreeRow: View {
    @Environment(Store.self) private var store
    let asset: Asset
    let counts: [ID: AssetCounts]
    @State private var expanded = false

    var body: some View {
        let children = store.archive.children(of: asset.id)
        if children.isEmpty {
            NavigationLink(value: AssetLink(id: asset.id)) { AssetRow(asset: asset, counts: counts[asset.id]) }
        } else {
            DisclosureGroup(isExpanded: $expanded) {
                ForEach(children) { AssetTreeRow(asset: $0, counts: counts) }
            } label: {
                NavigationLink(value: AssetLink(id: asset.id)) { AssetRow(asset: asset, counts: counts[asset.id]) }
            }
        }
    }
}

struct AssetDetailView: View {
    /// 1 at the default text size, more at larger sizes: grid cells grow with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var gridScale: CGFloat = 1
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let id: ID
    @State private var editing: Asset?
    @State private var addingChild: Asset?
    @State private var includeChildren = true
    @State private var drafting = false
    @State private var naming = false
    @State private var makingDossier = false
    @State private var zip: BytesDocument?
    @State private var zipMissing = 0
    @Environment(ProStore.self) private var pro

    var body: some View {
        if let a = store.archive.asset(id) { content(a) } else {
            EmptyState(title: "Gone", symbol: "building.2", message: "This asset has been deleted.")
        }
    }

    private func content(_ a: Asset) -> some View {
        let media = store.archive.media(on: id, includingChildren: includeChildren)
        let files = store.archive.files(on: id)
        let drawings = store.archive.drawings(for: id)
        let due = store.archive.asset(id).flatMap { store.archive.inspectionDue(for: $0) }
        return GlassList {
            Section {
                AssetHero(asset: a, photos: media.count, drawings: drawings.count, files: files.count)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            Section {
                if let p = a.parentID, let parent = store.archive.asset(p) {
                    NavigationLink(value: AssetLink(id: p)) { LabeledContent("Part of", value: parent.name) }
                }
                InfoRow("Address", a.address)
                InfoRow("Coordinates", Format.coordinate(a.latitude, a.longitude))
                if let notes = a.notes, !notes.isEmpty { Text(notes).textSelection(.enabled) }
            }

            if let lat = a.latitude, let lon = a.longitude, Geo.isValid(latitude: lat, longitude: lon) {
                Section {
                    Map(initialPosition: .region(MKCoordinateRegion(center: .init(latitude: lat, longitude: lon),
                                                                    latitudinalMeters: 800, longitudinalMeters: 800))) {
                        Marker(a.name, coordinate: .init(latitude: lat, longitude: lon))
                        ForEach(media.filter(\.hasLocation).prefix(100)) { m in
                            Annotation("", coordinate: .init(latitude: m.latitude!, longitude: m.longitude!)) {
                                Circle().fill(.orange).frame(width: 8, height: 8)
                            }
                        }
                    }
                    .frame(height: 200)
                    .listRowInsets(EdgeInsets())
                }
            }

            if let interval = a.inspectionIntervalDays {
                Section("Inspection") {
                    LabeledContent("Every", value: "\(interval) days")
                    LabeledContent("Last", value: Format.day(a.lastInspectedAt))
                    if let due {
                        LabeledContent("Due", value: Format.day(due.dueAt)).foregroundStyle(due.overdue ? Color.red : Color.primary)
                    }
                    Button("Inspected today") { store.change { $0.markInspected(id) } }
                }
            }

            VisitsSection(assetID: id)
            MeasurementsSection(assetID: id)
            InspectionsSection(assetID: id)

            let children = store.archive.children(of: id)
            Section("Inside (\(children.count))") {
                ForEach(children) { c in NavigationLink(value: AssetLink(id: c.id)) { AssetRow(asset: c) } }
                Button { addingChild = Asset(name: "", typeID: nil, parentID: id) } label: { Label("Add a part", systemImage: "plus") }
            }

            Section {
                if media.isEmpty {
                    Text("No photos yet").foregroundStyle(.secondary)
                }
                AddPhotosRow(assetID: id, videos: true)
                if !media.isEmpty {
                    if pro.isPro {
                        Button { naming = true } label: { Label(assistant: "Name all photos and videos") }
                    } else {
                        ProLock(feature: .photos).listRowInsets(EdgeInsets())
                    }
                }
                if !media.isEmpty {
                    LazyVGrid(columns: ScaledGrid.columns(130, scale: gridScale, spacing: 10), spacing: 10) {
                        ForEach(media.prefix(60)) { m in
                            NavigationLink(value: MediaLink(id: m.id)) { MediaCard(item: m) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Photos (\(media.count))")
                    Spacer()
                    if !children.isEmpty { Toggle("With parts", isOn: $includeChildren).toggleStyle(.button).font(.caption) }
                }
            }

            if !drawings.isEmpty {
                Section("Drawings (\(drawings.count))") {
                    ForEach(drawings) { d in NavigationLink(value: DrawingLink(id: d.id)) { DrawingRow(drawing: d) } }
                }
            }
            if !files.isEmpty {
                Section("Files (\(files.count))") {
                    ForEach(files) { f in NavigationLink(value: FileLink(id: f.id)) { FileRow(file: f) } }
                }
            }

            Section("Notes") {
                NotesList(assetID: id, drawingID: nil)
            }

            // 0.7: the web app's asset export, every photo, video and file in one zip.
            let plan = store.archive.exportPlan(for: id)
            if !plan.entries.isEmpty {
                Section {
                    Button {
                        let entries = plan.entries.compactMap { e in
                            store.data(for: e.id).map { Zip.Entry(name: e.name, data: $0, modified: e.modified) }
                        }
                        zipMissing = plan.entries.count - entries.count
                        zip = BytesDocument(data: Zip.archive(entries), name: plan.fileName, type: .zip)
                    } label: {
                        Label("Download photos and files (\(plan.entries.count))", systemImage: "doc.zipper")
                    }
                    if zipMissing > 0 {
                        Text("\(zipMissing) of them aren't on this device yet, so they're not in that zip. Wait for iCloud to finish, then download again.")
                            .font(.caption).foregroundStyle(.red)
                    }
                } footer: {
                    Text("One zip with this asset's photos and videos (media) and its files (files), as they were imported.")
                }
            }

            Section {
                if pro.isPro {
                    Button { drafting = true } label: { Label("Draft a site visit report", systemImage: Pro.Feature.report.symbol) }
                    LabelsButton(assets: [id], title: "Print a QR label")
                    Button { makingDossier = true } label: { Label("Make an asset dossier (PDF)", systemImage: Pro.Feature.dossier.symbol) }
                } else {
                    ProLock(feature: .report).listRowInsets(EdgeInsets())
                    ProLock(feature: .dossier).listRowInsets(EdgeInsets())
                }
            }

            Section {
                Button("Delete asset", role: .destructive) {
                    store.change { $0.trash(asset: id) }
                    dismiss()
                }
            } footer: {
                Text("Its photos and files stay in the archive, unfiled; its parts move up a level.")
            }
        }
        .navigationTitle(a.name)
        .toolbar { Button("Edit") { editing = a } }
        .recordWindowButton(RecordLink(.asset, id))
        .sheet(item: $editing) { AssetEditor(asset: $0) }
        .sheet(item: $addingChild) { AssetEditor(asset: $0) }
        .sheet(isPresented: $naming) { DescribePhotosSheet(ids: media.map(\.id), naming: true) }
        .sheet(isPresented: $drafting) { ReportDraftView(assetID: id) }
        .sheet(isPresented: $makingDossier) { DossierView(assetID: id) }
        .fileExporter(isPresented: Binding(get: { zip != nil }, set: { if !$0 { zip = nil } }), document: zip,
                      contentType: .zip, defaultFilename: zip?.name ?? "Asset.zip") { _ in zip = nil }
    }
}

/// Links to notes (Obsidian, or any page) on an asset or a drawing.
struct NotesList: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    let assetID: ID?
    let drawingID: ID?
    @State private var adding = false
    @State private var url = ""
    @State private var label = ""

    var body: some View {
        ForEach(store.archive.notes(assetID: assetID, drawingID: drawingID)) { n in
            Button {
                if let u = URL(string: n.url) { openURL(u) }
            } label: {
                Label(n.label.isEmpty ? n.url : n.label, systemImage: n.url.hasPrefix("obsidian:") ? "note.text" : "link")
            }
            .swipeActions { Button("Remove", role: .destructive) { store.change { $0.notes[n.id] = nil } } }
            .contextMenu { Button("Remove", role: .destructive) { store.change { $0.notes[n.id] = nil } } }
        }
        Button { adding = true } label: { Label("Link a note", systemImage: "plus") }
            .alert("Link a note", isPresented: $adding) {
                TextField("obsidian://… or https://…", text: $url)
                TextField("Label", text: $label)
                Button("Link") {
                    let u = url.trimmingCharacters(in: .whitespaces)
                    guard URL(string: u)?.scheme != nil else { return }
                    let note = NoteLink(url: u, label: label.trimmingCharacters(in: .whitespaces), assetID: assetID, drawingID: drawingID)
                    store.change { $0.notes[note.id] = note }
                    url = ""; label = ""
                }
                Button("Cancel", role: .cancel) {}
            }
    }
}

struct AssetEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var asset: Asset
    @State private var hasSchedule = false
    @State private var locating = false
    @State private var showingParent = false
    @State private var pickingPlace = false

    var body: some View {
        NavigationStack {
            GlassForm {
                Section {
                    TextField("Name", text: $asset.name)
                    Picker("Type", selection: $asset.typeID) {
                        Text("None").tag(ID?.none)
                        ForEach(store.archive.sortedTypes) { Text($0.label).tag(ID?.some($0.id)) }
                    }
                    Button {
                        showingParent = true
                    } label: {
                        LabeledContent("Part of", value: store.archive.asset(asset.parentID)?.name ?? "Nothing")
                    }
                    .buttonStyle(.plain)
                }
                Section("Location") {
                    TextField("Address", text: Binding($asset.address, default: ""))
                    TextField("Latitude", text: Binding(number: $asset.latitude))
                    TextField("Longitude", text: Binding(number: $asset.longitude))
                    Button(locating ? "Finding you…" : "Use where I am") {
                        locating = true
                        Task {
                            if let here = try? await Locator().current() {
                                asset.latitude = here.coordinate.latitude
                                asset.longitude = here.coordinate.longitude
                            }
                            locating = false
                        }
                    }
                    .disabled(locating)
                    Button("Pick on the map") { pickingPlace = true }
                }
                Section {
                    TextField("GeoJSON", text: Binding($asset.serviceAreaGeoJSON, default: ""), axis: .vertical)
                        .font(.caption.monospaced())
                        .lineLimit(2...8)
                        .autocorrectionDisabled()
                } header: {
                    Text("Service area")
                } footer: {
                    if let problem = ServiceArea.problem(asset.serviceAreaGeoJSON) {
                        Text(problem).foregroundStyle(.red)
                    } else {
                        Text("Optional: the area it serves, as a GeoJSON Polygon or MultiPolygon (or a Feature holding one), drawn on the Map in its type's colour.")
                    }
                }
                Section("Inspection") {
                    Toggle("Inspect regularly", isOn: $hasSchedule)
                    if hasSchedule {
                        Stepper("Every \(asset.inspectionIntervalDays ?? 90) days",
                                value: Binding(get: { asset.inspectionIntervalDays ?? 90 }, set: { asset.inspectionIntervalDays = $0 }),
                                in: 1...3650, step: 7)
                    }
                }
                Section("Notes") {
                    TextField("Notes", text: Binding($asset.notes, default: ""), axis: .vertical).lineLimit(3...10)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(store.archive.assets[asset.id] == nil ? "New asset" : "Edit asset")
            .inlineTitle()
            .sheet(isPresented: $pickingPlace) {
                LocationPickerSheet(title: "Where it is", latitude: asset.latitude, longitude: asset.longitude) { lat, lon in
                    asset.latitude = lat; asset.longitude = lon
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(asset.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { hasSchedule = asset.inspectionIntervalDays != nil }
            .sheet(isPresented: $showingParent) {
                AssetPickerSheet(current: asset.parentID) { p in
                    if !store.archive.wouldLoop(asset: asset.id, parent: p) { asset.parentID = p }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 520)
        #endif
    }

    private func save() {
        var a = asset
        a.name = a.name.trimmingCharacters(in: .whitespaces)
        if !hasSchedule { a.inspectionIntervalDays = nil } else if a.inspectionIntervalDays == nil { a.inspectionIntervalDays = 90 }
        if a.address?.isEmpty == true { a.address = nil }
        if a.notes?.isEmpty == true { a.notes = nil }
        a.updatedAt = Date()
        store.change { $0.assets[a.id] = a }
        dismiss()
    }
}

struct AssetTypesView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var newLabel = ""

    private static let palette = ["#1d4ed8", "#0891b2", "#059669", "#ca8a04", "#ea580c", "#dc2626", "#9333ea", "#475569"]

    var body: some View {
        NavigationStack {
            GlassList {
                ForEach(store.archive.sortedTypes) { t in
                    HStack {
                        Menu {
                            Button { store.change { $0.assetTypes[t.id]?.symbol = nil } } label: {
                                Label("From its name", glyph: TypeSymbol.suggested(for: t.label))
                            }
                            Divider()
                            ForEach(TypeSymbol.choices) { c in
                                Button { store.change { $0.assetTypes[t.id]?.symbol = c.symbol } } label: { Label(c.label, glyph: c.symbol) }
                            }
                        } label: {
                            Image(glyph: t.glyph).foregroundStyle(Color(hex: t.color)).frame(width: 28)
                        }
                        .menuStyle(.borderlessButton).fixedSize()
                        .accessibilityLabel("Icon for \(t.label)")
                        TextField("Label", text: Binding(get: { t.label }, set: { v in store.change { $0.assetTypes[t.id]?.label = v } }))
                        Menu {
                            ForEach(Self.palette, id: \.self) { c in
                                Button(c) { store.change { $0.assetTypes[t.id]?.color = c } }
                            }
                        } label: { Circle().fill(Color(hex: t.color)).frame(width: 18, height: 18) }
                        .menuStyle(.borderlessButton).fixedSize()
                    }
                }
                .onDelete { offsets in
                    let ids = offsets.map { store.archive.sortedTypes[$0].id }
                    store.change { a in
                        for id in ids { a.removeType(id) }
                    }
                }
                HStack {
                    TextField("New type", text: $newLabel).onSubmit(add)
                    Button("Add", action: add).disabled(newLabel.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("Asset types")
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 420)
        #endif
    }

    private func add() {
        let label = newLabel.trimmingCharacters(in: .whitespaces)
        guard !label.isEmpty else { return }
        let t = AssetType(label: label, color: Self.palette[store.archive.assetTypes.count % Self.palette.count])
        store.change { $0.assetTypes[t.id] = t }
        newLabel = ""
    }
}

extension Binding where Value == String {
    /// A text field over an optional string: empty means nil.
    init(_ source: Binding<String?>, default fallback: String) {
        self.init(get: { source.wrappedValue ?? fallback }, set: { source.wrappedValue = $0.isEmpty ? nil : $0 })
    }
}

extension Binding where Value == String {
    /// A text field over an optional number: empty or unreadable means nil.
    init(number source: Binding<Double?>) {
        self.init(get: { source.wrappedValue.map { String($0) } ?? "" },
                  set: { source.wrappedValue = Double($0.trimmingCharacters(in: .whitespaces)) })
    }
}
