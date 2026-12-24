import Foundation

/// 0.11: a note on a spot of a drawing's page, with a photo if there is one. The PDF itself is never changed.
/// The Engineering Archive's DrawingPin (2.8).
public struct DrawingPin: Record, Hashable, Identifiable {
    public init() {}
    public var id: ID = newID()
    public var drawingID: ID = ""
    /// The page of its PDF, from 1.
    public var page: Int = 1
    /// Where on the page as it's seen: fractions of its width and height, from the top left.
    public var x: Double = 0
    public var y: Double = 0
    public var text: String?
    public var mediaID: ID?
    public var resolved: Bool = false
    public var createdBy: String?
    public var createdAt: Date = Date()

    public init(id: ID = newID(), drawingID: ID, page: Int = 1, x: Double, y: Double, text: String? = nil, mediaID: ID? = nil) {
        self.id = id; self.drawingID = drawingID; self.page = page; self.x = x; self.y = y; self.text = text; self.mediaID = mediaID
    }
}

extension Archive {
    /// A drawing's pins in the order they were added, which is how they're numbered.
    public func pins(on drawingID: ID) -> [DrawingPin] {
        pins.values.filter { $0.drawingID == drawingID }.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
    }

    /// Whether a pin says something: it needs a note or a photo that's in the archive.
    public func canSave(_ pin: DrawingPin) -> Bool {
        guard let d = drawings[pin.drawingID], d.deletedAt == nil, pin.page >= 1, (0...1).contains(pin.x), (0...1).contains(pin.y) else { return false }
        let photo = pin.mediaID.flatMap { media[$0] }.map { $0.deletedAt == nil } ?? false
        return photo || !(pin.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Adds a pin or saves changes to one.
    @discardableResult
    public mutating func save(_ pin: DrawingPin) -> Bool {
        guard canSave(pin) else { return false }
        var p = pin
        let t = (p.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        p.text = t.isEmpty ? nil : t
        pins[p.id] = p
        return true
    }
}
