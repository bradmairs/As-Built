import Foundation
import XCTest
@testable import AsBuiltCore

/// Expected values from the Engineering Archive's inspections.test.ts and documentTextAndPins.test.ts.
final class HistoryAndPinsTests: XCTestCase {
    let may = Date(timeIntervalSince1970: 1_777_600_800), june = Date(timeIntervalSince1970: 1_780_279_200)
    let april = Date(timeIntervalSince1970: 1_775_008_800), now = Date(timeIntervalSince1970: 1_790_000_000)

    func archive() -> Archive {
        var a = Archive()
        a.assets["a"] = Asset(id: "a", name: "PS1", inspectionIntervalDays: 30)
        a.media["m1"] = MediaItem(id: "m1", fileName: "m1", kind: .photo); a.media["m1"]!.assetID = "a"
        a.media["other"] = MediaItem(id: "other", fileName: "other", kind: .photo)
        a.drawings["d"] = Drawing(id: "d", title: "GA")
        return a
    }

    func testRecordsConditionNotesAndPhotosNewestFirst() throws {
        var a = archive()
        let one = try a.recordInspection(on: "a", at: may, condition: 2, notes: " Seal weeping ", photoIDs: ["m1"], by: " Sam ", now: now)
        XCTAssertEqual(a.inspections[one]?.notes, "Seal weeping")
        XCTAssertEqual(a.inspections[one]?.inspector, "Sam")
        XCTAssertEqual(a.inspections[one]?.conditionLabel, "Good")
        XCTAssertEqual(a.photos(of: a.inspections[one]!).map(\.id), ["m1"])
        try a.recordInspection(on: "a", at: june, condition: 4, now: now)
        XCTAssertEqual(a.inspections(on: "a").map(\.condition), [4, 2])
        let rows = CSV.parse(CSV.inspections(a))
        XCTAssertEqual(rows.count, 2, "each has a row, with no checklist")
    }

    func testTheLastInspectionFollowsTheHistory() throws {
        var a = archive()
        let newer = try a.recordInspection(on: "a", at: june, now: now)
        try a.recordInspection(on: "a", at: may, now: now)
        XCTAssertEqual(a.assets["a"]?.lastInspectedAt, june)
        try a.recordInspection(newer, on: "a", at: april, now: now)
        XCTAssertEqual(a.assets["a"]?.lastInspectedAt, may)
        for id in a.inspections.keys { a.deleteInspection(id) }
        XCTAssertNil(a.assets["a"]?.lastInspectedAt)
        a.markInspected("a", at: june)
        XCTAssertEqual(a.inspections.count, 1)
    }

    func testADateFromBeforeBecomesTheFirstEntryOnce() throws {
        var a = archive()
        a.assets["a"]?.lastInspectedAt = may
        var b = a
        a.adoptLastInspections(); a.adoptLastInspections(); b.adoptLastInspections()
        XCTAssertEqual(a.inspections.values.map(\.finishedAt), [may])
        XCTAssertEqual(Array(a.inspections.keys), Array(b.inspections.keys), "the same on two devices")
        let june = try a.recordInspection(on: "a", at: self.june, now: now)
        a.deleteInspection(june)
        XCTAssertEqual(a.assets["a"]?.lastInspectedAt, may, "not lost")
        // The inspection it came from turns up later.
        var i = Inspection(); i.id = "real"; i.assetID = "a"; i.finishedAt = may
        b.inspections["real"] = i
        b.adoptLastInspections()
        XCTAssertEqual(Array(b.inspections.keys), ["real"])
    }

    func testRefusesBadValues() throws {
        var a = archive()
        func problem(_ f: () throws -> Void) -> Archive.InspectionProblem? { do { try f(); return nil } catch { return error as? Archive.InspectionProblem } }
        XCTAssertEqual(problem { try a.recordInspection(on: "a", at: may, condition: 6, now: now) }, .condition)
        XCTAssertEqual(problem { try a.recordInspection(on: "a", at: now.addingTimeInterval(86_400), now: now) }, .future)
        XCTAssertEqual(problem { try a.recordInspection(on: "a", at: may, photoIDs: ["other"], now: now) }, .photo)
        XCTAssertEqual(problem { try a.recordInspection(on: "nope", at: may, now: now) }, .noAsset)
        var done = Inspection(); done.id = "c"; done.assetID = "a"; done.finishedAt = may; done.items = [.init(id: "1", text: "Leaks", result: .pass)]
        a.inspections["c"] = done
        XCTAssertEqual(problem { try a.recordInspection("c", on: "a", at: may, now: now) }, .locked)
    }

