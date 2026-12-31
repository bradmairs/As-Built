import Foundation

/// 0.17: something measured on site with the LiDAR sensor, kept on the photo it's drawn on. Points are in metres with y
/// straight up, as ARKit gives them.
public struct SiteMeasurement: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case distance, height, path, area

        public var title: String {
            switch self {
            case .distance: return "Distance"
            case .height: return "Height"
            case .path: return "Run"
            case .area: return "Area"
            }
        }
        public var symbol: String {
            switch self {
            case .distance: return "ruler"
            case .height: return "arrow.up.and.down"
            case .path: return "point.topleft.down.to.point.bottomright.curvepath"
            case .area: return "skew"
            }
        }
        /// The fewest points that make one.
        public var points: Int { self == .area ? 3 : 2 }
        /// Whether it's finished by its last point, or goes on until the person says.
        public var isOpenEnded: Bool { self == .path || self == .area }
    }

    public struct Point: Codable, Hashable, Sendable {
        public var x, y, z: Double
        public init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
        public func distance(to p: Point) -> Double { ((x - p.x) * (x - p.x) + (y - p.y) * (y - p.y) + (z - p.z) * (z - p.z)).squareRoot() }

        /// How far it is from here, going `toward` (one metre long), to the flat surface last found at `surface`. For drawing
        /// the ring between the sensor's readings, never for measuring. Where the surface can't say (seen edge on, behind, or
        /// suddenly much nearer or farther) it's as far as it was.
        public func reach(toward d: Point, surface s: Point, facing n: Point) -> Double {
            let last = distance(to: s), across = d.x * n.x + d.y * n.y + d.z * n.z
            guard abs(across) > 0.1 else { return last }
            let t = ((s.x - x) * n.x + (s.y - y) * n.y + (s.z - z) * n.z) / across
            return t > last / 1.5 && t < last * 1.5 ? t : last
        }
    }

    public var id: ID
    public var kind: Kind
    public var points: [Point]
    /// What it is, in the person's words ("Inlet pipe").
    public var label: String?

    public init(id: ID = newID(), kind: Kind, points: [Point], label: String? = nil) {
        self.id = id; self.kind = kind; self.points = points; self.label = label
    }

    public var isComplete: Bool { points.count >= kind.points }

    /// Metres, or square metres for an area. Nothing until it's complete.
    public var value: Double {
        guard isComplete, let a = points.first, let b = points.last else { return 0 }
        switch kind {
        case .distance: return a.distance(to: b)
        case .height: return abs(b.y - a.y)
        case .path: return zip(points, points.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
        case .area:
            // Newell's: right for any flat shape however it's tilted, and close for one that's nearly flat.
            var n = Point(0, 0, 0)
            for i in points.indices {
                let p = points[i], q = points[(i + 1) % points.count]
                n.x += (p.y - q.y) * (p.z + q.z); n.y += (p.z - q.z) * (p.x + q.x); n.z += (p.x - q.x) * (p.y + q.y)
            }
            return n.distance(to: Point(0, 0, 0)) / 2
        }
    }

    /// How far down it goes from the first point to the last (up is less than zero), and how far along the level.
    public var fall: Double { points.isEmpty ? 0 : points[0].y - points[points.count - 1].y }
    public var level: Double {
        guard let a = points.first, let b = points.last else { return 0 }
        return ((a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z)).squareRoot()
    }

    /// The value as words: "1.24 m", "845 mm", "3.20 m²"; or in feet and inches.
    public func text(imperial: Bool = false) -> String { kind == .area ? Self.area(value, imperial: imperial) : Self.length(value, imperial: imperial) }

    /// What else is worth knowing: a distance's fall and grade, a run's fall, an area's edge.
    public func detail(imperial: Bool = false) -> String? {
        guard isComplete else { return nil }
        switch kind {
        case .height: return nil
        case .distance, .path:
            // Less than the sensor can tell is level.
            guard abs(fall) >= 0.01 else { return "Level" }
            let up = fall < 0 ? "Rises" : "Falls", steep = abs(fall)
            guard level >= 0.05 else { return "Straight \(fall < 0 ? "up" : "down")" }
            let run = level / steep
            let grade = run >= 1 ? "1 in \(run >= 10 ? String(Int(run.rounded())) : Self.trim(run))" : "\(Int((atan2(steep, level) * 180 / .pi).rounded()))°"
            return "\(up) \(Self.length(steep, imperial: imperial)), \(grade)"
        case .area:
            let around = zip(points, points.dropFirst() + points.prefix(1)).reduce(0) { $0 + $1.0.distance(to: $1.1) }
            return "\(Self.length(around, imperial: imperial)) around"
        }
    }

    public var name: String { (label?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? kind.title }

    private static func trim(_ v: Double) -> String { let s = String(format: "%.1f", v); return s.hasSuffix(".0") ? String(s.dropLast(2)) : s }

    /// To the centimetre, or five millimetres when it's short: no finer than the sensor.
    public static func length(_ m: Double, imperial: Bool = false) -> String {
        if imperial {
            let half = (m / 0.0254 * 2).rounded() / 2
            let feet = Int(half / 12), inches = half - Double(feet) * 12
            return feet == 0 ? "\(trim(inches)) in" : "\(feet) ft \(trim(inches)) in"
        }
        let mm = (m * 200).rounded() * 5
        return mm < 1000 ? "\(Int(mm)) mm" : String(format: "%.2f m", m)
    }
    public static func area(_ m2: Double, imperial: Bool = false) -> String {
        imperial ? String(format: "%.1f ft²", m2 / 0.09290304) : String(format: "%.2f m²", m2)
    }

    /// Several as a caption: "Inlet pipe 1.24 m · Area 3.20 m²".
    public static func caption(_ all: [SiteMeasurement], imperial: Bool = false) -> String {
        all.map { "\($0.name) \($0.text(imperial: imperial))" }.joined(separator: " · ")
    }
}

extension Archive {
    /// Photos with measurements on an asset (and its parts), newest first.
    public func measured(on assetID: ID, includingParts: Bool = true) -> [MediaItem] {
        let inside = includingParts ? Set(subtree(of: assetID)) : [assetID]
        return liveMedia.filter { m in m.measurements?.isEmpty == false && m.assetID.map(inside.contains) == true }
    }

    /// Puts measurements on a photo, with a caption made from them. The person's own words go first.
    public mutating func measure(_ all: [SiteMeasurement], on mediaID: ID, note: String? = nil, imperial: Bool = false) {
        guard media[mediaID] != nil, !all.isEmpty else { return }
        let words = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines), figures = SiteMeasurement.caption(all, imperial: imperial)
        media[mediaID]?.measurements = all
        media[mediaID]?.measuredImperial = imperial ? true : nil
        media[mediaID]?.caption = words.isEmpty ? figures : "\(words): \(figures)"
        addAutoTags(["Measured"], to: mediaID)
        media[mediaID]?.autoTaggedAt = nil // what's in the picture is still to be looked at
    }
}
