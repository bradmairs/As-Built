import AsBuiltCore
import CoreGraphics
import CoreText
import Foundation
import PDFKit

/// The demo archive's pictures and PDFs, drawn on the device, so the demo needs no files: site photos (a scene chosen
/// from the photo's tags and name), drawing sheets with linework and a title block, multi-sheet sets, and reports.
enum DemoArt {
    // MARK: Photos

    private struct Rand {
        var seed: UInt64
        init(_ s: String) { seed = UInt64(truncatingIfNeeded: s.unicodeScalars.reduce(5381) { ($0 << 5) &+ $0 &+ Int($1.value) }) }
        mutating func next() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) % 1000) / 1000
        }
    }

    private enum Scene { case tank, pumpHouse, valve, pipeline, cabinet, treatment, roof, generic }

    private static func scene(for item: MediaItem) -> Scene {
        let words = (item.tags + [item.fileName.lowercased()]).joined(separator: " ")
        if words.contains("electrical") || words.contains("switchboard") || words.contains("vsd") || words.contains("detector") { return .cabinet }
        if words.contains("roof") || words.contains("hatch") || words.contains("ladder") { return .roof }
        if words.contains("valve") || words.contains("gauge") || words.contains("scour") { return .valve }
        if words.contains("pipeline") || words.contains("main") || words.contains("pipe") { return .pipeline }
        if words.contains("filters") || words.contains("treatment") || words.contains("clarifier") || words.contains("chemical") { return .treatment }
        if words.contains("pump") || words.contains("sewer") || words.contains("ps4") { return .pumpHouse }
        if words.contains("reservoir") || words.contains("tank") || words.contains("corrosion") { return .tank }
        return .generic
    }

    static func photo(for item: MediaItem, width: Int = 1600, height: Int = 1200) -> Data? {
        var r = Rand(item.id)
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let w = CGFloat(width), h = CGFloat(height)
        func rgb(_ red: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(red: red, green: g, blue: b, alpha: a) }
        let horizon = h * (0.38 + r.next() * 0.12)
        let sky = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
            rgb(0.35 + r.next() * 0.2, 0.58 + r.next() * 0.15, 0.88), rgb(0.86, 0.9, 0.95),
        ] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(sky, start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: horizon), options: [])
        // Distant hills, then the ground.
        ctx.setFillColor(rgb(0.45, 0.55, 0.42, 0.7))
        ctx.move(to: CGPoint(x: 0, y: horizon))
        for i in 0...8 { ctx.addLine(to: CGPoint(x: w * CGFloat(i) / 8, y: horizon + h * 0.04 + r.next() * h * 0.06)) }
        ctx.addLine(to: CGPoint(x: w, y: horizon)); ctx.fillPath()
        let ground = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
            rgb(0.42 + r.next() * 0.1, 0.48 + r.next() * 0.1, 0.3), rgb(0.3, 0.36, 0.22),
        ] as CFArray, locations: [0, 1])!
        ctx.saveGState(); ctx.clip(to: CGRect(x: 0, y: 0, width: w, height: horizon))
        ctx.drawLinearGradient(ground, start: CGPoint(x: 0, y: horizon), end: .zero, options: [])
        ctx.restoreGState()

        let concrete = rgb(0.74, 0.74, 0.71), dark = rgb(0.28, 0.31, 0.36), steel = rgb(0.55, 0.6, 0.66)
        let blue = rgb(0.16, 0.42, 0.72), orange = rgb(0.9, 0.5, 0.15), green = rgb(0.2, 0.5, 0.3)
        let cx = w * (0.35 + r.next() * 0.3)
        switch scene(for: item) {
        case .tank:
            let tw = w * 0.5, th = h * 0.3, x = cx - tw / 2, y = horizon - h * 0.05
            ctx.setFillColor(item.tags.contains("corrosion") ? rgb(0.62, 0.5, 0.4) : concrete)
            ctx.fill(CGRect(x: x, y: y, width: tw, height: th))
            ctx.setFillColor(dark); ctx.fillEllipse(in: CGRect(x: x - 6, y: y + th - h * 0.04, width: tw + 12, height: h * 0.08))
            ctx.setStrokeColor(rgb(0, 0, 0, 0.12)); ctx.setLineWidth(3)
            for i in 1..<8 { let lx = x + tw * CGFloat(i) / 8; ctx.strokeLineSegments(between: [CGPoint(x: lx, y: y), CGPoint(x: lx, y: y + th)]) }
            ctx.setStrokeColor(steel); ctx.setLineWidth(6)
            ctx.strokeLineSegments(between: [CGPoint(x: x + tw - 30, y: y), CGPoint(x: x + tw - 30, y: y + th + 20)])
            if item.tags.contains("corrosion") {
                ctx.setFillColor(rgb(0.55, 0.3, 0.15, 0.7))
                for _ in 0..<14 { ctx.fillEllipse(in: CGRect(x: x + r.next() * tw, y: y + r.next() * th, width: 20 + r.next() * 50, height: 12 + r.next() * 30)) }
            }
        case .roof:
            // Looking along a roof: sheeting ribs to a vanishing point, a hatch.
            ctx.setFillColor(rgb(0.62, 0.66, 0.7)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: horizon + h * 0.05))
            ctx.setStrokeColor(rgb(0.45, 0.5, 0.55)); ctx.setLineWidth(4)
            for i in 0...24 { ctx.strokeLineSegments(between: [CGPoint(x: w * CGFloat(i) / 24 * 2 - w / 2, y: 0), CGPoint(x: cx, y: horizon + h * 0.05)]) }
            ctx.setFillColor(dark); ctx.fill(CGRect(x: cx - w * 0.12, y: h * 0.12, width: w * 0.24, height: h * 0.16))
            ctx.setFillColor(rgb(0.15, 0.15, 0.15)); ctx.fill(CGRect(x: cx - w * 0.1, y: h * 0.14, width: w * 0.2, height: h * 0.12))
            if item.fileName.lowercased().contains("ladder") {
                ctx.setStrokeColor(orange); ctx.setLineWidth(8)
                for i in 0..<6 { ctx.strokeEllipse(in: CGRect(x: cx + w * 0.18, y: CGFloat(i) * h * 0.08, width: w * 0.16, height: h * 0.05)) }
            }
        case .pumpHouse:
            let bw = w * 0.42, bh = h * 0.26, x = cx - bw / 2, y = horizon - h * 0.04
            ctx.setFillColor(rgb(0.78, 0.72, 0.62)); ctx.fill(CGRect(x: x, y: y, width: bw, height: bh))
            ctx.setFillColor(dark)
            ctx.move(to: CGPoint(x: x - 20, y: y + bh)); ctx.addLine(to: CGPoint(x: x + bw / 2, y: y + bh + h * 0.08))
            ctx.addLine(to: CGPoint(x: x + bw + 20, y: y + bh)); ctx.fillPath()
            ctx.setFillColor(rgb(0.25, 0.4, 0.55)); ctx.fill(CGRect(x: x + bw * 0.1, y: y, width: bw * 0.22, height: bh * 0.7))
            ctx.setFillColor(blue)
            for i in 0..<2 { ctx.fillEllipse(in: CGRect(x: x + bw * (0.45 + CGFloat(i) * 0.25), y: y - h * 0.12, width: w * 0.08, height: w * 0.08)) }
            ctx.setStrokeColor(blue); ctx.setLineWidth(18)
            ctx.strokeLineSegments(between: [CGPoint(x: 0, y: y - h * 0.08), CGPoint(x: x + bw, y: y - h * 0.08)])
        case .valve:
            ctx.setFillColor(rgb(0.5, 0.5, 0.48)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: horizon * 0.9))
            ctx.setStrokeColor(blue); ctx.setLineWidth(70)
            ctx.strokeLineSegments(between: [CGPoint(x: 0, y: h * 0.25), CGPoint(x: w, y: h * 0.25)])
            ctx.setFillColor(blue); ctx.fill(CGRect(x: cx - 70, y: h * 0.18, width: 140, height: h * 0.2))
            ctx.setStrokeColor(rgb(0.75, 0.1, 0.1)); ctx.setLineWidth(16)
            ctx.strokeEllipse(in: CGRect(x: cx - 110, y: h * 0.38, width: 220, height: 60))
            ctx.setStrokeColor(steel); ctx.setLineWidth(10)
            ctx.strokeLineSegments(between: [CGPoint(x: cx, y: h * 0.38), CGPoint(x: cx, y: h * 0.33)])
            if item.fileName.lowercased().contains("gauge") {
                ctx.setFillColor(rgb(1, 1, 1)); ctx.fillEllipse(in: CGRect(x: cx + 160, y: h * 0.3, width: 160, height: 160))
                ctx.setStrokeColor(dark); ctx.setLineWidth(8); ctx.strokeEllipse(in: CGRect(x: cx + 160, y: h * 0.3, width: 160, height: 160))
                ctx.setStrokeColor(rgb(0.8, 0.1, 0.1)); ctx.setLineWidth(5)
                ctx.strokeLineSegments(between: [CGPoint(x: cx + 240, y: h * 0.3 + 80), CGPoint(x: cx + 290, y: h * 0.3 + 120)])
            }
        case .pipeline:
            ctx.setFillColor(rgb(0.48, 0.38, 0.28))
            ctx.move(to: CGPoint(x: w * 0.3, y: 0)); ctx.addLine(to: CGPoint(x: cx - 20, y: horizon))
            ctx.addLine(to: CGPoint(x: cx + 20, y: horizon)); ctx.addLine(to: CGPoint(x: w * 0.7, y: 0)); ctx.fillPath()
            ctx.setStrokeColor(rgb(0.25, 0.25, 0.28)); ctx.setLineWidth(60)
            ctx.strokeLineSegments(between: [CGPoint(x: w * 0.5, y: 0), CGPoint(x: cx, y: horizon)])
            ctx.setFillColor(green)
            for _ in 0..<9 {
                let tx = r.next() * w, ty = horizon - r.next() * h * 0.1, s = 60 + r.next() * 120
                ctx.fillEllipse(in: CGRect(x: tx, y: ty, width: s, height: s * 1.3))
            }
            ctx.setFillColor(rgb(0.9, 0.85, 0.2)); ctx.fill(CGRect(x: w * 0.82, y: horizon - h * 0.1, width: 14, height: h * 0.14))
        case .cabinet:
            ctx.setFillColor(rgb(0.82, 0.82, 0.8)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let cw = w * 0.6, ch = h * 0.75, x = cx - cw / 2, y = h * 0.1
            ctx.setFillColor(rgb(0.86, 0.85, 0.78)); ctx.fill(CGRect(x: x, y: y, width: cw, height: ch))
            ctx.setStrokeColor(rgb(0.5, 0.5, 0.48)); ctx.setLineWidth(4)
            for i in 0..<3 { ctx.stroke(CGRect(x: x + CGFloat(i) * cw / 3 + 8, y: y + 8, width: cw / 3 - 16, height: ch - 16)) }
            for i in 0..<9 {
                ctx.setFillColor(i % 4 == 0 ? rgb(0.1, 0.7, 0.2) : (i % 3 == 0 ? rgb(0.85, 0.1, 0.1) : dark))
                ctx.fillEllipse(in: CGRect(x: x + 40 + CGFloat(i % 3) * cw / 3, y: y + ch - 80 - CGFloat(i / 3) * 60, width: 26, height: 26))
            }
            ctx.setFillColor(rgb(0.1, 0.1, 0.12)); ctx.fill(CGRect(x: x + cw / 3 + 40, y: y + ch * 0.35, width: cw / 3 - 80, height: ch * 0.18))
            ctx.setFillColor(rgb(0.2, 0.9, 0.4)); ctx.fill(CGRect(x: x + cw / 3 + 56, y: y + ch * 0.42, width: cw / 3 - 112, height: 14))
        case .treatment:
            for i in 0..<3 {
                let bx = w * 0.06 + CGFloat(i) * w * 0.31, by = h * 0.06
                ctx.setFillColor(concrete); ctx.fill(CGRect(x: bx, y: by, width: w * 0.27, height: horizon * 0.85))
                ctx.setFillColor(rgb(0.25, 0.45 + r.next() * 0.15, 0.45)); ctx.fill(CGRect(x: bx + 14, y: by + 14, width: w * 0.27 - 28, height: horizon * 0.85 - 28))
                ctx.setStrokeColor(rgb(1, 1, 1, 0.3)); ctx.setLineWidth(3)
                for j in 0..<5 { let ly = by + 30 + CGFloat(j) * 40; ctx.strokeLineSegments(between: [CGPoint(x: bx + 20, y: ly), CGPoint(x: bx + w * 0.25, y: ly + 8)]) }
            }
            ctx.setStrokeColor(rgb(0.9, 0.8, 0.1)); ctx.setLineWidth(8)
            ctx.strokeLineSegments(between: [CGPoint(x: 0, y: horizon * 0.95), CGPoint(x: w, y: horizon * 0.95)])
            if item.fileName.lowercased().contains("crack") {
                ctx.setStrokeColor(rgb(0.1, 0.1, 0.1)); ctx.setLineWidth(5)
                var p = CGPoint(x: cx, y: horizon * 0.85); ctx.move(to: p)
                for _ in 0..<10 { p = CGPoint(x: p.x + (r.next() - 0.5) * 60, y: p.y - 30); ctx.addLine(to: p) }
                ctx.strokePath()
            }
        case .generic:
            let bw = w * (0.3 + r.next() * 0.2), bh = h * (0.15 + r.next() * 0.15)
            ctx.setFillColor(concrete); ctx.fill(CGRect(x: cx - bw / 2, y: horizon - h * 0.05, width: bw, height: bh))
            ctx.setFillColor(dark); ctx.fill(CGRect(x: cx - bw / 2 - 10, y: horizon - h * 0.05 + bh, width: bw + 20, height: h * 0.03))
        }
        // A faint vignette, so it reads as a photo.
        let vignette = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [rgb(0, 0, 0, 0), rgb(0, 0, 0, 0.35)] as CFArray, locations: [0.55, 1])!
        ctx.drawRadialGradient(vignette, startCenter: CGPoint(x: w / 2, y: h / 2), startRadius: 0, endCenter: CGPoint(x: w / 2, y: h / 2),
                               endRadius: hypot(w, h) / 2, options: [])
        guard let image = ctx.makeImage() else { return nil }
        return Thumbnails.jpeg(image, quality: 0.85)
    }

    // MARK: PDFs

    /// The bytes for a demo file, and its thumbnail.
    static func file(_ file: AsBuiltCore.FileDocument, in archive: Archive) -> (data: Data, thumbnail: Data?)? {
        let data: Data?
        switch Demo.art(for: file, in: archive) {
        case .sheet(let id): data = archive.drawings[id].map { pdf(pages: [$0]) { ctx, box, d in sheet(d, ctx: ctx, box: box) } }
        case .set(let ids): data = pdf(pages: ids.compactMap { archive.drawings[$0] }) { ctx, box, d in sheet(d, ctx: ctx, box: box) }
        case .document: data = document(title: file.fileName, text: file.text ?? "")
        }
        guard let data else { return nil }
        let thumb = PDFDocument(data: data)?.page(at: 0).flatMap { Thumbnails.render($0, maxPixels: 480) }.flatMap { Thumbnails.jpeg($0) }
        return (data, thumb)
    }

    private static func pdf<T>(pages: [T], size: CGSize = CGSize(width: 1190, height: 842), draw: (CGContext, CGRect, T) -> Void) -> Data {
        let out = NSMutableData()
        var box = CGRect(origin: .zero, size: size)
        guard let consumer = CGDataConsumer(data: out), let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        for p in pages {
            ctx.beginPDFPage(nil)
            draw(ctx, box, p)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return out as Data
    }

    private static func text(_ s: String, at p: CGPoint, size: CGFloat, bold: Bool = false, ctx: CGContext, color: CGColor? = nil) {
        let font = CTFontCreateWithName((bold ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color ?? CGColor(gray: 0.1, alpha: 1),
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
        ctx.textPosition = p
        CTLineDraw(line, ctx)
    }

    /// A drawing sheet (A3 landscape): border, a plan or section by discipline, and the title block, so title-block
    /// reading and search see what a real sheet shows.
    private static func sheet(_ d: Drawing, ctx: CGContext, box: CGRect) {
        var r = Rand(d.id)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fill(box)
        let ink = CGColor(red: 0.05, green: 0.1, blue: 0.25, alpha: 1)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2); ctx.stroke(box.insetBy(dx: 20, dy: 20))
        ctx.setLineWidth(0.8); ctx.stroke(box.insetBy(dx: 26, dy: 26))
        // Grid references along the border.
        for i in 0..<8 { text("\(i + 1)", at: CGPoint(x: 30 + CGFloat(i) * (box.width - 60) / 8 + 60, y: box.height - 24), size: 7, ctx: ctx) }
        for (i, l) in ["A", "B", "C", "D", "E", "F"].enumerated() { text(l, at: CGPoint(x: 22, y: 60 + CGFloat(i) * (box.height - 100) / 6), size: 7, ctx: ctx) }

        let area = CGRect(x: 50, y: 170, width: box.width - 100, height: box.height - 220)
        ctx.setLineWidth(1.4)
        let c = CGPoint(x: area.midX, y: area.midY)
        switch d.discipline {
        case "Electrical":
            // Single line diagram: incomer, busbar, two feeders to motors.
            ctx.strokeLineSegments(between: [CGPoint(x: c.x, y: area.maxY - 20), CGPoint(x: c.x, y: c.y + 120)])
            ctx.setLineWidth(4); ctx.strokeLineSegments(between: [CGPoint(x: c.x - 300, y: c.y + 120), CGPoint(x: c.x + 300, y: c.y + 120)])
            ctx.setLineWidth(1.4)
            for dx in [-200.0, 0, 200] as [CGFloat] {
                ctx.strokeLineSegments(between: [CGPoint(x: c.x + dx, y: c.y + 120), CGPoint(x: c.x + dx, y: c.y - 120)])
                ctx.stroke(CGRect(x: c.x + dx - 18, y: c.y + 20, width: 36, height: 36))
                ctx.strokeEllipse(in: CGRect(x: c.x + dx - 34, y: c.y - 190, width: 68, height: 68))
                text("M", at: CGPoint(x: c.x + dx - 7, y: c.y - 162), size: 18, bold: true, ctx: ctx, color: ink)
            }
            text("400V MCC BUS", at: CGPoint(x: c.x + 310, y: c.y + 115), size: 10, ctx: ctx)
            text("VSD-1", at: CGPoint(x: c.x - 250, y: c.y + 30), size: 9, ctx: ctx)
            text("VSD-2", at: CGPoint(x: c.x - 50, y: c.y + 30), size: 9, ctx: ctx)
        case "Process":
            // Process flow: units in boxes with arrows.
            let units = ["INTAKE", "COAG", "CLARIFIER", "FILTERS", "CL2", "CWT"]
            for (i, u) in units.enumerated() {
                let x = area.minX + 30 + CGFloat(i) * (area.width - 60) / CGFloat(units.count)
                let rect = CGRect(x: x, y: c.y - 50 + (i % 2 == 0 ? 0 : 40), width: 110, height: 80)
                if u == "CLARIFIER" || u == "CWT" { ctx.strokeEllipse(in: rect) } else { ctx.stroke(rect) }
                text(u, at: CGPoint(x: rect.minX + 12, y: rect.midY - 4), size: 11, bold: true, ctx: ctx, color: ink)
                if i < units.count - 1 {
                    let y = rect.midY
                    ctx.strokeLineSegments(between: [CGPoint(x: rect.maxX, y: y), CGPoint(x: rect.maxX + (area.width - 60) / CGFloat(units.count) - 110, y: y)])
                }
            }
        case "Mechanical":
            // Plan: building outline, two pumps on plinths, pipework.
            let room = CGRect(x: c.x - 320, y: c.y - 180, width: 640, height: 360)
            ctx.setLineWidth(3); ctx.stroke(room); ctx.setLineWidth(1.4)
            for dx in [-120.0, 120] as [CGFloat] {
                ctx.stroke(CGRect(x: c.x + dx - 70, y: c.y - 60, width: 140, height: 90))
                ctx.strokeEllipse(in: CGRect(x: c.x + dx - 30, y: c.y - 40, width: 60, height: 60))
                ctx.strokeLineSegments(between: [CGPoint(x: c.x + dx, y: c.y + 30), CGPoint(x: c.x + dx, y: c.y + 140)])
            }
            ctx.setLineWidth(6); ctx.strokeLineSegments(between: [CGPoint(x: c.x - 120, y: c.y + 140), CGPoint(x: room.maxX + 120, y: c.y + 140)])
            ctx.setLineWidth(1.4)
            text("DN300 DELIVERY", at: CGPoint(x: room.maxX + 10, y: c.y + 150), size: 10, ctx: ctx)
            text("PUMP 1", at: CGPoint(x: c.x - 150, y: c.y - 85), size: 10, ctx: ctx)
            text("PUMP 2", at: CGPoint(x: c.x + 90, y: c.y - 85), size: 10, ctx: ctx)
        default:
            if d.title.lowercased().contains("section") || d.title.lowercased().contains("longitudinal") {
                // A long section: ground line, pipe invert, chainages.
                var pts: [CGPoint] = []
                for i in 0...20 { pts.append(CGPoint(x: area.minX + CGFloat(i) * area.width / 20, y: c.y + 60 + (r.next() - 0.5) * 80)) }
                ctx.addLines(between: pts); ctx.strokePath()
                ctx.setLineWidth(3); ctx.addLines(between: pts.map { CGPoint(x: $0.x, y: $0.y - 90) }); ctx.strokePath(); ctx.setLineWidth(0.6)
                for (i, p) in pts.enumerated() where i % 2 == 0 {
                    ctx.strokeLineSegments(between: [CGPoint(x: p.x, y: area.minY), CGPoint(x: p.x, y: p.y)])
                    text("CH \(i * 120)", at: CGPoint(x: p.x - 14, y: area.minY + 6), size: 7, ctx: ctx)
                }
            } else if d.title.lowercased().contains("details") {
                // Detail bubbles: a few enlarged parts, each with its callout.
                for (i, label) in ["DETAIL 1", "DETAIL 2", "DETAIL 3"].enumerated() {
                    let cx = area.minX + 180 + CGFloat(i) * (area.width - 200) / 3, cy = c.y + 30
                    ctx.strokeEllipse(in: CGRect(x: cx - 130, y: cy - 130, width: 260, height: 260))
                    ctx.setLineWidth(2.4)
                    ctx.stroke(CGRect(x: cx - 70, y: cy - 20 - r.next() * 30, width: 140, height: 40 + r.next() * 40))
                    ctx.strokeLineSegments(between: [CGPoint(x: cx - 100, y: cy - 60), CGPoint(x: cx + 100, y: cy - 60)])
                    ctx.setLineWidth(1)
                    for b in 0..<4 { ctx.strokeEllipse(in: CGRect(x: cx - 60 + CGFloat(b) * 36, y: cy - 66, width: 12, height: 12)) }
                    ctx.setLineWidth(1.4)
                    text(label, at: CGPoint(x: cx - 34, y: cy - 165), size: 12, bold: true, ctx: ctx, color: ink)
                    text("SCALE 1:10", at: CGPoint(x: cx - 30, y: cy - 182), size: 8, ctx: ctx)
                }
            } else if d.title.lowercased().contains("notes") {
                let notes = ["1. ALL DIMENSIONS IN MILLIMETRES UNLESS NOTED.", "2. CONCRETE 40 MPa, COVER 50 MM.",
                             "3. STEEL HOT-DIP GALVANISED TO AS/NZS 4680.", "4. CONTRACTOR TO VERIFY ALL LEVELS ON SITE.",
                             "5. NO ROOF ACCESS WITHOUT FALL ARREST IN PLACE.", "6. REFER R2-C-101 TO R2-C-103."]
                for (i, n) in notes.enumerated() { text(n, at: CGPoint(x: area.minX + 20, y: area.maxY - 40 - CGFloat(i) * 28), size: 13, ctx: ctx) }
            } else {
                // A plan: a circular tank, a fence, an access road, dimension lines.
                let rr: CGFloat = 170
                ctx.setLineWidth(3); ctx.strokeEllipse(in: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2))
                ctx.setLineWidth(1.2); ctx.strokeEllipse(in: CGRect(x: c.x - rr + 14, y: c.y - rr + 14, width: rr * 2 - 28, height: rr * 2 - 28))
                for i in 0..<12 {
                    let a = CGFloat(i) * .pi / 6
                    ctx.strokeLineSegments(between: [c, CGPoint(x: c.x + cos(a) * (rr - 14), y: c.y + sin(a) * (rr - 14))])
                }
                ctx.setLineDash(phase: 0, lengths: [10, 6])
                ctx.stroke(CGRect(x: c.x - 330, y: c.y - 250, width: 660, height: 500))
                ctx.setLineDash(phase: 0, lengths: [])
                ctx.stroke(CGRect(x: c.x + 330, y: c.y - 40, width: 150, height: 60))
                ctx.strokeLineSegments(between: [CGPoint(x: c.x - rr, y: c.y - rr - 30), CGPoint(x: c.x + rr, y: c.y - rr - 30)])
                text("Ø 24 000", at: CGPoint(x: c.x - 30, y: c.y - rr - 48), size: 11, ctx: ctx)
                text("ACCESS ROAD", at: CGPoint(x: c.x + 340, y: c.y - 15), size: 10, ctx: ctx)
                text("N", at: CGPoint(x: area.maxX - 40, y: area.maxY - 40), size: 22, bold: true, ctx: ctx, color: ink)
            }
        }

        // Title block, bottom right.
        let tb = CGRect(x: box.width - 26 - 520, y: 26, width: 520, height: 130)
        ctx.setLineWidth(1.4); ctx.stroke(tb)
        ctx.strokeLineSegments(between: [CGPoint(x: tb.minX, y: tb.minY + 44), CGPoint(x: tb.maxX, y: tb.minY + 44),
                                         CGPoint(x: tb.minX + 300, y: tb.minY), CGPoint(x: tb.minX + 300, y: tb.minY + 44),
                                         CGPoint(x: tb.minX + 420, y: tb.minY), CGPoint(x: tb.minX + 420, y: tb.minY + 44)])
        text("SHEPPARTON REGIONAL WATER (DEMO)", at: CGPoint(x: tb.minX + 10, y: tb.maxY - 20), size: 10, bold: true, ctx: ctx, color: ink)
        text("TITLE", at: CGPoint(x: tb.minX + 10, y: tb.maxY - 40), size: 7, ctx: ctx)
        text(d.title.uppercased(), at: CGPoint(x: tb.minX + 10, y: tb.maxY - 62), size: 15, bold: true, ctx: ctx)
        text("\((d.discipline ?? "").uppercased()) · \((d.status ?? "").uppercased())", at: CGPoint(x: tb.minX + 10, y: tb.minY + 54), size: 9, ctx: ctx)
        text("DRAWING NO", at: CGPoint(x: tb.minX + 10, y: tb.minY + 32), size: 7, ctx: ctx)
        text(d.number ?? "", at: CGPoint(x: tb.minX + 10, y: tb.minY + 10), size: 16, bold: true, ctx: ctx, color: ink)
        text("REV", at: CGPoint(x: tb.minX + 310, y: tb.minY + 32), size: 7, ctx: ctx)
        text(d.revision ?? "", at: CGPoint(x: tb.minX + 310, y: tb.minY + 10), size: 16, bold: true, ctx: ctx, color: ink)
        text("SCALE", at: CGPoint(x: tb.minX + 430, y: tb.minY + 32), size: 7, ctx: ctx)
        text(d.discipline == "Process" || d.discipline == "Electrical" ? "NTS" : "1:200", at: CGPoint(x: tb.minX + 430, y: tb.minY + 12), size: 12, ctx: ctx)
        if let date = d.drawingDate {
            text(date.formatted(date: .numeric, time: .omitted), at: CGPoint(x: tb.minX + 380, y: tb.maxY - 20), size: 9, ctx: ctx)
        }
        // Revision table, bottom left.
        let rt = CGRect(x: 26, y: 26, width: 360, height: 70)
        ctx.stroke(rt)
        text("REV  DATE        DESCRIPTION", at: CGPoint(x: rt.minX + 8, y: rt.maxY - 16), size: 8, bold: true, ctx: ctx)
        text("\(d.revision ?? "-")    \(d.drawingDate?.formatted(date: .numeric, time: .omitted) ?? "")   \((d.status ?? "Issued").uppercased())",
             at: CGPoint(x: rt.minX + 8, y: rt.maxY - 34), size: 8, ctx: ctx)
    }

    /// A report (A4 portrait): a heading on each page, wrapped paragraphs. Pages split on form feeds in the text.
    private static func document(title: String, text body: String) -> Data {
        let pages = body.components(separatedBy: "\u{0C}")
        return pdf(pages: Array(pages.enumerated()), size: CGSize(width: 595, height: 842)) { ctx, box, page in
            ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fill(box)
            ctx.setFillColor(CGColor(red: 0.04, green: 0.52, blue: 0.78, alpha: 1)); ctx.fill(CGRect(x: 0, y: box.height - 8, width: box.width, height: 8))
            text("SHEPPARTON REGIONAL WATER (DEMO)", at: CGPoint(x: 50, y: box.height - 40), size: 8, bold: true, ctx: ctx,
                 color: CGColor(red: 0.04, green: 0.4, blue: 0.62, alpha: 1))
            text((title as NSString).deletingPathExtension, at: CGPoint(x: 50, y: box.height - 70), size: page.offset == 0 ? 18 : 11,
                 bold: true, ctx: ctx)
            let font = CTFontCreateWithName("Helvetica" as CFString, 11, nil)
            let para = NSMutableAttributedString(string: page.element.trimmingCharacters(in: .whitespacesAndNewlines), attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.12, alpha: 1),
            ])
            let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(para), CFRange(location: 0, length: 0),
                                                 CGPath(rect: CGRect(x: 50, y: 80, width: box.width - 100, height: box.height - 180), transform: nil), nil)
            CTFrameDraw(frame, ctx)
            text("Page \(page.offset + 1) of \(pages.count)", at: CGPoint(x: box.width - 110, y: 40), size: 8, ctx: ctx)
        }
    }
}
