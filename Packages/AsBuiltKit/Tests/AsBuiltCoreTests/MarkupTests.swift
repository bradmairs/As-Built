import Foundation
import XCTest
@testable import AsBuiltCore

/// 0.14: drawing on photos and sheets.
final class MarkupTests: XCTestCase {
    typealias P = Markup.Point

    func testStrokesLoseOnlyPointsThatDontShow() {
        let straight = (0...100).map { P(Double($0) / 100, 0.5) }
        XCTAssertEqual(Markup.simplify(straight, aspect: 1.5, tolerance: 0.0006), [straight[0], straight[100]])
        let wave = (0...400).map { P(Double($0) / 400, 0.5 + 0.2 * sin(Double($0) / 20)) }
        let kept = Markup.simplify(wave, aspect: 1.5, tolerance: 0.0006)
        XCTAssertLessThan(kept.count, 200); XCTAssertEqual(kept.first, wave.first); XCTAssertEqual(kept.last, wave.last)
        for p in wave { XCTAssertLessThanOrEqual(zip(kept, kept.dropFirst()).map { Markup.distance(p, $0, $1, 1.5) }.min()!, 0.00061) }
    }

    func testWhatsWorthAdding() {
        var m = Markup()
        m.add(.init(tool: .arrow, points: [P(0.5, 0.5), P(0.501, 0.5)]), aspect: 1); m.add(.init(tool: .text, points: [P(0, 0)], text: "  "), aspect: 1)
        XCTAssertTrue(m.isEmpty, "a tap that drew nothing, and no words")
        m.add(.init(tool: .pen, points: [P(0.5, 0.5)]), aspect: 1); m.add(.init(tool: .text, points: [P(0, 0)], text: " Leak \n"), aspect: 1)
        m.add(.init(tool: .line, points: [P(0, 0), P(0.3, 0.1), P(0.5, 0.5)]), aspect: 1)
        XCTAssertEqual(m.shapes.map(\.points.count), [1, 1, 2]); XCTAssertEqual(m.shapes[1].text, "Leak")
    }

    func testRubbingOut() {
        var m = Markup()
        let box = Markup.Shape(id: "box", tool: .rectangle, points: [P(0.8, 0.8), P(0.2, 0.2)]), ring = Markup.Shape(id: "ring", tool: .ellipse, points: [P(0.4, 0.4), P(0.6, 0.6)])
        let line = Markup.Shape(id: "line", tool: .arrow, points: [P(0, 0), P(1, 1)]), note = Markup.Shape(id: "note", tool: .text, points: [P(0.1, 0.9)], text: "Leak here")
        m.shapes = [box, ring, line, note]
        XCTAssertEqual(m.shape(at: P(0.2, 0.6), aspect: 1), "box"); XCTAssertNil(m.shape(at: P(0.3, 0.6), aspect: 1), "inside it isn't on it")
        XCTAssertEqual(m.shape(at: P(0.6, 0.5), aspect: 1), "ring"); XCTAssertEqual(m.shape(at: P(0.9, 0.9), aspect: 1), "line"); XCTAssertEqual(m.shape(at: P(0.15, 0.91), aspect: 1), "note")
        XCTAssertEqual(m.shape(at: P(0.2, 0.2), aspect: 1), "line", "the top one")
        // On a wide sheet, up and down is a shorter way than across.
        let wide = Markup(shapes: [Markup.Shape(id: "l", tool: .line, points: [P(0, 0.5), P(1, 0.5)], width: 0)])
        XCTAssertNotNil(wide.shape(at: P(0.5, 0.52), aspect: 4)); XCTAssertNil(wide.shape(at: P(0.5, 0.52), aspect: 1))
    }

    func testAnArrowPointsTheRightWay() {
        let b = Markup.barbs(from: P(0, 0.5), to: P(1, 0.5), size: (200, 100), length: 10)
        XCTAssertEqual(b.count, 2); XCTAssertEqual(b[0].x, b[1].x, accuracy: 1e-9); XCTAssertLessThan(b[0].x, 1); XCTAssertEqual(b[0].y + b[1].y, 1, accuracy: 1e-9)
    }

    func testUndo() {
        var h = MarkupHistory()
        func add(_ id: String) { h.change { $0.shapes.append(.init(id: id, tool: .pen, points: [P(0, 0)])) } }
        add("a"); add("b"); h.change { _ in }
        h.undo(); XCTAssertEqual(h.now.shapes.map(\.id), ["a"]); h.redo(); XCTAssertEqual(h.now.shapes.map(\.id), ["a", "b"])
        h.change { $0.shapes.removeFirst() }; h.undo(); XCTAssertEqual(h.now.shapes.count, 2, "rubbing out can be undone")
        h.undo(); add("c"); XCTAssertFalse(h.canRedo); h.undo(); h.undo(); XCTAssertTrue(h.now.isEmpty); XCTAssertFalse(h.canUndo); h.undo()
    }

    func testCopiesSitBesideTheOriginal() throws {
        var a = Archive()
        a.assets["x"] = Asset(id: "x", name: "PS1")
        var m = MediaItem(id: "m", fileName: "Wet well.HEIC", kind: .photo, checksum: "1", capturedAt: Date(timeIntervalSince1970: 5)); m.assetID = "x"; m.latitude = 1; m.tags = ["pump"]; m.caption = "Leak"
        var f = FileDocument(id: "f", fileName: "WS-001.pdf"); f.assetID = "x"; f.category = "Drawing"; f.text = "TITLE GA"
        a.media["m"] = m; a.files["f"] = f
        a.drawings["d"] = Drawing(id: "d", number: "WS-001", title: "GA"); a.drawings["d"]!.fileID = "f"; a.drawings["d"]!.assetIDs = ["x"]
        let p = a.markedUp(m, fileSize: 9, checksum: "2"); a.media[p.id] = p
        XCTAssertEqual([p.fileName, p.caption, p.assetID, p.markupOf], ["Wet well marked up.jpg", "Leak", "x", "m"]); XCTAssertEqual(p.capturedAt, m.capturedAt); XCTAssertEqual(p.latitude, 1)
        XCTAssertEqual(a.markedUp(p, fileSize: 9, checksum: "3").fileName, "Wet well marked up (2).jpg", "not said twice")
        let c = a.markedUp(f, fileSize: 9, checksum: "4"); a.files[c.id] = c
        XCTAssertEqual(c.fileName, "WS-001 marked up.pdf"); XCTAssertEqual(a.files["f"], f, "the original as it was"); XCTAssertEqual(a.media["m"], m)
        XCTAssertEqual(a.markedUpFiles(of: "f").map(\.id), [c.id]); XCTAssertEqual(a.markedUpPhotos(of: "m").map(\.id), [p.id])
        XCTAssertEqual(a.fileRevisions(of: "f").map(\.id), ["f"], "not a revision"); XCTAssertEqual(a.makeDrawingsFromFiles(), [], "nor a drawing")
        XCTAssertEqual(a.dossier(for: "x")?.drawingsToAppend.map(\.fileID), ["f"], "the dossier has what was issued")
    }

    func testASignatureIsKeptAndSaid() throws {
        var i = Inspection(); i.name = "Monthly"; i.signature = Markup(shapes: [.init(tool: .pen, points: [P(0, 0), P(1, 1)])])
        XCTAssertEqual(try Records.decode(Inspection.self, from: Records.encode(i)), i)
        XCTAssertTrue(Archive().inspectionReport(i).text.contains("Signed")); i.signature = nil; XCTAssertFalse(Archive().inspectionReport(i).text.contains("Signed"))
    }
}
