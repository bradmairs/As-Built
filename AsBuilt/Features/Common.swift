import AsBuiltCore
import SwiftUI
import PDFKit
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
typealias PlatformImage = UIImage
#else
import AppKit
typealias PlatformImage = NSImage
#endif

/// SwiftUI has a `FileDocument` protocol too; in this app the name means the archive's file record.
typealias FileDocument = AsBuiltCore.FileDocument

extension Image {
    init?(data: Data?) {
        guard let data, let image = PlatformImage(data: data) else { return nil }
        #if os(iOS)
        self.init(uiImage: image)
        #else
        self.init(nsImage: image)
        #endif
    }
}

extension View {
    @ViewBuilder func inlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

extension Color {
    init(hex: String?, fallback: Color = .accentColor) {
        if let c = Format.rgb(hex: hex) { self.init(red: c.r, green: c.g, blue: c.b) } else { self = fallback }
    }
}

struct InfoRow: View {
    let label: String
    let value: String?
    init(_ label: String, _ value: String?) { self.label = label; self.value = value }
    var body: some View {
        if let value, !value.isEmpty {
            LabeledContent(label) { Text(value).textSelection(.enabled).multilineTextAlignment(.trailing) }
        }
    }
}

/// A stored thumbnail (or a symbol while there is none, such as before iCloud brings the bytes down).
struct StoredThumb: View {
    @Environment(Store.self) private var store
    let id: ID
    var symbol = "photo"

    var body: some View {
        let _ = store.blobRevision
        Rectangle().fill(.quaternary)
            .overlay {
                if let image = Image(data: store.thumbnail(for: id)) {
                    image.resizable().scaledToFill()
                } else {
                    Image(systemName: symbol).font(.title2).foregroundStyle(.secondary)
                }
            }
        .clipped()
    }
}

/// Thumbnail for a photo/video, with a play badge on videos.
struct MediaThumb: View {
    let item: MediaItem
    var body: some View {
        StoredThumb(id: item.id, symbol: item.kind == .video ? "video" : "photo")
            .overlay(alignment: .bottomLeading) {
                if item.kind == .video {
                    Image(systemName: "play.circle.fill").font(.title3).foregroundStyle(.white).shadow(radius: 2).padding(6)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(item.kind == .video ? "Video" : "Photo") \(item.fileName)"))
            .accessibilityValue(Text([item.capturedAt.map { Format.day($0) }, item.needsReview ? "to review" : nil]
                .compactMap { $0 }.joined(separator: ", ")))
    }
}

/// A photo or video as the web app's gallery shows it: a card with the picture, badges for what's worth knowing, and its
/// name, date and asset underneath.
struct MediaCard: View {
    @Environment(Store.self) private var store
    let item: MediaItem
    /// Off in the review list, where everything is waiting for review.
    var showsReview = true
    /// Whether it's ticked while selecting; nil when not selecting.
    var selected: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MediaThumb(item: item)
                .aspectRatio(1, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    if showsReview && item.needsReview { MediaBadge(text: "Review", color: .orange).padding(6) }
                }
                .overlay(alignment: .bottomTrailing) {
                    if item.hasLocation { MediaBadge(symbol: "location.fill", color: .teal).padding(6) }
                }
                .overlay(alignment: .topTrailing) {
                    if let selected {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.title2).foregroundStyle(.white, Color.brandFill).shadow(radius: 2).padding(6)
                    }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text((item.fileName as NSString).deletingPathExtension).font(.caption.weight(.medium)).lineLimit(1)
                Text(store.archive.asset(item.assetID)?.name ?? item.placeName ?? "Not on an asset")
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                Text(Format.day(item.date)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.horizontal, 9).padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background { GlassRow() }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.brand.opacity(selected == true ? 1 : 0.16), lineWidth: selected == true ? 2.5 : 1)
        }
        .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected == true ? .isSelected : [])
    }
}

