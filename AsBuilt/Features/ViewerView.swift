import AVKit
import AsBuiltCore
import PDFKit
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import Photos
import UIKit
#else
import AppKit
#endif

/// Something the full-screen viewer can show: a photo or video, or a file (a drawing sheet, a set, a report).
enum ViewerItem: Hashable, Identifiable {
    case media(ID)
    case file(ID)
    var id: ID { switch self { case .media(let id), .file(let id): id } }
}

/// What a viewer was opened on: the items to page through and where to start.
struct ViewerRequest: Identifiable {
    let items: [ViewerItem]
    let start: Int
    var id: String { items[safe: start]?.id ?? "none" }

    init(_ items: [ViewerItem], start: ViewerItem) {
        self.items = items.isEmpty ? [start] : items
        self.start = self.items.firstIndex(of: start) ?? 0
    }
    init(_ one: ViewerItem) { self.init([one], start: one) }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

extension View {
    /// Presents the full-screen viewer for a request: edge to edge on iPhone and iPad, a large sheet on the Mac.
    func viewer(_ request: Binding<ViewerRequest?>) -> some View {
        #if os(iOS)
        fullScreenCover(item: request) { ViewerView(request: $0) }
        #else
        sheet(item: request) { ViewerView(request: $0).frame(minWidth: 960, idealWidth: 1200, minHeight: 700, idealHeight: 860) }
        #endif
    }
}

/// Photos, videos and files, full screen: pinch or scroll to zoom, double-tap to zoom in, swipe (or ← →) between items.
/// Download saves the original to Files (or Finder); on iPhone and iPad a photo can go to Photos too.
struct ViewerView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let request: ViewerRequest
    @State private var index = 0
    @State private var exporting = false
    @State private var exportDoc: BytesDocument?
    @State private var note: String?
    @State private var chromeHidden = false

    var body: some View {
        let item = request.items[safe: index] ?? request.items[0]
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                pages
                if let note {
                    Text(note).font(.callout.weight(.medium)).foregroundStyle(.white).padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Color.black.opacity(0.75), in: Capsule())
                        .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 30)
                        .transition(.opacity)
                }
            }
            .navigationTitle(title(of: item))
            .inlineTitle()
            .toolbar { toolbar(item) }
            #if os(iOS)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar(chromeHidden ? .hidden : .visible, for: .navigationBar)
            .statusBarHidden(chromeHidden)
            #endif
        }
        .environment(\.colorScheme, .dark)
        .onAppear { index = request.start }
        .fileExporter(isPresented: $exporting, document: exportDoc, contentType: exportDoc?.type ?? .data,
                      defaultFilename: exportDoc?.name) { result in
            if case .success = result { flash("Saved") }
        }
        #if os(macOS)
        .onKeyPress(.leftArrow) { step(-1); return .handled }
        .onKeyPress(.rightArrow) { step(1); return .handled }
        .onKeyPress(.escape) { dismiss(); return .handled }
        #endif
    }

    @ViewBuilder private var pages: some View {
        #if os(iOS)
        TabView(selection: $index) {
            ForEach(Array(request.items.enumerated()), id: \.offset) { i, item in
                ViewerPage(item: item, onTap: { withAnimation { chromeHidden.toggle() } }).tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: request.items.count > 1 && !chromeHidden ? .automatic : .never))
        .ignoresSafeArea()
        #else
        ViewerPage(item: request.items[safe: index] ?? request.items[0], onTap: {})
            .id(index)
            .overlay(alignment: .leading) { if index > 0 { arrow("chevron.left") { step(-1) } } }
            .overlay(alignment: .trailing) { if index < request.items.count - 1 { arrow("chevron.right") { step(1) } } }
        #endif
    }

    private func arrow(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title2.bold()).padding(14).liquidGlass(in: Circle(), otherwise: Rectangle().fill(.ultraThinMaterial))
        }
        .buttonStyle(.plain).padding()
    }

    private func step(_ by: Int) { index = min(max(0, index + by), request.items.count - 1) }

    @ToolbarContentBuilder private func toolbar(_ item: ViewerItem) -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button { dismiss() } label: { Label("Close", systemImage: "xmark") }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if request.items.count > 1 {
                Text("\(index + 1) of \(request.items.count)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            if let url = url(of: item) {
                ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
            }
            Menu {
                Button { download(item) } label: { Label(saveLabel, systemImage: "folder") }
                #if os(iOS)
                if canSaveToPhotos(item) {
                    Button { saveToPhotos(item) } label: { Label("Save to Photos", systemImage: "photo.badge.arrow.down") }
                }
                #endif
            } label: {
                Label("Download", systemImage: "arrow.down.circle")
            } primaryAction: {
                download(item)
            }
            .disabled(store.data(for: item.id) == nil)
        }
    }

    private var saveLabel: String {
        #if os(iOS)
        "Save to Files"
        #else
        "Save to a folder…"
        #endif
    }

    private func name(of item: ViewerItem) -> String {
        switch item {
        case .media(let id): store.archive.media[id]?.fileName ?? "Photo"
        case .file(let id): store.archive.files[id]?.fileName ?? "File"
        }
    }

    private func title(of item: ViewerItem) -> String {
        if case .file(let id) = item, let d = store.archive.drawings.values.first(where: { $0.fileID == id }) { return d.displayName }
        return (name(of: item) as NSString).deletingPathExtension
    }

    private func url(of item: ViewerItem) -> URL? { store.fileURL(for: item.id, name: name(of: item)) }

    private func download(_ item: ViewerItem) {
        guard let data = store.data(for: item.id) else { return }
        let name = name(of: item)
        exportDoc = BytesDocument(data: data, name: name,
                                  type: UTType(filenameExtension: (name as NSString).pathExtension) ?? .data)
        exporting = true
    }

    private func flash(_ text: String) {
        withAnimation { note = text }
        Task { try? await Task.sleep(for: .seconds(2)); withAnimation { note = nil } }
    }

    #if os(iOS)
    private func canSaveToPhotos(_ item: ViewerItem) -> Bool {
        switch item {
        case .media: true
        case .file(let id): store.archive.files[id].map { FileCategory.isPicture($0.fileName) } ?? false
        }
    }

    private func saveToPhotos(_ item: ViewerItem) {
        let isVideo: Bool = { if case .media(let id) = item { return store.archive.media[id]?.kind == .video }; return false }()
        guard let url = url(of: item) else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in flash("Allow As-Built to add to Photos in Settings") }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: isVideo ? .video : .photo, fileURL: url, options: nil)
            } completionHandler: { ok, _ in
                Task { @MainActor in flash(ok ? "Saved to Photos" : "Couldn't save to Photos") }
            }
        }
    }
    #endif
}

