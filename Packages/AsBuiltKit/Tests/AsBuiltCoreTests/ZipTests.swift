import XCTest
@testable import AsBuiltCore

final class ZipTests: XCTestCase {
    func testCRC32() {
        XCTAssertEqual(Zip.crc32(Data("123456789".utf8)), 0xCBF4_3926)
        XCTAssertEqual(Zip.crc32(Data()), 0)
    }

    func testRoundTrip() {
        let entries = [Zip.Entry(name: "media/a.jpg", data: Data([1, 2, 3])),
                       Zip.Entry(name: "files/Pump 2 — report.pdf", data: Data("hello".utf8)),
                       Zip.Entry(name: "files/empty.txt", data: Data())]
        let zip = Zip.archive(entries)
        let back = Zip.entries(zip)
        XCTAssertEqual(back.map(\.name), entries.map(\.name))
        XCTAssertEqual(back.map(\.data), entries.map(\.data))
        // Ends with the end-of-central-directory record, counting 3 entries.
        let tail = [UInt8](zip.suffix(22))
        XCTAssertEqual(Array(tail.prefix(4)), [0x50, 0x4b, 0x05, 0x06])
        XCTAssertEqual(Int(tail[10]), 3)
    }

    func testUniqueNames() {
        var used = Set<String>()
        XCTAssertEqual(FileNames.unique("a.jpg", among: &used), "a.jpg")
        XCTAssertEqual(FileNames.unique("a.jpg", among: &used), "a (2).jpg")
        XCTAssertEqual(FileNames.unique("a.jpg", among: &used), "a (3).jpg")
        XCTAssertEqual(FileNames.unique("README", among: &used), "README")
        XCTAssertEqual(FileNames.unique("README", among: &used), "README (2)")
        XCTAssertEqual(FileNames.safeAssetName("Pump/Station: 2"), "Pump_Station_ 2")
        XCTAssertEqual(FileNames.safeAssetName("  "), "asset")
    }

    func testExportPlan() {
        var a = Archive()
        let pump = Asset(name: "Pump: 1")
        a.assets[pump.id] = pump
        var m1 = MediaItem(fileName: "IMG_1.jpg", kind: .photo, capturedAt: Date(timeIntervalSince1970: 1))
        m1.assetID = pump.id
        var m2 = MediaItem(fileName: "IMG_1.jpg", kind: .photo, capturedAt: Date(timeIntervalSince1970: 2))
        m2.assetID = pump.id
        var gone = MediaItem(fileName: "old.jpg", kind: .photo)
        gone.assetID = pump.id
        gone.deletedAt = Date()
        var f = FileDocument(fileName: "Manual.pdf")
        f.assetID = pump.id
        for m in [m1, m2, gone] { a.media[m.id] = m }
        a.files[f.id] = f
        let plan = a.exportPlan(for: pump.id)
        XCTAssertEqual(plan.fileName, "Pump_ 1.zip")
        XCTAssertEqual(plan.entries.map(\.name), ["media/IMG_1.jpg", "media/IMG_1 (2).jpg", "files/Manual.pdf"])
        XCTAssertEqual(plan.entries.first?.id, m1.id)
    }

    func testStreamingWriterMatches() throws {
        var streamed = Data()
        var w = Zip.Writer { streamed.append($0) }
        let when = Date(timeIntervalSince1970: 1_700_000_000)
        try w.add("a.txt", Data("a".utf8), modified: when)
        try w.add("b/c.txt", Data("bc".utf8), modified: when)
        try w.finish()
        XCTAssertEqual(streamed, Zip.archive([Zip.Entry(name: "a.txt", data: Data("a".utf8), modified: when),
                                              Zip.Entry(name: "b/c.txt", data: Data("bc".utf8), modified: when)]))
    }

    /// Past 4 GB or 65,535 entries a ZIP needs ZIP64 records: the limits lowered, so no huge file is needed here.
    func testZip64() throws {
        for (limit32, limit16) in [(0, 0), (40, 0xFFFF), (0xFFFF_FFFF, 1)] {
            var zip = Data()
            var w = Zip.Writer(limit32: limit32, limit16: limit16) { zip.append($0) }
            try w.add("a.txt", Data("a".utf8))
            try w.add("b.txt", Data(repeating: 7, count: 50))
            try w.finish()
            let locator = zip.suffix(42).prefix(4)
            XCTAssertEqual([UInt8](locator), [0x50, 0x4b, 0x06, 0x07])
        }
    }

    func testWriterPassesOnAFullDisk() {
        struct Full: Error {}
        var w = Zip.Writer { _ in throw Full() }
        XCTAssertThrowsError(try w.add("a.txt", Data("a".utf8)))
    }

    func testExportPlanAll() {
        let a = Demo.archive()
        let plan = a.exportPlanAll()
        XCTAssertEqual(plan.csv.map(\.name), ["Assets.csv", "Photos.csv", "Drawings.csv", "Files.csv", "Inspections.csv"])
        XCTAssertEqual(CSV.parse(plan.csv[3].text).count, a.liveFiles.count)
        XCTAssertEqual(plan.entries.count, a.liveMedia.count + a.liveFiles.count)
        XCTAssertEqual(Set(plan.entries.map(\.name)).count, plan.entries.count, "every name in the zip is unique")
        XCTAssertTrue(plan.entries.allSatisfy { $0.name.hasPrefix("media/") || $0.name.hasPrefix("files/") })
        XCTAssertTrue(plan.entries.allSatisfy { $0.name.split(separator: "/").count == 3 })
    }

}
