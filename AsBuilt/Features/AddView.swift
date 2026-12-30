import AsBuiltCore
import CoreLocation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#endif

/// Bringing photos, videos, files and drawing sets in: from Photos, the camera (iPhone/iPad), Files/Finder or a
/// folder (its folder names help match assets).
struct AddView: View {
    @Environment(Store.self) private var store
    @State private var assetID: ID?
    @State private var pickingAsset = false
    @State private var useLocation = true
    @State private var photoItems: [PhotosPickerItem] = []
    /// What the one file importer is open for (SwiftUI honours only one .fileImporter per view).
    @State private var importKind = ImportKind.files
    @State private var importing = false
    enum ImportKind { case files, folder, drawingSet }
    @State private var showingCamera = false
    @State private var setTypes: Set<ID> = []
    @State private var working = false
    @State private var progress = 0.0
    @State private var log: [String] = []

    var body: some View {
        GlassForm {
            Section {
                Button { pickingAsset = true } label: {
                    LabeledContent("File on", value: store.archive.asset(target)?.name ?? "Match automatically")
                }
                .buttonStyle(.plain)
                Toggle("Use where I am when a photo has no location", isOn: $useLocation)
            } footer: {
                if assetID == nil, target != nil { Text("You're on a visit, so what you add goes there. Choose another asset to put it somewhere else.") } else { Text("Automatically: a photo goes on the asset within \(Int(store.archive.settings.matchRadiusMeters)) m of where it was taken, or whose name matches its folder, and waits in Review for you to check.") }
            }

            Section("Photos and videos") {
                PhotosPicker(selection: $photoItems, matching: .any(of: [.images, .videos]), photoLibrary: .shared()) {
                    Label("From Photos", systemImage: "photo.on.rectangle")
                }
                #if os(iOS)
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showingCamera = true } label: { Label("Take a photo", systemImage: "camera") }
                }
                #endif
                Button { importKind = .folder; importing = true } label: { Label("From a folder…", systemImage: "folder") }
            }

            #if os(iOS)
            Section("LiDAR") { MeasureButton(assetID: target, explains: true) }
            #endif

            Section("Files") {
                Button { importKind = .files; importing = true } label: { Label("Files, photos or videos…", systemImage: "doc.badge.plus") }
            }

            Section {
                ForEach(store.archive.sortedTypes) { t in
                    Toggle("Applies to every \(t.label)", isOn: Binding(get: { setTypes.contains(t.id) }, set: { on in
                        if on { setTypes.insert(t.id) } else { setTypes.remove(t.id) }
                    }))
                }
                Button { importKind = .drawingSet; importing = true } label: { Label("Import a drawing set (PDF)…", systemImage: "doc.richtext") }
            } header: {
                Text("Drawing set")
            } footer: {
                Text("Each sheet becomes a drawing, with its number, revision and title read from the title block. Check them afterwards.")
            }