/// One item in the viewer.
private struct ViewerPage: View {
    @Environment(Store.self) private var store
    let item: ViewerItem
    let onTap: () -> Void
    @State private var data: Data?
    @State private var url: URL?
    @State private var loaded = false

    var body: some View {
        Group {
            if !loaded {
                ProgressView().tint(.white)
            } else if isModel, let url {
                ModelViewer(url: url)
            } else if let data, isPDF {
                PDFViewer(data: data)
            } else if isVideo, let url {
                VideoPlayer(player: AVPlayer(url: url))
            } else if let data, let image = PlatformImage(data: data) {
                ZoomableImage(image: image, onTap: onTap)
            } else if let thumb = store.thumbnail(for: item.id), let image = PlatformImage(data: thumb) {
                // The bytes are still in iCloud: show what we have.
                ZoomableImage(image: image, onTap: onTap)
                    .overlay(alignment: .bottom) {
                        Label("Full size is still downloading from iCloud", systemImage: "icloud.and.arrow.down")
                            .font(.caption).padding(8).liquidGlass(in: Capsule(), interactive: false, otherwise: Rectangle().fill(.ultraThinMaterial)).padding(.bottom, 40)
                    }
            } else {
                ContentUnavailableView("Can't show this here", systemImage: "doc.questionmark",
                                       description: Text(store.data(for: item.id) == nil
                                                         ? "It's still downloading from iCloud."
                                                         : "Download it or share it to open it in another app."))
                    .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: "\(item.id)-\(store.blobRevision)") {
            data = store.data(for: item.id)
            if isVideo || isModel { url = store.fileURL(for: item.id, name: fileName) }
            loaded = true
        }
    }

    private var fileName: String {
        switch item {
        case .media(let id): store.archive.media[id]?.fileName ?? ""
        case .file(let id): store.archive.files[id]?.fileName ?? ""
        }
    }
    private var isModel: Bool { ModelPicture.canShow(fileName) }
    private var isPDF: Bool { (fileName as NSString).pathExtension.lowercased() == "pdf" }
    private var isVideo: Bool { if case .media(let id) = item { return store.archive.media[id]?.kind == .video }; return false }
}

/// The original bytes, for the system's Save dialog.
struct BytesDocument: SwiftUI.FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    /// Every type the archive holds, so the Save dialog keeps the file's own type and extension.
    static var writableContentTypes: [UTType] {
        [.pdf, .jpeg, .png, .heic, .tiff, .gif, .image, .mpeg4Movie, .quickTimeMovie, .movie, .plainText, .commaSeparatedText,
         .spreadsheet, .presentation, .zip, .data]
            + ["dwg", "dxf", "docx", "xlsx", "doc", "xls"].compactMap { UTType(filenameExtension: $0) }
    }
    var data: Data
    var name: String
    var type: UTType
    init(data: Data, name: String, type: UTType) { self.data = data; self.name = name; self.type = type }
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data(); name = "file"; type = .data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

// MARK: Platform views

/// A PDF, zoomable, every page in one scroll, with the system's own pinch and scroll.
struct PDFViewer: View {
    let data: Data
    var body: some View { PDFKitRepresentable(data: data).ignoresSafeArea(edges: .bottom) }
}

#if os(iOS)
private struct PDFKitRepresentable: UIViewRepresentable {
    let data: Data
    /// Opens fitted to the whole page (a landscape sheet shows entire, title block included), then zooms freely.
    final class FitPDFView: PDFView {
        private var fitted = false
        override func layoutSubviews() {
            super.layoutSubviews()
            guard !fitted, bounds.width > 0, document != nil else { return }
            fitted = true
            DispatchQueue.main.async { [self] in
                guard let page = document?.page(at: 0) else { return }
                let box = page.bounds(for: displayBox)
                let room = bounds.inset(by: safeAreaInsets).insetBy(dx: 8, dy: 8)
                // A whole first page, and no page wider than the screen (a dossier's A3 sheets after A4 pages).
                guard let doc = document else { return }
                let widest = (0..<doc.pageCount).compactMap { doc.page(at: $0)?.bounds(for: displayBox).width }.max() ?? box.width
                let fit = min(room.width / widest, room.height / box.height)
                autoScales = false
                minScaleFactor = fit * 0.5
                scaleFactor = fit
                go(to: page)
            }
        }
    }

