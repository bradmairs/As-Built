import AsBuiltCore
import SwiftUI

/// An inspection opened from an asset's history: a checklist one, or one that was simply recorded (0.11).
struct InspectionSheet: View {
    @Environment(Store.self) private var store
    let id: ID
    var body: some View {
        if let i = store.archive.inspections[id], i.isRecord {
            RecordInspectionView(assetID: i.assetID, existing: i)
        } else {
            InspectionView(id: id)
        }
    }
}

/// Records an inspection that's been done, or corrects one: the date, the condition found, notes and photos.
struct RecordInspectionView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("inspectorName") private var inspectorName = ""
    let assetID: ID
    let existing: Inspection?
    @State private var date: Date
    @State private var condition: Int?
    @State private var notes: String
    @State private var inspector: String
    @State private var chosen: Set<ID>
    @State private var problem: String?
    @State private var confirmingDelete = false
    @ScaledMetric(relativeTo: .body) private var gridScale: CGFloat = 1

    init(assetID: ID, existing: Inspection? = nil) {
        self.assetID = assetID
        self.existing = existing
        _date = State(initialValue: existing?.date ?? Date())
        _condition = State(initialValue: existing?.condition)
        _notes = State(initialValue: existing?.notes ?? "")
        _inspector = State(initialValue: existing?.inspector ?? "")
        _chosen = State(initialValue: Set(existing?.photoIDs ?? []))
    }

    var body: some View {
        let photos = store.archive.media(on: assetID)
        NavigationStack {
            GlassForm {
                Section {
                    LabeledContent("Asset", value: store.archive.path(of: assetID))
                    DatePicker("Inspected", selection: $date, in: ...Date())
                    TextField("Inspected by", text: $inspector)
                }
                Section("Condition") {
                    Picker("Condition", selection: $condition) {
                        Text("Not rated").tag(Int?.none)
                        ForEach(1...5, id: \.self) { n in Text("\(n) · \(Inspection.conditions[n - 1])").tag(Int?.some(n)) }
                    }
                }
                Section("Notes") { TextField("What you found", text: $notes, axis: .vertical).lineLimit(3...) }
                Section {
                    AddPhotosRow(assetID: assetID) { chosen.insert($0) }
                    if !photos.isEmpty {
                        LazyVGrid(columns: ScaledGrid.columns(84, scale: gridScale, spacing: 8), spacing: 8) {
                            ForEach(photos.prefix(120)) { m in choice(m) }
                        }
                    }
                } header: {
                    Text(chosen.isEmpty ? "Photos" : "Photos (\(chosen.count))")
                } footer: {
                    if !photos.isEmpty { Text("Tap the photos of this asset that go with the inspection.") }
                }
                if let problem { Section { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) } }
                if existing != nil {
                    Section {
                        Button("Delete this inspection", role: .destructive) { confirmingDelete = true }
                            .confirmationDialog("Delete this inspection?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                                Button("Delete", role: .destructive, action: delete)
                            } message: {
                                Text("This can't be undone. Its photos stay in the archive, and the asset's last inspection goes back to the one before.")
                            }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(existing == nil ? "Record an inspection" : "Inspection")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .onAppear { if existing == nil, inspector.isEmpty { inspector = inspectorName } }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 600)
        #endif
    }

    private func choice(_ m: MediaItem) -> some View {
        let on = chosen.contains(m.id)
        return Button { if on { chosen.remove(m.id) } else { chosen.insert(m.id) } } label: {
            MediaThumb(item: m).scaledSquare(84)
                .overlay(alignment: .topTrailing) {
                    if on { Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, Color.brand).padding(5) }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(m.caption ?? m.fileName)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func save() {
        var failure: Archive.InspectionProblem?
        // A photo deleted or filed elsewhere since it was chosen is left out.
        let photos = chosen.filter { store.archive.media[$0]?.assetID == assetID && store.archive.media[$0]?.deletedAt == nil }.sorted()
        store.change { a in
            do { try a.recordInspection(existing?.id, on: assetID, at: date, condition: condition, notes: notes, photoIDs: photos, by: inspector) }
            catch { failure = error as? Archive.InspectionProblem }
        }
        switch failure {
        case nil:
            if !inspector.isEmpty { inspectorName = inspector }
            dismiss()
        case .future: problem = String(localized: "An inspection can't be in the future.")
        case .noAsset: problem = String(localized: "This asset has been deleted.")
        case .condition, .photo, .locked: problem = String(localized: "That couldn't be saved. Close it and try again.")
        }
    }

    private func delete() {
        if let existing { store.change { $0.deleteInspection(existing.id) } }
        dismiss()
    }
}

/// Two photos of an asset compared: a slider across them, or side by side. Starts with the oldest and the newest.
struct BeforeAfterView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let assetID: ID
    @State private var before: ID?
    @State private var after: ID?
    @State private var sideBySide = false
    @State private var split: CGFloat = 0.5

    var body: some View {
        let photos = store.archive.datedPhotos(on: assetID)
        NavigationStack {
            VStack(spacing: 14) {
                Picker("View", selection: $sideBySide) {
                    Text("Slider").tag(false)
                    Text("Side by side").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden()
                if let b = photos.first(where: { $0.id == before }), let a = photos.first(where: { $0.id == after }) {
                    if sideBySide {
                        HStack(spacing: 8) { ComparedPhoto(id: b.id); ComparedPhoto(id: a.id) }
                    } else {
                        slider(b, a)
                    }
                    HStack {
                        choose("Before", photos, $before)
                        Spacer()
                        choose("After", photos, $after)
                    }
                } else {
                    EmptyState(title: "Two dated photos needed", symbol: "photo.on.rectangle.angled", message: "Add photos of this asset taken on different days to compare them.")
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Before and after")
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onAppear {
                before = before ?? photos.first?.id
                after = after ?? photos.last?.id
            }
        }
        #if os(macOS)
        .frame(minWidth: 760, minHeight: 600)
        #endif
    }

    private func slider(_ b: MediaItem, _ a: MediaItem) -> some View {
        GeometryReader { g in
            let x = g.size.width * split
            ZStack(alignment: .leading) {
                ComparedPhoto(id: a.id).frame(width: g.size.width, height: g.size.height)
                ComparedPhoto(id: b.id).frame(width: g.size.width, height: g.size.height)
                    .mask(alignment: .leading) { Rectangle().frame(width: x) }
                Rectangle().fill(.white).frame(width: 3).shadow(radius: 2)
                    .overlay {
                        Image(systemName: "arrow.left.and.right").font(.footnote.bold()).foregroundStyle(.black)
                            .padding(9).background(.white, in: Circle()).shadow(radius: 2)
                    }
                    .offset(x: x - 1.5)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { split = min(max($0.location.x / max(g.size.width, 1), 0), 1) })
        }
        .accessibilityElement()
        .accessibilityLabel("Before \(Format.day(b.capturedAt)), after \(Format.day(a.capturedAt))")
        .accessibilityValue("\(Int(split * 100)) percent before")
        .accessibilityAdjustableAction { direction in split = min(max(split + (direction == .increment ? 0.1 : -0.1), 0), 1) }
    }

    private func choose(_ title: LocalizedStringKey, _ photos: [MediaItem], _ selection: Binding<ID?>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Picker(title, selection: selection) {
                ForEach(photos) { m in Text("\(Format.day(m.capturedAt)) · \(m.caption ?? m.fileName)").lineLimit(1).tag(ID?.some(m.id)) }
            }
            .labelsHidden()
        }
    }
}

/// A photo at a size to look at: the original made smaller, or its thumbnail until that's here.
private struct ComparedPhoto: View {
    @Environment(Store.self) private var store
    let id: ID
    @State private var picture: Data?
    @State private var sharp = false

    var body: some View {
        Group {
            if let image = Image(data: picture ?? store.thumbnail(for: id)) {
                image.resizable().scaledToFit()
            } else {
                Image(systemName: "photo").font(.largeTitle).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: id) { _, _ in picture = nil; sharp = false }
        .task(id: "\(id)-\(store.blobRevision)") {
            guard !sharp, let data = store.original(for: id) else { return }
            let made = await Task.detached(priority: .userInitiated) { Thumbnails.jpeg(fromImageData: data, maxPixels: 1800) }.value
            guard !Task.isCancelled, let made else { return }
            picture = made
            sharp = true
        }
    }
}
