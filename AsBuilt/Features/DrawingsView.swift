import AsBuiltCore
import SwiftUI

struct DrawingRow: View {
    @Environment(\.dynamicTypeSize) private var size
    let drawing: Drawing
    var body: some View {
        let heading = [drawing.number, drawing.revision.map { "Rev \($0)" }].compactMap { $0 }.joined(separator: " ")
        RowStack {
            ZStack(alignment: .bottomLeading) {
                if let f = drawing.fileID {
                    StoredThumb(id: f, symbol: "doc.richtext").frame(width: 56, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.quaternary, lineWidth: 0.5) }
                } else {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.quaternary).frame(width: 56, height: 40)
                        .overlay { Image(systemName: "doc.richtext").foregroundStyle(.secondary) }
                }
                // The discipline's colour along the sheet's edge.
                Rectangle().fill(Color.discipline(drawing.discipline)).frame(width: 3, height: 40)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 6))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(heading.isEmpty ? drawing.title : heading).font(.body.monospaced().weight(.medium))
                RowStack(spacing: 6) {
                    if let d = drawing.discipline {
                        // The title gives way, not this: "Mechani-cal" was split over two lines.
                        Text(d).font(.caption2.weight(.semibold)).foregroundStyle(Color.discipline(d)).lineLimit(1).fixedSize()
                    }
                    if drawing.number != nil { Text(drawing.title).font(.caption).foregroundStyle(.secondary).lineLimit(size.isAccessibilitySize ? 3 : 1) }
                }
            }
            if !size.isAccessibilitySize { Spacer(minLength: 4) }
            if let status = drawing.status { StatusPill(text: status) }
        }
        .padding(.vertical, 2)
        .recordContextMenu(RecordLink(.drawing, drawing.id))
    }
}

struct DrawingsView: View {
    @Environment(Store.self) private var store
    @State private var query = ""
    @State private var discipline: String?
    @State private var status: String?
    @State private var bySet = false
    @State private var adding: Drawing?
    @State private var made: Int?

    var body: some View {
        let words = Search.words(query)
        let waiting = store.archive.drawingFilesWithoutDrawings.count
        let drawings = store.archive.liveDrawings.filter { d in
            (discipline == nil || d.discipline == discipline) && (status == nil || d.status == status)
                && (words.isEmpty || Search.matches(words, in: [d.number, d.title, d.revision, d.discipline, d.notes, d.fileID.flatMap { store.archive.files[$0]?.text }]))
        }
        GlassList {
            if store.archive.liveDrawings.isEmpty {
                EmptyState(title: "No drawings yet", symbol: "doc.richtext", message: "Import a drawing set (a multi-sheet PDF) from Add; each sheet's number, revision and title are read from its title block.")
            }
            if !store.archive.liveDrawings.isEmpty {
                FilterBar {
                    FilterPill(text: "By set", symbol: "square.stack.3d.up", on: bySet) { bySet.toggle() }
                    FilterMenu(all: "Any discipline", selection: $discipline,
                               options: store.archive.disciplines.map { FilterMenu.Option(id: $0, label: $0) })
                    FilterMenu(all: "Any status", selection: $status,
                               options: store.archive.statuses.map { FilterMenu.Option(id: $0, label: $0) })
                }
                .filterRow()
                if drawings.isEmpty { Text("No drawings match.").foregroundStyle(.secondary) }
            }
            if bySet {
                ForEach(store.archive.drawingSets.values.filter { $0.deletedAt == nil }.sorted { $0.createdAt > $1.createdAt }) { set in
                    let sheets = drawings.filter { $0.setID == set.id }
                    if !sheets.isEmpty {
                        Section {
                            ForEach(sheets) { d in NavigationLink(value: DrawingLink(id: d.id)) { DrawingRow(drawing: d) } }
                        } header: {
                            NavigationLink(value: SetLink(id: set.id)) { Text(set.name) }
                        }
                    }
                }
                let loose = drawings.filter { $0.setID == nil }
                if !loose.isEmpty {
                    Section("Not in a set") {
                        ForEach(loose) { d in NavigationLink(value: DrawingLink(id: d.id)) { DrawingRow(drawing: d) } }
                    }
                }
            } else {
                ForEach(drawings) { d in
                    NavigationLink(value: DrawingLink(id: d.id)) { DrawingRow(drawing: d) }
                        .swipeActions { Button("Delete", role: .destructive) { store.change { $0.trash(drawing: d.id) } } }
                }
            }
        }
        .searchable(text: $query, prompt: "Number, title, text on the sheet")
        .navigationTitle("Drawings")
        .toolbar {
            // 0.6: the web app's "Import": files typed Drawing become drawings, read from their title block.
            if waiting > 0 {
                ToolbarItem {
                    Button {
                        var ids: [ID] = []
                        store.change { ids = $0.makeDrawingsFromFiles() }
                        made = ids.count
                    } label: {
                        Label("Make drawings from \(waiting) files", systemImage: "doc.badge.plus")
                    }
                    .help("Files typed Drawing that aren't drawings yet: each becomes a drawing, its number, revision and title read from its title block.")
                }
            }
            ToolbarItem { Button { adding = Drawing(title: "") } label: { Label("New drawing", systemImage: "plus") } }
        }
        .sheet(item: $adding) { DrawingEditor(drawing: $0) }
        .alert("Drawings made", isPresented: Binding(get: { made != nil }, set: { if !$0 { made = nil } }), presenting: made) { _ in
            Button("OK") {}
        } message: { n in
            Text("\(n) files typed Drawing are drawings now. Check their numbers and titles: they're read from each sheet.")
        }
    }
}

