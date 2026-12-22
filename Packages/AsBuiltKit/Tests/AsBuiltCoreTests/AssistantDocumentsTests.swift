import XCTest
@testable import AsBuiltCore

final class AssistantDocumentsTests: XCTestCase {
    func testCleanTitle() {
        // The web app's cleanSuggestedTitle cases.
        XCTAssertEqual(AssistantDocuments.cleanTitle("\"Culvert 12 Hydraulic Design Report.pdf\"\nMore"), "Culvert 12 Hydraulic Design Report")
        XCTAssertEqual(AssistantDocuments.cleanTitle("\n\n**Pump Station 3/4 Manual**"), "Pump Station 3-4 Manual")
        XCTAssertEqual(AssistantDocuments.cleanTitle("# Stormwater  Plan:  Sheet 3."), "Stormwater Plan- Sheet 3")
        XCTAssertNil(AssistantDocuments.cleanTitle("  \"\"  "))
        XCTAssertEqual(AssistantDocuments.cleanTitle(String(repeating: "a", count: 300))?.count, 100)
    }

    func testRequestsSendOnlyClippedText() {
        let long = String(repeating: "word ", count: 5000)
        let r = AssistantDocuments.nameRequest(fileName: "scan.pdf", text: long)
        XCTAssertTrue(r.user.contains("File name: scan.pdf"))
        XCTAssertLessThan(r.user.count, AssistantDocuments.textLimit + 800)
        XCTAssertFalse(AssistantDocuments.nameRequest(fileName: "a.pdf", text: nil).user.contains("Document text"))
        XCTAssertNil(AssistantDocuments.summaryRequest(fileName: "a.pdf", text: "   "))
        XCTAssertNotNil(AssistantDocuments.summaryRequest(fileName: "a.pdf", text: "A report"))
    }

    func testCleanDrawing() {
        let reply = """
        Here you go:
        {"drawingNumber": "WS-101", "title": "Pump Station General Arrangement", "revision": "Rev. C",
         "discipline": "Mechanical", "status": "As Built", "drawingDate": "2024-02-30", "description": null}
        """
        let d = AssistantDocuments.cleanDrawing(reply)
        XCTAssertEqual(d?.number, "WS-101")
        XCTAssertEqual(d?.revision, "C")
        XCTAssertEqual(d?.discipline, "mechanical")
        XCTAssertEqual(d?.status, "as built")
        XCTAssertNil(d?.date, "not a real day")
        XCTAssertNil(d?.description)
        XCTAssertEqual(AssistantDocuments.cleanDrawing(#"{"drawingDate": "2024-02-29", "title": "n/a"}"#)?.date,
                       CSV.dayOnly("2024-02-29"))
        XCTAssertNil(AssistantDocuments.cleanDrawing(#"{"drawingDate": "2024-02-29", "title": "n/a"}"#)?.title)
        XCTAssertNil(AssistantDocuments.cleanDrawing("no json here"))
    }

    func testFillEmptyFromDetails() {
        var d = Drawing()
        d.number = "KEEP-1"
        let filled = d.fillEmpty(from: .init(number: "WS-101", title: "GA", revision: "C", discipline: "mechanical",
                                             description: "The pump room."))
        XCTAssertEqual(d.number, "KEEP-1")
        XCTAssertEqual(d.title, "GA")
        XCTAssertEqual(d.notes, "The pump room.")
        XCTAssertEqual(filled, ["title", "revision", "discipline", "description"])
    }

    func testAskSet() throws {
        var a = Archive()
        a.drawingSets["s"] = DrawingSet(id: "s", name: "Hillcrest Upgrade")
        func sheet(_ id: ID, _ n: Int, _ title: String, _ text: String, set: ID? = "s") {
            var f = FileDocument(id: "f" + id, fileName: id + ".pdf"); f.text = text
            var d = Drawing(id: id, number: "M-0\(n)", title: title)
            d.setID = set; d.sheetNumber = n; d.fileID = f.id
            a.files[f.id] = f; a.drawings[id] = d
        }
        sheet("a", 1, "Cover", "GENERAL ARRANGEMENT")
        sheet("b", 2, "Inlet works", "DN300 PENSTOCK " + String(repeating: "x", count: 5000))
        sheet("c", 3, "Penstock elsewhere", "PENSTOCK", set: nil)
        let r = try XCTUnwrap(AssistantContext.askSet("Which sheet shows the penstock?", setID: "s", archive: a))
        XCTAssertTrue(r.user.contains("[drawing:a] sheet 1: M-01 · Cover"))
        XCTAssertTrue(r.user.contains("DN300 PENSTOCK"))
        XCTAssertFalse(r.user.contains("GENERAL ARRANGEMENT"), "only matching sheets' text goes")
        XCTAssertFalse(r.user.contains("elsewhere"), "only this set")
        XCTAssertLessThan(r.user.count, AssistantContext.fileTextLimit + 800)
        XCTAssertNil(AssistantContext.askSet("x", setID: "gone", archive: a))
    }

    func testSetName() {
        let r = AssistantDocuments.setRequest(sheets: [("M-01", "Cover"), (nil, "Pipework")], coverText: "Hillcrest", fileName: "set.pdf")
        XCTAssertTrue(r.user.contains("1. M-01 — Cover\n2. Pipework"))
        XCTAssertTrue(r.user.contains("Cover sheet text:\nHillcrest"))
        let n = AssistantDocuments.cleanSetName(#"{"name": "Hillcrest Upgrade — Mechanical", "description": "null"}"#)
        XCTAssertEqual(n?.name, "Hillcrest Upgrade — Mechanical")
        XCTAssertNil(n?.description)
        XCTAssertNil(AssistantDocuments.cleanSetName(#"{"name": ""}"#))
    }
}
