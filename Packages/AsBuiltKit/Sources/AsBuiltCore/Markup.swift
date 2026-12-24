import Foundation

/// 0.14: what's drawn over a photo or a sheet. Places are fractions of the picture from its top left, and widths are
/// fractions of its long side, so it's the same at any size.
public struct Markup: Codable, Hashable, Sendable {
    public struct Point: Codable, Hashable, Sendable {
        public var x: Double, y: Double
        public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    }

    public enum Tool: String, Codable, CaseIterable, Sendable { case pen, highlighter, arrow, line, rectangle, ellipse, text }

    public struct Shape: Codable, Hashable, Identifiable, Sendable {
        public var id: ID
        public var tool: Tool
        /// Every point of a stroke, the two ends or corners of the others, or where text starts (its top left).
        public var points: [Point]
        public var color: String
        public var width: Double
        public var text: String?

        public init(id: ID = newID(), tool: Tool, points: [Point], color: String = "#dc2626", width: Double = 0.004, text: String? = nil) {
            self.id = id; self.tool = tool; self.points = points; self.color = color; self.width = width; self.text = text
        }

        /// How tall its letters are, as a fraction of the long side.
        public var textHeight: Double { width * 7 }
    }

    public var shapes: [Shape] = []
    public var isEmpty: Bool { shapes.isEmpty }
    public init(shapes: [Shape] = []) { self.shapes = shapes }

    /// Adds a finished shape: a stroke loses the points it doesn't need, and a tap that drew nothing is left out.
    public mutating func add(_ shape: Shape, aspect: Double) {
        var s = shape
        switch s.tool {
        case .pen, .highlighter:
            guard !s.points.isEmpty else { return }
            s.points = Self.simplify(s.points, aspect: aspect, tolerance: 0.0006)
        case .text:
            let words = (s.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !words.isEmpty, s.points.count == 1 else { return }
            s.text = words
        default:
            guard let a = s.points.first, let b = s.points.last, Self.distance(a, b, aspect) > 0.004 else { return }
            s.points = [a, b]
        }
        shapes.append(s)
    }

    // MARK: Geometry (in fractions of the long side; `aspect` is the picture's width over its height)

    static func scale(_ aspect: Double) -> (x: Double, y: Double) { aspect >= 1 ? (1, 1 / aspect) : (aspect, 1) }

    static func distance(_ a: Point, _ b: Point, _ aspect: Double) -> Double {
        let s = scale(aspect)
        return hypot((a.x - b.x) * s.x, (a.y - b.y) * s.y)
    }

    static func distance(_ p: Point, _ a: Point, _ b: Point, _ aspect: Double) -> Double {
        let s = scale(aspect), dx = (b.x - a.x) * s.x, dy = (b.y - a.y) * s.y, px = (p.x - a.x) * s.x, py = (p.y - a.y) * s.y
        let length = dx * dx + dy * dy
        let t = length == 0 ? 0 : min(max((px * dx + py * dy) / length, 0), 1)
        return hypot(px - t * dx, py - t * dy)
    }

    /// Leaves out points within `tolerance` of the line without them (Douglas-Peucker).
    static func simplify(_ p: [Point], aspect: Double, tolerance: Double) -> [Point] {
        guard p.count > 2 else { return p }
        var keep = [Bool](repeating: false, count: p.count), spans = [(0, p.count - 1)]
        keep[0] = true; keep[p.count - 1] = true
        while let (from, to) = spans.popLast() {
            guard to - from > 1 else { continue }
            var far = 0.0, at = from
            for i in (from + 1)..<to { let d = distance(p[i], p[from], p[to], aspect); if d > far { far = d; at = i } }
            if far > tolerance { keep[at] = true; spans.append((from, at)); spans.append((at, to)) }
        }
        return zip(p, keep).filter(\.1).map(\.0)
    }

    /// The two barbs of an arrow that ends at `to`, for a picture of this size.
    public static func barbs(from: Point, to: Point, size: (width: Double, height: Double), length: Double) -> [Point] {
        let angle = atan2((to.y - from.y) * size.height, (to.x - from.x) * size.width)
        return [angle + .pi * 0.85, angle - .pi * 0.85].map { Point(to.x + cos($0) * length / size.width, to.y + sin($0) * length / size.height) }
    }

    /// The top shape within reach of a point, for rubbing out.
    public func shape(at p: Point, aspect: Double, reach: Double = 0.012) -> ID? {
        let s = Self.scale(aspect)
        return shapes.last { shape in
            let near = reach + shape.width / 2
            func along(_ q: [Point]) -> Bool {
                if q.count == 1 { return Self.distance(p, q[0], aspect) <= near }
                return zip(q, q.dropFirst()).contains { Self.distance(p, $0, $1, aspect) <= near }
            }
            guard let a = shape.points.first, let b = shape.points.last else { return false }
            switch shape.tool {
            case .pen, .highlighter, .line, .arrow: return along(shape.points)
            case .rectangle: return along([a, Point(b.x, a.y), b, Point(a.x, b.y), a])
            case .ellipse:
                let c = Point((a.x + b.x) / 2, (a.y + b.y) / 2), rx = abs(b.x - a.x) / 2, ry = abs(b.y - a.y) / 2
                return along((0...32).map { let t = Double($0) / 32 * 2 * .pi; return Point(c.x + cos(t) * rx, c.y + sin(t) * ry) })
            case .text:
                let lines = (shape.text ?? "").split(separator: "\n", omittingEmptySubsequences: false)
                let w = Double(lines.map(\.count).max() ?? 0) * shape.textHeight * 0.6, h = Double(lines.count) * shape.textHeight * 1.25
                let x = (p.x - a.x) * s.x, y = (p.y - a.y) * s.y
                return x >= -reach && x <= w + reach && y >= -reach && y <= h + reach
            }
        }?.id
    }
}

/// A markup being drawn, with undo and redo.
public struct MarkupHistory: Hashable, Sendable {
    public private(set) var now = Markup()
    private var past: [Markup] = [], future: [Markup] = []
    public init() {}
    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }

