import AsBuiltCore
import SwiftUI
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
        ZStack {
            Rectangle().fill(.quaternary)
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

struct TypeBadge: View {
    let type: AssetType?
    var body: some View {
        if let type {
            Label(type.label, systemImage: type.symbol ?? "circle.fill")
                .font(.caption)
                .foregroundStyle(Color(hex: type.color))
        }
    }
}

struct AssetRow: View {
    @Environment(Store.self) private var store
    let asset: Asset
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: store.archive.type(of: asset)?.symbol ?? "building.2")
                .foregroundStyle(Color(hex: store.archive.type(of: asset)?.color))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(asset.name)
                Text([store.archive.type(of: asset)?.label, asset.address].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .recordContextMenu(RecordLink(.asset, asset.id))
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
            List {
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

/// Opens a stored file in Quick Look (iOS) or the default app (macOS), or shares it.
struct OpenFileButton: View {
    @Environment(Store.self) private var store
    let id: ID
    let name: String
    @State private var url: URL?

    var body: some View {
        Group {
            if let url {
                #if os(macOS)
                Button { NSWorkspace.shared.open(url) } label: { Label("Open", systemImage: "arrow.up.forward.app") }
                #endif
                ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
            } else {
                Label("Waiting for iCloud…", systemImage: "icloud.and.arrow.down").foregroundStyle(.secondary)
            }
        }
        .task(id: id) { url = store.fileURL(for: id, name: name) }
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
