import AsBuiltCore
import PDFKit
import SwiftUI

struct OpenVisit: Identifiable { let id: ID }

/// Under every screen while this device is on a visit (0.15): where, for how long, and the camera.
struct VisitBar: View {
    @Environment(Store.self) private var store
    @State private var opened: OpenVisit?
    @State private var showingCamera = false
    @State private var problem: String?

    var body: some View {
        // The sheet is on the outside: finishing the visit takes the bar away, and the report still needs it.
        VStack(spacing: 0) {
            if let v = VisitSession.shared.current(in: store.archive), let place = store.archive.place(of: v.id) { bar(v, place) }
        }
        .sheet(item: $opened) { VisitView(id: $0.id) }
        .alert("Not added", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }

    private func bar(_ v: Visit, _ place: ID) -> some View {
        HStack(spacing: 12) {
            Button { opened = OpenVisit(id: v.id) } label: {
                HStack(spacing: 12) {
                    IconTile(symbol: Pro.Feature.visits.symbol, color: .green, size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.archive.asset(place)?.name ?? "Site visit").font(.subheadline.weight(.semibold)).lineLimit(1)
                        Group {
                            if store.archive.looksForgotten(v) { Text("Still on site? Tap to finish the visit") }
                            else { Text("On site for \(Text(v.startedAt, style: .relative))") }
                        }
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .accessibilityHint("Opens the visit")
            #if os(iOS)
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { showingCamera = true } label: { Image(systemName: "camera.fill").font(.title3).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .foregroundStyle(Color.brand)
                    .accessibilityLabel("Take a photo")
                    .fullScreenCover(isPresented: $showingCamera) {
                        CameraView { data in
                            Task { problem = await Importer(store: store).capture(data, ext: "jpg", at: Date(), on: place).problem }
                        }
                        .ignoresSafeArea()
                    }
            }
            #endif
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .modifier(VisitBarSurface())
    }
}

/// The visit bar floats in glass on iOS 26 and macOS 26, and is a plain bar along the bottom before that.
private struct VisitBarSurface: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            content
                .glassEffect(.regular.interactive(), in: Capsule())
                .padding(.horizontal, 12).padding(.bottom, 6)
                .frame(maxWidth: 560)
        } else {
            content.background(.bar).overlay(alignment: .top) { Divider() }
        }
    }
}

/// On an asset: start a visit (Pro), carry on with one, and look back at the ones that are done.
struct VisitsSection: View {
    @Environment(Store.self) private var store
    @Environment(ProStore.self) private var pro
    @AppStorage("inspectorName") private var visitor = ""
    let assetID: ID
    @State private var opened: OpenVisit?
    @State private var showingAll = false

    var body: some View {
        let all = store.archive.visits(on: assetID)
        let now = VisitSession.shared.current(in: store.archive)
        Section {
            ForEach(showingAll ? all : Array(all.prefix(3))) { v in
                Button { opened = OpenVisit(id: v.id) } label: { row(v) }.buttonStyle(.plain)
            }
            if all.count > 3 && !showingAll { Button("Show all \(all.count)") { showingAll = true } }
            action(now).sheet(item: $opened) { VisitView(id: $0.id) }
        } header: {
            Text(all.isEmpty ? "Site visits" : "Site visits (\(all.count))")
        }
    }

    @ViewBuilder private func action(_ now: Visit?) -> some View {
        if let now {
            if now.assetID == assetID {
                Button { opened = OpenVisit(id: now.id) } label: { Label("Carry on with this visit", systemImage: Pro.Feature.visits.symbol) }
            } else {
                Button { opened = OpenVisit(id: now.id) } label: {
                    Label("You're on a visit to \(store.archive.asset(now.assetID)?.name ?? "another asset"). Finish it first.", systemImage: Pro.Feature.visits.symbol)
                }
            }
        } else if pro.isPro {
            Button(action: start) { Label("Start a visit", systemImage: Pro.Feature.visits.symbol) }
        } else {
            ProLock(feature: .visits).listRowInsets(EdgeInsets())
        }
    }

