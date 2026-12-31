import Foundation

// 0.6: more of the Engineering Archive's features, ported from its server (backend/src) to run on the device.

/// An asset's service area: an optional polygon as GeoJSON text, shown on the map in the asset's type colour. As in the
/// web app (Asset.serviceAreaGeoJson), it's edited as text, and text that doesn't parse is skipped, never an error on
/// the map. GeoJSON puts longitude first.
public enum ServiceArea {
    public struct Point: Hashable, Sendable {
        public var latitude: Double
        public var longitude: Double
        public init(latitude: Double, longitude: Double) { self.latitude = latitude; self.longitude = longitude }
    }

    /// Every ring of a Polygon or MultiPolygon, alone, in a Feature or in a FeatureCollection. Rings with fewer than
    /// three valid points are left out. Empty when the text isn't GeoJSON or holds no polygon.
    public static func rings(_ geoJSON: String?) -> [[Point]] {
        guard let geoJSON, !geoJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let object = try? JSONSerialization.jsonObject(with: Data(geoJSON.utf8)) as? [String: Any] else { return [] }
        return rings(object)
    }

    /// Why the text won't do, for the editor; nil when it's empty (no service area) or has at least one polygon.
    public static func problem(_ geoJSON: String?) -> String? {
        guard let text = geoJSON?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        guard (try? JSONSerialization.jsonObject(with: Data(text.utf8))) is [String: Any] else {
            return "This isn't GeoJSON: paste a Polygon, MultiPolygon or a Feature holding one."
        }
        return rings(text).isEmpty ? "No polygon found: the GeoJSON needs a Polygon or MultiPolygon with at least three points." : nil
    }

    static func rings(_ object: [String: Any]) -> [[Point]] {
        switch object["type"] as? String {
        case "Feature":
            return (object["geometry"] as? [String: Any]).map(rings) ?? []
        case "FeatureCollection":
            return (object["features"] as? [[String: Any]] ?? []).flatMap(rings)
        case "GeometryCollection":
            return (object["geometries"] as? [[String: Any]] ?? []).flatMap(rings)
        case "Polygon":
            return polygon(object["coordinates"])
        case "MultiPolygon":
            return (object["coordinates"] as? [Any] ?? []).flatMap(polygon)
        default:
            return []
        }
    }

    static func polygon(_ coordinates: Any?) -> [[Point]] {
        (coordinates as? [Any] ?? []).compactMap { ring -> [Point]? in
            let points = (ring as? [Any] ?? []).compactMap { position -> Point? in
                guard let p = position as? [Any], p.count >= 2,
                      let lon = (p[0] as? NSNumber)?.doubleValue, let lat = (p[1] as? NSNumber)?.doubleValue,
                      Geo.isValid(latitude: lat, longitude: lon) else { return nil }
                return Point(latitude: lat, longitude: lon)
            }
            return points.count >= 3 ? points : nil
        }
    }
}

extension ServiceArea {
    /// One asset's service area, ready to draw.
    public struct Shape: Identifiable, Hashable, Sendable {
        public var asset: Asset
        public var rings: [[Point]]
        public var id: ID { asset.id }
    }
}

extension Archive {
    /// The assets with a service area, and its rings, for the map.
    public var serviceAreas: [ServiceArea.Shape] {
        liveAssets.compactMap { a in
            let rings = ServiceArea.rings(a.serviceAreaGeoJSON)
            return rings.isEmpty ? nil : ServiceArea.Shape(asset: a, rings: rings)
        }
    }
}

// MARK: - CSV import

extension CSV {
    /// Reads CSV (RFC 4180: quoted fields, doubled quotes, commas and line breaks inside quotes; a byte-order mark and
    /// blank lines are ignored) into rows keyed by the header, lowercased and trimmed.
    public static func parse(_ text: String) -> [[String: String]] {
        var records: [[String]] = []
        var record: [String] = []
        var field = ""
        var quoted = false
        var chars = Array(text)
        if chars.first == "\u{FEFF}" { chars.removeFirst() }
        var i = 0
        func endField() { record.append(field); field = "" }
        func endRecord() {
            endField()
            if !(record.count == 1 && record[0].trimmingCharacters(in: .whitespaces).isEmpty) { records.append(record) }
            record = []
        }
        while i < chars.count {
            let c = chars[i]
            if quoted {
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" { field.append("\""); i += 1 } else { quoted = false }
                } else {
                    field.append(c)
                }
            } else {
                switch c {
                case "\"": quoted = true
                case ",": endField()
                case "\r\n", "\n", "\r": endRecord()
                default: field.append(c)
                }
            }
            i += 1
        }
        if !field.isEmpty || !record.isEmpty { endRecord() }
        guard let header = records.first?.map({ $0.trimmingCharacters(in: .whitespaces).lowercased() }) else { return [] }
        return records.dropFirst().map { values in
            var row: [String: String] = [:]
            for (k, key) in header.enumerated() where !key.isEmpty && k < values.count { row[key] = values[k] }
            return row
        }
    }
}

