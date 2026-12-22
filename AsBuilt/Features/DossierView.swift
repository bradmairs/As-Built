import AsBuiltCore
import SwiftUI
import UniformTypeIdentifiers

/// An asset dossier (Pro): made on the device from the archive, shown as it will print, then downloaded or shared.
struct DossierView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let assetID: ID
    @State private var includePhotos = true
    @State private var includeDrawings = true
    @State private var pdf: Data?
    @State private var url: URL?
    @State private var making = false
    @State private var exporting = false

    var body: some View {
        NavigationStack {
            Group {
                if let pdf {
                    PDFViewer(data: pdf).ignoresSafeArea(edges: .bottom)
                } else {
                    GlassForm {
                        if let d = store.archive.dossier(for: assetID) {
                            Section {
                                LabeledContent("Parts", value: "\(d.parts.count)")
                                LabeledContent("Drawings", value: "\(d.drawings.count) current, \(d.supersededDrawings.count) superseded")
                                LabeledContent("Files", value: "\(d.files.count)")
                                LabeledContent("Photos", value: "\(d.photoTotal)")
                            } header: {
                                Text(d.path)
                            } footer: {
                                Text("A cover with the details, inspection and notes, the parts, a register of every drawing and file, then the pages you choose below. Made on this device; nothing is sent anywhere.")
                            }
                            Section {
                                Toggle("Photos with captions (the newest 36)", isOn: $includePhotos)
                                Toggle("Append the current drawings (\(d.drawingsToAppend.count))", isOn: $includeDrawings)
                            }
                            Section {
                                Button { make(d) } label: {
                                    HStack {
                                        Label(making ? "Making the dossier…" : "Make the dossier", systemImage: Pro.Feature.dossier.symbol)
                                        if making { Spacer(); ProgressView() }
                                    }
                                }
                                .disabled(making)
                            }
                        }
                    }
                    .formStyle(.grouped)
                }
            }
            .navigationTitle("Asset dossier")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if pdf != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button { exporting = true } label: { Label("Download", systemImage: "arrow.down.circle") }
                    }
                    if let url {
                        ToolbarItem(placement: .primaryAction) { ShareLink(item: url) }
                    }
                }
            }
            .fileExporter(isPresented: $exporting, document: pdf.map { BytesDocument(data: $0, name: name, type: .pdf) },
                          contentType: .pdf, defaultFilename: name) { _ in }
        }
        #if os(macOS)
        .frame(minWidth: 620, minHeight: 720)
        #endif
    }

    private var name: String { store.archive.dossier(for: assetID).map(DossierPDF.fileName) ?? "Dossier.pdf" }

    private func make(_ base: Dossier) {
        making = true
        var d = base
        if !includePhotos { d.photos = [] }
        if !includeDrawings { d.drawings = d.drawings.map { var x = $0; x.fileID = nil; return x } }
        // Read the blobs here (the store is on the main actor), then lay out off it.
        var blobs: [ID: Data] = [:]
        for m in d.photos { if let b = store.data(for: m.id) { blobs[m.id] = b } }
        for dr in d.drawingsToAppend { if let id = dr.fileID, let b = store.data(for: id) { blobs[id] = b } }
        let snapshot = d, bytes = blobs, fileName = DossierPDF.fileName(d)
        Task {
            let out = await Task.detached(priority: .userInitiated) { DossierPDF.render(snapshot, data: { bytes[$0] }) }.value
            let u = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            try? out.write(to: u, options: .atomic)
            url = u
            pdf = out
            making = false
        }
    }
}
