import XCTest
@testable import AsBuiltCore

final class InspectionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func archive() -> Archive {
        var a = Archive()
        a.assetTypes["pump"] = AssetType(id: "pump", label: "Pump station")
        a.assets["a"] = Asset(id: "a", name: "PS 1/2", typeID: "pump")
        a.assets["b"] = Asset(id: "b", name: "Tank")
        a.checklists["any"] = Checklist(id: "any", name: "Access", items: ["Gate"])
        a.checklists["pump"] = Checklist(id: "pump", name: "Pumps", typeID: "pump", items: ["Noise", "Leaks", "Valves"])
        a.checklists["empty"] = Checklist(id: "empty", name: "Empty", items: [])
        return a
    }

    func testChecklistText() {
        var c = Checklist(name: "x", items: ["Noise", "Leaks"])
        let ids = c.items.map(\.id)
        c.text = "- Leaks\n\n  • New one \n[ ] Noise\n* [x] Ticked\n-5 degrees"
        XCTAssertEqual(c.items.map(\.text), ["Leaks", "New one", "Noise", "Ticked", "-5 degrees"])
        XCTAssertEqual(c.items[0].id, ids[1], "a check keeps its id when it moves")
        XCTAssertEqual(c.items[2].id, ids[0])
        c.text = "Same\nSame"
        XCTAssertEqual(Set(c.items.map(\.id)).count, 2)
    }

    func testWhichChecklists() {
        let a = archive()
        XCTAssertEqual(a.checklists(for: "a").map(\.id), ["pump", "any"])
        XCTAssertEqual(a.checklists(for: "b").map(\.id), ["any"])
        XCTAssertEqual(a.checklists(for: "gone").count, 0)
    }

    func testCarryingOneOut() throws {
        var a = archive()
        let id = try XCTUnwrap(a.startInspection("pump", on: "a", by: " ", now: now))
        XCTAssertNil(a.inspections[id]?.inspector)
        XCTAssertNil(a.startInspection("empty", on: "a"))
        XCTAssertFalse(a.finishInspection(id, now: now), "nothing checked yet")

        var i = try XCTUnwrap(a.inspections[id])
        i.items[0].result = .pass
        i.items[1].result = .fail
        i.items[1].note = "Weep"
        a.update(i)
        a.checklists["pump"]?.text = "Something else"
        XCTAssertEqual(a.inspections[id]?.items.map(\.text), ["Noise", "Leaks", "Valves"], "keeps its own copy")

        XCTAssertTrue(a.finishInspection(id, now: now))
        XCTAssertFalse(a.finishInspection(id, now: now))
        XCTAssertEqual(a.assets["a"]?.lastInspectedAt, now)
        XCTAssertEqual(a.inspections[id]?.summary, "1 failed, 1 passed, 1 not checked")
        i.items[1].result = .pass
        a.update(i)
        XCTAssertEqual(a.inspections[id]?.items[1].result, .fail, "finished means finished")
        a.inspections[id] = nil
        a.update(i)
        XCTAssertNil(a.inspections[id], "a deleted one doesn't come back")
    }

    func testFinishingNeverMovesTheLastInspectionBack() throws {
        var a = archive()
        a.assets["a"]?.lastInspectedAt = now.addingTimeInterval(60)
        let id = try XCTUnwrap(a.startInspection("any", on: "a", now: now))
        a.inspections[id]?.items[0].result = .pass
        XCTAssertTrue(a.finishInspection(id, now: now))
        XCTAssertEqual(a.assets["a"]?.lastInspectedAt, now.addingTimeInterval(60))
    }

    func testFindingsAndOrder() throws {
        var a = archive()
        func visit(_ list: ID, _ result: CheckResult, _ days: Double) throws -> ID {
            let when = now.addingTimeInterval(days * 86_400)
            let id = try XCTUnwrap(a.startInspection(list, on: "a", now: when))
            a.inspections[id]?.items[0].result = result
            a.finishInspection(id, now: when)
            return id
        }
        let old = try visit("pump", .fail, 0)
        let gate = try visit("any", .fail, 1)
        XCTAssertEqual(Set(a.openFindings(on: "a").map(\.inspection)), [old, gate])
        let new = try visit("pump", .pass, 2)
        XCTAssertEqual(a.openFindings(on: "a").map(\.inspection), [gate], "put right since")
        let open = try XCTUnwrap(a.startInspection("any", on: "a", now: now))
        XCTAssertEqual(a.inspections(on: "a").map(\.id), [open, new, gate, old])
    }

    func testReportAndCSV() throws {
        var a = archive()
        var m = MediaItem(id: "m", fileName: "leak.jpg", kind: .photo)
        a.media["m"] = m
        m.id = "t"; m.deletedAt = now; a.media["t"] = m
        let id = try XCTUnwrap(a.startInspection("pump", on: "a", by: "R. Lee", now: now))
        a.inspections[id]?.items[1] = .init(id: "x", text: "Leaks", result: .fail, note: "Weep, at the flange", photoIDs: ["m", "t", "gone"])
        a.finishInspection(id, now: now)
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        let r = a.inspectionReport(try XCTUnwrap(a.inspections[id]), calendar: utc)
        XCTAssertEqual(r.fileName, "PS 1_2 Pumps inspection 2026-09-21.pdf")
        XCTAssertTrue(r.text.contains("Inspected by R. Lee"))
        XCTAssertTrue(r.text.contains("Fail: Leaks. Weep, at the flange"))
        XCTAssertTrue(r.text.contains("Not checked: Noise"))
        let rows = CSV.parse(CSV.inspections(a))
        XCTAssertEqual(rows.count, 3)
        XCTAssertTrue(CSV.inspections(a).contains("\"Weep, at the flange\",leak.jpg,"))
    }

    func testTypesPurgeAndSaving() throws {
        var a = archive()
        let id = try XCTUnwrap(a.startInspection("pump", on: "a", now: now))
        let back = try Records.decode(Inspection.self, from: Records.encode(XCTUnwrap(a.inspections[id])))
        XCTAssertEqual(back, a.inspections[id])
        XCTAssertEqual(try JSONDecoder().decode(Archive.self, from: Data("{}".utf8)).inspections, [:], "older archives still read")
        a.removeType("pump")
        XCTAssertNil(a.checklists["pump"]?.typeID)
        XCTAssertNil(a.assets["a"]?.typeID)
        a.trash(asset: "a", at: now)
        XCTAssertNotNil(a.inspections[id], "kept while it can be restored")
        a.purge(now: now, everything: true)
        XCTAssertNil(a.inspections[id])
    }

    func testDemo() {
        var a = Demo.archive()
        XCTAssertEqual(a.openFindings(on: "demo-ps4").count, 1)
        Demo.remove(from: &a)
        XCTAssertTrue(a.checklists.isEmpty && a.inspections.isEmpty)
    }
}
