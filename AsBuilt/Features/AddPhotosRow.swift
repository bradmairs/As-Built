import AsBuiltCore
import PhotosUI
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// "Take a photo" and "Add photos", filed straight onto an asset (0.12): on its page, and while inspecting it.
struct AddPhotosRow: View {
    @Environment(Store.self) private var store
    let assetID: ID
    var videos = false
    /// Off where there's a camera button already.
    var camera = true
    /// Each photo now on the asset, new or already in the archive.
    var added: (ID) -> Void = { _ in }
    @State private var picked: [PhotosPickerItem] = []
    @State private var working = false
    @State private var note: String?
    @State private var showingCamera = false

    private var kinds: PHPickerFilter { videos ? .any(of: [.images, .videos]) : .images }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                #if os(iOS)
                if camera, UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showingCamera = true } label: { Label("Take a photo", systemImage: "camera") }
                        .fullScreenCover(isPresented: $showingCamera) {
                            CameraView { data in Task { await add([(data, "jpg", Date())]) } }.ignoresSafeArea()
                        }
                    Spacer()
                }
                #endif
                PhotosPicker(selection: $picked, matching: kinds) { Label("Add photos", systemImage: "photo.badge.plus") }
                if working { ProgressView().controlSize(.small) }
            }
            .buttonStyle(.borderless)
            .disabled(working)
            if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task { await add(items) }
        }
    }

    /// One at a time, so a lot of videos aren't all in memory at once.
    private func add(_ items: [PhotosPickerItem]) async {
        working = true
        note = nil
        var unread = 0
        for p in items {
            if let data = try? await p.loadTransferable(type: Data.self) {
                await file(data, p.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg", nil)
            } else { unread += 1 }
        }
        if unread > 0 { note = String(localized: "\(unread) couldn't be read. If they're in iCloud, open them in Photos first.") }
        working = false
    }

    private func add(_ taken: [(Data, String, Date?)]) async {
        working = true
        note = nil
        for (data, ext, at) in taken { await file(data, ext, at) }
        working = false
    }

    private func file(_ data: Data, _ ext: String, _ at: Date?) async {
        let done = await Importer(store: store).capture(data, ext: ext, at: at, on: assetID)
        if let id = done.id { added(id) }
        if let problem = done.problem { note = problem }
    }
}

extension Importer {
    /// A photo or video taken or picked for an asset, and part of the visit under way if there is one (0.15). Gives back
    /// its id, or why it isn't on the asset.
    func capture(_ data: Data, ext: String, at: Date?, on assetID: ID) async -> (id: ID?, problem: String?) {
        let name = FileNames.capture(asset: store.archive.asset(assetID)?.name, date: at ?? Date()) + "." + ext
        switch await addMedia(data, fileName: name, assetID: assetID, fileDate: at) {
        case .added(let id):
            store.change { $0.capture(id, on: VisitSession.shared.id) }
            return (id, nil)
        case .duplicate(existing: let id):
            guard let m = store.archive.media[id] else { return (nil, nil) }
            // Already in the archive but on nothing: it's this asset's now. On another asset, it stays there.
            guard m.assetID == nil || m.assetID == assetID else {
                return (nil, String(localized: "\(m.fileName) is already in the archive, on \(store.archive.asset(m.assetID)?.name ?? "another asset")."))
            }
            store.change { a in
                if a.media[id]?.assetID == nil { a.media[id]?.assetID = assetID; a.media[id]?.needsReview = false }
                a.capture(id, on: VisitSession.shared.id)
            }
            return (id, nil)
        case .unsupported:
            return (nil, String(localized: "One of those isn't a photo or video As-Built can read."))
        }
    }
}
