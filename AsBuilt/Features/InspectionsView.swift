import AsBuiltCore
import PDFKit
import PhotosUI
import SwiftUI

/// On an asset (0.8, Pro): start a checklist, carry on with one, and look back at finished ones. What's been recorded
/// stays open to everyone; starting a new one is Pro.
struct InspectionsSection: View {
    @Environment(Store.self) private var store
    @Environment(ProStore.self) private var pro
    @AppStorage("inspectorName") private var inspector = ""
    let assetID: ID
    @State private var opened: OpenInspection?
    @State private var editingLists = false
    @State private var showingAll = false
    @State private var recording = false
    @State private var comparing = false

    struct OpenInspection: Identifiable { let id: ID }

    var body: some View {
        let all = store.archive.inspections(on: assetID)
        let lists = store.archive.checklists(for: assetID)
        let findings = store.archive.openFindings(on: assetID)
        Section {
            if !findings.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Failed last time", systemImage: "exclamationmark.triangle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
                    ForEach(Array(findings.prefix(5).enumerated()), id: \.offset) { _, f in
                        Text(f.item.note.map { "\(f.item.text): \($0)" } ?? f.item.text).font(.caption)
                    }
                    if findings.count > 5 { Text("and \(findings.count - 5) more").font(.caption).foregroundStyle(.secondary) }
                }
            }
            ForEach(showingAll ? all : Array(all.prefix(5))) { i in
                Button { opened = OpenInspection(id: i.id) } label: { row(i) }.buttonStyle(.plain)
            }
            if all.count > 5 && !showingAll { Button("Show all \(all.count)") { showingAll = true } }
            // 0.11: recording an inspection is everyone's; a checklist with a report is Pro.
            Button { recording = true } label: { Label("Record an inspection", systemImage: "square.and.pencil") }
                .sheet(isPresented: $recording) { RecordInspectionView(assetID: assetID) }
            if store.archive.datedPhotos(on: assetID).count > 1 {
                Button { comparing = true } label: { Label("Compare before and after", systemImage: "rectangle.split.2x1") }
                    .sheet(isPresented: $comparing) { BeforeAfterView(assetID: assetID) }
            }
            if pro.isPro {
                Menu {
                    ForEach(lists) { c in Button("\(c.name) (\(c.items.count) checks)") { start(c) } }
                    Divider()
                    Button("Edit checklists…") { editingLists = true }
                } label: {
                    Label("Start a checklist", systemImage: Pro.Feature.checklists.symbol)
                }
                .sheet(item: $opened) { InspectionSheet(id: $0.id) }
                .sheet(isPresented: $editingLists) { ChecklistsView() }
            } else {
                ProLock(feature: .checklists).listRowInsets(EdgeInsets())
                    .sheet(item: $opened) { InspectionSheet(id: $0.id) }
            }
        } header: {
            Text(all.isEmpty ? "Inspection history" : "Inspection history (\(all.count))")
        }
    }

    private func needsCare(_ i: Inspection) -> Bool { i.count(.fail) > 0 || (i.condition ?? 0) >= 4 }

    private func row(_ i: Inspection) -> some View {
        HStack {
            Image(systemName: !i.isFinished ? "circle.dotted" : needsCare(i) ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(!i.isFinished ? Color.accentColor : needsCare(i) ? .orange : .green)
            VStack(alignment: .leading) {
                Text(i.name)
                Text(i.isFinished ? [Format.day(i.finishedAt), i.conditionLabel, i.isRecord ? i.notes : i.summary].compactMap { $0 }.joined(separator: " · ") : "Under way since \(Format.dateTime(i.startedAt))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }

    private func start(_ c: Checklist) {
        var id: ID?
        store.change { id = $0.startInspection(c.id, on: assetID, by: inspector) }
        opened = id.map { OpenInspection(id: $0) }
    }
}

/// An inspection: filled in on site, saved as it goes, then finished, which locks it and makes its PDF report.
struct InspectionView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("inspectorName") private var inspectorName = ""
    let id: ID
    @State private var draft: Inspection?
    @State private var confirmingFinish = false
    @State private var confirmingDelete = false
    @State private var making = false

    var body: some View {
        NavigationStack {
            GlassForm {
                if let i = store.archive.inspections[id], i.isFinished {
                    finished(i)
                } else if draft != nil {
                    editing(Binding(get: { draft ?? Inspection() }, set: { draft = $0 }))
                } else {
                    EmptyState(title: "Gone", symbol: "checklist", message: "This inspection has been deleted.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle(store.archive.inspections[id]?.name ?? "Inspection")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if let d = draft, store.archive.inspections[id]?.isFinished == false {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Finish") { confirmingFinish = true }.disabled(d.unchecked == d.items.count)
                    }
                }
            }
            .confirmationDialog("Finish this inspection?", isPresented: $confirmingFinish, titleVisibility: .visible) {
                Button("Finish", action: finish)
            } message: {
                let left = draft?.unchecked ?? 0
                Text((left > 0 ? "\(left) not checked yet: they'll be recorded as not checked. " : "") + "It can't be changed afterwards. The asset is marked as inspected and a PDF report is saved to it.")
            }
            .confirmationDialog("Delete this inspection?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    draft = nil
                    store.change { $0.deleteInspection(id) }
                    dismiss()
                }
            } message: {
                Text("This can't be undone. Its photos, and its report if it has one, stay in the archive.")
            }
        }
        .onAppear { if draft == nil { draft = store.archive.inspections[id].flatMap { $0.isFinished ? nil : $0 } } }
        // Saved a moment after each change, and when it closes.
        .task(id: draft) {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { save() }
        }
        .onDisappear(perform: save)
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 640)
        #endif
    }

    @ViewBuilder private func editing(_ i: Binding<Inspection>) -> some View {
        Section {
            LabeledContent("Asset", value: store.archive.path(of: i.wrappedValue.assetID))
            TextField("Inspected by", text: Binding(optional: i.inspector))
        }
        ForEach(i.items) { item in
            InspectionItemSection(item: item, assetID: i.wrappedValue.assetID)
        }
        Section("Notes") { TextField("Anything else", text: Binding(optional: i.notes), axis: .vertical) }
        Section { Button("Delete this inspection", role: .destructive) { confirmingDelete = true } }
    }

    @ViewBuilder private func finished(_ i: Inspection) -> some View {
        Section {
            LabeledContent("Asset", value: store.archive.path(of: i.assetID))
            LabeledContent("Finished", value: Format.dateTime(i.finishedAt))
            InfoRow("Inspected by", i.inspector)
            LabeledContent("Result", value: i.summary)
            if let n = i.notes { Text(n) }
        }
        Section("Report") {
            if let f = i.reportFileID, let file = store.archive.files[f], file.deletedAt == nil {
                OpenFileButton(id: f, name: file.fileName)
            } else if making {
                HStack { ProgressView(); Text("Making the report…").foregroundStyle(.secondary) }
            } else {
                Button("Make the PDF report") { makeReport() }
            }
        }
        Section("Checks") {
            ForEach(i.items) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.text)
                        Spacer()
                        Text(item.resultLabel).font(.callout.weight(.semibold)).foregroundStyle(color(item.result))
                    }
                    if let n = item.note { Text(n).font(.callout).foregroundStyle(.secondary) }
                    PhotoStrip(photos: store.archive.photos(of: item))
                }
            }
        }
        Section { Button("Delete this inspection", role: .destructive) { confirmingDelete = true } }
    }

    private func color(_ r: CheckResult?) -> Color {
        switch r {
        case .pass: return .green
        case .fail: return .orange
        case .notApplicable, nil: return .secondary
        }
    }

    private func save() {
        guard let d = draft else { return }
        store.change { $0.update(d) }
    }

    private func finish() {
        guard let d = draft else { return }
        if let who = d.inspector { inspectorName = who }
        var done = false
        store.change { a in
            a.update(d)
            done = a.finishInspection(id)
        }
        guard done else { return }
        draft = nil
        makeReport()
    }

    /// Lays the report out off the main thread, then saves it to the asset as a file, like any other.
    private func makeReport() {
        guard !making, let i = store.archive.inspections[id] else { return }
        making = true
        let archive = store.archive
        let photos = i.items.flatMap { item in archive.photos(of: item).filter { $0.kind == .photo }.map { (item: item, media: $0) } }
        var blobs: [ID: Data] = [:]
        for p in photos { blobs[p.media.id] = store.data(for: p.media.id) ?? store.thumbnail(for: p.media.id) }
        let bytes = blobs, name = archive.asset(i.assetID)?.name ?? "Asset", path = archive.path(of: i.assetID)
        let report = archive.inspectionReport(i)
        Task {
            let made = await Task.detached(priority: .userInitiated) { () -> (pdf: Data, thumbnail: Data?) in
                let pdf = DossierPDF.inspection(i, asset: name, path: path, photos: photos, data: { bytes[$0] })
                let first = PDFDocument(data: pdf)?.page(at: 0).flatMap { Thumbnails.render($0, maxPixels: 480) }
                return (pdf, first.flatMap { Thumbnails.jpeg($0) })
            }.value
            making = false
            guard !made.pdf.isEmpty, store.archive.inspections[id] != nil else { return }
            var file = FileDocument(fileName: report.fileName, fileSize: made.pdf.count, checksum: Checksum.sha256(made.pdf))
            file.category = "Report"
            file.assetID = i.assetID
            file.needsReview = false
            file.text = report.text
            store.saveBlob(id: file.id, data: made.pdf, thumbnail: made.thumbnail)
            store.change { a in
                a.files[file.id] = file
                a.inspections[id]?.reportFileID = file.id
            }
        }
    }
}

