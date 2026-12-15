import XCTest
@testable import AsBuiltCore

final class ArchiveTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func archive() -> Archive {
        var a = Archive()
        a.assets["r"] = Asset(id: "r", name: "Reservoir 2", latitude: -36.3785, longitude: 145.4120)
        a.assets["p"] = Asset(id: "p", name: "Pump Station 4", latitude: -36.3601, longitude: 145.3988)
        a.assets["c"] = Asset(id: "c", name: "Inlet chamber", parentID: "r")
        return a
    }

    func testGeoDistance() {
        // Melbourne to Sydney is about 714 km.
        XCTAssertEqual(Geo.distance(-37.8136, 144.9631, -33.8688, 151.2093) / 1000, 713.4, accuracy: 2)
        XCTAssertEqual(Geo.distance(1, 1, 1, 1), 0)
        XCTAssertFalse(Geo.isValid(latitude: 0, longitude: 0))
        XCTAssertFalse(Geo.isValid(latitude: 91, longitude: 0))
    }

    func testMatchByGPSWithinRadius() {
        let a = archive()
        // ~30 m from Reservoir 2.
        XCTAssertEqual(a.matchAsset(latitude: -36.3787, longitude: 145.4122, folder: nil), "r")
        // ~2 km from both: no match.
        XCTAssertNil(a.matchAsset(latitude: -36.39, longitude: 145.43, folder: nil))
    }

    func testMatchByFolderDeepestFirst() {
        let a = archive()
        XCTAssertEqual(a.matchAsset(latitude: nil, longitude: nil, folder: "Site visits/reservoir 2/Inlet Chamber"), "c")
        XCTAssertEqual(a.matchAsset(latitude: nil, longitude: nil, folder: "Site visits/Reservoir 2/misc"), "r")
        XCTAssertNil(a.matchAsset(latitude: nil, longitude: nil, folder: "Holidays"))
        // GPS beats the folder.
        XCTAssertEqual(a.matchAsset(latitude: -36.3601, longitude: 145.3988, folder: "Reservoir 2"), "p")
    }

    func testAddFilesOrQueues() {
        var a = archive()
        var m = MediaItem(id: "m1", fileName: "a.jpg", kind: .photo)
        m.latitude = -36.3786; m.longitude = 145.4121
        let matched = a.add(m)
        XCTAssertEqual(matched.assetID, "r")
        XCTAssertTrue(matched.needsReview, "an automatic match still waits for review")
        let chosen = a.add(MediaItem(id: "m2", fileName: "b.jpg", kind: .photo), onto: "p")
        XCTAssertEqual(chosen.assetID, "p")
        XCTAssertFalse(chosen.needsReview)
    }

    func testInspectionsDue() {
        var a = archive()
        a.assets["r"]!.inspectionIntervalDays = 30
        a.assets["r"]!.lastInspectedAt = now.addingTimeInterval(-40 * 86_400)
        a.assets["p"]!.inspectionIntervalDays = 30
        a.assets["p"]!.lastInspectedAt = now.addingTimeInterval(-10 * 86_400)
        let due = a.inspectionsDue(now: now)
        XCTAssertEqual(due.map(\.id), ["r", "p"])
        XCTAssertTrue(due[0].overdue)
        XCTAssertFalse(due[1].overdue)
        XCTAssertEqual(due[1].daysLeft(from: now), 20)
        a.markInspected("r", at: now)
        XCTAssertFalse(a.inspectionsDue(now: now).first { $0.id == "r" }!.overdue)
    }

    func testTreeAndLoops() {
        let a = archive()
        XCTAssertEqual(a.subtree(of: "r"), ["r", "c"])
        XCTAssertTrue(a.wouldLoop(asset: "r", parent: "c"))
        XCTAssertFalse(a.wouldLoop(asset: "c", parent: "p"))
        XCTAssertEqual(a.path(of: "c"), "Reservoir 2 › Inlet chamber")
    }

    func testSearchAllWordsAcrossFields() {
        var a = archive()
        var m = MediaItem(id: "m", fileName: "IMG_1.jpg", kind: .photo)
        m.assetID = "r"; m.tags = ["Valve"]; m.caption = "Corrosion on the flange"
        a.media["m"] = m
        var f = FileDocument(id: "f", fileName: "report.pdf")
        f.text = "Café inspection: résumé of defects"
        a.files["f"] = f
        XCTAssertEqual(a.search("reservoir valve").media.map(\.id), ["m"])
        XCTAssertEqual(a.search("CORROSION").media.map(\.id), ["m"])
        XCTAssertTrue(a.search("valve pump").media.isEmpty)
        XCTAssertEqual(a.search("cafe resume").files.map(\.id), ["f"], "accents ignored")
        XCTAssertEqual(a.search("inlet").assets.map(\.id), ["c"])
        XCTAssertTrue(a.search("   ").isEmpty)
    }

    func testDuplicates() {
        var a = Archive()
        for (id, sum, size, t) in [("a", "x", 100, 1.0), ("b", "x", 100, 2.0), ("c", "y", 50, 1.0), ("d", "", 10, 1.0), ("e", "", 10, 2.0)] {
            var m = MediaItem(id: id, fileName: id, kind: .photo, fileSize: size, checksum: sum, importedAt: Date(timeIntervalSince1970: t))
            m.needsReview = false
            a.media[id] = m
        }
        let groups = a.duplicates()
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].items.map(\.id), ["a", "b"], "oldest first, the one to keep")
        XCTAssertEqual(groups[0].wastedBytes, 100)
        XCTAssertEqual(a.existing(checksum: "y")?.id, "c")
        XCTAssertNil(a.existing(checksum: ""))
    }

    func testTrashAssetUnassignsAndPurges() {
        var a = archive()
        var m = MediaItem(id: "m", fileName: "a.jpg", kind: .photo)
        m.assetID = "r"; m.needsReview = false
        a.media["m"] = m
        a.notes["n"] = NoteLink(id: "n", url: "obsidian://x", label: "x", assetID: "r")
        a.trash(asset: "r", at: now)
        XCTAssertNil(a.media["m"]!.assetID)
        XCTAssertTrue(a.media["m"]!.needsReview)
        XCTAssertNil(a.assets["c"]!.parentID, "children move up")
        XCTAssertEqual(a.trashContents.assets.map(\.id), ["r"])
        XCTAssertTrue(a.purge(now: now.addingTimeInterval(86_400)).isEmpty, "not old enough yet")
        XCTAssertEqual(a.purge(now: now.addingTimeInterval(31 * 86_400)), ["r"])
        XCTAssertNil(a.notes["n"])
        a.trash(media: ["m"], at: now)
        a.restore("m")
        XCTAssertNil(a.media["m"]!.deletedAt)
    }

    func testDashboard() {
        var a = archive()
        a.media["m"] = MediaItem(id: "m", fileName: "a.jpg", kind: .photo, fileSize: 10, importedAt: now)
        a.media["v"] = MediaItem(id: "v", fileName: "b.mov", kind: .video, fileSize: 20, importedAt: now.addingTimeInterval(-86_400))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Australia/Melbourne")!
        let s = a.dashboard(now: now, days: 7, calendar: cal)
        XCTAssertEqual(s.photos, 1)
        XCTAssertEqual(s.videos, 1)
        XCTAssertEqual(s.mediaToReview, 2)
        XCTAssertEqual(s.storageBytes, 30)
        XCTAssertEqual(s.days.count, 7)
        XCTAssertEqual(s.days.last?.media, 1)
        XCTAssertEqual(s.days.reduce(0) { $0 + $1.media }, 2)
        XCTAssertEqual(s.byType.first?.label, "No type")
    }

    func testRevisionsOrder() {
        XCTAssertEqual(Revision.order("A", "B"), .orderedAscending)
        XCTAssertEqual(Revision.order("2", "10"), .orderedAscending)
        XCTAssertEqual(Revision.order("P3", "A"), .orderedAscending)
        var a = Archive()
        for (id, rev) in [("1", "A"), ("2", "C"), ("3", "B")] {
            a.drawings[id] = Drawing(id: id, number: "WS-001", title: "Plan", revision: rev)
        }
        XCTAssertEqual(a.revisions(of: a.drawings["1"]!).map(\.revision), ["C", "B"])
    }

    func testDemoAddsAndRemovesOnlyItself() {
        var a = archive()
        Demo.merge(into: &a, now: now)
        XCTAssertGreaterThan(a.liveMedia.count, 5)
        XCTAssertFalse(a.inspectionsDue(now: now).isEmpty)
        var mine = MediaItem(id: "mine", fileName: "x.jpg", kind: .photo)
        mine.assetID = Demo.prefix + "ps4"
        a.media["mine"] = mine
        Demo.remove(from: &a)
        XCTAssertEqual(Set(a.assets.keys), ["r", "p", "c"])
        XCTAssertEqual(a.media.keys.sorted(), ["mine"])
        XCTAssertNil(a.media["mine"]!.assetID)
    }

    func testRecordsDecodeWithMissingFields() throws {
        // A record from another version, without most fields.
        let m = try Records.decode(MediaItem.self, from: Data(#"{"id":"x","fileName":"a.jpg","futureField":1}"#.utf8))
        XCTAssertEqual(m.id, "x")
        let back = try Records.decode(MediaItem.self, from: Records.encode(m))
        XCTAssertEqual(back, m)
        XCTAssertEqual(m.kind, .photo)
        XCTAssertTrue(m.needsReview)
        let a = try JSONDecoder().decode(Archive.self, from: Data("{}".utf8))
        XCTAssertTrue(a.assets.isEmpty)
    }
}

final class HelpersTests: XCTestCase {
    func testFileCategory() {
        XCTAssertEqual(FileCategory.guess("WS-001 Site plan.pdf"), "Drawing")
        XCTAssertEqual(FileCategory.guess("GVW-C-1234 Rev B.pdf"), "Drawing")
        XCTAssertEqual(FileCategory.guess("Reservoir condition report.pdf"), "Report")
        XCTAssertEqual(FileCategory.guess("minutes.pdf"), "Document")
        XCTAssertEqual(FileCategory.guess("flows.xlsx"), "Spreadsheet")
        XCTAssertEqual(FileCategory.guess("layout.DWG"), "Drawing")
        XCTAssertEqual(FileCategory.guess("IMG_0001.HEIC"), "Photo")
    }

    func testFileNames() {
        XCTAssertEqual(FileNames.sanitize("  a/b:c?.  "), "a_b_c_")
        XCTAssertNil(FileNames.sanitize(" . "))
        XCTAssertEqual(FileNames.rename("IMG_0042.HEIC", to: "Valve chamber"), "Valve chamber.HEIC")
        XCTAssertEqual(FileNames.mediaKind("clip.MOV"), .video)
        XCTAssertNil(FileNames.mediaKind("notes.txt"))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        XCTAssertEqual(FileNames.capture(asset: "PS4", date: Date(timeIntervalSince1970: 0), calendar: cal), "PS4 1970-01-01 000000")
    }

    func testTitleBlock() {
        let text = """
        CONSULTING ENGINEERS
        PROJECT: RESERVOIR 2 UPGRADE
        DRAWING TITLE
        Inlet valve chamber general arrangement
        DRAWING NO.
        GVW-C-1234-02
        REV: B
        SHEET 2 OF 5
        """
        let tb = TitleBlock.read(text)
        XCTAssertEqual(tb.number, "GVW-C-1234-02")
        XCTAssertEqual(tb.revision, "B")
        XCTAssertEqual(tb.title, "Inlet valve chamber general arrangement")
        XCTAssertEqual(tb.sheet, "2 OF 5")
        let loose = TitleBlock.read("Site plan  WS-001  issued for construction")
        XCTAssertEqual(loose.number, "WS-001")
        XCTAssertNil(TitleBlock.read("REVIEWED BY JS").revision, "REVIEWED isn't REV")
    }

    func testCSV() {
        XCTAssertEqual(CSV.field("a,b"), "\"a,b\"")
        XCTAssertEqual(CSV.field("say \"hi\""), "\"say \"\"hi\"\"\"")
        XCTAssertEqual(CSV.table(["x", "y"], [["1", nil]]), "x,y\r\n1,\r\n")
        var a = Archive()
        a.assets["r"] = Asset(id: "r", name: "Reservoir, 2")
        XCTAssertTrue(CSV.assets(a).contains("\"Reservoir, 2\""))
    }
}