    func makeUIView(context: Context) -> PDFView {
        let v = FitPDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.displayDirection = .vertical
        v.backgroundColor = .black
        v.pageShadowsEnabled = true
        v.document = PDFDocument(data: data)
        v.maxScaleFactor = 12
        return v
    }
    func updateUIView(_ v: PDFView, context: Context) {}
}

/// UIScrollView zooming: pinch, pan, and double-tap to zoom in on a point (and back out).
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    let onTap: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onTap: onTap) }

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.delegate = context.coordinator
        scroll.maximumZoomScale = 8
        scroll.minimumZoomScale = 1
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.backgroundColor = .clear
        let view = UIImageView(image: image)
        view.contentMode = .scaleAspectFit
        view.isUserInteractionEnabled = true
        view.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(view)
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            view.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            view.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            view.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            view.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
        ])
        context.coordinator.imageView = view
        let double = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTap(_:)))
        double.numberOfTapsRequired = 2
        scroll.addGestureRecognizer(double)
        let single = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.singleTap))
        single.require(toFail: double)
        scroll.addGestureRecognizer(single)
        return scroll
    }

    func updateUIView(_ scroll: UIScrollView, context: Context) {
        if context.coordinator.imageView?.image !== image { context.coordinator.imageView?.image = image }
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var imageView: UIImageView?
        let onTap: () -> Void
        init(onTap: @escaping () -> Void) { self.onTap = onTap }
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
        @objc func singleTap() { onTap() }
        @objc func doubleTap(_ g: UITapGestureRecognizer) {
            guard let scroll = g.view as? UIScrollView else { return }
            if scroll.zoomScale > 1.01 {
                scroll.setZoomScale(1, animated: true)
            } else {
                let p = g.location(in: imageView)
                let size = CGSize(width: scroll.bounds.width / 3, height: scroll.bounds.height / 3)
                scroll.zoom(to: CGRect(x: p.x - size.width / 2, y: p.y - size.height / 2, width: size.width, height: size.height), animated: true)
            }
        }
    }
}
#else
private struct PDFKitRepresentable: NSViewRepresentable {
    let data: Data
    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.backgroundColor = .black
        v.document = PDFDocument(data: data)
        return v
    }
    func updateNSView(_ v: PDFView, context: Context) {}
}

/// NSScrollView magnification: pinch on the trackpad, ⌘-scroll, double-click to zoom in and out.
struct ZoomableImage: NSViewRepresentable {
    let image: NSImage
    let onTap: () -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.allowsMagnification = true
        scroll.minMagnification = 1
        scroll.maxMagnification = 8
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        let view = NSImageView(image: image)
        view.imageScaling = .scaleProportionallyUpOrDown
        view.autoresizingMask = [.width, .height]
        scroll.documentView = view
        let double = NSClickGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleClick(_:)))
        double.numberOfClicksRequired = 2
        scroll.addGestureRecognizer(double)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        if let v = scroll.documentView as? NSImageView, v.image !== image { v.image = image }
        scroll.documentView?.frame = CGRect(origin: .zero, size: scroll.contentSize)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject {
        @objc func doubleClick(_ g: NSClickGestureRecognizer) {
            guard let scroll = g.view as? NSScrollView else { return }
            let p = g.location(in: scroll.documentView)
            scroll.animator().setMagnification(scroll.magnification > 1.01 ? 1 : 3, centeredAt: p)
        }
    }
}
#endif