    public mutating func change(_ edit: (inout Markup) -> Void) {
        var next = now
        edit(&next)
        guard next != now else { return }
        past.append(now); future = []; now = next
    }
    public mutating func undo() { if let p = past.popLast() { future.append(now); now = p } }
    public mutating func redo() { if let f = future.popLast() { past.append(now); now = f } }
}

extension Archive {
    /// The record for a photo's marked-up copy: where and when the photo was taken, filed where it is. The photo itself
    /// stays as it was.
    public func markedUp(_ m: MediaItem, fileSize: Int, checksum: String, now: Date = Date()) -> MediaItem {
        var c = m
        c.id = newID(); c.kind = .photo; c.markupOf = m.id; c.deletedAt = nil
        c.fileName = FileNames.markedUp(m.fileName, as: "jpg", among: Set(liveMedia.map(\.fileName)))
        c.fileSize = fileSize; c.checksum = checksum; c.importedAt = now; c.capturedAt = m.capturedAt ?? m.importedAt
        c.needsReview = false
        return c
    }

    /// The record for a sheet's marked-up copy. It isn't one of the sheet's revisions, nor a drawing: those stay what
    /// was issued.
    public func markedUp(_ f: FileDocument, fileSize: Int, checksum: String, now: Date = Date()) -> FileDocument {
        var c = FileDocument(fileName: FileNames.markedUp(f.fileName, as: "pdf", among: Set(liveFiles.map(\.fileName))), fileSize: fileSize, checksum: checksum)
        c.importedAt = now; c.modifiedAt = now
        c.markupOf = f.id; c.assetID = f.assetID; c.category = "Document"; c.needsReview = false
        c.notes = "Marked-up copy of \(f.fileName)"
        return c
    }

    public func markedUpPhotos(of id: ID) -> [MediaItem] { media.values.filter { $0.markupOf == id && $0.deletedAt == nil }.sorted { $0.importedAt > $1.importedAt } }
    public func markedUpFiles(of id: ID) -> [FileDocument] { files.values.filter { $0.markupOf == id && $0.deletedAt == nil }.sorted { $0.importedAt > $1.importedAt } }
}

extension FileNames {
    /// "WS-001.pdf" is "WS-001 marked up.pdf", then "WS-001 marked up (2).pdf". A copy of a copy doesn't say it twice.
    static func markedUp(_ name: String, as ext: String, among used: Set<String>) -> String {
        var base = (name as NSString).deletingPathExtension
        base = base.replacingOccurrences(of: #" marked up( \(\d+\))?$"#, with: "", options: .regularExpression)
        var used = used
        return unique("\(base.isEmpty ? "Picture" : base) marked up.\(ext)", among: &used)
    }
}