/// A small filled badge on a picture.
struct MediaBadge: View {
    var text: String?
    var symbol: String?
    let color: Color
    var body: some View {
        HStack(spacing: 3) {
            if let symbol { Image(systemName: symbol) }
            if let text { Text(text) }
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(color.opacity(0.92), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct TypeBadge: View {
    let type: AssetType?
    var body: some View {
        if let type {
            Label(type.label, glyph: type.glyph)
                .font(.caption)
                .foregroundStyle(Color(hex: type.color))
        }
    }
}

struct AssetRow: View {
    @Environment(\.dynamicTypeSize) private var size
    @Environment(Store.self) private var store
    let asset: Asset
    /// What's filed on it, where the list worked that out.
    var counts: AssetCounts?
    var body: some View {
        let type = store.archive.type(of: asset)
        let due = store.archive.inspectionDue(for: asset)
        HStack(spacing: 12) {
            IconTile(symbol: type?.glyph ?? TypeSymbol.fallback, color: type?.color.map { Color(hex: $0) } ?? .slate, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(asset.name).fontWeight(.medium)
                RowStack(spacing: 7) {
                    if let type { TypePill(type: type) }
                    if let detail = counts?.summary ?? asset.address {
                        Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(size.isAccessibilitySize ? 3 : 1)
                    }
                }
            }
            Spacer(minLength: 4)
            if let due, due.overdue {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red).help("Inspection overdue")
            }
        }
        .padding(.vertical, 2)
        .recordContextMenu(RecordLink(.asset, asset.id))
    }
}

/// The top of an asset's page: its type's colour washed behind a large tile, its name and where it sits, and chips for
/// what's on it and when it's next due.
struct AssetHero: View {
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    let asset: Asset
    let photos: Int
    let drawings: Int
    let files: Int

    var body: some View {
        let type = store.archive.type(of: asset)
        let tint = type?.color.map { Color(hex: $0) } ?? Color.brand
        let due = store.archive.inspectionDue(for: asset)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                IconTile(symbol: type?.glyph ?? TypeSymbol.fallback, color: tint, size: 58)
                    .shadow(color: tint.opacity(0.35), radius: 10, y: 4)
                VStack(alignment: .leading, spacing: 3) {
                    Text(type?.label.uppercased() ?? "ASSET").font(.caption.weight(.semibold)).foregroundStyle(tint).tracking(0.6)
                    Text(asset.name).font(.title2.weight(.bold)).foregroundStyle(.primary)
                    let path = store.archive.path(of: asset.id)
                    if path != asset.name {
                        Text(path).font(.subheadline).foregroundStyle(.primary).opacity(0.6).lineLimit(1)
                    } else if let address = asset.address {
                        Text(address).font(.subheadline).foregroundStyle(.primary).opacity(0.6).lineLimit(1)
                    }
                }
            }
            FlowLayout(spacing: 8) {
                Chip(text: "\(photos) photo\(photos == 1 ? "" : "s")", symbol: "photo.on.rectangle", tone: .info)
                Chip(text: "\(drawings) drawing\(drawings == 1 ? "" : "s")", symbol: "doc.richtext", tone: .info)
                Chip(text: "\(files) file\(files == 1 ? "" : "s")", symbol: "folder", tone: .info)
                if let due {
                    if due.overdue {
                        Chip(text: "Inspection overdue", symbol: "exclamationmark.circle", tone: .bad)
                    } else {
                        let days = due.daysLeft(from: Date())
                        Chip(text: days <= 14 ? "Inspection in \(days) days" : "Next inspection \(Format.day(due.dueAt))",
                             symbol: "calendar", tone: days <= 14 ? .warn : .good)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                Rectangle().fill(.regularMaterial)
                LinearGradient(colors: [tint.opacity(scheme == .dark ? 0.35 : 0.22), tint.opacity(0.02)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(tint.opacity(scheme == .dark ? 0.25 : 0.15)).frame(width: 220).blur(radius: 40)
                    .offset(x: 160, y: -70)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(tint.opacity(0.25), lineWidth: 1) }
    }
}

/// A searchable picker of assets, for filing photos, files and drawings.
struct AssetPickerSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let current: ID?
    var allowNone = true
    let onPick: (ID?) -> Void
    @State private var query = ""

    private var filtered: [Asset] {
        let all = store.archive.liveAssets
        guard !query.isEmpty else { return all }
        return all.filter { Search.matches(Search.words(query), in: [$0.name, $0.address, store.archive.type(of: $0)?.label]) }
    }

    var body: some View {
        NavigationStack {
            GlassList {
                if allowNone { Button("No asset") { onPick(nil); dismiss() } }
                ForEach(filtered) { asset in
                    Button {
                        onPick(asset.id); dismiss()
                    } label: {
                        HStack {
                            AssetRow(asset: asset).foregroundStyle(.primary)
                            Spacer()
                            if asset.id == current { Image(systemName: "checkmark") }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .searchable(text: $query)
            .navigationTitle("Choose asset")
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 480)
        #endif
    }
}

/// A stored file's actions: view it full screen, download the original, open it in another app (Mac), share it.
struct OpenFileButton: View {
    @Environment(Store.self) private var store
    let id: ID
    let name: String
    @State private var url: URL?
    @State private var viewing: ViewerRequest?
    @State private var exporting = false

    var body: some View {
        // Each child of a Group is its own Form row, so the loader and the presentations go on one row only:
        // put on the Group, every row would present at once.
        if let url {
            Button { viewing = ViewerRequest(.file(id)) } label: { Label("View full screen", systemImage: "arrow.up.left.and.arrow.down.right") }
                .viewer($viewing)
                .fileExporter(isPresented: $exporting, document: exporting ? store.data(for: id).map {
                    BytesDocument(data: $0, name: name, type: type)
                } : nil, contentType: type, defaultFilename: name) { _ in }
            Button { exporting = true } label: { Label("Download", systemImage: "arrow.down.circle") }
            #if os(macOS)
            Button { NSWorkspace.shared.open(url) } label: { Label("Open in another app", systemImage: "arrow.up.forward.app") }
            #endif
            ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
        } else {
            Label("Waiting for iCloud…", systemImage: "icloud.and.arrow.down").foregroundStyle(.secondary)
                .task(id: "\(id)-\(store.blobRevision)") { url = store.fileURL(for: id, name: name) }
        }
    }

    private var type: UTType { UTType(filenameExtension: (name as NSString).pathExtension) ?? .data }
}

/// A stored preview (thumbnail) that opens the full-screen viewer when tapped.
struct ViewablePreview: View {
    let id: ID
    var symbol = "doc"
    var item: ViewerItem? = nil
    var items: [ViewerItem] = []
    @State private var viewing: ViewerRequest?

    @Environment(Store.self) private var store
    @State private var sharp: PlatformImage?

    var body: some View {
        let me = item ?? .file(id)
        Button { viewing = ViewerRequest(items, start: me) } label: {
            Group {
                if let sharp {
                    Rectangle().fill(.white).overlay { platformImage(sharp).resizable().scaledToFit() }
                } else {
                    StoredThumb(id: id, symbol: symbol)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.caption.bold()).padding(7).liquidGlass(in: Circle(), interactive: false, otherwise: Rectangle().fill(.ultraThinMaterial)).padding(8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .viewer($viewing)
        .task(id: "\(id)-\(store.blobRevision)") {
            guard sharp == nil, let data = store.data(for: id) else { return }
            sharp = await Task.detached(priority: .userInitiated) { () -> PlatformImage? in
                if let page = PDFDocument(data: data)?.page(at: 0), let cg = Thumbnails.render(page, maxPixels: 2000) {
                    #if os(iOS)
                    return UIImage(cgImage: cg)
                    #else
                    return NSImage(cgImage: cg, size: .zero)
                    #endif
                }
                return PlatformImage(data: data)
            }.value
        }
    }

    private func platformImage(_ i: PlatformImage) -> Image {
        #if os(iOS)
        Image(uiImage: i)
        #else
        Image(nsImage: i)
        #endif
    }
}

struct EmptyState: View {
    let title: String
    let symbol: String
    let message: String
    var body: some View {
        ContentUnavailableView(title, systemImage: symbol, description: Text(message))
    }
}

/// A square that grows with Dynamic Type (0.4), for the thumbnails in rows: 44 points at the default size.
struct ScaledSquare: ViewModifier {
    @ScaledMetric private var side: CGFloat
    init(_ side: CGFloat) { _side = ScaledMetric(wrappedValue: side, relativeTo: .body) }
    func body(content: Content) -> some View { content.frame(width: side, height: side) }
}

/// A grid's cells, at least `minimum` points wide at the default text size and wider at larger ones.
struct ScaledGrid {
    static func columns(_ minimum: CGFloat, scale: CGFloat, spacing: CGFloat = 4) -> [GridItem] {
        [GridItem(.adaptive(minimum: minimum * scale), spacing: spacing)]
    }
}

extension View {
    func scaledSquare(_ side: CGFloat) -> some View { modifier(ScaledSquare(side)) }
}

/// Photos in a grid inside a list (0.17). Buttons, not links: a list row follows every link in it on one tap, so all
/// the photos opened on top of each other. The list itself needs `.opensPhotos`.
struct MediaGrid<Items: RandomAccessCollection>: View where Items.Element == MediaItem {
    /// 1 at the default text size, more at larger sizes: grid cells grow with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    let items: Items
    @Binding var opened: OpenedPhoto?

    init(_ items: Items, opened: Binding<OpenedPhoto?>) { self.items = items; _opened = opened }

    var body: some View {
        LazyVGrid(columns: ScaledGrid.columns(130, scale: scale, spacing: 10), spacing: 10) {
            ForEach(items) { m in
                Button { opened = OpenedPhoto(id: m.id) } label: { MediaCard(item: m).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
            }
        }
    }
}

/// The photo tapped in a `MediaGrid`.
struct OpenedPhoto: Hashable { let id: ID }

extension View {
    /// Shows the photo tapped in a `MediaGrid`, one step from here. Goes on the list, not in its rows.
    func opensPhotos(_ opened: Binding<OpenedPhoto?>) -> some View {
        navigationDestination(item: opened) { MediaDetailView(id: $0.id) }
    }
}
