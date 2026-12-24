import AsBuiltCore
import PDFKit
import SwiftUI

/// What's being drawn on.
struct MarkupTarget: Identifiable, Hashable {
    enum Kind { case photo, file }
    let kind: Kind
    let id: ID
}

/// Draw on a photo or a sheet with a finger, Apple Pencil or the mouse (Pro, 0.14), and save a copy beside it. The
/// original is never changed.
struct MarkupView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let target: MarkupTarget
    var saved: (String) -> Void = { _ in }

    private enum Mode: Hashable { case draw(Markup.Tool), erase, move }

    @State private var picture: PlatformImage?
    @State private var loaded = false
    @State private var page = 1
    @State private var pages = 1
    @State private var history = MarkupHistory()
    @State private var current: Markup.Shape?
    @State private var mode = Mode.draw(.pen)
    @State private var color = Self.colors[0]
    @State private var width = Self.widths[1]
    @State private var zoom: CGFloat = 1
    @State private var offset = CGSize.zero
    @State private var pinching = false
    @State private var zoomBefore: CGFloat?
    @State private var offsetBefore: CGSize?
    @State private var writingAt: Markup.Point?
    @State private var words = ""
    @State private var saving = false
    @State private var problem: String?
    @State private var confirmingClose = false

    private static let colors = ["#dc2626", "#2563eb", "#16a34a", "#f59e0b", "#111827", "#ffffff"]
    private static let widths = [0.002, 0.004, 0.008]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let picture {
                    canvas(picture)
                    if let problem { Text(problem).font(.caption).foregroundStyle(.red).padding(.top, 6) }
                    tools
                } else if loaded {
                    EmptyState(title: "Nothing to draw on", symbol: "pencil.slash", message: "It isn't on this device yet, or it isn't a PDF or a picture.")
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("Mark up")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if history.now.isEmpty { dismiss() } else { confirmingClose = true } }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    // One page at a time: turning it would leave the marks behind.
                    if pages > 1 && history.now.isEmpty {
                        Button { page -= 1 } label: { Label("Previous page", systemImage: "chevron.left") }.disabled(page <= 1)
                        Text("\(page) of \(pages)").font(.caption).monospacedDigit()
                        Button { page += 1 } label: { Label("Next page", systemImage: "chevron.right") }.disabled(page >= pages)
                    }
                    Button { history.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                        .disabled(!history.canUndo).keyboardShortcut("z")
                    Button { history.redo() } label: { Label("Redo", systemImage: "arrow.uturn.forward") }
                        .disabled(!history.canRedo).keyboardShortcut("z", modifiers: [.command, .shift])
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView().controlSize(.small) } else { Button("Save a copy", action: save).disabled(history.now.isEmpty) }
                }
            }
            .confirmationDialog("Close without saving?", isPresented: $confirmingClose, titleVisibility: .visible) {
                Button("Discard the markup", role: .destructive) { dismiss() }
            }
            .alert("Text", isPresented: Binding(get: { writingAt != nil }, set: { if !$0 { writingAt = nil } })) {
                TextField("What it says", text: $words)
                Button("Add", action: write)
                Button("Cancel", role: .cancel) { writingAt = nil }
            }
        }
        .interactiveDismissDisabled(!history.now.isEmpty)
        .task(id: "\(page)-\(store.blobRevision)") { await load() }
        #if os(macOS)
        .frame(minWidth: 900, idealWidth: 1200, minHeight: 700, idealHeight: 840)
        #endif
    }

    // MARK: Drawing

    /// The canvas is only ever as big as the screen, however far in it's zoomed.
    private func canvas(_ picture: PlatformImage) -> some View {
        GeometryReader { g in
            let r = place(picture, in: g.size)
            Canvas { c, _ in
                c.draw(image(picture), in: r)
                var all = history.now
                if let current { all.shapes.append(current) }
                c.withCGContext { cg in
                    cg.translateBy(x: r.minX, y: r.minY)
                    MarkupDrawing.draw(all, in: cg, size: r.size)
                }
            }
            .contentShape(Rectangle())
            .gesture(drag(r, aspect: r.width / max(r.height, 1), screen: g.size, picture: picture))
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { v in
                        pinching = true
                        current = nil
                        let from = zoomBefore ?? zoom
                        zoomBefore = from
                        zoom = min(max(from * v.magnification, 1), 10)
                        offset = kept(offset, picture, g.size)
                    }
                    .onEnded { _ in zoomBefore = nil; offsetBefore = nil; pinching = false }
            )
        }
        .clipped()
        .background(Color.secondary.opacity(0.12))
        .accessibilityLabel("The picture, with \(history.now.shapes.count) marks on it")
    }

    /// Where the picture is on the screen, zoomed and moved.
    private func place(_ picture: PlatformImage, in screen: CGSize) -> CGRect {
        let size = fitted(picture, screen)
        return CGRect(x: (screen.width - size.width) / 2 + offset.width, y: (screen.height - size.height) / 2 + offset.height, width: size.width, height: size.height)
    }

    private func fitted(_ picture: PlatformImage, _ screen: CGSize) -> CGSize {
        let fit = min(screen.width / max(picture.size.width, 1), screen.height / max(picture.size.height, 1)) * zoom
        return CGSize(width: picture.size.width * fit, height: picture.size.height * fit)
    }

    /// Not moved so far that the picture leaves the screen.
    private func kept(_ o: CGSize, _ picture: PlatformImage, _ screen: CGSize) -> CGSize {
        let size = fitted(picture, screen), x = max(0, (size.width - screen.width) / 2), y = max(0, (size.height - screen.height) / 2)
        return CGSize(width: min(max(o.width, -x), x), height: min(max(o.height, -y), y))
    }

    private func drag(_ r: CGRect, aspect: Double, screen: CGSize, picture: PlatformImage) -> some Gesture {
        func point(_ p: CGPoint) -> Markup.Point {
            Markup.Point(min(max((p.x - r.minX) / max(r.width, 1), 0), 1), min(max((p.y - r.minY) / max(r.height, 1), 0), 1))
        }
        return DragGesture(minimumDistance: 0)
            .onChanged { v in
                guard !pinching else { return }
                switch mode {
                case .move:
                    let from = offsetBefore ?? offset
                    offsetBefore = from
                    offset = kept(CGSize(width: from.width + v.translation.width, height: from.height + v.translation.height), picture, screen)
                case .erase:
                    if let hit = history.now.shape(at: point(v.location), aspect: aspect) { history.change { $0.shapes.removeAll { $0.id == hit } } }
                case .draw(.text): break
                case .draw(let tool):
                    var s = current ?? Markup.Shape(tool: tool, points: [point(v.startLocation)], color: color, width: width)
                    if tool == .pen || tool == .highlighter { s.points.append(point(v.location)) } else { s.points = [s.points[0], point(v.location)] }
                    current = s
                }
            }
            .onEnded { v in
                offsetBefore = nil
                defer { current = nil }
                guard !pinching else { return }
                if case .draw(.text) = mode {
                    words = ""
                    writingAt = point(v.location)
                } else if let current {
                    history.change { $0.add(current, aspect: aspect) }
                }
            }
    }

    private func write() {
        guard let at = writingAt else { return }
        let s = Markup.Shape(tool: .text, points: [at], color: color, width: width, text: words)
        history.change { $0.add(s, aspect: 1) }
        writingAt = nil
    }

    // MARK: Tools

    private var tools: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Markup.Tool.allCases, id: \.self) { t in tool(.draw(t), Self.name(t), Self.symbol(t)) }
                    tool(.erase, "Rub out", "eraser")
                    tool(.move, "Move the picture", "hand.draw")
                    Divider().frame(height: 24)
                    Button { zoomTo(zoom / 1.5) } label: { Image(systemName: "minus.magnifyingglass").frame(width: 34, height: 34) }
                        .accessibilityLabel("Zoom out").disabled(zoom <= 1)
                    Button { zoomTo(zoom * 1.5) } label: { Image(systemName: "plus.magnifyingglass").frame(width: 34, height: 34) }
                        .accessibilityLabel("Zoom in").disabled(zoom >= 10)
                }
                .padding(.horizontal)
            }
            HStack(spacing: 12) {
                ForEach(Self.colors, id: \.self) { c in
                    Button { color = c } label: {
                        Circle().fill(Color(hex: c)).frame(width: 26, height: 26)
                            .overlay(Circle().stroke(.secondary.opacity(0.5), lineWidth: 1))
                            .padding(3)
                            .overlay(Circle().stroke(c == color ? Color.accentColor : .clear, lineWidth: 2.5))
                    }
                    .accessibilityLabel(Self.colorNames[c] ?? "Colour")
                    .accessibilityAddTraits(c == color ? .isSelected : [])
                }
                Spacer(minLength: 0)
                Picker("Thickness", selection: $width) {
                    Text("Thin").tag(Self.widths[0])
                    Text("Medium").tag(Self.widths[1])
                    Text("Thick").tag(Self.widths[2])
                }
                .pickerStyle(.menu).labelsHidden()
            }
            .padding(.horizontal)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func tool(_ m: Mode, _ name: LocalizedStringKey, _ symbol: String) -> some View {
        Button { mode = m } label: {
            Image(systemName: symbol).frame(width: 38, height: 34)
                .background(mode == m ? Color.accentColor.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(mode == m ? .isSelected : [])
    }

    private func zoomTo(_ z: CGFloat) {
        let to = min(max(z, 1), 10)
        // About the middle of the screen; back at the start, back in the middle.
        offset = to == 1 ? .zero : CGSize(width: offset.width * to / zoom, height: offset.height * to / zoom)
        zoom = to
    }

    private static let colorNames: [String: LocalizedStringKey] = ["#dc2626": "Red", "#2563eb": "Blue", "#16a34a": "Green", "#f59e0b": "Orange", "#111827": "Black", "#ffffff": "White"]

    private static func name(_ t: Markup.Tool) -> LocalizedStringKey {
        switch t {
        case .pen: "Pen"
        case .highlighter: "Highlighter"
        case .arrow: "Arrow"
        case .line: "Line"
        case .rectangle: "Rectangle"
        case .ellipse: "Circle"
        case .text: "Text"
        }
    }

    private static func symbol(_ t: Markup.Tool) -> String {
        switch t {
        case .pen: "pencil.tip"
        case .highlighter: "highlighter"
        case .arrow: "arrow.up.right"
        case .line: "line.diagonal"
        case .rectangle: "rectangle"
        case .ellipse: "circle"
        case .text: "textformat"
        }
    }

    private func image(_ i: PlatformImage) -> Image {
        #if os(iOS)
        Image(uiImage: i)
        #else
        Image(nsImage: i)
        #endif
    }

    // MARK: Loading and saving

    @State private var shownPage = 0

    private func load() async {
        guard shownPage != page || picture == nil else { return }
        guard let data = store.original(for: target.id) else { loaded = true; return }
        let wanted = page
        let made = await Task.detached(priority: .userInitiated) { () -> (Data?, Int) in
            if let doc = PDFDocument(data: data), doc.pageCount > 0 {
                return (doc.page(at: wanted - 1).flatMap { Thumbnails.render($0, maxPixels: 3600) }.flatMap { Thumbnails.jpeg($0, quality: 0.95) }, doc.pageCount)
            }
            return (Thumbnails.jpeg(fromImageData: data, maxPixels: 3600), 1)
        }.value
        guard !Task.isCancelled else { return }
        picture = made.0.flatMap { PlatformImage(data: $0) }
        pages = made.1
        shownPage = wanted
        loaded = true
    }

    private func save() {
        guard !saving, let data = store.data(for: target.id) else { return }
        saving = true
        problem = nil
        let markup = history.now, marked = page, isPhoto = target.kind == .photo
        Task {
            let made = await Task.detached(priority: .userInitiated) { () -> (data: Data, thumbnail: Data?, checksum: String)? in
                let out: Data?
                if isPhoto { out = MarkupDrawing.photo(data, with: markup) }
                else if PDFDocument(data: data) != nil { out = MarkupDrawing.pdf(data, page: marked, with: markup) }
                else { out = MarkupDrawing.scan(data, with: markup) }
                guard let out, !out.isEmpty else { return nil }
                let small = isPhoto ? Thumbnails.jpeg(fromImageData: out, maxPixels: 480)
                    : PDFDocument(data: out)?.page(at: 0).flatMap { Thumbnails.render($0, maxPixels: 480) }.flatMap { Thumbnails.jpeg($0) }
                return (out, small, Checksum.sha256(out))
            }.value
            saving = false
            guard let made else { problem = String(localized: "The copy couldn't be made."); return }
            let name: String
            if isPhoto, let m = store.archive.media[target.id] {
                let copy = store.archive.markedUp(m, fileSize: made.data.count, checksum: made.checksum)
                store.saveBlob(id: copy.id, data: made.data, thumbnail: made.thumbnail)
                store.change { $0.media[copy.id] = copy }
                name = copy.fileName
            } else if let f = store.archive.files[target.id] {
                let copy = store.archive.markedUp(f, fileSize: made.data.count, checksum: made.checksum)
                store.saveBlob(id: copy.id, data: made.data, thumbnail: made.thumbnail)
                store.change { $0.files[copy.id] = copy }
                name = copy.fileName
            } else { return }
            saved(name)
            dismiss()
        }
    }
}

/// "Mark up" and the copies already made, on a photo's, a file's and a drawing's page.
struct MarkupSection: View {
    @Environment(Store.self) private var store
    @Environment(ProStore.self) private var pro
    let target: MarkupTarget
    @State private var marking = false
    @State private var saved: String?

    var body: some View {
        Section {
            Button { marking = true } label: { Label("Mark up a copy", systemImage: Pro.Feature.markup.symbol) }
                .sheet(isPresented: $marking) {
                    if pro.isPro { MarkupView(target: target) { saved = $0 } } else { PaywallView(reason: .markup) }
                }
            if let saved { Text("Saved as \(saved)").font(.caption).foregroundStyle(.secondary) }
            ForEach(store.archive.markedUpPhotos(of: target.id)) { m in
                NavigationLink(value: MediaLink(id: m.id)) {
                    HStack(spacing: 12) {
                        StoredThumb(id: m.id, symbol: "photo").scaledSquare(44).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading) {
                            Text(m.fileName).lineLimit(1)
                            Text(Format.dateTime(m.importedAt)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            ForEach(store.archive.markedUpFiles(of: target.id)) { f in NavigationLink(value: FileLink(id: f.id)) { FileRow(file: f) } }
        } header: {
            Text("Markup")
        }
    }
}

/// Somewhere to sign with a finger, Apple Pencil or the mouse (0.14).
struct SignaturePad: View {
    @Binding var signature: Markup?
    @State private var current: Markup.Shape?
    /// Three times as wide as it's tall, on screen and on the report.
    static let aspect = 3.0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { g in
                Canvas { c, size in
                    var all = signature ?? Markup()
                    if let current { all.shapes.append(current) }
                    c.withCGContext { MarkupDrawing.draw(all, in: $0, size: size) }
                }
                .contentShape(Rectangle())
                // At once, so signing isn't taken for scrolling.
                .highPriorityGesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        func point(_ p: CGPoint) -> Markup.Point { Markup.Point(min(max(p.x / g.size.width, 0), 1), min(max(p.y / g.size.height, 0), 1)) }
                        var s = current ?? Markup.Shape(tool: .pen, points: [point(v.startLocation)], color: "#111827", width: 0.007)
                        s.points.append(point(v.location))
                        current = s
                    }
                    .onEnded { _ in
                        if let current {
                            var next = signature ?? Markup()
                            next.add(current, aspect: Self.aspect)
                            signature = next
                        }
                        current = nil
                    })
            }
            .aspectRatio(Self.aspect, contentMode: .fit)
            .frame(maxWidth: 480)
            .background(.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.secondary.opacity(0.4)))
            .accessibilityLabel(signature == nil ? "Signature, not signed" : "Signature, signed")
            if signature != nil { Button("Clear") { signature = nil }.buttonStyle(.borderless) }
        }
    }
}