            if working || !log.isEmpty {
                Section("Progress") {
                    if working { ProgressView(value: progress) }
                    ForEach(Array(log.suffix(30).enumerated()), id: \.offset) { Text($0.element).font(.caption) }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Add")
        .disabled(working)
        // Drag photos, videos and files in from Finder, Files or another app (iPad and Mac).
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty, !working else { return false }
            run { await importURLs(files, folder: nil) }
            return true
        }
        .sheet(isPresented: $pickingAsset) { AssetPickerSheet(current: assetID) { assetID = $0 } }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            photoItems = []
            run { await importPhotos(items) }
        }
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: importKind == .folder ? [.folder] : importKind == .drawingSet ? [.pdf] : [.item],
                      allowsMultipleSelection: importKind == .files) { result in
            guard case .success(let urls) = result, let first = urls.first else { return }
            switch importKind {
            case .folder: run { await importFolder(first) }
            case .drawingSet: run { await importSet(first) }
            case .files: run { await importURLs(urls, folder: nil) }
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showingCamera) {
            CameraView { data in run { await add(data, name: FileNames.capture(asset: store.archive.asset(target)?.name, date: Date()) + ".jpg", folder: nil, date: Date()) } }.ignoresSafeArea()
        }
        #endif
    }

    private func run(_ work: @escaping @MainActor () async -> Void) {
        working = true
        progress = 0
        Task {
            await work()
            working = false
        }
    }

    private var importer: Importer { Importer(store: store) }
    /// The asset chosen here, or where they are on a visit (0.15).
    private var target: ID? { assetID ?? store.archive.place(of: VisitSession.shared.id) }

    private func here() async -> CLLocationCoordinate2D? {
        guard useLocation else { return nil }
        return try? await Locator().current()?.coordinate
    }

    private func add(_ data: Data, name: String, folder: String?, date: Date? = nil) async {
        let outcome: Importer.Outcome
        let target = self.target
        if FileNames.mediaKind(name) != nil {
            outcome = await importer.addMedia(data, fileName: name, folder: folder, assetID: target, location: await here(), fileDate: date)
        } else {
            outcome = .added(await importer.addFile(data, fileName: name, assetID: target))
        }
        switch outcome {
        case .added(let id):
            store.change { $0.capture(id, on: VisitSession.shared.id) }
            let where_ = store.archive.media[id].flatMap { store.archive.asset($0.assetID)?.name }
            log.append("Added \(name)" + (where_.map { " → \($0)" } ?? ""))
        case .duplicate: log.append("Skipped \(name): already in the archive")
        case .unsupported: log.append("Skipped \(name): not a photo or video")
        }
    }

    private func importPhotos(_ items: [PhotosPickerItem]) async {
        for (i, item) in items.enumerated() {
            if let data = try? await item.loadTransferable(type: Data.self) {
                let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                await add(data, name: "IMG_\(String(i + 1))." + ext, folder: nil)
            }
            progress = Double(i + 1) / Double(items.count)
        }
    }

    private func importURLs(_ urls: [URL], folder: String?) async {
        for (i, url) in urls.enumerated() {
            let access = url.startAccessingSecurityScopedResource()
            if let data = try? Data(contentsOf: url) { await add(data, name: url.lastPathComponent, folder: folder, date: Importer.fileDate(url)) }
            if access { url.stopAccessingSecurityScopedResource() }
            progress = Double(i + 1) / Double(urls.count)
        }
    }

    /// Every photo and video in a folder and the folders inside it; the folder path helps match assets by name.
    private func importFolder(_ root: URL) async {
        let access = root.startAccessingSecurityScopedResource()
        defer { if access { root.stopAccessingSecurityScopedResource() } }
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])?
            .compactMap { $0 as? URL } ?? []).filter { FileNames.mediaKind($0.lastPathComponent) != nil }
        log.append("\(files.count) photos and videos in \(root.lastPathComponent)")
        for (i, url) in files.enumerated() {
            let relative = url.deletingLastPathComponent().path.replacingOccurrences(of: root.deletingLastPathComponent().path + "/", with: "")
            if let data = try? Data(contentsOf: url) { await add(data, name: url.lastPathComponent, folder: relative, date: Importer.fileDate(url)) }
            progress = Double(i + 1) / Double(max(files.count, 1))
        }
    }

    private func importSet(_ url: URL) async {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { log.append("Couldn't read \(url.lastPathComponent)"); return }
        log.append("Splitting \(url.lastPathComponent)…")
        let setID = await importer.addDrawingSet(data, fileName: url.lastPathComponent, assetIDs: assetID.map { [$0] } ?? [],
                                                 typeIDs: Array(setTypes)) { progress = $0 }
        if let setID {
            log.append("Added \(store.archive.sheets(of: setID).count) sheets. Check their numbers and titles in Drawings.")
        } else {
            log.append("\(url.lastPathComponent) isn't a PDF As-Built can read")
        }
    }
}

#if os(iOS)
/// The camera, for a photo on site.
struct CameraView: UIViewControllerRepresentable {
    let onPhoto: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView
        init(_ parent: CameraView) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.9) { parent.onPhoto(data) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
#endif