/// What importing assets from CSV did.
public struct AssetImport: Hashable, Sendable {
    public var created = 0
    public var updated = 0
    public var warnings: [String] = []

    public init(created: Int = 0, updated: Int = 0, warnings: [String] = []) {
        self.created = created
        self.updated = updated
        self.warnings = warnings
    }
}

extension Archive {
    /// Imports assets from CSV, as the web app's "Import CSV" does: one row per asset, matched by name to update an
    /// existing one or create a new one; the type by its label (an unknown type is left unset, with a warning, rather
    /// than making a near-duplicate); the parent by name once every row exists, so rows can come in any order. Takes
    /// the web app's columns (name, type, parent, description, lat, lon, address) and As-Built's own export
    /// (latitude, longitude, notes, inspection_interval_days, last_inspected), so an export imports back.
    @discardableResult
    public mutating func importAssets(csv text: String, now: Date = Date()) -> AssetImport {
        var result = AssetImport()
        let rows = CSV.parse(text)
        guard !rows.isEmpty else {
            result.warnings.append("The CSV has no rows under its header.")
            return result
        }
        func value(_ row: [String: String], _ keys: String...) -> String? {
            for k in keys { if let v = row[k]?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty { return v } }
            return nil
        }
        let typeByLabel = Dictionary(assetTypes.values.map { ($0.label.lowercased(), $0.id) }, uniquingKeysWith: { a, _ in a })
        var byName = Dictionary(liveAssets.map { ($0.name, $0.id) }, uniquingKeysWith: { a, _ in a })
        func live(named name: String) -> ID? { byName[name] }

        // Pass 1: every named asset, created or updated.
        for (i, row) in rows.enumerated() {
            let line = i + 2
            guard let name = value(row, "name") else {
                result.warnings.append("Row \(line): no name, skipped")
                continue
            }
            var asset = live(named: name).flatMap { assets[$0] } ?? Asset(name: name)
            let isNew = assets[asset.id] == nil
            if let label = value(row, "type") {
                if let id = typeByLabel[label.lowercased()] { asset.typeID = id }
                else { result.warnings.append("Row \(line) (\(name)): asset type \"\(label)\" not found, left unset") }
            }
            if let notes = value(row, "description", "notes") { asset.notes = notes }
            if let address = value(row, "address") { asset.address = address }
            let lat = value(row, "lat", "latitude"), lon = value(row, "lon", "longitude")
            if lat != nil || lon != nil {
                if let la = lat.flatMap(Double.init), let lo = lon.flatMap(Double.init), Geo.isValid(latitude: la, longitude: lo) {
                    asset.latitude = la; asset.longitude = lo
                } else {
                    result.warnings.append("Row \(line) (\(name)): latitude and longitude need to be numbers on the map, left as they were")
                }
            }
            if let days = value(row, "inspection_interval_days", "inspect_every_days") {
                if let n = Int(days), n > 0 { asset.inspectionIntervalDays = n }
                else { result.warnings.append("Row \(line) (\(name)): inspection interval \"\(days)\" isn't a number of days, left as it was") }
            }
            if let last = value(row, "last_inspected"), let date = ISO8601DateFormatter().date(from: last) ?? CSV.dayOnly(last) {
                asset.lastInspectedAt = date
            }
            asset.updatedAt = now
            if isNew { asset.createdAt = now; result.created += 1 } else { result.updated += 1 }
            assets[asset.id] = asset
            if byName[asset.name] == nil { byName[asset.name] = asset.id }
            adoptLastInspection(of: asset.id)
        }

        // Pass 2: parents, by name, now that every row's asset exists.
        for (i, row) in rows.enumerated() {
            guard let name = value(row, "name"), let parentName = value(row, "parent"), let id = live(named: name) else { continue }
            guard let parent = live(named: parentName) else {
                result.warnings.append("Row \(i + 2) (\(name)): parent asset \"\(parentName)\" not found, left unset")
                continue
            }
            if parent == id || wouldLoop(asset: id, parent: parent) {
                result.warnings.append("Row \(i + 2) (\(name)): \"\(parentName)\" can't be its parent (it would be inside itself), left unset")
                continue
            }
            assets[id]?.parentID = parent
        }
        return result
    }
}

