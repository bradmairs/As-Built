import Foundation
import XCTest
@testable import AsBuiltCore

/// 0.12: labels, reminders, and why a search found something.
final class OnSiteTests: XCTestCase {
    func testLabelsFitTheirSheetAndDontOverlap() {
        for s in LabelSheet.all {
            let places = (0..<s.perPage).map { s.place($0) }
            for (i, p) in places.enumerated() {
                XCTAssertEqual(p.page, 0)
                XCTAssertTrue(p.x >= 0 && p.y >= 0 && p.x + p.width <= s.pageSize.width + 0.01 && p.y + p.height <= s.pageSize.height + 0.01, "\(s.id) \(i)")
                for q in places[(i + 1)...] {
                    let apart = p.x + p.width <= q.x + 0.01 || q.x + q.width <= p.x + 0.01 || p.y + p.height <= q.y + 0.01 || q.y + q.height <= p.y + 0.01
                    XCTAssertTrue(apart, "\(s.id) \(i)")
                }
            }
            // The same space left and right, or it wouldn't line up with the paper.
            let right = s.paper.width - s.left - Double(s.columns) * s.width - Double(s.columns - 1) * s.gapX
            XCTAssertEqual(right, s.left, accuracy: 0.3, s.id)
        }
        let s = LabelSheet.all[0]
        XCTAssertGreaterThan(s.place(0).y, s.place(3).y, "from the top")
        XCTAssertEqual(s.place(0, used: 20).page, 0); XCTAssertEqual(s.place(1, used: 20), LabelSheet.Place(page: 1, x: s.place(0).x, y: s.place(0).y, width: s.place(0).width, height: s.place(0).height))
    }

    func testScanning() {
        var a = Archive()
        a.assets["x1"] = Asset(id: "x1", name: "PS1"); a.assets["gone"] = Asset(id: "gone", name: "Old"); a.assets["gone"]!.deletedAt = Date()
        XCTAssertEqual(a.scanned(RecordLink(.asset, "x1").url.absoluteString), RecordLink(.asset, "x1"))
        for ok in ["asbuilt://asset/x1", "asbuiltsiris://asset/x1", "http://nas.local:8091/assets/x1", " https://a.example/assets/x1/ \n"] {
            XCTAssertEqual(a.scanned(ok), RecordLink(.asset, "x1"), ok)
        }
        for no in ["asbuilt://asset/gone", "asbuilt://asset/", "asbuilt://drawing/x1", "https://a.example/other/x1", "https://a.example", "x1", "", "WIFI:S:x;;"] {
            XCTAssertNil(a.scanned(no), no)
        }
    }

    // MARK: Reminders

    let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    let now = Date(timeIntervalSince1970: 1_790_035_200) // 22 Sep 2026, 00:00 UTC

    private func due(_ id: String, inDays days: Double, in a: inout Archive) {
        a.assets[id] = Asset(id: id, name: id.uppercased(), inspectionIntervalDays: 30, lastInspectedAt: now.addingTimeInterval((days - 30) * 86_400))
    }

    func testEachDueDateIsToldOnce() {
        var a = Archive()
        due("soon", inDays: 2.5, in: &a)
        let first = a.inspectionReminders(told: [:], now: now, calendar: utc)
        XCTAssertEqual(first.reminders.map(\.assetID), ["soon"])
        XCTAssertEqual(first.reminders[0].at, now.addingTimeInterval(2 * 86_400 + 9 * 3600), "nine in the morning")
        // Opened again before then: still waiting. After it: told already.
        XCTAssertEqual(a.inspectionReminders(told: first.told, now: now.addingTimeInterval(86_400), calendar: utc), first)
        let after = a.inspectionReminders(told: first.told, now: now.addingTimeInterval(4 * 86_400), calendar: utc)
        XCTAssertEqual(after.reminders, []); XCTAssertEqual(after.told, first.told)
        // Inspected: the next one is told in its turn.
        a.markInspected("soon", at: now.addingTimeInterval(4 * 86_400))
        let next = a.inspectionReminders(told: after.told, now: now.addingTimeInterval(4 * 86_400), calendar: utc)
        XCTAssertEqual(next.reminders.count, 1); XCTAssertNotNil(next.reminders[0].at); XCTAssertEqual(next.told.count, 1)
    }

