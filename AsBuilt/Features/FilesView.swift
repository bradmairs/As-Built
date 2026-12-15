import QuickLook
import SwiftUI

struct FilesView: View {
    @Environment(AppModel.self) private var model
    @State private var files: [FileDocument] = []
    @State private var total = 0
    @State private var page = 1
    @State private var search = ""
    @State private var onlyReview = false
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        List {
            if let error { ErrorRow(message: error) { Task { await load(reset: true) } } }
            ForEach(files) { file in
                NavigationLink(value: file) { FileRow(file: file) }
                    .onAppear { if file.id == files.last?.id, files.count < total { Task { await load(reset: false) } } }
            }
            if loading { ProgressView().frame(maxWidth: .infinity) }
        }
        .overlay { if !loading && files.isEmpty && error == nil { ContentUnavailableView.search(text: search) } }
        .navigationTitle("Files")
        .searchable(text: $search, prompt: "Name, path, text inside")
        .onSubmit(of: .search) { Task { await load(reset: true) } }
        .onChange(of: search) { if search.isEmpty { Task { await load(reset: true) } } }
        .toolbar { ToolbarItem { Toggle(isOn: $onlyReview) { Label("To review", systemImage: "doc.badge.ellipsis") } } }
        .onChange(of: onlyReview) { Task { await load(reset: true) } }
        .refreshable { await load(reset: true) }
        .task(id: model.revision) { await load(reset: true) }
    }

    private func load(reset: Bool) async {
        guard let c = model.client, !loading || reset else { return }
        loading = true
        defer { loading = false }
        let next = reset ? 1 : page + 1
        do {
            let result = try await c.files(q: search.isEmpty ? nil : search, needsReview: onlyReview, page: next)
            files = reset ? result.items : files + result.items
            total = result.total
            page = next
            error = nil
        } catch is CancellationError {
        } catch { self.error = error.localizedDescription }
    }
}

struct FileRow: View {
    let file: FileDocument
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: FileRow.symbol(for: file.fileName)).font(.title2).foregroundStyle(.tint).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(file.fileName).lineLimit(1)
                Text([file.category, file.asset?.name, Format.bytes(file.fileSize)].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if file.needsReview == true { Circle().fill(.orange).frame(width: 8, height: 8) }
        }
    }

    static func symbol(for name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "pdf": "doc.richtext"
        case "dwg", "dxf": "square.on.square.dashed"
        case "xls", "xlsx", "csv": "tablecells"
        case "doc", "docx", "txt", "md", "rtf": "doc.text"
        case "jpg", "jpeg", "png", "heic", "tif", "tiff": "photo"
        case "zip": "doc.zipper"
        default: "doc"
        }
    }
}

/// Opens an archive file with Quick Look (PDFs, Office files, images) and lets you share or save it.
struct FilePreviewButton: View {
    @Environment(AppModel.self) private var model
    let fileId: String
    let fileName: String
    @State private var localURL: URL?
    @State private var previewURL: URL?
    @State private var action = Action()

    var body: some View {
        HStack {
            Button {
                if let localURL { previewURL = localURL; return }
                action.run {
                    let url = try await model.client?.downloadFile(fileId, fileName: fileName)
                    localURL = url
                    previewURL = url
                }
            } label: {
                Label(action.running ? "Downloading…" : "Open", systemImage: "eye")
            }
            .buttonStyle(.borderedProminent)
            .disabled(action.running)
            if let localURL { ShareLink(item: localURL).buttonStyle(.bordered) }
        }
        .quickLookPreview($previewURL)
        .errorAlert(action)
    }
}

struct FileDetailView: View {
    @Environment(AppModel.self) private var model
    @State var file: FileDocument
    @State private var revisions: [FileDocument] = []
    @State private var summary: String?
    @State private var action = Action()
    @State private var pickingAsset = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: FileRow.symbol(for: file.fileName)).font(.largeTitle).foregroundStyle(.tint)
                    Text(file.fileName).font(.headline).textSelection(.enabled)
                }
                FilePreviewButton(fileId: file.id, fileName: file.fileName)
            }
            Section("Details") {
                if let asset = file.asset {
                    NavigationLink(value: asset) { LabeledContent("Asset", value: asset.name) }
                } else {
                    LabeledContent("Asset", value: "Not assigned")
                }
                InfoRow("Category", file.category)
                InfoRow("Revision", file.revisionLabel)
                InfoRow("Size", Format.bytes(file.fileSize))
                InfoRow("Modified", Format.dateTime(file.modifiedAt))
                InfoRow("Path", file.relPath)
                if let d = file.description, !d.isEmpty { Text(d) }
                if file.needsReview == true { Label("Waiting for review", systemImage: "doc.badge.ellipsis").foregroundStyle(.orange) }
            }
            if model.isAdmin {
                Section {
                    Button("Assign to asset…") { pickingAsset = true }
                    if file.needsReview == true {
                        Button("Mark reviewed") {
                            action.run { file = try await model.client?.updateFile(file.id, ["needsReview": false]) ?? file; model.changed() }
                        }
                    }
                    Button("Summarise with AI") {
                        action.run { summary = try await model.client?.fileSummary(file.id) }
                    }
                }
            }
            if let summary { Section("AI summary") { Text(summary).textSelection(.enabled) } }
            if revisions.count > 1 {
                Section("Revisions") {
                    ForEach(revisions) { r in
                        NavigationLink(value: r) {
                            LabeledContent(r.revisionLabel ?? r.fileName, value: Format.day(r.modifiedAt))
                        }
                    }
                }
            }
            if let text = file.ocrText, !text.isEmpty {
                Section("Text found in the file") { Text(String(text.prefix(4000))).font(.caption).textSelection(.enabled) }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(file.fileName)
        .inlineTitle()
        .task { revisions = (try? await model.client?.fileRevisions(file.id)) ?? [] }
        .sheet(isPresented: $pickingAsset) {
            AssetPickerSheet(current: file.assetId) { asset in
                action.run {
                    file = try await model.client?.updateFile(file.id, ["assetId": asset.map { $0.id as Any } ?? NSNull()]) ?? file
                    model.changed()
                }
            }
        }
        .errorAlert(action)
    }
}