/// One check: its result, a note, and photos taken or chosen for it, which are filed on the asset.
private struct InspectionItemSection: View {
    @Environment(Store.self) private var store
    @Binding var item: Inspection.Item
    let assetID: ID
    @State private var picked: [PhotosPickerItem] = []
    @State private var adding = false
    @State private var showingCamera = false

    var body: some View {
        Section {
            Text(item.text).font(.headline)
            Picker("Result", selection: $item.result) {
                ForEach(CheckResult.allCases, id: \.self) { Text($0.label).tag(CheckResult?.some($0)) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            TextField("Note", text: Binding(optional: $item.note), axis: .vertical)
            PhotoStrip(photos: store.archive.photos(of: item))
            HStack {
                #if os(iOS)
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showingCamera = true } label: { Label("Take a photo", systemImage: "camera") }
                        .fullScreenCover(isPresented: $showingCamera) {
                            CameraView { data in
                                add([(data, FileNames.capture(asset: store.archive.asset(assetID)?.name, date: Date()) + ".jpg")])
                            }.ignoresSafeArea()
                        }
                    Spacer()
                }
                #endif
                PhotosPicker(selection: $picked, matching: .images) { Label("Add photos", systemImage: "photo.badge.plus") }
                if adding { ProgressView() }
            }
            .buttonStyle(.borderless)
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            adding = true
            Task {
                var loaded: [(Data, String)] = []
                for p in items {
                    guard let data = try? await p.loadTransferable(type: Data.self) else { continue }
                    loaded.append((data, "Photo." + (p.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg")))
                }
                add(loaded)
            }
        }
    }

    private func add(_ photos: [(Data, String)]) {
        adding = true
        Task {
            for (data, name) in photos {
                switch await Importer(store: store).addMedia(data, fileName: name, assetID: assetID) {
                case .added(let id), .duplicate(existing: let id):
                    if !item.photoIDs.contains(id) { item.photoIDs.append(id) }
                case .unsupported: break
                }
            }
            adding = false
        }
    }
}

private struct PhotoStrip: View {
    let photos: [MediaItem]
    var body: some View {
        if !photos.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack { ForEach(photos) { MediaThumb(item: $0).scaledSquare(64) } }
            }
        }
    }
}

/// The checklists: written one check to a line, for one type of asset or any.
struct ChecklistsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editing: Checklist?