    func testOlderInspectionsStillRead() throws {
        let i = try Records.decode(Inspection.self, from: Data(#"{"id":"x","assetID":"a","name":"Pumps"}"#.utf8))
        XCTAssertNil(i.condition); XCTAssertEqual(i.photoIDs, [])
        XCTAssertEqual(try JSONDecoder().decode(Archive.self, from: Data("{}".utf8)).pins, [:])
    }

    func testBeforeAndAfterNeedsDates() {
        var a = archive()
        a.media["new"] = MediaItem(id: "new", fileName: "n", kind: .photo); a.media["new"]!.assetID = "a"; a.media["new"]!.capturedAt = june
        a.media["old"] = MediaItem(id: "old", fileName: "o", kind: .photo); a.media["old"]!.assetID = "a"; a.media["old"]!.capturedAt = april
        XCTAssertEqual(a.datedPhotos(on: "a").map(\.id), ["old", "new"])
    }

    func testRestoringAnAssetPutsBackWhatWasOnIt() {
        var a = archive()
        a.assets["top"] = Asset(id: "top", name: "Top"); a.assets["a"]!.parentID = "top"
        a.assets["part"] = Asset(id: "part", name: "Pump", parentID: "a")
        a.media["m1"]!.needsReview = false
        a.media["m2"] = MediaItem(id: "m2", fileName: "m2", kind: .photo); a.media["m2"]!.assetID = "a"
        a.files["f"] = FileDocument(id: "f", fileName: "f.pdf"); a.files["f"]!.assetID = "a"
        a.drawings["d"]!.assetIDs = ["a"]
        let before = a
        a.trash(asset: "a", at: now); a.trash(asset: "a", at: now)
        XCTAssertNil(a.media["m1"]?.assetID); XCTAssertEqual(a.assets["part"]?.parentID, "top"); XCTAssertEqual(a.drawings["d"]?.assetIDs, [])
        var b = a
        a.restore("a")
        XCTAssertEqual(a, before)
        b.media["m2"]?.assetID = "top"
        b.restore("a")
        XCTAssertEqual(b.media["m2"]?.assetID, "top", "filed somewhere else since")
        XCTAssertEqual(b.media["m1"]?.assetID, "a")
    }

    func testPins() {
        var a = archive()
        var p = DrawingPin(id: "p", drawingID: "d", page: 2, x: 0.25, y: 0.5, text: " Flange corroded ", mediaID: "m1")
        XCTAssertTrue(a.save(p))
        XCTAssertEqual(a.pins["p"]?.text, "Flange corroded")
        XCTAssertEqual(a.search("corroded").drawings.map(\.id), ["d"])
        for bad in [DrawingPin(drawingID: "d", x: 1.2, y: 0, text: "a"), DrawingPin(drawingID: "d", x: 0, y: 0, text: " "),
                    DrawingPin(drawingID: "d", page: 0, x: 0, y: 0, text: "a"), DrawingPin(drawingID: "d", x: 0, y: 0, mediaID: "nope"),
                    DrawingPin(drawingID: "nope", x: 0, y: 0, text: "a")] { XCTAssertFalse(a.save(bad)) }
        p.text = nil
        XCTAssertTrue(a.save(p), "a photo is enough")
        var second = DrawingPin(id: "a-later", drawingID: "d", x: 0, y: 0, text: "b"); second.createdAt = p.createdAt.addingTimeInterval(5)
        a.save(second)
        XCTAssertEqual(a.pins(on: "d").map(\.id), ["p", "a-later"])
        a.trash(drawing: "d", at: now)
        XCTAssertEqual(a.pins.count, 2, "kept while it can be restored")
        a.purge(now: now, everything: true)
        XCTAssertTrue(a.pins.isEmpty)
    }
}
