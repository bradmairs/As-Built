import Foundation
import XCTest
@testable import AsBuiltCore

/// 0.15: site visits.
final class VisitTests: XCTestCase {
    let nine = Date(timeIntervalSince1970: 1_798_102_800) // 24 Dec 2026, 09:00 UTC
    var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    func after(_ minutes: Double) -> Date { nine.addingTimeInterval(minutes * 60) }

    func site() -> Archive {
        var a = Archive()
        a.assets["ps"] = Asset(id: "ps", name: "PS4"); a.assets["well"] = Asset(id: "well", name: "Wet well", typeID: nil, parentID: "ps")
        a.assets["other"] = Asset(id: "other", name: "Reservoir")
        return a
    }
    func shot(_ id: ID, _ minutes: Double, on asset: ID?, _ caption: String? = nil) -> MediaItem {
        var m = MediaItem(id: id, fileName: "\(id).jpg", kind: .photo, capturedAt: after(minutes), importedAt: after(minutes)); m.assetID = asset; m.caption = caption; return m
    }

    func testCapturesGoWhereTheyAre() throws {
        var a = site()
        let v = try a.startVisit(on: "ps", by: "  Sam ", now: nine)
        XCTAssertEqual(a.visits[v]?.visitor, "Sam"); XCTAssertEqual(a.place(of: v), "ps"); XCTAssertEqual(a.places(of: v).map(\.id), ["ps", "well"])
        a.move(visit: v, to: "well"); XCTAssertEqual(a.place(of: v), "well")
        a.move(visit: v, to: "other"); XCTAssertEqual(a.place(of: v), "well", "only its own parts")
        a.media["1"] = shot("1", 1, on: "well"); a.media["2"] = shot("2", 2, on: "other"); a.media["3"] = shot("3", 3, on: nil)
        for id in ["1", "2", "3", "none"] { a.capture(id, on: v) }
        XCTAssertEqual(a.media(of: v).map(\.id), ["1"], "a photo filed elsewhere isn't from this visit")
        a.trash(asset: "well"); XCTAssertEqual(a.place(of: v), "ps", "the part has gone")
        a.trash(asset: "ps"); XCTAssertNil(a.place(of: v)); XCTAssertNil(a.place(of: nil)); XCTAssertNil(a.place(of: "nope"))
        XCTAssertThrowsError(try a.startVisit(on: "ps"))
    }

    func testTheDraftSaysWhatWasRecorded() throws {
        var a = site()
        var list = Checklist(); list.id = "c"; list.name = "Monthly"; list.items = [.init(id: "1", text: "Valves"), .init(id: "2", text: "Alarms")]; a.checklists["c"] = list
        let v = try a.startVisit(on: "ps", now: nine)
        a.addNote("Gate stiff\nto open ", to: v, now: after(5)); a.addNote("  ", to: v, now: after(6))
        a.move(visit: v, to: "well"); a.addNote("Smell of gas", to: v, now: after(10))
        a.media["m1"] = shot("m1", 11, on: "well", "Corroded ladder"); a.media["m2"] = shot("m2", 12, on: "ps"); a.capture("m1", on: v); a.capture("m2", on: v)
        let i = try XCTUnwrap(a.startInspection("c", on: "ps", now: after(15)))
        a.inspections[i]!.items[0].result = .fail; a.inspections[i]!.items[0].note = "Seized"; a.inspections[i]!.items[1].result = .pass; a.finishInspection(i, now: after(20))
        try a.recordInspection(on: "other", at: after(16), now: after(20))
        XCTAssertTrue(a.finishVisit(v, now: after(30), calendar: utc)); XCTAssertFalse(a.finishVisit(v, now: after(90)), "once")
        XCTAssertEqual(a.visits[v]?.finishedAt, after(30)); XCTAssertNil(a.place(of: v), "nothing files itself there now")
        XCTAssertEqual(a.visits[v]?.report, """
        ## Summary
        Visited PS4 and recorded 2 notes, 2 photos and 1 inspection.
        ## Observations
        - 09:05 Gate stiff to open
        - 09:10 (Wet well) Smell of gas
        - Corroded ladder (Wet well) [media:m1]
        ## Inspections
        - Monthly: 1 failed, 1 passed
        ## Follow-up actions
        - Valves: Seized
        """)
        a.addNote("Late", to: v); a.media["m3"] = shot("m3", 40, on: "ps"); a.capture("m3", on: v)
        XCTAssertEqual(a.visits[v]?.notes.count, 2); XCTAssertEqual(a.media(of: v).count, 2, "it's over")
        XCTAssertEqual(a.visitReportName(a.visits[v]!, calendar: utc), "PS4 site visit 2026-12-24.pdf")
        a.files["r"] = FileDocument(id: "r", fileName: "PS4 site visit 2026-12-24.pdf"); XCTAssertEqual(a.visitReportName(a.visits[v]!, calendar: utc), "PS4 site visit 2026-12-24 (2).pdf")
        let prompt = try XCTUnwrap(AssistantContext.report(assetID: "ps", archive: a, from: nine, to: after(30), visit: a.visits[v]))
        XCTAssertTrue(prompt.user.contains("Smell of gas")); XCTAssertTrue(prompt.user.contains("[media:m2]")); XCTAssertFalse(prompt.user.contains("[media:m3]"))
    }

