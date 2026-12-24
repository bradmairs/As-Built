import Foundation
import XCTest
@testable import AsBuiltCore

/// 0.13: an export that can be put back, and two revisions compared.
final class KeepTests: XCTestCase {
    private func none(_: Data, _: Int) -> Data? { nil }

    private func full() -> Archive {
        var a = Demo.archive()
        a.checklists["c"] = Checklist(id: "c", name: "Monthly", typeID: a.assetTypes.keys.sorted()[0], items: ["Look"])
        a.save(DrawingPin(id: "p", drawingID: a.liveDrawings[0].id, x: 0.5, y: 0.5, text: "Here"))
        _ = try? a.recordInspection(on: a.liveAssets[0].id, at: Date(timeIntervalSince1970: 1_780_000_000), condition: 2, notes: "Fine")
        a.settings.matchRadiusMeters = 75
        return a
    }

    func testAnExportComesBackWhole() throws {
        let a = full()
        let data = try Backup(of: a, names: ["x": "media/x.jpg"]).data()
        let b = try Backup(data)
        XCTAssertEqual(b.archive, a); XCTAssertEqual(b.names, ["x": "media/x.jpg"]); XCTAssertEqual(b.unreadable, 0); XCTAssertNotNil(b.made)
        var empty = Archive()
        let r = empty.restore(from: b)
        XCTAssertEqual(empty, a); XCTAssertEqual(r.assets, a.assets.count); XCTAssertEqual(r.photos, a.media.count)
        XCTAssertEqual(empty.restore(from: b).total, 0, "twice is the same as once"); XCTAssertEqual(empty, a)
    }

    func testRestoringNeverChangesWhatsHere() throws {
        var a = Archive()
        a.assetTypes["t"] = AssetType(id: "t", label: "Pump station")
        a.assets["edited"] = Asset(id: "edited", name: "Old name"); a.assets["lost"] = Asset(id: "lost", name: "Lost", typeID: "t"); a.assets["binned"] = Asset(id: "binned", name: "Binned")
        var m = MediaItem(id: "m", fileName: "a.jpg", kind: .photo); m.assetID = "binned"; a.media["m"] = m
        a.assets["trashed"] = Asset(id: "trashed", name: "Trashed"); a.assets["trashed"]!.deletedAt = Date()
        a.drawings["d"] = Drawing(id: "d", title: "GA"); a.drawings["d"]!.assetTypeIDs = ["t"]
        let backup = try Backup(Backup(of: a, names: [:]).data())
        XCTAssertNil(backup.archive.assets["trashed"], "not what was in the Trash")

        var now = a
        now.assetTypes = ["other": AssetType(id: "other", label: "pump Station")] // made again by hand
        now.assets["edited"]!.name = "New name"; now.assets["lost"] = nil; now.drawings = [:]
        now.trash(asset: "binned"); now.settings.matchRadiusMeters = 999
        now.assets["new"] = Asset(id: "new", name: "New")
        XCTAssertNil(now.media["m"]?.assetID)
        let r = now.restore(from: backup)
        XCTAssertEqual(r.assets, 2); XCTAssertEqual(r.drawings, 1); XCTAssertEqual(r.photos, 0)
        XCTAssertEqual(now.assets["edited"]!.name, "New name"); XCTAssertNotNil(now.assets["new"]); XCTAssertEqual(now.settings.matchRadiusMeters, 999)
        XCTAssertEqual(now.assets["lost"]!.typeID, "other"); XCTAssertEqual(now.drawings["d"]!.assetTypeIDs, ["other"]); XCTAssertEqual(now.assetTypes.count, 1)
        XCTAssertNil(now.assets["binned"]!.deletedAt); XCTAssertEqual(now.media["m"]!.assetID, "binned", "and its photo back on it")
    }

