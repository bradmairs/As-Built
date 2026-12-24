import Foundation

/// 0.12: a sheet of sticky labels, in millimetres, as the label makers give them.
public struct LabelSheet: Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    /// The paper, in millimetres.
    public let paper: (width: Double, height: Double)
    public let columns: Int, rows: Int
    public let width: Double, height: Double
    public let left: Double, top: Double
    public let gapX: Double, gapY: Double

    public static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    public func hash(into h: inout Hasher) { h.combine(id) }

    public var perPage: Int { columns * rows }

    public static let all: [LabelSheet] = [
        .init(id: "a4-21", name: "A4, 21 labels (63.5 × 38.1 mm, L7160)", paper: (210, 297), columns: 3, rows: 7, width: 63.5, height: 38.1, left: 7.25, top: 15.15, gapX: 2.5, gapY: 0),
        .init(id: "a4-14", name: "A4, 14 labels (99.1 × 38.1 mm, L7163)", paper: (210, 297), columns: 2, rows: 7, width: 99.1, height: 38.1, left: 4.65, top: 15.15, gapX: 2.5, gapY: 0),
        .init(id: "a4-8", name: "A4, 8 labels (99.1 × 67.7 mm, L7165)", paper: (210, 297), columns: 2, rows: 4, width: 99.1, height: 67.7, left: 4.65, top: 13.1, gapX: 2.5, gapY: 0),
        .init(id: "letter-10", name: "US Letter, 10 labels (4 × 2 in, 5163)", paper: (215.9, 279.4), columns: 2, rows: 5, width: 101.6, height: 50.8, left: 3.95, top: 12.7, gapX: 4.8, gapY: 0),
    ]

    public struct Place: Hashable, Sendable { public let page: Int; public let x: Double, y: Double, width: Double, height: Double }

    private static let point = 72 / 25.4
    public var pageSize: (width: Double, height: Double) { (paper.width * Self.point, paper.height * Self.point) }

    /// Where the nth label goes, in points from the bottom left of its page as a PDF has it. `used` labels are already
    /// gone from the first sheet.
    public func place(_ n: Int, used: Int = 0) -> Place {
        let at = n + min(max(used, 0), perPage - 1)
        let onPage = at % perPage, column = onPage % columns, row = onPage / columns
        let x = left + Double(column) * (width + gapX), fromTop = top + Double(row) * (height + gapY)
        return Place(page: at / perPage, x: x * Self.point, y: (paper.height - fromTop - height) * Self.point, width: width * Self.point, height: height * Self.point)
    }
}

extension Archive {
    /// What a scanned label is for: one of As-Built's own links, or the web app's `<address>/assets/<id>`, if it's here.
    public func scanned(_ text: String) -> RecordLink? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), let scheme = url.scheme?.lowercased() else { return nil }
        var found: RecordLink?
        if ["asbuilt", "asbuiltsiris"].contains(scheme), let kind = url.host.flatMap({ RecordLink.Kind(rawValue: $0.lowercased()) }) {
            found = RecordLink(kind, url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        } else if ["http", "https"].contains(scheme) {
            let parts = url.path.split(separator: "/").map(String.init)
            if parts.count >= 2, parts[parts.count - 2] == "assets" { found = RecordLink(.asset, parts[parts.count - 1]) }
        }
        guard let link = found else { return nil }
        let here: Bool
        switch link.kind {
        case .asset: here = asset(link.id) != nil
        case .drawing: here = drawings[link.id].map { $0.deletedAt == nil } ?? false
        case .file: here = files[link.id].map { $0.deletedAt == nil } ?? false
        case .media: here = media[link.id].map { $0.deletedAt == nil } ?? false
        }
        return here ? link : nil
    }
}