extension CSV {
    /// "2026-12-21", as people type dates in a spreadsheet.
    static func dayOnly(_ text: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: text)
    }
}

// MARK: - Drawings from files, and the title block

extension FileNames {
    /// A title from a file's name, as the web app's titleFromFileName: no extension, underscores and dashes as spaces.
    /// "WS-001_rev_B.pdf" is "WS 001 rev B".
    public static func title(fromFileName fileName: String) -> String {
        let base = (fileName as NSString).deletingPathExtension
        let spaced = base.replacingOccurrences(of: "[_-]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return spaced.isEmpty ? fileName : spaced
    }
}

extension Drawing {
    /// Fills the fields that are empty from what a title block says, leaving anything already typed alone (the web
    /// app's "Fill empty fields from the drawing"; here rules read it, free and offline). Returns the names of the
    /// fields it filled.
    @discardableResult
    public mutating func fillEmpty(from block: TitleBlock) -> [String] {
        var filled: [String] = []
        if (number ?? "").isEmpty, let n = block.number { number = n; filled.append("number") }
        if (revision ?? "").isEmpty, let r = block.revision { revision = r; filled.append("revision") }
        if title.trimmingCharacters(in: .whitespaces).isEmpty, let t = block.title { title = t; filled.append("title") }
        return filled
    }
}

extension Archive {
    /// Files typed Drawing that aren't a drawing yet.
    public var drawingFilesWithoutDrawings: [FileDocument] {
        let linked = Set(drawings.values.filter { $0.deletedAt == nil }.compactMap(\.fileID))
        return liveFiles.filter { ($0.category ?? "").caseInsensitiveCompare("Drawing") == .orderedSame && !linked.contains($0.id) }
    }

    /// Turns every file typed Drawing into a drawing, as the web app's "Import" on the Drawings page: the file stays
    /// where it is and the drawing links to it, on the file's asset, with its revision. Where the file has text, its
    /// title block fills the number, revision and title; otherwise the title comes from the file's name.
    @discardableResult
    public mutating func makeDrawingsFromFiles(now: Date = Date()) -> [ID] {
        var made: [ID] = []
        for f in drawingFilesWithoutDrawings {
            var d = Drawing()
            d.fileID = f.id
            d.revision = f.revisionLabel
            if let a = f.assetID, asset(a) != nil { d.assetIDs = [a] }
            if let text = f.text, !text.isEmpty { d.fillEmpty(from: TitleBlock.read(text)) }
            if d.title.trimmingCharacters(in: .whitespaces).isEmpty { d.title = FileNames.title(fromFileName: f.fileName) }
            d.createdAt = now; d.updatedAt = now
            drawings[d.id] = d
            made.append(d.id)
        }
        return made
    }
}

// MARK: - File review

extension Archive {
    /// Files waiting for review (the web app's File Review page), newest first.
    public var filesToReview: [FileDocument] { liveFiles.filter(\.needsReview) }

    /// Everything waiting for review: photos, videos and files, as the web app's "Waiting for review" counts them. The one
    /// number for the sidebar, the dashboard and the widgets, so they can't differ.
    public var toReview: Int {
        media.values.lazy.filter { $0.deletedAt == nil && $0.needsReview }.count + files.values.lazy.filter { $0.deletedAt == nil && $0.needsReview }.count
    }

    /// Marks files reviewed, optionally filing them all on one asset or giving them one type at the same time.
    public mutating func review(files ids: [ID], assetID: ID? = nil, category: String? = nil) {
        for id in ids where files[id]?.deletedAt == nil {
            if let assetID { files[id]?.assetID = assetID }
            if let category { files[id]?.category = category }
            files[id]?.needsReview = false
        }
    }
}