    func testOverdueOnesComeTogether() {
        var a = Archive()
        for i in 1...5 { due("p\(i)", inDays: Double(-i), in: &a) }
        a.assets["none"] = Asset(id: "none", name: "No interval")
        let plan = a.inspectionReminders(told: [:], now: now, calendar: utc)
        XCTAssertEqual(plan.reminders.map(\.title), ["5 inspections are due"])
        XCTAssertEqual(plan.reminders[0].body, "P5, P4, P3 and 2 more"); XCTAssertNil(plan.reminders[0].at)
        XCTAssertEqual(a.inspectionReminders(told: plan.told, now: now, calendar: utc).reminders, [])
    }

    func testMoreThanTheSystemKeepsWaitTheirTurn() {
        var a = Archive()
        for i in 1...60 { due("p\(i)", inDays: Double(i), in: &a) }
        let plan = a.inspectionReminders(told: [:], now: now, calendar: utc)
        XCTAssertEqual(plan.reminders.count, 50); XCTAssertEqual(plan.told.count, 50, "the rest aren't told yet")
        XCTAssertEqual(Demo.archive().inspectionReminders(told: [:]).reminders, [], "not for the demo")
    }

    // MARK: Search

    func testSnippets() {
        let long = String(repeating: "x", count: 100) + " the Valve is here " + String(repeating: "y", count: 100)
        let s = Search.snippet([long], "valve", around: 10)
        XCTAssertTrue(s!.hasPrefix("…") && s!.hasSuffix("…") && s!.contains("Valve"))
        XCTAssertNil(Search.snippet(["nothing", nil], "valve")); XCTAssertNil(Search.snippet(["nothing"], "  "))
        XCTAssertEqual(Search.snippet(["Free\n  chlorine   residual"], "free chlorine"), "Free chlorine residual", "across lines")
        XCTAssertEqual(Search.snippet(["Résumé of defects"], "resume"), "Résumé of defects")
        XCTAssertEqual(Search.snippet(["a (b", "c"], "(b"), "a (b", "nothing in a query is a pattern")
    }

    func testASearchSaysWhyItFoundSomething() {
        var a = Archive()
        var f = FileDocument(id: "f", fileName: "Manual.pdf"); f.text = String(repeating: "word ", count: 30_000) + "the gland packing\nneeds care"
        a.files["f"] = f
        a.drawings["d"] = Drawing(id: "d", title: "GA"); a.drawings["d"]!.fileID = "f"
        a.drawings["e"] = Drawing(id: "e", title: "Gland packing")
        a.save(DrawingPin(id: "p", drawingID: "e", x: 0, y: 0, text: "Gland packing worn"))
        let r = a.search("gland packing")
        XCTAssertEqual(Set(r.drawings.map(\.id)), ["d", "e"])
        XCTAssertTrue(r.snippets["f"]!.contains("the gland packing needs care")); XCTAssertNotNil(r.snippets["d"])
        XCTAssertNil(r.snippets["e"], "its title says why")
    }

    // MARK: Big archives

    func testNamesStayInOrderHoweverTheyChange() {
        var a = Archive(), rng = SystemRandomNumberGenerator()
        func check(_ at: Int) {
            let expected = a.assets.values.filter { $0.deletedAt == nil }.sorted { NameOrder.before(($0.name, $0.id), ($1.name, $1.id)) }
            XCTAssertEqual(a.liveAssets, expected, "\(at)")
        }
        for i in 0..<400 {
            let id = "n\(Int.random(in: 0..<60, using: &rng))", name = "Pump \(Int.random(in: 0..<30, using: &rng))"
            switch i % 4 {
            case 0, 1: a.assets[id] = Asset(id: id, name: name)
            case 2:
                let live = a.assets[id]?.deletedAt == nil
                a.assets[id]?.deletedAt = live ? Date() : nil
            default: a.assets[id] = nil
            }
            check(i)
            if i % 50 == 0 { var other = Archive(); other.assets["n1"] = Asset(id: "n1", name: "Another archive"); XCTAssertEqual(other.liveAssets.count, 1) }
        }
        var b = Archive()
        for n in ["Pump 10", "Pump 2", "pump 1"] { b.assets[n] = Asset(id: n, name: n); b.assets[n]!.parentID = "top" }
        b.assets["top"] = Asset(id: "top", name: "Top")
        XCTAssertEqual(b.liveAssets.map(\.name), ["pump 1", "Pump 2", "Pump 10", "Top"])
        XCTAssertEqual(b.children(of: "top").map(\.name), ["pump 1", "Pump 2", "Pump 10"])
    }

