import AsBuiltCore
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import PDFKit

/// Lays out an asset dossier (Pro) as an A4 PDF: a cover with the details, inspection and notes; the parts; a register
/// of drawings and files; the photos, six to a page with their captions; then the current drawings themselves.
/// CoreGraphics and CoreText only, so iPhone, iPad and Mac make the same document.
enum DossierPDF {
    static let page = CGSize(width: 595, height: 842)
    private static let margin: CGFloat = 48
    private static let brand = CGColor(red: 0.04, green: 0.52, blue: 0.78, alpha: 1)
    private static let ink = CGColor(gray: 0.12, alpha: 1)
    private static let muted = CGColor(gray: 0.45, alpha: 1)
    private static let rule = CGColor(gray: 0.85, alpha: 1)

    /// The file name a dossier saves as.
    static func fileName(_ d: Dossier) -> String {
        let day = d.generatedAt.formatted(.iso8601.year().month().day())
        return "\(d.title) dossier \(day).pdf".replacingOccurrences(of: "/", with: "-")
    }

    /// Builds the PDF. `data` returns a stored blob (photo or file bytes) by ID. Runs off the main thread.
    static func render(_ d: Dossier, data: (ID) -> Data?) -> Data {
        let out = NSMutableData()
        var box = CGRect(origin: .zero, size: page)
        guard let consumer = CGDataConsumer(data: out), let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        let w = Writer(ctx: ctx, title: d.title)

        // Cover: the asset, its details, the inspection and the notes.
        w.newPage()
        w.text("ASSET DOSSIER", size: 9, bold: true, color: brand)
        w.gap(6)
        w.text(d.title, size: 26, bold: true)
        if d.path != d.title { w.text(d.path, size: 11, color: muted) }
        w.gap(4)
        w.text("Made \(d.generatedAt.formatted(date: .long, time: .shortened)) with As-Built", size: 9, color: muted)
        w.gap(18)
        w.table(d.details.map { ($0.label, $0.value) })
        if let i = d.inspection {
            w.heading("Inspection")
            w.table([
                ("Last inspected", i.lastInspectedAt.map { $0.formatted(date: .long, time: .omitted) } ?? "Never"),
                ("Next due", i.dueAt.formatted(date: .long, time: .omitted) + (i.overdue ? "  (OVERDUE)" : "")),
            ])
        }
        if let notes = d.notes {
            w.heading("Notes")
            w.paragraph(notes)
        }
        if !d.noteLinks.isEmpty {
            w.heading("Linked notes")
            for n in d.noteLinks { w.paragraph("• " + (n.label.isEmpty ? n.url : "\(n.label): \(n.url)"), size: 10) }
        }
        w.heading("Contents")
        w.table([
            ("Parts", "\(d.parts.count)"),
            ("Drawings", "\(d.drawings.count) current" + (d.supersededDrawings.isEmpty ? "" : ", \(d.supersededDrawings.count) superseded")),
            ("Files", "\(d.files.count)"),
            ("Photos", d.photos.count == d.photoTotal ? "\(d.photoTotal)" : "The newest \(d.photos.count) of \(d.photoTotal)"),
        ])

        if !d.parts.isEmpty {
            w.heading("Parts")
            w.table(d.parts.map { ($0.label, $0.value) }, labelWidth: 300)
        }

        // Register: every drawing and file, so the pack says what exists even where a file isn't appended.
        if !d.drawings.isEmpty || !d.supersededDrawings.isEmpty {
            w.heading("Drawing register")
            w.columns(["Number", "Rev", "Title", "Status"], widths: [110, 40, 220, 129])
            for dr in d.drawings { w.columns([dr.number ?? "—", dr.revision ?? "—", dr.title, dr.status ?? ""], widths: [110, 40, 220, 129]) }
            for dr in d.supersededDrawings {
                w.columns([dr.number ?? "—", dr.revision ?? "—", dr.title, "Superseded"], widths: [110, 40, 220, 129], color: muted)
            }
        }
        if !d.files.isEmpty {
            w.heading("File register")
            w.columns(["File", "Category", "Rev"], widths: [340, 110, 49])
            for f in d.files { w.columns([f.fileName, f.category ?? "", f.revisionLabel ?? ""], widths: [340, 110, 49]) }
        }

        // Photos, six to a page, newest first, with what was written about them.
        photoPages(d.photos.map { m -> (id: ID, caption: String, line: String) in
            var line = m.date.formatted(date: .abbreviated, time: .shortened)
            if !m.tags.isEmpty { line += "  ·  " + m.tags.joined(separator: ", ") }
            return (m.id, m.caption?.isEmpty == false ? m.caption! : (m.fileName as NSString).deletingPathExtension, line)
        }, on: w, data: data)
        w.finish()
        ctx.closePDF()

        // Append the current drawings, each one's own pages, after a divider.
        guard let doc = PDFDocument(data: out as Data) else { return out as Data }
        for dr in d.drawingsToAppend {
            guard let id = dr.fileID, let bytes = data(id), let sheet = PDFDocument(data: bytes) else { continue }
            for i in 0..<sheet.pageCount {
                if let p = sheet.page(at: i) { doc.insert(p, at: doc.pageCount) }
            }
        }
        return doc.dataRepresentation() ?? out as Data
    }