    func testAnOldOrDamagedBackup() throws {
        // From a version that had fewer fields, with one record spoilt and a kind this one doesn't know.
        let old = #"{"format":1,"names":{},"archive":{"assets":{"a":{"id":"a","name":"PS1"},"b":7,"c":{"name":[]}},"robots":{"r":{}}}}"#
        let b = try Backup(Data(old.utf8))
        XCTAssertEqual(b.archive.assets.map(\.value.name), ["PS1"]); XCTAssertEqual(b.unreadable, 2)
        XCTAssertThrowsError(try Backup(Data("{}".utf8))) { XCTAssertEqual($0 as? Backup.Problem, .notABackup) }
        XCTAssertThrowsError(try Backup(Data(#"{"format":99,"archive":{}}"#.utf8))) { XCTAssertEqual($0 as? Backup.Problem, .newerVersion) }
    }

    func testZipsReadBackBigAndSmall() throws {
        let files = (0..<5).map { ("media/Café \($0).jpg", Data(repeating: UInt8($0), count: 100 * $0)) }
        for (big, many) in [(0xFFFF_FFFF, 0xFFFF), (150, 3), (1, 1)] { // the last two write ZIP64 records
            var out = Data()
            var w = Zip.Writer(limit32: big, limit16: many) { out.append($0) }
            for f in files { try w.add(f.0, f.1) }
            try w.finish()
            let z = ZipReader(out)
            XCTAssertEqual(Set(z.names), Set(files.map(\.0)), "\(big)")
            for f in files { XCTAssertEqual(z.data(f.0, inflate: none), f.1, "\(big) \(f.0)") }
            XCTAssertNil(z.data("media/Café 4.jpg", largest: 399, inflate: none)); XCTAssertNil(z.data("nothing", inflate: none))
            for i in out.indices { var d = out; d[i] ^= 0xFF; let r = ZipReader(d); for n in r.names { _ = r.data(n, inflate: none) } } // damaged: no crash
            for n in stride(from: 0, to: out.count, by: 13) { _ = ZipReader(out.prefix(n)).names }
        }
    }

    // MARK: Revisions

    private func sheet(_ boxes: [(x: Int, y: Int, w: Int, h: Int)]) -> [UInt8] {
        var p = [UInt8](repeating: 255, count: 300 * 200)
        for b in boxes { for y in b.y..<(b.y + b.h) { for x in b.x..<(b.x + b.w) { p[y * 300 + x] = 0 } } }
        return p
    }

    func testChangesAreFoundAndColoured() throws {
        let same = (x: 20, y: 20, w: 100, h: 2)
        let c = try XCTUnwrap(RevisionCompare(old: sheet([same, (200, 20, 40, 3)]), new: sheet([same, (30, 150, 60, 4)]), width: 300, height: 200))
        func colour(_ x: Int, _ y: Int) -> [UInt8] { Array(c.pixels[((y * 300 + x) * 4)..<((y * 300 + x) * 4 + 4)]) }
        XCTAssertEqual(colour(210, 21), [220, 38, 38, 255], "taken away"); XCTAssertEqual(colour(40, 152), [29, 100, 235, 255], "added")
        XCTAssertEqual(colour(150, 100), [255, 255, 255, 255]); let both = colour(50, 20); XCTAssertEqual(both[0], both[2]); XCTAssertLessThan(both[0], 200)
        XCTAssertEqual(c.areas.count, 2)
        let first = c.areas[0] // the bigger
        XCTAssertTrue(first.x <= 0.1 && first.x + first.width >= 0.3 && first.y <= 0.75 && first.y + first.height >= 0.77)
    }

    func testAPrintAPixelOutIsTheSame() throws {
        let a = sheet([(20, 20, 200, 1), (50, 60, 1, 100)]), b = sheet([(21, 21, 200, 1), (51, 61, 1, 100)])
        XCTAssertEqual(try XCTUnwrap(RevisionCompare(old: a, new: b, width: 300, height: 200)).areas, [])
        XCTAssertEqual(try XCTUnwrap(RevisionCompare(old: a, new: a, width: 300, height: 200)).areas, [])
        XCTAssertNil(RevisionCompare(old: a, new: [], width: 300, height: 200)); XCTAssertNil(RevisionCompare(old: [], new: [], width: 0, height: 0))
    }
}