    var body: some View {
        NavigationStack {
            GlassList {
                Section {
                    ForEach(store.archive.sortedChecklists) { c in
                        Button { editing = c } label: {
                            LabeledContent(c.name, value: "\(c.typeID.flatMap { store.archive.assetTypes[$0]?.label } ?? "Any asset") · \(c.items.count)")
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        let ids = offsets.map { store.archive.sortedChecklists[$0].id }
                        store.change { a in for id in ids { a.checklists[id] = nil } }
                    }
                } footer: {
                    Text("Deleting or editing a checklist never changes inspections already made with it.")
                }
                Section("Add") {
                    Button { editing = Checklist(name: "", items: []) } label: { Label("A blank checklist", systemImage: "plus") }
                    ForEach(Checklist.starters, id: \.name) { s in
                        Button { editing = Checklist(name: s.name, items: s.items) } label: { Label("Start from: \(s.name)", systemImage: "checklist") }
                    }
                }
            }
            .navigationTitle("Checklists")
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $editing) { ChecklistEditor(checklist: $0) }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 480)
        #endif
    }
}

private struct ChecklistEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var checklist: Checklist
    @State private var text = ""

    var body: some View {
        NavigationStack {
            GlassForm {
                Section {
                    TextField("Name", text: $checklist.name)
                    Picker("For", selection: $checklist.typeID) {
                        Text("Any asset").tag(ID?.none)
                        ForEach(store.archive.sortedTypes) { Text($0.label).tag(ID?.some($0.id)) }
                    }
                }
                Section {
                    TextEditor(text: $text).frame(minHeight: 260)
                } header: {
                    Text("Checks, one to a line")
                } footer: {
                    Text("Paste a list from anywhere: bullets and tick boxes are taken off.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle(store.archive.checklists[checklist.id] == nil ? "New checklist" : "Edit checklist")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var c = checklist
                        c.name = c.name.trimmingCharacters(in: .whitespaces)
                        c.text = text
                        store.change { $0.checklists[c.id] = c }
                        dismiss()
                    }
                    .disabled(checklist.name.trimmingCharacters(in: .whitespaces).isEmpty || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { text = checklist.text }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 520)
        #endif
    }
}