    private func row(_ v: Visit) -> some View {
        HStack {
            Image(systemName: v.isFinished ? "checkmark.circle.fill" : "circle.dotted").foregroundStyle(v.isFinished ? Color.green : Color.accentColor)
            VStack(alignment: .leading) {
                Text(Format.day(v.startedAt))
                Text(v.isFinished ? [v.visitor, counted(store.archive.media(of: v.id).count, "photo"), counted(v.notes.count, "note")].compactMap { $0 }.joined(separator: " · ")
                     : "Under way since \(Format.dateTime(v.startedAt))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }

    private func counted(_ n: Int, _ what: String) -> String? { n == 0 ? nil : "\(n) \(what)\(n == 1 ? "" : "s")" }

    private func start() {
        var id: ID?
        store.change { id = try? $0.startVisit(on: assetID, by: visitor) }
        guard let id else { return }
        VisitSession.shared.begin(id)
        opened = OpenVisit(id: id)
    }
}

/// A visit: what's being captured while it's on, then its report.
struct VisitView: View {
    @Environment(Store.self) private var store
    @Environment(AssistantModel.self) private var assistant
    @Environment(ProStore.self) private var pro
    @Environment(\.dismiss) private var dismiss
    @AppStorage("inspectorName") private var inspectorName = ""
    let id: ID
    @State private var note = ""
    @State private var checking: OpenVisit?
    @State private var confirmingFinish = false
    @State private var confirmingDelete = false
    @State private var confirmingDraft = false
    @State private var words: String?
    @State private var changing = false
    @State private var making = false
    @State private var problem: String?

    private var visit: Visit? { store.archive.visits[id] }

    var body: some View {
        NavigationStack {
            GlassForm {
                if let v = visit {
                    if v.isFinished { finished(v) } else { underWay(v) }
                } else {
                    EmptyState(title: "Gone", symbol: Pro.Feature.visits.symbol, message: "This visit has been deleted.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle(visit.flatMap { store.archive.assets[$0.assetID]?.name } ?? "Site visit")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if visit?.isFinished == false {
                    ToolbarItem(placement: .confirmationAction) { Button("Finish") { confirmingFinish = true } }
                }
            }
            .confirmationDialog("Finish this visit?", isPresented: $confirmingFinish, titleVisibility: .visible) {
                Button("Finish", action: finish)
            } message: {
                Text("A report is drafted from what you recorded, for you to check and edit. Nothing more files itself here.")
            }
            .confirmationDialog("Delete this visit?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive, action: delete)
            } message: {
                Text("Its notes go for good. Its photos and files, and its report if it has one, stay in the archive.")
            }
        }
        .sheet(item: $checking) { InspectionSheet(id: $0.id) }
        // The report's words are saved a moment after each change, and when it closes.
        .task(id: words) {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { keepWords() }
        }
        .onDisappear(perform: keepWords)
        #if os(macOS)
        .frame(minWidth: 540, minHeight: 660)
        #endif
    }

    // MARK: Under way

    @ViewBuilder private func underWay(_ v: Visit) -> some View {
        let place = store.archive.place(of: id) ?? v.assetID, places = store.archive.places(of: id)
        Section {
            LabeledContent("Arrived", value: Format.dateTime(v.startedAt))
            if places.count > 1 {
                Picker("Now at", selection: Binding(get: { place }, set: { p in store.change { $0.move(visit: id, to: p) } })) {
                    ForEach(places) { Text($0.name).tag($0.id) }
                }
            }
            TextField("Visited by", text: Binding(get: { v.visitor ?? "" }, set: { t in
                store.change { $0.visits[id]?.visitor = t.isEmpty ? nil : t }
                inspectorName = t
            }))
            if VisitSession.shared.current(in: store.archive)?.id != id {
                Button("Carry on with it on this device") { VisitSession.shared.begin(id) }
            }
        } footer: {
            Text(VisitSession.shared.id == id ? "Photos and files you add on this device go here until you finish." : "This visit was started on another device.")
        }
        Section("Photos") {
            AddPhotosRow(assetID: place, videos: true)
        }
        Section("Notes") {
            HStack(alignment: .firstTextBaseline) {
                TextField("What did you see?", text: $note, axis: .vertical)
                Button("Add", action: addNote).disabled(note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            notes(v, removable: true)
        }
        let lists = store.archive.checklists(for: place), checks = store.archive.inspections(of: v)
        if !checks.isEmpty || (pro.isPro && !lists.isEmpty) {
            Section("Inspections") {
                inspections(checks)
                if pro.isPro && !lists.isEmpty {
                    Menu {
                        ForEach(lists) { c in
                            Button("\(c.name) (\(c.items.count) checks)") {
                                var made: ID?
                                store.change { made = $0.startInspection(c.id, on: place, by: v.visitor) }
                                checking = made.map { OpenVisit(id: $0) }
                            }
                        }
                    } label: {
                        Label("Start a checklist", systemImage: Pro.Feature.checklists.symbol)
                    }
                }
            }
        }
        captured(v)
        Section { Button("Delete this visit", role: .destructive) { confirmingDelete = true } }
    }

    @ViewBuilder private func notes(_ v: Visit, removable: Bool) -> some View {
        ForEach(v.notes.sorted { $0.at > $1.at }) { n in
            VStack(alignment: .leading, spacing: 2) {
                Text(n.text)
                Text([Format.dateTime(n.at), n.assetID.flatMap { store.archive.assets[$0]?.name }].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .contextMenu {
                if removable { Button("Remove", role: .destructive) { store.change { $0.visits[id]?.notes.removeAll { $0.id == n.id } } } }
            }
        }
    }

    @ViewBuilder private func inspections(_ all: [Inspection]) -> some View {
        ForEach(all) { i in
            Button { checking = OpenVisit(id: i.id) } label: {
                LabeledContent(i.name, value: i.isRecord ? (i.conditionLabel ?? "Recorded") : i.isFinished ? i.summary : "Under way")
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private func captured(_ v: Visit) -> some View {
        let media = store.archive.media(of: id), files = store.archive.files(of: id)
        if !media.isEmpty {
            Section("Captured (\(media.count))") { ForEach(media) { CaptionRow(item: $0) } }
        }
        if !files.isEmpty {
            Section("Files (\(files.count))") { ForEach(files) { Text($0.fileName) } }
        }
    }

    // MARK: Finished

    @ViewBuilder private func finished(_ v: Visit) -> some View {
        Section {
            LabeledContent("Arrived", value: Format.dateTime(v.startedAt))
            LabeledContent("Left", value: Format.dateTime(v.finishedAt))
            InfoRow("Visited by", v.visitor)
        }
        if let f = v.reportFileID, let file = store.archive.files[f], file.deletedAt == nil, !changing {
            Section("Report") {
                OpenFileButton(id: f, name: file.fileName)
                Button("Change the report") { changing = true }
            }
        } else {
            Section {
                TextEditor(text: Binding(get: { words ?? v.report ?? "" }, set: { words = $0 })).frame(minHeight: 280)
                if pro.isPro && assistant.ready {
                    Button(assistant.working ? "Drafting…" : "Draft it again with \(assistant.settings.provider.label)") { confirmingDraft = true }
                        .disabled(assistant.working || making)
                        .confirmationDialog("Replace what's written?", isPresented: $confirmingDraft, titleVisibility: .visible) {
                            Button("Draft it again", action: draft)
                        } message: {
                            Text("Sends this asset's details, your notes and checks from the visit, and its photos' captions, tags and dates to \(assistant.settings.provider.label). Never the photos themselves.")
                        }
                }
                if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                if making {
                    HStack { ProgressView(); Text("Making the report…").foregroundStyle(.secondary) }
                } else {
                    Button("Save the report as a PDF", action: save).buttonStyle(.primaryPill).disabled(assistant.working)
                }
            } header: {
                Text("Draft: check and edit before saving")
            } footer: {
                Text("A line starting with ## is a heading, and one starting with - is a point. The visit's photos go at the end.")
            }
        }
        if !v.notes.isEmpty { Section("Notes") { notes(v, removable: false) } }
        let checks = store.archive.inspections(of: v)
        if !checks.isEmpty { Section("Inspections") { inspections(checks) } }
        captured(v)
        Section { Button("Delete this visit", role: .destructive) { confirmingDelete = true } }
    }

    // MARK: Doing it

    private func addNote() {
        let text = note
        note = ""
        store.change { $0.addNote(text, to: id) }
    }

    private func finish() {
        addNote() // one typed but not added yet
        store.change { $0.finishVisit(id) }
        if VisitSession.shared.id == id { VisitSession.shared.end() }
    }

    private func delete() {
        words = nil
        if VisitSession.shared.id == id { VisitSession.shared.end() }
        store.change { $0.deleteVisit(id) }
        dismiss()
    }

    private func keepWords() {
        guard let words, visit?.isFinished == true else { return }
        store.change { $0.visits[id]?.report = words }
    }

    private func draft() {
        guard let v = visit else { return }
        problem = nil
        Task {
            do { words = try await assistant.draftReport(assetID: v.assetID, archive: store.archive, from: v.startedAt, to: v.finishedAt ?? Date(), visit: v) }
            catch { problem = error.localizedDescription }
        }
    }

    /// Lays the report out off the main thread, then saves it to the asset as a file. One made before goes to the Trash.
    private func save() {
        keepWords()
        guard !making, let v = visit else { return }
        making = true
        problem = nil
        let archive = store.archive, text = v.report ?? ""
        let photos = archive.media(of: id).filter { $0.kind == .photo }
        var blobs: [ID: Data] = [:]
        for p in photos { blobs[p.id] = store.data(for: p.id) ?? store.thumbnail(for: p.id) }
        let bytes = blobs, name = archive.assets[v.assetID]?.name ?? "Asset", path = archive.path(of: v.assetID)
        Task {
            let made = await Task.detached(priority: .userInitiated) { () -> (pdf: Data, thumbnail: Data?) in
                let pdf = DossierPDF.visit(v, asset: name, path: path, text: text, photos: photos, data: { bytes[$0] })
                let first = PDFDocument(data: pdf)?.page(at: 0).flatMap { Thumbnails.render($0, maxPixels: 480) }
                return (pdf, first.flatMap { Thumbnails.jpeg($0) })
            }.value
            making = false
            guard !made.pdf.isEmpty, let now = visit else { problem = String(localized: "The report couldn't be made."); return }
            let old = now.reportFileID
            if let old { store.change { $0.trash(file: old) } }
            var file = FileDocument(fileName: store.archive.visitReportName(v), fileSize: made.pdf.count, checksum: Checksum.sha256(made.pdf))
            file.category = "Report"
            file.assetID = store.archive.asset(v.assetID)?.id
            file.needsReview = false
            file.text = VisitReport.plainText(text, photos: photos.map(\.id))
            store.saveBlob(id: file.id, data: made.pdf, thumbnail: made.thumbnail)
            store.change { a in
                a.files[file.id] = file
                a.visits[id]?.reportFileID = file.id
            }
            changing = false
        }
    }
}

/// A photo or video from the visit, with its caption to write.
private struct CaptionRow: View {
    @Environment(Store.self) private var store
    let item: MediaItem
    @State private var caption: String?

    var body: some View {
        HStack(spacing: 12) {
            MediaThumb(item: item).scaledSquare(56).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            TextField("Caption", text: Binding(get: { caption ?? item.caption ?? "" }, set: { caption = $0 }), axis: .vertical)
        }
        .task(id: caption) {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { keep() }
        }
        .onDisappear(perform: keep)
    }

    private func keep() {
        guard let caption, store.archive.media[item.id] != nil else { return }
        store.change { $0.media[item.id]?.caption = caption.isEmpty ? nil : caption }
    }
}
