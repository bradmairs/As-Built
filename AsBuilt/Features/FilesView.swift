import AsBuiltCore
import SwiftUI
import UniformTypeIdentifiers

struct FileRow: View {
    @Environment(\.dynamicTypeSize) private var size
    @Environment(Store.self) private var store
    let file: FileDocument
    var body: some View {
        RowStack {
            StoredThumb(id: file.id, symbol: symbol).scaledSquare(44)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    Text(file.fileExtension.uppercased().prefix(4))
                        .font(.system(size: 8, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(extColor, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                        .offset(x: 4, y: 4)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(file.fileName).fontWeight(.medium).lineLimit(size.isAccessibilitySize ? 3 : 1)
                Text([file.category, file.revisionLabel.map { "Rev \($0)" }, store.archive.asset(file.assetID)?.name, Format.bytes(file.fileSize)]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(size.isAccessibilitySize ? 3 : 1)
            }
        }
        .recordContextMenu(RecordLink(.file, file.id))
    }
    private var extColor: Color {
        switch file.fileExtension {
        case "pdf": .rose
        case "xlsx", "xls", "csv": .green
        case "docx", "doc", "txt", "md": .series1
        case "dwg", "dxf": .series3
        case "zip": .amber
        case "jpg", "jpeg", "png", "heic": .violet
        default: .slate
        }
    }
    private var symbol: String {
        switch file.category {
        case "Drawing": "doc.richtext"
        case "Spreadsheet": "tablecells"
        case "Report", "Document": "doc.text"
        case "Photo": "photo"
        case "Archive": "doc.zipper"
        case "Model": "cube"
        default: "doc"
        }
    }
}

struct FilesView: View {
    @Environment(Store.self) private var store
    @State private var query = ""
    @State private var category: String?
    @State private var reviewOnly = false
    @State private var filingAll = false

    /// From Review, it opens on the files waiting.
    init(reviewOnly: Bool = false) { _reviewOnly = State(initialValue: reviewOnly) }

    var body: some View {
        let words = Search.words(query)
        let files = store.archive.liveFiles.filter { f in
            (category == nil || f.category == category) && (!reviewOnly || f.needsReview)
                && (words.isEmpty || Search.matches(words, in: [f.fileName, f.category, f.notes, f.text, store.archive.asset(f.assetID)?.name]))
        }
        GlassList {
            if store.archive.liveFiles.isEmpty {
                EmptyState(title: "No files yet", symbol: "folder", message: "Add reports, spreadsheets and documents from Add. Text inside them is searchable.")
            }
            if !store.archive.liveFiles.isEmpty {
                FilterBar {
                    FilterPill(text: "To review", symbol: "checkmark.circle", on: reviewOnly) { reviewOnly.toggle() }
                    FilterMenu(all: "Any category", selection: $category,
                               options: FileCategory.all.map { FilterMenu.Option(id: $0, label: $0) })
                }
                .filterRow()
                if files.isEmpty { Text(reviewOnly ? "Nothing to review." : "No files match.").foregroundStyle(.secondary) }
            }
            ForEach(files) { f in
                NavigationLink(value: FileLink(id: f.id)) { FileRow(file: f) }
                    .swipeActions { Button("Delete", role: .destructive) { store.change { $0.trash(file: f.id) } } }
                    .swipeActions(edge: .leading) {
                        if f.needsReview {
                            Button { store.change { $0.review(files: [f.id]) } } label: { Label("Reviewed", systemImage: "checkmark") }
                                .tint(.green)
                        }
                    }
            }
        }
        .searchable(text: $query, prompt: "Name or text inside")
        .navigationTitle("Files")
        .toolbar {
            // 0.6: the web app's File Review, in bulk: what's shown, reviewed at once.
            if reviewOnly && !files.isEmpty {
                Menu {
                    Button { filingAll = true } label: { Label("File all on an asset…", systemImage: "building.2") }
                    Button { store.change { $0.review(files: files.map(\.id)) } } label: {
                        Label("Mark all reviewed", systemImage: "checkmark.circle")
                    }
                } label: { Label("Review all", systemImage: "checkmark.circle") }
            }
        }
        .sheet(isPresented: $filingAll) {
            AssetPickerSheet(current: nil, allowNone: false) { a in
                if let a { store.change { $0.review(files: files.map(\.id), assetID: a) } }
            }
        }
    }
}

struct FileDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let id: ID
    @State private var picking = false
    @State private var addingRevision = false
    @State private var importing = false

    var body: some View {
        if let f = store.archive.files[id], f.deletedAt == nil { content(f) } else {
            EmptyState(title: "Gone", symbol: "doc", message: "This file has been deleted.")
        }
    }

    private func content(_ f: FileDocument) -> some View {
        let revisions = store.archive.fileRevisions(of: id)
        return GlassForm {
            Section {
                ViewablePreview(id: id, symbol: "doc").frame(maxWidth: .infinity, minHeight: 200, maxHeight: 380)
                    .listRowInsets(EdgeInsets())
                OpenFileButton(id: id, name: f.fileName)
            }
            Section {
                TextField("Name", text: Binding(get: { f.fileName }, set: { v in
                    if let n = FileNames.sanitize(v) { store.change { $0.files[id]?.fileName = n } }
                }))
                Picker("Category", selection: Binding(get: { f.category ?? "Other" }, set: { v in store.change { $0.files[id]?.category = v } })) {
                    ForEach(FileCategory.all, id: \.self) { Text($0) }
                }
                Button { picking = true } label: {
                    LabeledContent("Asset", value: store.archive.asset(f.assetID)?.name ?? "None")
                }
                .buttonStyle(.plain)
                TextField("Revision", text: Binding(get: { f.revisionLabel ?? "" }, set: { v in
                    store.change { $0.files[id]?.revisionLabel = v.isEmpty ? nil : v }
                }))
                if f.needsReview { Button("Mark reviewed") { store.change { $0.files[id]?.needsReview = false } } }
            }
            if f.fileExtension == "pdf" || FileCategory.isPicture(f.fileName) { MarkupSection(target: MarkupTarget(kind: .file, id: id)) }
            FileAssistantSection(id: id)
            Section("Notes") {
                TextField("Notes", text: Binding(get: { f.notes ?? "" }, set: { v in
                    store.change { $0.files[id]?.notes = v.isEmpty ? nil : v }
                }), axis: .vertical)
            }
            Section("Revisions") {
                ForEach(revisions) { r in
                    if r.id == id {
                        LabeledContent(r.revisionLabel.map { "Rev \($0)" } ?? r.fileName, value: Format.day(r.importedAt)).bold()
                    } else {
                        NavigationLink(value: FileLink(id: r.id)) {
                            LabeledContent(r.revisionLabel.map { "Rev \($0)" } ?? r.fileName, value: Format.day(r.importedAt))
                        }
                    }
                }
                Button { importing = true } label: { Label("Add a new revision", systemImage: "plus") }
            }
            Section("Details") {
                InfoRow("Size", Format.bytes(f.fileSize))
                InfoRow("Added", Format.dateTime(f.importedAt))
                InfoRow("Checksum", String(f.checksum.prefix(16)))
            }
            if let text = f.text, !text.isEmpty {
                Section("Text inside") {
                    Text(String(text.prefix(2000))).font(.caption).textSelection(.enabled).foregroundStyle(.secondary)
                }
            }
            Section {
                Button("Move to Trash", role: .destructive) { store.change { $0.trash(file: id) }; dismiss() }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(f.fileName)
        .recordWindowButton(RecordLink(.file, id))
        .inlineTitle()
        .sheet(isPresented: $picking) {
            AssetPickerSheet(current: f.assetID) { a in store.change { $0.files[id]?.assetID = a } }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item]) { result in
            guard case .success(let url) = result else { return }
            Task {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else { return }
                await Importer(store: store).addFile(data, fileName: url.lastPathComponent, revisionOf: id)
            }
        }
    }
}