    func testLoops() {
        var a = Archive()
        for (id, parent) in [("a", nil), ("b", "a"), ("c", "b"), ("x", "y"), ("y", "x")] as [(String, String?)] { a.assets[id] = Asset(id: id, name: id, parentID: parent) }
        XCTAssertTrue(a.wouldLoop(asset: "a", parent: "c")); XCTAssertTrue(a.wouldLoop(asset: "a", parent: "a"))
        XCTAssertFalse(a.wouldLoop(asset: "c", parent: "a")); XCTAssertFalse(a.wouldLoop(asset: "a", parent: nil))
        XCTAssertFalse(a.wouldLoop(asset: "a", parent: "x"), "one already going round is no reason to hang")
    }

    func testALongRegisterImportsQuickly() {
        var a = Archive()
        let csv = "name,parent\n" + (0..<3_000).map { "Asset \($0),\($0 > 9 ? "Asset \($0 / 10)" : "")" }.joined(separator: "\n")
        let start = Date()
        XCTAssertEqual(a.importAssets(csv: csv).created, 3_000)
        XCTAssertEqual(a.importAssets(csv: csv).updated, 3_000)
        XCTAssertEqual(a.path(of: a.liveAssets.first { $0.name == "Asset 2999" }!.id), "Asset 2 › Asset 29 › Asset 299 › Asset 2999")
        XCTAssertLessThan(Date().timeIntervalSince(start), 20, "it took minutes")
    }

    func testLongDocumentsAreSearchedLikeShortOnes() {
        let long = String(repeating: "Filler text ", count: 1_000) + "Résumé\nof DEFECTS"
        for _ in 0..<2 { // the second time from what's kept
            XCTAssertTrue(Search.matches(Search.words("resume defects"), in: ["Name", long, nil]))
            XCTAssertTrue(Search.matches(Search.words("name defects"), in: ["Name", long]), "words may be in different places")
            XCTAssertFalse(Search.matches(Search.words("resume valve"), in: ["Name", long]))
        }
        let cache = FoldedTexts()
        for i in 0..<40 { _ = cache.folded("\(i)" + String(repeating: "x", count: 2_000_000)); XCTAssertLessThanOrEqual(cache.size, FoldedTexts.most) }
    }

    // MARK: Word, Excel and PowerPoint

    /// A zip of files stored as they are, and one compressed: Python's zipfile made it.
    private func zip(_ base64: String) -> Data { Data(base64Encoded: base64)! }

