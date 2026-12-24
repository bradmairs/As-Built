import AsBuiltCore
import PDFKit
import SwiftUI

/// On a drawing's page: its pins, and the way to them on the sheet (0.11).
struct PinsSection: View {
    @Environment(Store.self) private var store
    let drawingID: ID
    @State private var opened: OpenPins?

    private struct OpenPins: Identifiable { let id: ID; let pin: ID? }

    var body: some View {
        let pins = store.archive.pins(on: drawingID)
        Section {
            ForEach(Array(pins.enumerated()), id: \.element.id) { n, pin in
                Button { opened = OpenPins(id: drawingID, pin: pin.id) } label: {
                    HStack(spacing: 12) {
                        PinMark(number: n + 1, resolved: pin.resolved)
                        VStack(alignment: .leading) {
                            Text(pin.text ?? "Photo").lineLimit(2)
                            Text("Page \(pin.page)" + (pin.resolved ? " · Resolved" : "")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let m = pin.mediaID.flatMap({ store.archive.media[$0] }), m.deletedAt == nil { MediaThumb(item: m).scaledSquare(40) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Button { opened = OpenPins(id: drawingID, pin: nil) } label: { Label(pins.isEmpty ? "Pin a note to the drawing" : "See them on the drawing", systemImage: "mappin.and.ellipse") }
                .sheet(item: $opened) { PinsView(drawingID: $0.id, focus: $0.pin) }
        } header: {
            Text(pins.isEmpty ? "Pins" : "Pins (\(pins.count))")
        } footer: {
            Text("Notes and photos pinned to a spot on the sheet. The drawing itself isn't changed.")
        }
    }
}

struct PinMark: View {
    let number: Int
    let resolved: Bool
    var body: some View {
        Text("\(number)")
            .font(.caption.bold()).monospacedDigit().foregroundStyle(.white)
            .frame(minWidth: 26, minHeight: 26)
            .background(resolved ? Color.green : Color.red, in: Circle())
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(radius: 1.5)
            .accessibilityLabel("Pin \(number)" + (resolved ? ", resolved" : ""))
    }
}

/// The sheet with its pins on it. Turn on "Add a pin" and tap where it goes.
struct PinsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let drawingID: ID
    /// A pin to show first.
    var focus: ID?
    @State private var page = 1
    @State private var pages = 0
    @State private var picture: PlatformImage?
    @State private var loaded = false
    @State private var adding = false
    @State private var zoom: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1
    @State private var editing: DrawingPin?

    private var fileID: ID? { store.archive.drawings[drawingID]?.fileID }

    var body: some View {
        NavigationStack {
            Group {
                if let picture {
                    sheet(picture)
                } else if loaded {
                    EmptyState(title: "No sheet to show", symbol: "doc.richtext",
                               message: fileID == nil ? "This drawing has no file. Add one to pin notes to it." : "The file isn't on this device yet, or it isn't a PDF or a picture.")
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(store.archive.drawings[drawingID].map(\.displayName) ?? "Pins")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItemGroup(placement: .primaryAction) {
                    if pages > 1 {
                        Button { page -= 1 } label: { Label("Previous page", systemImage: "chevron.left") }.disabled(page <= 1)
                        Text("\(page) of \(pages)").font(.caption).monospacedDigit()
                        Button { page += 1 } label: { Label("Next page", systemImage: "chevron.right") }.disabled(page >= pages)
                    }
                    Button { zoom = max(1, zoom / 1.5) } label: { Label("Zoom out", systemImage: "minus.magnifyingglass") }.disabled(zoom <= 1)
                    Button { zoom = min(8, zoom * 1.5) } label: { Label("Zoom in", systemImage: "plus.magnifyingglass") }.disabled(zoom >= 8)
                    Toggle(isOn: $adding) { Label("Add a pin", systemImage: "mappin.and.ellipse") }.disabled(picture == nil)
                }
            }
            .overlay(alignment: .bottom) {
                if adding {
                    Text("Tap where the pin goes").font(.callout.weight(.medium)).padding(.horizontal, 14).padding(.vertical, 9)
                        .background(.thinMaterial, in: Capsule()).padding(.bottom, 20)
                }
            }
        }
        .onAppear {
            guard let focus, let pin = store.archive.pins[focus] else { return }
            page = pin.page
            editing = pin
        }
        .task(id: "\(page)-\(store.blobRevision)") { await load() }
        .sheet(item: $editing) { PinEditor(pin: $0) }
        #if os(macOS)
        .frame(minWidth: 900, idealWidth: 1200, minHeight: 680, idealHeight: 820)
        #endif
    }

    private func sheet(_ picture: PlatformImage) -> some View {
        GeometryReader { g in
            let fit = min(g.size.width / max(picture.size.width, 1), g.size.height / max(picture.size.height, 1))
            let scale = fit * min(max(zoom * pinch, 1), 8)
            let size = CGSize(width: picture.size.width * scale, height: picture.size.height * scale)
            ScrollView([.horizontal, .vertical]) {
                ZStack(alignment: .topLeading) {
                    image(picture).resizable()
                        .contentShape(Rectangle())
                        .onTapGesture { spot in
                            guard adding, size.width > 0, size.height > 0 else { return }
                            adding = false
                            editing = DrawingPin(drawingID: drawingID, page: page, x: min(max(spot.x / size.width, 0), 1), y: min(max(spot.y / size.height, 0), 1))
                        }
                    ForEach(Array(store.archive.pins(on: drawingID).enumerated()), id: \.element.id) { n, pin in
                        if pin.page == page {
                            Button { editing = pin } label: { PinMark(number: n + 1, resolved: pin.resolved) }
                                .buttonStyle(.plain)
                                .position(x: pin.x * size.width, y: pin.y * size.height)
                        }
                    }
                }
                .frame(width: size.width, height: size.height)
                .frame(minWidth: g.size.width, minHeight: g.size.height)
            }
            .simultaneousGesture(MagnifyGesture().updating($pinch) { v, s, _ in s = v.magnification }
                .onEnded { zoom = min(max(zoom * $0.magnification, 1), 8) })
        }
    }

    private func image(_ i: PlatformImage) -> Image {
        #if os(iOS)
        Image(uiImage: i)
        #else
        Image(nsImage: i)
        #endif
    }

    @State private var shownPage = 0

    private func load() async {
        guard shownPage != page || picture == nil else { return }
        guard let fileID, let data = store.original(for: fileID) else { loaded = true; return }
        let wanted = page
        let made = await Task.detached(priority: .userInitiated) { () -> (PlatformImage?, Int) in
            guard let doc = PDFDocument(data: data) else { return (PlatformImage(data: data), 1) }
            guard let p = doc.page(at: wanted - 1) else { return (nil, doc.pageCount) }
            // As it's seen, turned if the page is, so a pin is in the same place in the Engineering Archive.
            var size = p.bounds(for: .mediaBox).size
            if p.rotation % 180 != 0 { size = CGSize(width: size.height, height: size.width) }
            let scale = 3000 / max(size.width, size.height, 1)
            return (p.thumbnail(of: CGSize(width: size.width * scale, height: size.height * scale), for: .mediaBox), doc.pageCount)
        }.value
        guard !Task.isCancelled else { return }
        (picture, pages) = made
        shownPage = wanted
        loaded = true
    }
}

/// A pin's note, photo and whether it's dealt with.
private struct PinEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("inspectorName") private var name = ""
    @State var pin: DrawingPin
    @State private var choosing = false
    @State private var viewing: ViewerRequest?
    @State private var confirmingDelete = false

    var body: some View {
        let isNew = store.archive.pins[pin.id] == nil
        NavigationStack {
            GlassForm {
                Section("Note") { TextField("What's here", text: Binding(optional: $pin.text), axis: .vertical).lineLimit(3...) }
                Section("Photo") {
                    if let m = pin.mediaID.flatMap({ store.archive.media[$0] }), m.deletedAt == nil {
                        Button { viewing = ViewerRequest(.media(m.id)) } label: {
                            HStack { MediaThumb(item: m).scaledSquare(72); Text(m.caption ?? m.fileName).lineLimit(2) }
                        }
                        .buttonStyle(.plain)
                        .viewer($viewing)
                        Button("Take the photo off", role: .destructive) { pin.mediaID = nil }
                    }
                    Button { choosing = true } label: { Label(pin.mediaID == nil ? "Choose a photo" : "Choose another", systemImage: "photo") }
                        .sheet(isPresented: $choosing) { PinPhotoPicker(drawingID: pin.drawingID) { pin.mediaID = $0 } }
                }
                Section { Toggle("Resolved", isOn: $pin.resolved) }
                if !isNew {
                    Section {
                        if let who = pin.createdBy { LabeledContent("Added by", value: who) }
                        LabeledContent("Added", value: Format.dateTime(pin.createdAt))
                        Button("Delete this pin", role: .destructive) { confirmingDelete = true }
                            .confirmationDialog("Delete this pin?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) { store.change { $0.pins[pin.id] = nil }; dismiss() }
                            } message: { Text("This can't be undone. Its photo stays in the archive.") }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isNew ? "New pin" : "Pin")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var p = pin
                        if isNew { p.createdAt = Date(); p.createdBy = name.isEmpty ? nil : name }
                        store.change { $0.save(p) }
                        dismiss()
                    }
                    .disabled(!store.archive.canSave(pin))
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 460)
        #endif
    }
}

/// Photos for a pin: those of the assets the drawing is about first, then the rest, newest first.
private struct PinPhotoPicker: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var gridScale: CGFloat = 1
    let drawingID: ID
    let pick: (ID) -> Void

    var body: some View {
        let about = Set(store.archive.drawings[drawingID]?.assetIDs ?? [])
        let all = store.archive.liveMedia
        let mine = all.filter { $0.assetID.map(about.contains) ?? false }
        let rest = all.filter { !($0.assetID.map(about.contains) ?? false) }
        NavigationStack {
            ScrollView {
                if all.isEmpty { EmptyState(title: "No photos yet", symbol: "photo", message: "Add photos to the archive first.") }
                LazyVGrid(columns: ScaledGrid.columns(100, scale: gridScale, spacing: 8), spacing: 8) {
                    ForEach(Array((mine + rest).prefix(300))) { m in
                        Button { pick(m.id); dismiss() } label: { MediaThumb(item: m).scaledSquare(100) }
                            .buttonStyle(.plain).accessibilityLabel(m.caption ?? m.fileName)
                    }
                }
                .padding()
            }
            .navigationTitle("Choose a photo")
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 520)
        #endif
    }
}
