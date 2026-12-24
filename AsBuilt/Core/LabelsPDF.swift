import AsBuiltCore
import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreText
import Foundation

/// Lays out QR labels (Pro) as a PDF that fits a sheet of sticky labels: the code, the asset's name, where it is and its type.
enum LabelsPDF {
    struct Label: Sendable { var name: String; var place: String; var type: String; var link: URL }

    static func render(_ labels: [Label], on sheet: LabelSheet, used: Int) -> Data {
        let out = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: sheet.pageSize.width, height: sheet.pageSize.height)
        guard !labels.isEmpty, let consumer = CGDataConsumer(data: out), let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        let images = CIContext()
        var page = -1
        for (n, label) in labels.enumerated() {
            let p = sheet.place(n, used: used)
            if p.page != page {
                if page >= 0 { ctx.endPDFPage() }
                ctx.beginPDFPage(nil)
                page = p.page
            }
            draw(label, in: CGRect(x: p.x, y: p.y, width: p.width, height: p.height).insetBy(dx: 9, dy: 9), ctx: ctx, images: images)
        }
        ctx.endPDFPage()
        ctx.closePDF()
        return out as Data
    }

    static func code(_ text: String, images: CIContext = CIContext()) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M" // still reads with a scratch or some dirt on it
        guard let image = filter.outputImage else { return nil }
        return images.createCGImage(image, from: image.extent)
    }

    private static func draw(_ label: Label, in r: CGRect, ctx: CGContext, images: CIContext) {
        let side = min(r.height, r.width * 0.45)
        if let code = code(label.link.absoluteString, images: images) {
            ctx.saveGState()
            ctx.interpolationQuality = .none
            ctx.draw(code, in: CGRect(x: r.minX, y: r.midY - side / 2, width: side, height: side))
            ctx.restoreGState()
        }
        let words = CGRect(x: r.minX + side + 8, y: r.minY, width: r.width - side - 8, height: r.height)
        var size = min(16, r.height / 5.5)
        // Smaller for a long name, until it fits.
        while size > 5, height(text(label, size), width: words.width) > words.height { size -= 0.5 }
        let s = text(label, size)
        let used = min(height(s, width: words.width), words.height)
        let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(s), CFRange(location: 0, length: 0),
                                             CGPath(rect: CGRect(x: words.minX, y: words.midY - used / 2, width: words.width, height: used), transform: nil), nil)
        CTFrameDraw(frame, ctx)
    }

    private static func text(_ label: Label, _ size: CGFloat) -> NSAttributedString {
        let s = NSMutableAttributedString()
        func add(_ t: String, _ size: CGFloat, bold: Bool, gray: CGFloat) {
            guard !t.isEmpty else { return }
            let font = CTFontCreateUIFontForLanguage(bold ? .emphasizedSystem : .system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
            s.append(NSAttributedString(string: (s.length > 0 ? "\n" : "") + t, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: gray, alpha: 1),
            ]))
        }
        add(label.name, size, bold: true, gray: 0)
        add(label.type, size * 0.75, bold: false, gray: 0.25)
        add(label.place, size * 0.7, bold: false, gray: 0.4)
        return s
    }

    private static func height(_ s: NSAttributedString, width: CGFloat) -> CGFloat {
        let fit = CTFramesetterSuggestFrameSizeWithConstraints(CTFramesetterCreateWithAttributedString(s), CFRange(location: 0, length: 0), nil,
                                                               CGSize(width: width, height: .greatestFiniteMagnitude), nil)
        return fit.height.rounded(.up) + 1
    }
}
