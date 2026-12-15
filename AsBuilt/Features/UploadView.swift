#if os(iOS)
import UIKit
#endif
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The web Upload page: photos and videos into Mobile Uploads, documents into Files, optionally onto an asset.
struct UploadView: View {
    @Environment(AppModel.self) private var model
    @State private var picked: [PhotosPickerItem] = []
    @State private var asset: Asset?
    @State private var pickingAsset = false
    @State private var tagLocation = false
    @State private var importing = false
    @State private var showCamera = false
    @State private var jobs: [UploadJob] = []
    @State private var locator = Locator()

    struct UploadJob: Identifiable {
        let id = UUID()
        let name: String
        var state: Status = .waiting
        enum Status { case waiting, uploading, done, failed(String) }
    }

    var body: some View {
        Form {
            Section {
                Button(asset?.name ?? "Choose an asset (optional)") { pickingAsset = true }
                Toggle("Tag with my current location", isOn: $tagLocation)
            } footer: {
                Text("Photos on an asset skip the review queue. Without an asset they're sorted by GPS or folder like any other photo. Leave location off to keep a photo's own.")
            }
            Section("Add") {
                #if os(iOS)
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showCamera = true } label: { Label("Take photo or video", systemImage: "camera") }
                }
                #endif
                PhotosPicker(selection: $picked, matching: .any(of: [.images, .videos]), photoLibrary: .shared()) {
                    Label("Photos & videos", systemImage: "photo.on.rectangle")
                }
                Button { importing = true } label: { Label("Documents & drawings", systemImage: "doc") }
            }
            if !jobs.isEmpty {
                Section("Uploads") {
                    ForEach(jobs) { job in
                        HStack {
                            Text(job.name).lineLimit(1)
                            Spacer()
                            switch job.state {
                            case .waiting: Text("Waiting").foregroundStyle(.secondary)
                            case .uploading: ProgressView().controlSize(.small)
                            case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            case .failed(let m): Text(m).font(.caption).foregroundStyle(.red).lineLimit(2)
                            }
                        }
                    }
                    Button("Clear") { jobs.removeAll { if case .uploading = $0.state { false } else { true } } }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Upload")
        .sheet(isPresented: $pickingAsset) { AssetPickerSheet(current: asset?.id) { asset = $0 } }
        .onChange(of: picked) {
            let items = picked
            picked = []
            guard !items.isEmpty else { return }
            Task { await uploadLibrary(items) }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { Task { await uploadDocuments(urls) } }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { captured in Task { await uploadCaptured(captured) } }.ignoresSafeArea()
        }
        #endif
    }

    private func location() async -> (Double, Double)? {
        guard tagLocation, let l = try? await locator.current() else { return nil }
        return (l.coordinate.latitude, l.coordinate.longitude)
    }

    private func start(_ name: String) -> UUID {
        let job = UploadJob(name: name, state: .uploading)
        jobs.insert(job, at: 0)
        return job.id
    }

    private func finish(_ id: UUID, _ error: Error?) {
        guard let i = jobs.firstIndex(where: { $0.id == id }) else { return }
        jobs[i].state = error.map { .failed($0.localizedDescription) } ?? .done
        if error == nil { model.changed() }
    }

    private func uploadMedia(data: Data, name: String, type: UTType?, where loc: (Double, Double)?) async {
        let id = start(name)
        do {
            _ = try await model.client?.uploadMedia(data: data, fileName: name, mimeType: type?.preferredMIMEType ?? "application/octet-stream",
                                                     assetId: asset?.id, latitude: loc?.0, longitude: loc?.1)
            finish(id, nil)
        } catch { finish(id, error) }
    }

    private func uploadLibrary(_ items: [PhotosPickerItem]) async {
        let loc = await location()
        for (n, item) in items.enumerated() {
            let type = item.supportedContentTypes.first { $0.conforms(to: .image) || $0.conforms(to: .movie) } ?? item.supportedContentTypes.first
            let ext = type?.preferredFilenameExtension ?? "jpg"
            let name = "\(Self.stamp())-\(n + 1).\(ext)"
            guard let data = try? await item.loadTransferable(type: Data.self) else {
                let id = start(name)
                finish(id, APIError(status: 0, message: "Couldn't read this item from the library"))
                continue
            }
            await uploadMedia(data: data, name: name, type: type, where: loc)
        }
    }

    private func uploadCaptured(_ captured: Captured) async {
        let loc = await location()
        switch captured {
        case .photo(let data): await uploadMedia(data: data, name: "\(Self.stamp()).jpg", type: .jpeg, where: loc)
        case .video(let url):
            guard let data = try? Data(contentsOf: url) else { return }
            await uploadMedia(data: data, name: "\(Self.stamp()).\(url.pathExtension.isEmpty ? "mov" : url.pathExtension)", type: .quickTimeMovie, where: loc)
        }
    }

    private func uploadDocuments(_ urls: [URL]) async {
        for url in urls {
            let id = start(url.lastPathComponent)
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let type = UTType(filenameExtension: url.pathExtension)
                if let type, type.conforms(to: .image) || type.conforms(to: .movie) {
                    _ = try await model.client?.uploadMedia(data: data, fileName: url.lastPathComponent, mimeType: type.preferredMIMEType ?? "application/octet-stream",
                                                             assetId: asset?.id, latitude: nil, longitude: nil)
                } else {
                    _ = try await model.client?.uploadFile(data: data, fileName: url.lastPathComponent, mimeType: type?.preferredMIMEType ?? "application/octet-stream",
                                                            assetId: asset?.id, category: nil, description: nil)
                }
                finish(id, nil)
            } catch { finish(id, error) }
        }
    }

    private static func stamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return "IMG-\(f.string(from: .now))"
    }
}

enum Captured { case photo(Data), video(URL) }

#if os(iOS)
import UIKit

/// The system camera, for photos and videos.
struct CameraPicker: UIViewControllerRepresentable {
    let onCapture: (Captured) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.image.identifier, UTType.movie.identifier]
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let url = info[.mediaURL] as? URL {
                parent.onCapture(.video(url))
            } else if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.9) {
                parent.onCapture(.photo(data))
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
#endif
