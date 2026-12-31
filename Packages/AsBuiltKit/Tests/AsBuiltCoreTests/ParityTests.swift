import Foundation
import XCTest
@testable import AsBuiltCore

final class ParityTests: XCTestCase {
    func testServiceAreas() {
        let polygon = #"{"type":"Polygon","coordinates":[[[145.40,-36.38],[145.45,-36.38],[145.45,-36.34],[145.40,-36.38]]]}"#
        let rings = ServiceArea.rings(polygon)
        XCTAssertEqual(rings.count, 1)
        XCTAssertEqual(rings[0].count, 4)
        XCTAssertEqual(rings[0][1], ServiceArea.Point(latitude: -36.38, longitude: 145.45), "GeoJSON is longitude first")
        let feature = #"{"type":"Feature","properties":{},"geometry":\#(polygon)}"#
        XCTAssertEqual(ServiceArea.rings(feature), rings)
        let multi = #"{"type":"MultiPolygon","coordinates":[[[[1,1],[2,1],[2,2]]],[[[5,5],[6,5],[6,6],[5,6]]]]}"#
        XCTAssertEqual(ServiceArea.rings(multi).map(\.count), [3, 4])
        let collection = #"{"type":"FeatureCollection","features":[\#(feature),{"type":"Feature","geometry":{"type":"Point","coordinates":[1,2]}}]}"#
        XCTAssertEqual(ServiceArea.rings(collection), rings)
        // Skipped, never thrown: nothing to draw.
        XCTAssertEqual(ServiceArea.rings("not json"), [])
        XCTAssertEqual(ServiceArea.rings(#"{"type":"Point","coordinates":[1,2]}"#), [])
        XCTAssertEqual(ServiceArea.rings(#"{"type":"Polygon","coordinates":[[[1,1],[2,2]]]}"#), [], "a ring needs three points")
        XCTAssertEqual(ServiceArea.rings(#"{"type":"Polygon","coordinates":[[[1,100],[2,2],[3,3]]]}"#), [], "latitude 100 isn't on Earth")
        XCTAssertNil(ServiceArea.problem(nil))
        XCTAssertNil(ServiceArea.problem("  "))
        XCTAssertNil(ServiceArea.problem(polygon))
        XCTAssertNotNil(ServiceArea.problem("{oops"))
        XCTAssertNotNil(ServiceArea.problem(#"{"type":"Point","coordinates":[1,2]}"#))

        var a = Archive()
        var x = Asset(name: "Zone 1"); x.serviceAreaGeoJSON = polygon
        a.assets[x.id] = x
        a.assets[newID()] = Asset(name: "No area")
        XCTAssertEqual(a.serviceAreas.map(\.asset.name), ["Zone 1"])
        // An older record without the field still decodes.
        XCTAssertNoThrow(try Records.decode(Asset.self, from: Data(#"{"name":"Old"}"#.utf8)))
    }

    func testCSVParse() {
        let text = "\u{FEFF}Name, Type ,notes\r\n\"Pump, No. 1\",Pump,\"Says \"\"hi\"\"\non two lines\"\r\n\r\nTank,,\n"
        let rows = CSV.parse(text)
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0]["name"], "Pump, No. 1")
        XCTAssertEqual(rows[0]["type"], "Pump")
        XCTAssertEqual(rows[0]["notes"], "Says \"hi\"\non two lines")
        XCTAssertEqual(rows[1]["name"], "Tank")
        XCTAssertEqual(CSV.parse(""), [])
    }

    func testImportAssets() {
        var a = Archive()
        let pump = AssetType(label: "Pump station")
        a.assetTypes[pump.id] = pump
        let existing = Asset(name: "Reservoir 2", address: "Old address")
        a.assets[existing.id] = existing

        // The web app's columns; the child comes before its parent; one unknown type, one missing name, one bad parent.
        let csv = """
        name,type,parent,description,lat,lon,address
        Inlet valve,Valve,Reservoir 2,,,,
        Reservoir 2,,,Main storage,-36.36,145.42,
        PS 4,pump station,Nowhere,,,,1 Main St
        ,Pump station,,,,,
        Loop,,Loop,,,,
        Bad place,,,,abc,145,
        """
        let r = a.importAssets(csv: csv)
        XCTAssertEqual(r.created, 4)
        XCTAssertEqual(r.updated, 1)
        let named = Dictionary(a.liveAssets.map { ($0.name, $0) }, uniquingKeysWith: { x, _ in x })
        XCTAssertEqual(named["Reservoir 2"]?.id, existing.id, "matched by name, not duplicated")
        XCTAssertEqual(named["Reservoir 2"]?.notes, "Main storage")
        XCTAssertEqual(named["Reservoir 2"]?.address, "Old address", "an empty cell leaves the field as it was")
        XCTAssertEqual(named["Reservoir 2"]?.latitude, -36.36)
        XCTAssertEqual(named["Inlet valve"]?.parentID, existing.id, "a parent later in the file still links")
        XCTAssertNil(named["Inlet valve"]?.typeID)
        XCTAssertEqual(named["PS 4"]?.typeID, pump.id, "type labels match whatever the case")
        XCTAssertNil(named["PS 4"]?.parentID)
        XCTAssertNil(named["Loop"]?.parentID)
        XCTAssertNil(named["Bad place"]?.latitude)
        XCTAssertEqual(r.warnings.count, 5)
        XCTAssertTrue(r.warnings.contains { $0.hasPrefix("Row 2 (Inlet valve): asset type \"Valve\"") })
        XCTAssertTrue(r.warnings.contains { $0.hasPrefix("Row 5:") })

        // A parent that would put an asset inside itself is refused.
        var b = Archive()
        _ = b.importAssets(csv: "name,parent\nA,\nB,A\n")
        let r2 = b.importAssets(csv: "name,parent\nA,B\n")
        XCTAssertTrue(r2.warnings.first?.contains("inside itself") ?? false)

        // As-Built's own export imports back into an empty archive, the same.
        let demo = Demo.archive()
        var copy = Archive()
        copy.assetTypes = demo.assetTypes
        let back = copy.importAssets(csv: CSV.assets(demo))
        XCTAssertEqual(back.created, demo.liveAssets.count)
        XCTAssertEqual(back.warnings, [])
        XCTAssertEqual(CSV.assets(copy), CSV.assets(demo))

        var empty = Archive()
        XCTAssertEqual(empty.importAssets(csv: "name\n").warnings.count, 1)
    }

    func testDrawingsFromFiles() {
        var a = Archive()
        let site = Asset(name: "WTP")
        a.assets[site.id] = site
        var withText = FileDocument(fileName: "scan.pdf")
        withText.category = "Drawing"; withText.assetID = site.id; withText.revisionLabel = "C"
        withText.text = "PROJECT\nDRAWING NO: WS-104\nREV: B\nTITLE: CLEAR WATER TANK GENERAL ARRANGEMENT"
        var named = FileDocument(fileName: "WS-001_inlet_works.pdf"); named.category = "drawing"
        var already = FileDocument(fileName: "x.pdf"); already.category = "Drawing"
        var report = FileDocument(fileName: "report.pdf"); report.category = "Report"
        for f in [withText, named, already, report] { a.files[f.id] = f }
        var linked = Drawing(title: "Existing"); linked.fileID = already.id
        a.drawings[linked.id] = linked

        XCTAssertEqual(Set(a.drawingFilesWithoutDrawings.map(\.id)), [withText.id, named.id])
        let made = a.makeDrawingsFromFiles()
        XCTAssertEqual(made.count, 2)
        let fromText = a.drawings.values.first { $0.fileID == withText.id }!
        XCTAssertEqual(fromText.number, "WS-104")
        XCTAssertEqual(fromText.revision, "C", "the file's own revision label wins over the title block")
        XCTAssertEqual(fromText.assetIDs, [site.id])
        XCTAssertFalse(fromText.title.isEmpty)
        let fromName = a.drawings.values.first { $0.fileID == named.id }!
        XCTAssertEqual(fromName.title, "WS 001 inlet works")
        XCTAssertEqual(a.makeDrawingsFromFiles(), [], "running it again makes nothing new")
        XCTAssertEqual(FileNames.title(fromFileName: "___.pdf"), "___.pdf")
    }

    func testFillEmptyFromTitleBlock() {
        var d = Drawing(title: "")
        d.revision = "A"
        let filled = d.fillEmpty(from: TitleBlock(number: "C-201", revision: "B", title: "Pump station plan"))
        XCTAssertEqual(filled, ["number", "title"])
        XCTAssertEqual(d.number, "C-201")
        XCTAssertEqual(d.revision, "A", "typed fields are left alone")
        XCTAssertEqual(d.title, "Pump station plan")
        XCTAssertEqual(d.fillEmpty(from: TitleBlock()), [])
    }

    func testReviewFiles() {
        var a = Archive()
        let site = Asset(name: "Site")
        a.assets[site.id] = site
        let f1 = FileDocument(fileName: "a.pdf"), f2 = FileDocument(fileName: "b.pdf")
        var done = FileDocument(fileName: "c.pdf"); done.needsReview = false
        for f in [f1, f2, done] { a.files[f.id] = f }
        XCTAssertEqual(Set(a.filesToReview.map(\.id)), [f1.id, f2.id])
        a.review(files: [f1.id], assetID: site.id, category: "Report")
        XCTAssertEqual(a.files[f1.id]?.assetID, site.id)
        XCTAssertEqual(a.files[f1.id]?.category, "Report")
        XCTAssertEqual(a.filesToReview.map(\.id), [f2.id])
        a.review(files: [f2.id])
        XCTAssertNil(a.files[f2.id]?.assetID)
        XCTAssertTrue(a.filesToReview.isEmpty)
    }

    /// 0.17.3: one number everywhere, files and all, and nothing in the Trash.
    func testToReviewCountsPhotosAndFiles() {
        var a = Archive()
        for n in 0..<15 { a.files["f\(n)"] = FileDocument(id: "f\(n)", fileName: "\(n).pdf") }
        for id in ["m", "seen", "gone"] { a.media[id] = MediaItem(id: id, fileName: id, kind: .photo) }
        a.media["seen"]!.needsReview = false
        a.media["gone"]!.deletedAt = Date()
        XCTAssertEqual(a.toReview, 16)
        XCTAssertEqual(Glance(a).toReview, 16)
        let s = a.dashboard()
        XCTAssertEqual(s.mediaToReview + s.filesToReview, 16)
        a.review(files: ["f0"]); a.trash(file: "f1"); a.review(media: ["m"], done: true)
        XCTAssertEqual(a.toReview, 13)
    }
}