    func testAnEmptyVisitSaysSo() throws {
        var a = site(); let v = try a.startVisit(on: "ps", now: nine); a.finishVisit(v, now: after(1))
        XCTAssertEqual(a.visits[v]?.report, "## Summary\nVisited PS4. Nothing was recorded.")
    }

    func testAForgottenVisitEndsWhenTheyLeft() throws {
        var a = site(); let v = try a.startVisit(on: "ps", now: nine)
        a.addNote("Done", to: v, now: after(45))
        XCTAssertFalse(a.looksForgotten(a.visits[v]!, now: after(45 + 8 * 60))); XCTAssertTrue(a.looksForgotten(a.visits[v]!, now: after(46 + 8 * 60)))
        a.finishVisit(v, now: after(24 * 60)); XCTAssertEqual(a.visits[v]?.finishedAt, after(45)); XCTAssertFalse(a.looksForgotten(a.visits[v]!, now: .distantFuture))
    }

    func testTheDemoHasOne() throws {
        var a = Demo.archive(now: nine)
        let v = try XCTUnwrap(a.allVisits.first); XCTAssertTrue(Demo.isDemo(v.id) && a.needsReport(v))
        XCTAssertGreaterThan(a.moments(of: v).count, 2); XCTAssertEqual(a.counts(of: v).inspections, 1); XCTAssertEqual(a.measured(on: "demo-main-north").count, 1)
        Demo.remove(from: &a); XCTAssertTrue(a.visits.isEmpty)
    }

    func testReportBlocks() {
        let text = "# Report\n\n## Summary\nThe **pump** leaks [media:b], see [asset:x] and [media:zz].\n* Fix it ([media:a])\n- \n###"
        XCTAssertEqual(VisitReport.blocks(text, photos: ["a", "b"]).prefix(2), [.heading("Report"), .heading("Summary")])
        XCTAssertEqual(VisitReport.blocks(text, photos: ["a", "b"])[2], .paragraph("The pump leaks (photo 2), see and ."))
        XCTAssertEqual(VisitReport.blocks("- Ladder [media:a]", photos: ["a"]), [.bullet("Ladder (photo 1)")])
        XCTAssertEqual(VisitReport.plainText("## Summary\n- Ladder [media:a]", photos: ["a"]), "Summary\nLadder (photo 1)")
    }

    func testVisitsAreKept() throws {
        var a = site(); let v = try a.startVisit(on: "ps", now: nine)
        a.addNote("Hi", to: v, now: after(1)); a.media["m"] = shot("m", 1, on: "ps"); a.capture("m", on: v)
        XCTAssertEqual(try Records.decode(Visit.self, from: Records.encode(a.visits[v]!)), a.visits[v]!)
        XCTAssertEqual(try JSONDecoder().decode(Archive.self, from: JSONEncoder().encode(a)), a)
        XCTAssertEqual(try JSONDecoder().decode(Archive.self, from: Data(#"{"assets":{}}"#.utf8)).visits, [:], "one from before 0.15")
        var fresh = Archive(); fresh.restore(from: try Backup(Backup(of: a, names: [:]).data())); XCTAssertEqual(fresh.visits, a.visits)
        a.deleteVisit(v); XCTAssertNil(a.visits[v]); XCTAssertNotNil(a.media["m"]); XCTAssertNil(a.media["m"]?.visitID)
        var b = site(); let w = try b.startVisit(on: "ps", now: nine); b.trash(asset: "ps"); XCTAssertNotNil(b.visits[w]); b.purge(everything: true); XCTAssertNil(b.visits[w])
    }
}