    func testOfficeText() {
        let word = zip("UEsDBBQAAAAAACUHmF0rhCYSBAAAAAQAAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbDx4Lz5QSwMEFAAAAAAAJQeYXTw7mHrdAAAA3QAAABEAAAB3b3JkL2RvY3VtZW50LnhtbDx3OmJvZHk+PHc6cCB3OnJzaWQ9IjEiPjx3OnBQci8+PHc6cj48dzp0PlZhbDwvdzp0PjwvdzpyPjx3OnI+PHc6dCB4bWw6c3BhY2U9InByZXNlcnZlIj52ZSAmbHQ7Y2hhbWJlciZndDs8L3c6dD48dzp0YWIvPjx3OnQ+JmFtcDsgcGl0PC93OnQ+PC93OnI+PC93OnA+PHc6cD48dzpyPjx3OnQvPjx3OnRibC8+PHc6dD5HbGFuZCBwYWNraW5nPC93OnQ+PC93OnI+PC93OnA+PC93OmJvZHk+UEsBAhQDFAAAAAAAJQeYXSuEJhIEAAAABAAAABMAAAAAAAAAAAAAAIABAAAAAFtDb250ZW50X1R5cGVzXS54bWxQSwECFAMUAAAAAAAlB5hdPDuYet0AAADdAAAAEQAAAAAAAAAAAAAAgAE1AAAAd29yZC9kb2N1bWVudC54bWxQSwUGAAAAAAIAAgCAAAAAQQEAAAAA")
        func none(_ d: Data, _ n: Int) -> Data? { XCTFail("nothing here is compressed"); return nil }
        XCTAssertEqual(OfficeText.read(word, extension: "DOCX", limit: 1000, inflate: none), "Valve <chamber> & pit\nGland packing")
        XCTAssertEqual(OfficeText.read(word, extension: "docx", limit: 5, inflate: none), "Valve")
        XCTAssertEqual(OfficeText.read(zip("UEsDBBQAAAAAACUHmF2DGrp9YQAAAGEAAAAPAAAAeGwvd29ya2Jvb2sueG1sPHNoZWV0cz48c2hlZXQgbmFtZT0iUHVtcHMgJmFtcDsgbW90b3JzIiBzaGVldElkPSIxIi8+PHNoZWV0IG5hbWU9IlZhbHZlcyIgc2hlZXRJZD0iMiIvPjwvc2hlZXRzPlBLAwQUAAAAAAAlB5hdz3QeO1AAAABQAAAAFAAAAHhsL3NoYXJlZFN0cmluZ3MueG1sPHNzdD48c2k+PHQ+UHVtcCAxPC90Pjwvc2k+PHNpPjxyPjx0PkR1dHkgPC90Pjwvcj48cj48dD5wb2ludDwvdD48L3I+PC9zaT48L3NzdD5QSwECFAMUAAAAAAAlB5hdgxq6fWEAAABhAAAADwAAAAAAAAAAAAAAgAEAAAAAeGwvd29ya2Jvb2sueG1sUEsBAhQDFAAAAAAAJQeYXc90HjtQAAAAUAAAABQAAAAAAAAAAAAAAIABjgAAAHhsL3NoYXJlZFN0cmluZ3MueG1sUEsFBgAAAAACAAIAfwAAABABAAAAAA=="), extension: "xlsx", limit: 1000, inflate: none), "Pumps & motors, Valves\nPump 1\nDuty point")
        XCTAssertEqual(OfficeText.read(zip("UEsDBBQAAAAAACUHmF1jVA22JgAAACYAAAAWAAAAcHB0L3NsaWRlcy9zbGlkZTEwLnhtbDxhOnA+PGE6cj48YTp0PnRlbnRoPC9hOnQ+PC9hOnI+PC9hOnA+UEsDBBQAAAAAACUHmF0ZJivRJgAAACYAAAAVAAAAcHB0L3NsaWRlcy9zbGlkZTEueG1sPGE6cD48YTpyPjxhOnQ+Zmlyc3Q8L2E6dD48L2E6cj48L2E6cD5QSwMEFAAAAAAAJQeYXSmAMgMnAAAAJwAAABUAAABwcHQvc2xpZGVzL3NsaWRlMi54bWw8YTpwPjxhOnI+PGE6dD5zZWNvbmQ8L2E6dD48L2E6cj48L2E6cD5QSwECFAMUAAAAAAAlB5hdY1QNtiYAAAAmAAAAFgAAAAAAAAAAAAAAgAEAAAAAcHB0L3NsaWRlcy9zbGlkZTEwLnhtbFBLAQIUAxQAAAAAACUHmF0ZJivRJgAAACYAAAAVAAAAAAAAAAAAAACAAVoAAABwcHQvc2xpZGVzL3NsaWRlMS54bWxQSwECFAMUAAAAAAAlB5hdKYAyAycAAAAnAAAAFQAAAAAAAAAAAAAAgAGzAAAAcHB0L3NsaWRlcy9zbGlkZTIueG1sUEsFBgAAAAADAAMAygAAAA0BAAAAAA=="), extension: "pptx", limit: 1000, inflate: none), "first\n\nsecond\n\ntenth")
        var asked: [Int] = []
        XCTAssertEqual(OfficeText.read(zip("UEsDBBQAAAAIACUHmF3EjDvtjgAAAJcCAAARAAAAd29yZC9kb2N1bWVudC54bWztjzEOwyAMRa+CGFhRV0JYu3bqDgGlqJBaBoX29oUkEqrUC1Tq8mzL/v76sgjzsC8liwBSBCZvR3qi23xB3io2ZHXVQfLWNGJfkGcMIoGe3EgBXXK4OqpWR1jIw3TT0Thkcx4OcYU2fH/JdISBgM8fjyth8+8e+70Jh+4c9GJJtbz7Zf6i5T3UP9xPhnsDUEsBAhQDFAAAAAgAJQeYXcSMO+2OAAAAlwIAABEAAAAAAAAAAAAAAIABAAAAAHdvcmQvZG9jdW1lbnQueG1sUEsFBgAAAAABAAEAPwAAAL0AAAAAAA=="), extension: "docx", limit: 1000) { d, n in asked = [d.count, n]; return Data("<w:p><w:t>From it</w:t></w:p>".padding(toLength: n, withPad: " ", startingAt: 0).utf8) }, "From it")
        XCTAssertEqual(asked, [142, 663])
        // Not a zip, or cut short: nothing, and no crash.
        XCTAssertNil(OfficeText.read(Data("not a zip at all, just some words".utf8), extension: "docx", limit: 10, inflate: none))
        for n in stride(from: 0, to: word.count, by: 7) { _ = OfficeText.read(word.prefix(n), extension: "docx", limit: 1000, inflate: none) }
        for i in 0..<word.count { var d = word; d[i] ^= 0xFF; _ = OfficeText.read(d, extension: "docx", limit: 1000) { _, _ in nil } }
        XCTAssertNil(OfficeText.read(word, extension: "doc", limit: 10, inflate: none))
    }
}
