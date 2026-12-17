import Foundation
import XCTest
@testable import AsBuiltCore

final class PolishTests: XCTestCase {
    func testGlance() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        var a = Archive()
        func asset(_ name: String, every days: Int, lastDaysAgo: Double) {
            let x = Asset(name: name, inspectionIntervalDays: days, lastInspectedAt: now.addingTimeInterval(-lastDaysAgo * 86_400))
            a.assets[x.id] = x
        }
        asset("Late", every: 30, lastDaysAgo: 40)      // 10 days overdue
        asset("Soon", every: 30, lastDaysAgo: 25)      // due in 5
        asset("Later", every: 90, lastDaysAgo: 10)     // due in 80
        a.assets[newID()] = Asset(name: "No schedule")
        var m = MediaItem(fileName: "a.jpg", kind: .photo)
        m.needsReview = true
        a.media[m.id] = m
        let g = Glance(a, now: now)
        XCTAssertEqual(g.overdue, 1)
        XCTAssertEqual(g.dueSoon, 1)
        XCTAssertEqual(g.next.map(\.name), ["Late", "Soon"])
        XCTAssertTrue(g.next[0].overdue)
        XCTAssertEqual(g.toReview, 1)
        XCTAssertEqual(g.assets, 4)
        XCTAssertEqual(Glance(data: g.data), g)
        XCTAssertNil(Glance(data: Data("x".utf8)))
        XCTAssertEqual(Glance.sample.next.count, 3)
    }

    func testRecordLinks() {
        let l = RecordLink(.drawing, "ABC-1")
        XCTAssertEqual(l.url.absoluteString, "asbuilt://drawing/ABC-1")
        XCTAssertEqual(RecordLink(url: l.url), l)
        XCTAssertEqual(RecordLink(identifier: l.identifier), l)
        XCTAssertNil(RecordLink(url: URL(string: "https://drawing/ABC")!))
        XCTAssertNil(RecordLink(url: URL(string: "asbuilt://note/1")!))
        XCTAssertNil(RecordLink(url: URL(string: "asbuilt://asset/")!))
        XCTAssertNil(RecordLink(identifier: "asset"))
    }

    func testSpotlightEntries() {
        let a = Demo.archive()
        let e = SpotlightEntry.entries(a)
        XCTAssertEqual(e.filter { $0.link.kind == .asset }.count, a.liveAssets.count)
        XCTAssertEqual(e.filter { $0.link.kind == .drawing }.count, a.liveDrawings.count)
        XCTAssertTrue(e.contains { $0.title.contains("WS-001") })
        var b = a
        if let id = b.liveAssets.first?.id { b.trash(asset: id) }
        XCTAssertEqual(SpotlightEntry.entries(b).filter { $0.link.kind == .asset }.count, a.liveAssets.count - 1)
    }

    func testRecordWindows() throws {
        let l = RecordLink(.asset, "A-1")
        let data = try JSONEncoder().encode(l)
        XCTAssertEqual(try JSONDecoder().decode(RecordLink.self, from: data), l)

        let a = Demo.archive()
        let asset = try XCTUnwrap(a.liveAssets.first)
        XCTAssertEqual(a.title(of: RecordLink(.asset, asset.id)), asset.name)
        let numbered = try XCTUnwrap(a.liveDrawings.first { $0.number != nil && $0.revision != nil })
        XCTAssertEqual(a.title(of: RecordLink(.drawing, numbered.id)), "\(numbered.number!) Rev \(numbered.revision!)")
        if let m = a.liveMedia.first { XCTAssertEqual(a.title(of: RecordLink(.media, m.id)), m.fileName) }
        XCTAssertNil(a.title(of: RecordLink(.file, "gone")))
    }
}