    /// Photos, six to a page: a caption under each, and a smaller line under that.
    private static func photoPages(_ photos: [(id: ID, caption: String, line: String)], on w: Writer, data: (ID) -> Data?) {
        let ctx = w.ctx
        let cellW: CGFloat = (page.width - margin * 2 - 16) / 2, cellH: CGFloat = 220
        for start in stride(from: 0, to: photos.count, by: 6) {
            w.newPage()
            w.text("Photos", size: 16, bold: true)
            w.gap(10)
            for (i, p) in photos[start..<min(start + 6, photos.count)].enumerated() {
                let x = margin + CGFloat(i % 2) * (cellW + 16)
                let top = w.y - CGFloat(i / 2) * (cellH + 10)
                let frame = CGRect(x: x, y: top - 150, width: cellW, height: 150)
                ctx.setFillColor(CGColor(gray: 0.94, alpha: 1)); ctx.fill(frame)
                if let bytes = data(p.id), let img = image(bytes, maxPixels: 1200) {
                    ctx.saveGState(); ctx.clip(to: frame)
                    ctx.draw(img, in: aspectFill(CGSize(width: img.width, height: img.height), in: frame))
                    ctx.restoreGState()
                }
                Writer.draw(p.caption, in: CGRect(x: x, y: top - 186, width: cellW, height: 30), size: 9.5, bold: true, color: ink, ctx: ctx)
                Writer.draw(p.line, in: CGRect(x: x, y: top - 204, width: cellW, height: 16), size: 8, bold: false, color: muted, ctx: ctx)
            }
        }
    }

    /// A finished inspection (0.8) as a PDF: what was inspected and by whom, what failed first, every check with its
    /// result and note, then the photos, each under its check.
    static func inspection(_ i: Inspection, asset: String, path: String, photos: [(item: Inspection.Item, media: MediaItem)],
                           data: (ID) -> Data?) -> Data {
        let out = NSMutableData()
        var box = CGRect(origin: .zero, size: page)
        guard let consumer = CGDataConsumer(data: out), let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        let w = Writer(ctx: ctx, title: asset)
        w.newPage()
        w.text("INSPECTION REPORT", size: 9, bold: true, color: brand)
        w.gap(6)
        w.text(asset, size: 26, bold: true)
        if path != asset { w.text(path, size: 11, color: muted) }
        w.gap(14)
        var details = [("Checklist", i.name), ("Date", i.date.formatted(date: .long, time: .shortened))]
        if let who = i.inspector { details.append(("Inspected by", who)) }
        details.append(("Result", i.summary))
        w.table(details)
        if let notes = i.notes {
            w.heading("Notes")
            w.paragraph(notes)
        }
        let failed = i.items.filter { $0.result == .fail }
        if !failed.isEmpty {
            w.heading("Needs attention")
            for item in failed { w.paragraph("• " + item.text + (item.note.map { ": \($0)" } ?? "")) }
        }
        w.heading("Checks")
        let widths: [CGFloat] = [230, 70, 199]
        w.columns(["Check", "Result", "Note"], widths: widths, header: true)
        for item in i.items {
            w.columns([item.text, item.resultLabel, item.note ?? ""], widths: widths, header: false, color: item.result == nil ? muted : ink)
        }
        if let s = i.signature, !s.isEmpty { w.signature(s, by: i.inspector, on: i.date) }
        photoPages(photos.map { p -> (id: ID, caption: String, line: String) in
            (p.media.id, p.item.text, p.item.resultLabel + "  ·  " + p.media.date.formatted(date: .abbreviated, time: .shortened))
        }, on: w, data: data)
        w.finish()
        ctx.closePDF()
        return out as Data
    }

