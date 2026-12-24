import AsBuiltCore
import CoreGraphics
import ImageIO
import PDFKit
import SwiftUI

/// Two revisions of a drawing over each other (Pro, 0.13), with what changed in colour. Flicking between the older and
/// the newer keeps the zoom, so a small change shows as it moves.
struct CompareRevisionsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let drawingID: ID
    @State private var otherID: ID?
    @State private var showing = Layer.changes
    @State private var made: Made?
    @State private var problem: String?

    private enum Layer: Hashable { case changes, older, newer }

    private struct Made: @unchecked Sendable {
        let changes: PlatformImage, older: PlatformImage, newer: PlatformImage
        let areas: Int
        let sameShape: Bool
    }

    var body: some View {
        let drawing = store.archive.drawings[drawingID]
        let others = drawing.map { store.archive.revisions(of: $0).filter { $0.fileID != nil } } ?? []
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Show", selection: $showing) {
                    Text("Changes").tag(Layer.changes)
                    Text("Older").tag(Layer.older)
                    Text("Newer").tag(Layer.newer)
                }
                .pickerStyle(.segmented).labelsHidden()
                if others.count > 1 {
                    Picker("Compare with", selection: $otherID) {
                        ForEach(others) { d in Text(Self.name(d)).tag(ID?.some(d.id)) }
                    }
                }
                Group {
                    if let made {
                        ZoomableImage(image: showing == .changes ? made.changes : showing == .older ? made.older : made.newer, onTap: {})
                            .background(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .accessibilityElement()
                            .accessibilityLabel(summary(made))
                    } else if let problem {
                        EmptyState(title: "Can't compare these", symbol: "doc.richtext", message: problem)
                    } else {
                        ProgressView("Comparing…")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let made {
                    VStack(spacing: 4) {
                        Text(summary(made)).font(.headline)
                        HStack(spacing: 16) {
                            key("Added", Color(red: 29 / 255, green: 100 / 255, blue: 235 / 255))
                            key("Taken away", Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255))
                        }
                        if !made.sameShape {
                            Text("These sheets aren't the same shape, so one is stretched to fit and more may show as changed.")
                                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                    }
                }
            }
            .padding()
            .navigationTitle(title(drawing, others))
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task(id: "\(otherID ?? "")-\(store.blobRevision)") {
                guard let other = otherID else { otherID = others.first?.id; return }
                await compare(drawing, others.first { $0.id == other })
            }
            .onChange(of: otherID) { _, _ in made = nil; problem = nil }
        }
        #if os(macOS)
        .frame(minWidth: 860, minHeight: 680)
        #endif
    }

    private static func name(_ d: Drawing) -> String { d.revision.map { "Rev \($0)" } ?? d.title }

    /// The older first.
    private func inOrder(_ a: Drawing, _ b: Drawing) -> (older: Drawing, newer: Drawing) {
        Revision.order(a.revision, b.revision) == .orderedDescending ? (b, a) : (a, b)
    }

    private func title(_ drawing: Drawing?, _ others: [Drawing]) -> String {
        guard let drawing, let other = others.first(where: { $0.id == otherID }) else { return String(localized: "Compare revisions") }
        let pair = inOrder(drawing, other)
        return "\(Self.name(pair.older)) → \(Self.name(pair.newer))"
    }

    private func summary(_ made: Made) -> String {
        switch made.areas {
        case 0: String(localized: "No changes found")
        case 1: String(localized: "1 changed area")
        default: String(localized: "\(made.areas) changed areas")
        }
    }

    private func key(_ title: LocalizedStringKey, _ color: Color) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 14, height: 14)
            Text(title).font(.caption)
        }
    }

    private func compare(_ drawing: Drawing?, _ other: Drawing?) async {
        guard made == nil, let drawing, let other else { return }
        let pair = inOrder(drawing, other)
        guard let oldID = pair.older.fileID, let newID = pair.newer.fileID,
              let old = store.original(for: oldID), let new = store.original(for: newID) else {
            problem = String(localized: "One of the sheets isn't on this device yet. It opens here when it arrives.")
            return
        }
        let result = await Task.detached(priority: .userInitiated) { () -> Made? in
            guard let a = Sheet(old), let b = Sheet(new) else { return nil }
            let scale = 2400 / max(b.size.width, b.size.height)
            let w = max(1, Int(b.size.width * scale)), h = max(1, Int(b.size.height * scale))
            guard let ga = a.grey(w, h), let gb = b.grey(w, h), let c = RevisionCompare(old: ga, new: gb, width: w, height: h),
                  let changes = Self.image(c.pixels, w, h, 4), let older = Self.image(ga, w, h, 1), let newer = Self.image(gb, w, h, 1) else { return nil }
            let shapes = (a.size.width / a.size.height) / (b.size.width / b.size.height)
            return Made(changes: changes, older: older, newer: newer, areas: c.areas.count, sameShape: abs(shapes - 1) < 0.02)
        }.value
        guard !Task.isCancelled else { return }
        made = result
        problem = result == nil ? String(localized: "One of the sheets isn't a PDF or a picture.") : nil
    }

    /// A drawing's first page, or a picture of one.
    private struct Sheet {
        let size: CGSize
        private let page: PDFPage?
        private let picture: CGImage?

        init?(_ data: Data) {
            if let p = PDFDocument(data: data)?.page(at: 0), let s = Thumbnails.pageSize(p) {
                page = p; picture = nil; size = s
            } else if let source = CGImageSourceCreateWithData(data as CFData, nil), let i = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                page = nil; picture = i; size = CGSize(width: i.width, height: i.height)
            } else { return nil }
        }

        func grey(_ w: Int, _ h: Int) -> [UInt8]? {
            guard let image = picture ?? page.flatMap({ Thumbnails.render($0, width: w, height: h) }) else { return nil }
            var bytes = [UInt8](repeating: 255, count: w * h)
            let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
                guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
                ctx.setFillColor(gray: 1, alpha: 1)
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
                ctx.interpolationQuality = .high
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
                return true
            }
            return drawn ? bytes : nil
        }
    }

    private nonisolated static func image(_ bytes: [UInt8], _ w: Int, _ h: Int, _ each: Int) -> PlatformImage? {
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8 * each, bytesPerRow: w * each,
                               space: each == 1 ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: each == 1 ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        #if os(macOS)
        return NSImage(cgImage: cg, size: CGSize(width: w, height: h))
        #else
        return UIImage(cgImage: cg)
        #endif
    }
}