struct DrawingDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let id: ID
    @State private var editing: Drawing?
    @State private var comparing = false
    @Environment(ProStore.self) private var pro

    var body: some View {
        if let d = store.archive.drawings[id], d.deletedAt == nil { content(d) } else {
            EmptyState(title: "Gone", symbol: "doc.richtext", message: "This drawing has been deleted.")
        }
    }

    private func content(_ d: Drawing) -> some View {
        let revisions = store.archive.revisions(of: d)
        return GlassForm {
            if let f = d.fileID, let file = store.archive.files[f] {
                Section {
                    ViewablePreview(id: f, symbol: "doc.richtext").frame(maxWidth: .infinity, minHeight: 240, maxHeight: 420)
                        .aspectRatio(1.414, contentMode: .fit)
                        .listRowInsets(EdgeInsets())
                    OpenFileButton(id: f, name: file.fileName)
                }
            }
            Section {
                InfoRow("Number", d.number)
                InfoRow("Revision", d.revision)
                InfoRow("Title", d.title)
                InfoRow("Discipline", d.discipline)
                InfoRow("Status", d.status)
                InfoRow("Date", d.drawingDate.map { Format.day($0) })
                InfoRow("Address", d.address)
                if let s = d.setID, let set = store.archive.drawingSets[s] {
                    NavigationLink(value: SetLink(id: s)) { LabeledContent("Set", value: "\(set.name), sheet \(d.sheetNumber ?? 0)") }
                }
                if let notes = d.notes, !notes.isEmpty { Text(notes) }
            }
            if !d.assetIDs.isEmpty || !d.assetTypeIDs.isEmpty {
                Section("Applies to") {
                    ForEach(d.assetIDs.compactMap { store.archive.asset($0) }) { a in NavigationLink(value: AssetLink(id: a.id)) { AssetRow(asset: a) } }
                    ForEach(d.assetTypeIDs.compactMap { store.archive.assetTypes[$0] }) { t in
                        Label("Every \(t.label)", glyph: t.glyph).foregroundStyle(Color(hex: t.color))
                    }
                }
            }
            if !revisions.isEmpty {
                Section("Other revisions") {
                    ForEach(revisions) { r in NavigationLink(value: DrawingLink(id: r.id)) { DrawingRow(drawing: r) } }
                    if d.fileID != nil && revisions.contains(where: { $0.fileID != nil }) {
                        Button { comparing = true } label: { Label("Compare revisions", systemImage: Pro.Feature.compare.symbol) }
                    }
                }
            }
            if d.fileID != nil || !store.archive.pins(on: id).isEmpty { PinsSection(drawingID: id) }
            if let f = d.fileID, store.archive.files[f] != nil { MarkupSection(target: MarkupTarget(kind: .file, id: f)) }
            Section("Notes") { NotesList(assetID: nil, drawingID: id) }
            Section {
                Button("Move to Trash", role: .destructive) { store.change { $0.trash(drawing: id) }; dismiss() }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(d.number ?? d.title)
        .inlineTitle()
        .toolbar { Button("Edit") { editing = d } }
        .recordWindowButton(RecordLink(.drawing, id))
        .sheet(item: $editing) { DrawingEditor(drawing: $0) }
        .sheet(isPresented: $comparing) {
            if pro.isPro { CompareRevisionsView(drawingID: id) } else { PaywallView(reason: .compare) }
        }
    }
}

struct DrawingEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var drawing: Drawing
    @State private var pickingAsset = false
    @State private var hasDate = false
    @State private var filled: [String]?

    var body: some View {
        NavigationStack {
            GlassForm {
                Section {
                    TextField("Number", text: Binding(optional: $drawing.number))
                    TextField("Revision", text: Binding(optional: $drawing.revision))
                    TextField("Title", text: $drawing.title)
                    TextField("Discipline", text: Binding(optional: $drawing.discipline))
                    TextField("Status", text: Binding(optional: $drawing.status))
                    Toggle("Dated", isOn: $hasDate)
                    if hasDate {
                        DatePicker("Date", selection: Binding(get: { drawing.drawingDate ?? Date() }, set: { drawing.drawingDate = $0 }),
                                   displayedComponents: .date)
                    }
                    TextField("Address", text: Binding(optional: $drawing.address))
                    if let text = drawing.fileID.flatMap({ store.archive.files[$0]?.text }), !text.isEmpty {
                        Button {
                            filled = drawing.fillEmpty(from: TitleBlock.read(text))
                        } label: {
                            Label("Fill empty fields from the title block", systemImage: "text.viewfinder")
                        }
                        DrawingAssistantRow(drawing: $drawing, filled: $filled)
                        if let filled {
                            Text(filled.isEmpty ? "Nothing new: the empty fields aren't on the title block, or none are empty."
                                                : "Filled \(ListFormatter.localizedString(byJoining: filled)). Check them.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Applies to assets") {
                    ForEach(drawing.assetIDs, id: \.self) { a in Text(store.archive.asset(a)?.name ?? "Deleted asset") }
                        .onDelete { drawing.assetIDs.remove(atOffsets: $0) }
                    Button { pickingAsset = true } label: { Label("Add an asset", systemImage: "plus") }
                }
                Section("Applies to every asset of type") {
                    ForEach(store.archive.sortedTypes) { t in
                        Toggle(t.label, isOn: Binding(get: { drawing.assetTypeIDs.contains(t.id) }, set: { on in
                            if on { drawing.assetTypeIDs.append(t.id) } else { drawing.assetTypeIDs.removeAll { $0 == t.id } }
                        }))
                    }
                }
                Section("Notes") {
                    TextField("Notes", text: Binding(optional: $drawing.notes), axis: .vertical)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(store.archive.drawings[drawing.id] == nil ? "New drawing" : "Edit drawing")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var d = drawing
                        if !hasDate { d.drawingDate = nil }
                        d.updatedAt = Date()
                        store.change { $0.drawings[d.id] = d }
                        dismiss()
                    }
                    .disabled(drawing.title.trimmingCharacters(in: .whitespaces).isEmpty && (drawing.number ?? "").isEmpty)
                }
            }
            .onAppear { hasDate = drawing.drawingDate != nil }
            .onChange(of: filled) { if filled?.contains("date") == true { hasDate = true } }
            .sheet(isPresented: $pickingAsset) {
                AssetPickerSheet(current: nil, allowNone: false) { a in
                    if let a, !drawing.assetIDs.contains(a) { drawing.assetIDs.append(a) }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 560)
        #endif
    }
}

struct DrawingSetView: View {
    @Environment(Store.self) private var store
    let id: ID
    @State private var opened: RecordLink?

    var body: some View {
        let set = store.archive.drawingSets[id]
        let sheets = store.archive.sheets(of: id)
        GlassList {
            if let f = set?.fileID, let file = store.archive.files[f] {
                Section { OpenFileButton(id: f, name: file.fileName) }
            }
            Section("Sheets (\(sheets.count))") {
                ForEach(sheets) { d in NavigationLink(value: DrawingLink(id: d.id)) { DrawingRow(drawing: d) } }
            }
            if !sheets.isEmpty { AskSetSection(id: id) }
            SetAssistantSection(id: id)
            Section {
                Button("Delete set and its sheets", role: .destructive) {
                    store.change { a in
                        for d in sheets { a.trash(drawing: d.id); if let f = d.fileID { a.trash(file: f) } }
                        a.drawingSets[id]?.deletedAt = Date()
                    }
                }
            }
        }
        .navigationTitle(set?.name ?? "Drawing set")
        .navigationDestination(item: $opened) { RecordView(link: $0) }
        .environment(\.openURL, OpenURLAction { url in
            guard let link = RecordLink(url: url) else { return .systemAction }
            opened = link
            return .handled
        })
    }
}

extension Binding where Value == String {
    /// A text field over an optional string, trimmed: empty means nil.
    init(optional source: Binding<String?>) {
        self.init(get: { source.wrappedValue ?? "" }, set: {
            let t = $0.trimmingCharacters(in: .whitespacesAndNewlines)
            source.wrappedValue = t.isEmpty ? nil : $0
        })
    }
}
