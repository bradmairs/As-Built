import Foundation

/// A small sample archive, for trying the app (Settings → Load demo archive), App Review and screenshots. Every id
/// starts with "demo-", so it can be taken out again without touching the person's own records. The app draws the
/// demo pictures itself; there are no files to ship.
public enum Demo {
    public static let prefix = "demo-"
    public static func isDemo(_ id: ID) -> Bool { id.hasPrefix(prefix) }

    public static func archive(now: Date = Date()) -> Archive {
        var a = Archive()
        let day = 86_400.0
        func t(_ id: String, _ label: String, _ color: String, _ symbol: String) -> AssetType {
            AssetType(id: prefix + id, label: label, color: color, symbol: symbol)
        }
        let types = [t("type-reservoir", "Reservoir", "#1d4ed8", "drop"), t("type-pump", "Pump station", "#0891b2", "gearshape.2"),
                     t("type-pipeline", "Pipeline", "#16a34a", "point.topleft.down.to.point.bottomright.curvepath"),
                     t("type-treatment", "Treatment plant", "#9333ea", "building.columns")]
        types.forEach { a.assetTypes[$0.id] = $0 }

        func asset(_ id: String, _ name: String, _ type: String, _ lat: Double, _ lon: Double, parent: String? = nil,
                   every: Int? = nil, last: Double? = nil, address: String? = nil, notes: String? = nil) -> Asset {
            var x = Asset(id: prefix + id, name: name, typeID: prefix + type, parentID: parent.map { prefix + $0 }, notes: notes,
                          address: address, latitude: lat, longitude: lon, inspectionIntervalDays: every,
                          lastInspectedAt: last.map { now.addingTimeInterval(-$0 * day) }, createdAt: now.addingTimeInterval(-400 * day))
            x.updatedAt = x.createdAt
            return x
        }
        let assets = [
            asset("res2", "Reservoir 2", "type-reservoir", -36.3785, 145.4120, every: 180, last: 200, address: "Hill Rd, Shepparton",
                  notes: "4 ML concrete tank, roof replaced 2019."),
            asset("res2-inlet", "Reservoir 2 inlet valve chamber", "type-reservoir", -36.3787, 145.4124, parent: "res2", every: 90, last: 30),
            asset("ps4", "Pump Station 4", "type-pump", -36.3601, 145.3988, every: 30, last: 12, address: "Riverside Dr",
                  notes: "Two duty/standby pumps, 15 kW."),
            asset("main-north", "North rising main", "type-pipeline", -36.3700, 145.4050, notes: "DN300 DICL, 2.4 km."),
            asset("wtp", "Water treatment plant", "type-treatment", -36.3920, 145.4301, every: 365, last: 340),
        ]
        assets.forEach { a.assets[$0.id] = $0 }

        let photos: [(String, String, String?, Double, [String], String?)] = [
            ("roof", "Reservoir roof hatch", "res2", 3, ["roof", "access"], "Hatch seal worn on the north side."),
            ("inlet", "Inlet valve", "res2-inlet", 30, ["valve"], nil),
            ("pumps", "Duty pump", "ps4", 12, ["pump", "electrical"], "Bearing noise on pump 1."),
            ("switchboard", "Switchboard", "ps4", 12, ["electrical"], nil),
            ("scour", "Scour valve", "main-north", 45, ["valve"], nil),
            ("filters", "Filter gallery", "wtp", 60, ["filters"], nil),
            ("new", "Site photo", nil, 0, [], nil),
        ]
        for (i, p) in photos.enumerated() {
            var m = MediaItem(id: prefix + "photo-" + p.0, fileName: "\(p.1).jpg", kind: .photo, fileSize: 2_400_000 + i * 131_072,
                              checksum: "demo\(i)", capturedAt: now.addingTimeInterval(-p.3 * day - 3600), importedAt: now.addingTimeInterval(-p.3 * day))
            if let at = p.2.flatMap({ a.assets[prefix + $0] }) {
                m.latitude = (at.latitude ?? 0) + 0.0002; m.longitude = (at.longitude ?? 0) - 0.0001
                m.assetID = at.id; m.needsReview = false
            } else {
                m.latitude = -36.3650; m.longitude = 145.4000; m.needsReview = true
            }
            m.width = 4032; m.height = 3024; m.cameraMake = "Apple"; m.cameraModel = "iPhone"
            m.tags = p.4; m.caption = p.5; m.placeName = "Shepparton VIC"
            a.media[m.id] = m
        }

        var report = FileDocument(id: prefix + "file-report", fileName: "Reservoir 2 condition assessment.pdf", fileSize: 1_850_000,
                                  checksum: "demo-f1", importedAt: now.addingTimeInterval(-20 * day))
        report.assetID = prefix + "res2"; report.needsReview = false; report.category = "Report"
        report.text = "Condition assessment. Reservoir 2. Roof sheeting fair, hatch seal to replace within 6 months."
        var sheet = FileDocument(id: prefix + "file-dwg", fileName: "WS-001 Site plan.pdf", fileSize: 640_000, checksum: "demo-f2",
                                 importedAt: now.addingTimeInterval(-50 * day))
        sheet.needsReview = false; sheet.category = "Drawing"; sheet.text = "DRAWING NO WS-001 REV B TITLE Reservoir 2 site plan"
        [report, sheet].forEach { a.files[$0.id] = $0 }

        var d1 = Drawing(id: prefix + "dwg-ws001b", number: "WS-001", title: "Reservoir 2 site plan", revision: "B", createdAt: now.addingTimeInterval(-50 * day))
        d1.discipline = "Civil"; d1.status = "As built"; d1.fileID = sheet.id; d1.assetIDs = [prefix + "res2"]
        d1.drawingDate = now.addingTimeInterval(-300 * day)
        var d0 = Drawing(id: prefix + "dwg-ws001a", number: "WS-001", title: "Reservoir 2 site plan", revision: "A", createdAt: now.addingTimeInterval(-500 * day))
        d0.discipline = "Civil"; d0.status = "Superseded"; d0.assetIDs = [prefix + "res2"]
        var d2 = Drawing(id: prefix + "dwg-ps-m01", number: "PS4-M-01", title: "Pump Station 4 mechanical layout", revision: "2", createdAt: now.addingTimeInterval(-90 * day))
        d2.discipline = "Mechanical"; d2.status = "As built"; d2.assetTypeIDs = [prefix + "type-pump"]; d2.assetIDs = [prefix + "ps4"]
        [d0, d1, d2].forEach { a.drawings[$0.id] = $0 }

        let note = NoteLink(id: prefix + "note-ps4", url: "https://example.com/ps4-maintenance", label: "Pump Station 4 maintenance log", assetID: prefix + "ps4")
        a.notes[note.id] = note
        return a
    }