    /// A site visit (0.15) as a PDF: where, when and by whom, the report's words, then the photos, numbered as the words
    /// refer to them.
    static func visit(_ v: Visit, asset: String, path: String, text: String, photos: [MediaItem], data: (ID) -> Data?) -> Data {
        let out = NSMutableData()
        var box = CGRect(origin: .zero, size: page)
        guard let consumer = CGDataConsumer(data: out), let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        let w = Writer(ctx: ctx, title: asset)
        w.newPage()
        w.text("SITE VISIT REPORT", size: 9, bold: true, color: brand)
        w.gap(6)
        w.text(asset, size: 26, bold: true)
        if path != asset { w.text(path, size: 11, color: muted) }
        w.gap(14)
        var details = [("Arrived", v.startedAt.formatted(date: .long, time: .shortened))]
        if let end = v.finishedAt { details.append(("Left", end.formatted(date: .long, time: .shortened))) }
        if let who = v.visitor { details.append(("Visited by", who)) }
        w.table(details)
        for block in VisitReport.blocks(text, photos: photos.map(\.id)) {
            switch block {
            case .heading(let s): w.heading(s)
            case .bullet(let s): w.paragraph("• " + s)
            case .paragraph(let s): w.paragraph(s)
            }
        }
        photoPages(photos.enumerated().map { n, m -> (id: ID, caption: String, line: String) in
            let caption = m.caption?.isEmpty == false ? "Photo \(n + 1): \(m.caption!)" : "Photo \(n + 1)"
            return (m.id, caption, m.date.formatted(date: .abbreviated, time: .shortened))
        }, on: w, data: data)
        w.finish()
        ctx.closePDF()
        return out as Data
    }

