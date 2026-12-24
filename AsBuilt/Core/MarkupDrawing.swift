import AsBuiltCore
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import PDFKit

/// Draws a markup: on screen while it's made, and into the copy that's saved. One drawing, so they're the same.
enum MarkupDrawing {
    /// Into a context whose origin is the picture's top left, y downwards.
    static func draw(_ markup: Markup, in ctx: CGContext, size: CGSize) {
        for shape in markup.shapes { draw(shape, in: ctx, size: size) }
    }

    static func draw(_ s: Markup.Shape, in ctx: CGContext, size: CGSize) {
        guard let first = s.points.first, let last = s.points.last else { return }
        let long = max(size.width, size.height), width = max(CGFloat(s.width) * long, 0.5)
        func at(_ p: Markup.Point) -> CGPoint { CGPoint(x: p.x * size.width, y: p.y * size.height) }
        let a = at(first), b = at(last), ink = color(s.color)
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        switch s.tool {
        case .pen, .highlighter:
            if s.tool == .highlighter {
                ctx.setStrokeColor(ink.copy(alpha: 0.35) ?? ink)
                ctx.setLineWidth(width * 5)
            }
            let p = s.points.map(at)
            ctx.move(to: p[0])
            if p.count < 3 {
                ctx.addLine(to: p[p.count - 1]) // a dot, too
            } else {
                // Through the middle of each pair of points, so a stroke is a curve.
                for i in 1..<(p.count - 1) { ctx.addQuadCurve(to: CGPoint(x: (p[i].x + p[i + 1].x) / 2, y: (p[i].y + p[i + 1].y) / 2), control: p[i]) }
                ctx.addLine(to: p[p.count - 1])
            }
            ctx.strokePath()
        case .line, .arrow:
            ctx.move(to: a)
            ctx.addLine(to: b)
            if s.tool == .arrow {
                let barbs = Markup.barbs(from: first, to: last, size: (Double(size.width), Double(size.height)), length: Double(width) * 5).map(at)
                ctx.move(to: barbs[0])
                ctx.addLine(to: b)
                ctx.addLine(to: barbs[1])
            }
            ctx.strokePath()
        case .rectangle, .ellipse:
            let r = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
            if s.tool == .ellipse { ctx.strokeEllipse(in: r) } else { ctx.stroke(r) }
        case .text:
            let points = CGFloat(s.textHeight) * long
            let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, points, nil) ?? CTFontCreateWithName("Helvetica-Bold" as CFString, points, nil)
            // Text is drawn upwards: turned over for a context that goes down.
            ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            for (i, line) in (s.text ?? "").split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                // A white edge, so it reads over a photo or linework.
                for pass in 0..<2 {
                    var look: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): font]
                    look[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = pass == 0 ? CGColor(gray: 1, alpha: 0.9) : ink
                    if pass == 0 {
                        look[NSAttributedString.Key(kCTStrokeWidthAttributeName as String)] = -18
                        look[NSAttributedString.Key(kCTStrokeColorAttributeName as String)] = CGColor(gray: 1, alpha: 0.9)
                    }
                    ctx.textPosition = CGPoint(x: a.x, y: a.y + points * (0.95 + 1.25 * CGFloat(i)))
                    CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: String(line), attributes: look)), ctx)
                }
            }
        }
    }

    static func color(_ hex: String) -> CGColor {
        let v = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0xDC2626
        return CGColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    /// A photo at its full size with the markup on it, as a JPEG.
    static func photo(_ data: Data, with markup: Markup) -> Data? {
        guard let image = upright(data, maxPixels: 12_000) else { return nil }
        let size = CGSize(width: image.width, height: image.height)
        guard let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.draw(image, in: CGRect(origin: .zero, size: size))
        flip(ctx, size)
        draw(markup, in: ctx, size: size)
        return ctx.makeImage().flatMap { Thumbnails.jpeg($0, quality: 0.92) }
    }

    /// A PDF with the markup on one of its pages (counted from 1). The pages stay as sharp, and their text as text.
    static func pdf(_ data: Data, page marked: Int, with markup: Markup) -> Data? {
        guard let doc = PDFDocument(data: data), doc.pageCount > 0 else { return nil }
        let out = NSMutableData()
        guard let consumer = CGDataConsumer(data: out), let ctx = CGContext(consumer: consumer, mediaBox: nil, nil) else { return nil }
        for n in 0..<doc.pageCount {
            guard let page = doc.page(at: n), let size = Thumbnails.pageSize(page) else { continue }
            var box = CGRect(origin: .zero, size: size)
            ctx.beginPage(mediaBox: &box)
            ctx.saveGState()
            Thumbnails.draw(page, in: ctx, size: size)
            ctx.restoreGState()
            if n == marked - 1 {
                flip(ctx, size)
                draw(markup, in: ctx, size: size)
            }
            ctx.endPage()
        }
        ctx.closePDF()
        return out as Data
    }

    /// A picture that isn't a PDF, as a one-page PDF with the markup on it: a scanned sheet, say.
    static func scan(_ data: Data, with markup: Markup) -> Data? {
        guard let image = upright(data, maxPixels: 12_000) else { return nil }
        let scale = 1190 / CGFloat(max(image.width, image.height)), size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        let out = NSMutableData()
        var box = CGRect(origin: .zero, size: size)
        guard let consumer = CGDataConsumer(data: out), let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        ctx.beginPage(mediaBox: &box)
        ctx.draw(image, in: box)
        flip(ctx, size)
        draw(markup, in: ctx, size: size)
        ctx.endPage()
        ctx.closePDF()
        return out as Data
    }

    /// Turned the way it was taken.
    static func upright(_ data: Data, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(max(w, h), maxPixels),
        ] as CFDictionary)
    }

    private static func flip(_ ctx: CGContext, _ size: CGSize) {
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
    }
}