    /// Takes the demo records out, leaving everything else.
    public static func remove(from a: inout Archive) {
        a.assetTypes = a.assetTypes.filter { !isDemo($0.key) }
        a.assets = a.assets.filter { !isDemo($0.key) }
        a.media = a.media.filter { !isDemo($0.key) }
        a.files = a.files.filter { !isDemo($0.key) }
        a.drawings = a.drawings.filter { !isDemo($0.key) }
        a.drawingSets = a.drawingSets.filter { !isDemo($0.key) }
        a.notes = a.notes.filter { !isDemo($0.key) }
        // A record of the person's own that pointed at a demo asset or type points nowhere now.
        for (id, m) in a.media where m.assetID.map(isDemo) ?? false { a.media[id]?.assetID = nil }
        for (id, f) in a.files where f.assetID.map(isDemo) ?? false { a.files[id]?.assetID = nil }
        for (id, x) in a.assets {
            if x.typeID.map(isDemo) ?? false { a.assets[id]?.typeID = nil }
            if x.parentID.map(isDemo) ?? false { a.assets[id]?.parentID = nil }
        }
    }

    public static func merge(into a: inout Archive, now: Date = Date()) {
        let d = archive(now: now)
        a.assetTypes.merge(d.assetTypes) { $1 }
        a.assets.merge(d.assets) { $1 }
        a.media.merge(d.media) { $1 }
        a.files.merge(d.files) { $1 }
        a.drawings.merge(d.drawings) { $1 }
        a.notes.merge(d.notes) { $1 }
    }
}