    private static func image(_ data: Data, maxPixels: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                                     kCGImageSourceCreateThumbnailWithTransform: true]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    private static func aspectFill(_ size: CGSize, in r: CGRect) -> CGRect {
        let s = max(r.width / size.width, r.height / size.height)
        let w = size.width * s, h = size.height * s
        return CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)
    }

    /// Flows text down the page, starting a new page when it runs out of room, with a header and page numbers.
    private final class Writer {
        let ctx: CGContext
        let title: String
        var y: CGFloat = 0
        var pageNumber = 0
        var open = false

        init(ctx: CGContext, title: String) { self.ctx = ctx; self.title = title }

        func newPage() {
            if open { footer(); ctx.endPDFPage() }
            ctx.beginPDFPage(nil)
            open = true
            pageNumber += 1
            let box = CGRect(origin: .zero, size: DossierPDF.page)
            ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fill(box)
            ctx.setFillColor(DossierPDF.brand); ctx.fill(CGRect(x: 0, y: box.height - 6, width: box.width, height: 6))
            if pageNumber > 1 {
                Self.draw(title.uppercased(), in: CGRect(x: margin, y: box.height - 34, width: 400, height: 14), size: 8, bold: true,
                          color: DossierPDF.brand, ctx: ctx)
            }
            y = box.height - (pageNumber > 1 ? 56 : 64)
        }

        func finish() { if open { footer(); ctx.endPDFPage(); open = false } }

        private func footer() {
            Self.draw("Page \(pageNumber)", in: CGRect(x: DossierPDF.page.width - margin - 60, y: 24, width: 60, height: 12), size: 8,
                      bold: false, color: DossierPDF.muted, ctx: ctx, alignRight: true)
        }

        private func room(_ h: CGFloat) { if y - h < 56 { newPage() } }

        func gap(_ h: CGFloat) { y -= h }

        func text(_ s: String, size: CGFloat, bold: Bool = false, color: CGColor = DossierPDF.ink) {
            let width = DossierPDF.page.width - margin * 2
            let h = Self.height(s, width: width, size: size, bold: bold)
            room(h)
            Self.draw(s, in: CGRect(x: margin, y: y - h, width: width, height: h), size: size, bold: bold, color: color, ctx: ctx)
            y -= h
        }

        func heading(_ s: String) {
            room(60)
            gap(16)
            text(s, size: 13, bold: true)
            ctx.setFillColor(DossierPDF.rule); ctx.fill(CGRect(x: margin, y: y - 4, width: DossierPDF.page.width - margin * 2, height: 0.8))
            gap(10)
        }

        /// Signed on screen: the signature on a line, with who and when under it.
        func signature(_ s: Markup, by who: String?, on date: Date) {
            let size = CGSize(width: 210, height: 70)
            room(size.height + 80)
            heading("Signed")
            ctx.saveGState()
            ctx.translateBy(x: margin, y: y)
            ctx.scaleBy(x: 1, y: -1)
            MarkupDrawing.draw(s, in: ctx, size: size)
            ctx.restoreGState()
            y -= size.height
            ctx.setFillColor(DossierPDF.muted); ctx.fill(CGRect(x: margin, y: y, width: size.width, height: 0.8))
            gap(6)
            text([who, date.formatted(date: .long, time: .shortened)].compactMap { $0 }.joined(separator: ", "), size: 9, color: DossierPDF.muted)
        }

        func paragraph(_ s: String, size: CGFloat = 10.5) { text(s, size: size); gap(4) }

        func table(_ rows: [(String, String)], labelWidth: CGFloat = 130) {
            let valueWidth = DossierPDF.page.width - margin * 2 - labelWidth
            for (label, value) in rows {
                let h = max(Self.height(value, width: valueWidth, size: 10.5, bold: false), 14) + 5
                room(h)
                Self.draw(label, in: CGRect(x: margin, y: y - h, width: labelWidth - 8, height: h), size: 10, bold: false, color: DossierPDF.muted, ctx: ctx)
                Self.draw(value, in: CGRect(x: margin + labelWidth, y: y - h, width: valueWidth, height: h), size: 10.5, bold: false,
                          color: DossierPDF.ink, ctx: ctx)
                y -= h
            }
        }

        func columns(_ cells: [String], widths: [CGFloat], header isHeader: Bool? = nil, color: CGColor = DossierPDF.ink) {
            let header = isHeader ?? (cells.first == "Number" || cells.first == "File")
            let h = zip(cells, widths).map { Self.height($0, width: $1 - 6, size: 9.5, bold: header) }.max().map { $0 + 5 } ?? 14
            room(h)
            var x = margin
            for (c, w) in zip(cells, widths) {
                Self.draw(c, in: CGRect(x: x, y: y - h, width: w - 6, height: h), size: 9.5, bold: header,
                          color: header ? DossierPDF.muted : color, ctx: ctx)
                x += w
            }
            y -= h
            ctx.setFillColor(DossierPDF.rule); ctx.fill(CGRect(x: margin, y: y + 1, width: DossierPDF.page.width - margin * 2, height: 0.4))
        }

        static func attributed(_ s: String, size: CGFloat, bold: Bool, color: CGColor, alignRight: Bool = false) -> NSAttributedString {
            let font = CTFontCreateWithName((bold ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
            var align: CTTextAlignment = alignRight ? .right : .left
            let style = withUnsafePointer(to: &align) { p in
                CTParagraphStyleCreate([CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: p)], 1)
            }
            return NSAttributedString(string: s, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                NSAttributedString.Key(kCTParagraphStyleAttributeName as String): style,
            ])
        }

        static func height(_ s: String, width: CGFloat, size: CGFloat, bold: Bool) -> CGFloat {
            let setter = CTFramesetterCreateWithAttributedString(attributed(s, size: size, bold: bold, color: DossierPDF.ink))
            let fit = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil, CGSize(width: width, height: .greatestFiniteMagnitude), nil)
            return ceil(fit.height) + 2
        }

        static func draw(_ s: String, in r: CGRect, size: CGFloat, bold: Bool, color: CGColor, ctx: CGContext, alignRight: Bool = false) {
            let setter = CTFramesetterCreateWithAttributedString(attributed(s, size: size, bold: bold, color: color, alignRight: alignRight))
            let frame = CTFramesetterCreateFrame(setter, CFRange(), CGPath(rect: r, transform: nil), nil)
            CTFrameDraw(frame, ctx)
        }
    }
}
