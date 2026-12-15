import SwiftUI

struct DrawingsView: View {
    @Environment(AppModel.self) private var model
    @State private var drawings: [Drawing] = []
    @State private var facets: DrawingFacets?
    @State private var sets: [DrawingSet] = []
    @State private var search = ""
    @State private var discipline: String?
    @State private var status: String?
    @State private var error: String?
    @State private var loaded = false

    var body: some View {
        List {
            if let error { ErrorRow(message: error) { Task { await load() } } }
            let active = sets.filter { $0.status != "ready" }
            if !active.isEmpty {
                Section("Drawing sets in progress") {
                    ForEach(active) { s in
                        HStack {
                            Text(s.name)
                            Spacer()
                            if s.status == "failed" { Text("Failed").foregroundStyle(.red) }
                            else { ProgressView(value: s.progress ?? 0).frame(width: 80) }
                        }
                    }
                }
            }
            Section {
                ForEach(drawings) { d in NavigationLink(value: d) { DrawingRow(drawing: d) } }
            }
        }
        .overlay { if loaded && drawings.isEmpty && error == nil { ContentUnavailableView("No drawings", systemImage: "doc.richtext") } }
        .navigationTitle("Drawings")
        .searchable(text: $search, prompt: "Number, title, description")
        .onSubmit(of: .search) { Task { await load() } }
        .onChange(of: search) { if search.isEmpty { Task { await load() } } }
        .toolbar {
            ToolbarItem {
                Menu {
                    Picker("Discipline", selection: $discipline) {
                        Text("All disciplines").tag(String?.none)
                        ForEach(facets?.disciplines ?? [], id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                    Picker("Status", selection: $status) {
                        Text("All statuses").tag(String?.none)
                        ForEach(facets?.statuses ?? [], id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                } label: {
                    Label("Filter", systemImage: discipline == nil && status == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
            }
        }
        .onChange(of: discipline) { Task { await load() } }
        .onChange(of: status) { Task { await load() } }
        .refreshable { await load() }
        .task(id: model.revision) { await load() }
    }

    private func load() async {
        guard let c = model.client else { return }
        do {
            async let d = c.drawings(q: search.isEmpty ? nil : search, discipline: discipline, status: status)
            async let f = c.drawingFacets()
            async let s = c.drawingSets()
            (drawings, facets, sets) = try await (d, f, s)
            error = nil
        } catch is CancellationError {
        } catch { self.error = error.localizedDescription }
        loaded = true
    }
}

struct DrawingRow: View {
    let drawing: Drawing
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                if let n = drawing.drawingNumber { Text(n).font(.subheadline.monospaced()).foregroundStyle(.secondary) }
                if let r = drawing.revision { Text("Rev \(r)").font(.caption).padding(.horizontal, 6).background(.quaternary, in: Capsule()) }
                Spacer()
                if let s = drawing.status { Text(s).font(.caption).foregroundStyle(.secondary) }
            }
            Text(drawing.title).lineLimit(2)
            let tags = (drawing.assetTypes ?? []).map(\.label) + (drawing.assets ?? []).map(\.name)
            if !tags.isEmpty || drawing.discipline != nil {
                Text(([drawing.discipline].compactMap { $0 } + tags).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

struct DrawingDetailView: View {
    @Environment(AppModel.self) private var model
    let drawingId: String
    let title: String
    @State private var drawing: Drawing?
    @State private var notes: [NoteLink] = []
    @State private var error: String?

    var body: some View {
        Form {
            if let error { ErrorRow(message: error) }
            if let d = drawing {
                if let file = d.file {
                    Section {
                        Label(file.fileName, systemImage: "doc.richtext")
                        FilePreviewButton(fileId: file.id, fileName: file.fileName)
                    }
                }
                Section("Title block") {
                    InfoRow("Number", d.drawingNumber)
                    InfoRow("Title", d.title)
                    InfoRow("Revision", d.revision)
                    InfoRow("Discipline", d.discipline)
                    InfoRow("Status", d.status)
                    InfoRow("Date", d.drawingDate.map { Format.day($0) })
                    InfoRow("Address", d.address)
                    if let set = d.set { InfoRow("Set", "\(set.name)\(d.sheetNumber.map { ", sheet \($0)" } ?? "")") }
                    if let desc = d.description, !desc.isEmpty { Text(desc) }
                }
                if let types = d.assetTypes, !types.isEmpty {
                    Section("Asset types") { ForEach(types) { Text($0.label) } }
                }
                if let assets = d.assets, !assets.isEmpty {
                    Section("Assets") { ForEach(assets) { a in NavigationLink(value: a) { Text(a.name) } } }
                }
                if let revs = d.revisions, !revs.isEmpty {
                    Section("Other revisions") {
                        ForEach(revs) { r in
                            NavigationLink(value: DrawingLink(id: r.id, title: r.title)) {
                                LabeledContent(r.revision.map { "Rev \($0)" } ?? r.title, value: r.status ?? "")
                            }
                        }
                    }
                }
                if !notes.isEmpty {
                    Section("Notes") {
                        ForEach(notes) { n in if let url = URL(string: n.url) { Link(n.label, destination: url) } }
                    }
                }
            } else if error == nil {
                ProgressView()
            }
        }
        .formStyle(.grouped)
        .navigationTitle(drawing?.drawingNumber ?? title)
        .inlineTitle()
        .task {
            guard let c = model.client else { return }
            do {
                async let d = c.drawing(drawingId)
                async let n = c.noteLinks(drawingId: drawingId)
                (drawing, notes) = try await (d, n)
            } catch is CancellationError {
            } catch { self.error = error.localizedDescription }
        }
    }
}

/// A drawing known by id and title (another revision of the one on screen).
struct DrawingLink: Hashable { let id: String; let title: String }
