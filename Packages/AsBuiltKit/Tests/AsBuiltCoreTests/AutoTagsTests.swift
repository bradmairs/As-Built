import XCTest
@testable import AsBuiltCore

final class AutoTagsTests: XCTestCase {
    private func photo(_ id: ID, _ name: String = "IMG_1.HEIC", on asset: ID? = nil, tags: [String] = []) -> MediaItem {
        var m = MediaItem(id: id, fileName: name, kind: .photo)
        m.assetID = asset
        m.tags = tags
        return m
    }

    /// The same expectations as the server's autoTags.test.ts.
    func testSameAsTheServer() {
        XCTAssertEqual(AutoTags.tags(in: "Underground valve chamber with blue gate valves and rusty pipework"), ["Valve", "Chamber", "Corrosion", "Pipe"])
        XCTAssertEqual(AutoTags.tags(in: "A pumping station beside a concrete reservoir"), ["Pump station", "Reservoir"])
        XCTAssertEqual(AutoTags.tags(in: "Open pit, two pumps"), ["Pit", "Pump"])
        XCTAssertEqual(AutoTags.tags(in: "A spitfire over the pumpkin patch"), [])
        XCTAssertEqual(AutoTags.tags(in: "A trench two meters deep"), ["Excavation"])
        XCTAssertEqual(AutoTags.tags(in: "Steel tank, no visible corrosion or leaks"), ["Tank"])
        XCTAssertEqual(AutoTags.tags(in: "No corrosion on the tank"), ["Tank"])
        XCTAssertEqual(AutoTags.tags(in: nil), [])
        XCTAssertEqual(AutoTags.tags(in: "Meter in a pit"), ["Meter", "Pit"])
        XCTAssertEqual(Set(AutoTags.list.map { $0.tag.lowercased() }).count, AutoTags.list.count)
    }

    func testWhatTheDeviceSees() {
        XCTAssertEqual(AutoTags.tags(labels: ["structure", "fire_hydrant", "water_tower"], signs: "PUMP 2\nHydrant"), ["Hydrant", "Tank", "Pump"])
        let page = "Notes 1 refer to drawing for valve schedule and pump details before work starts on site today"
        XCTAssertEqual(AutoTags.tags(labels: ["document"], signs: page), [], "a page of text isn't a sign")
    }

    func testAddedOnceInTheArchivesSpelling() throws {
        var a = Archive()
        a.media = ["old": photo("old", tags: ["valve"]), "p": photo("p", tags: ["PIPE", "2026 audit"])]
        XCTAssertEqual(Set(a.untagged), ["old", "p"])
        a.addAutoTags(["Valve", "Pipe", "Pit"], to: "p")
        a.addAutoTags(["Valve"], to: "gone")
        XCTAssertEqual(a.media["p"]?.tags, ["PIPE", "2026 audit", "valve", "Pit"])
        XCTAssertEqual(a.untagged, ["old"], "done once, so a tag taken off stays off")
        XCTAssertEqual(a.media.count, 2)
        // One word from a tag, one from the name.
        XCTAssertEqual(a.media(matching: MediaFilter(query: "pit img")).map(\.id), ["p"])
        XCTAssertEqual(a.search("valve img").media.count, 2)
        // A photo saved before 0.16 still opens.
        let json = try JSONEncoder().encode(photo("x"))
        XCTAssertNil(try JSONDecoder().decode(MediaItem.self, from: json).autoTaggedAt)
    }

    /// Brad, 2026-12-30: assigned everything first, meaning to rename it after, and it all left Review.
    func testFilingLeavesThingsInReview() {
        var a = Archive()
        a.assets["res"] = Asset(id: "res", name: "Reservoir 2")
        a.media = ["a": photo("a"), "b": photo("b")]
        a.file(media: ["a", "b", "gone"], on: "res")
        XCTAssertEqual(a.media(matching: MediaFilter(), reviewOnly: true).count, 2)
        XCTAssertEqual(a.media["a"]?.assetID, "res")
        a.review(media: ["a", "gone"], done: true)
        XCTAssertEqual(a.media(matching: MediaFilter(), reviewOnly: true).map(\.id), ["b"])
        a.review(media: ["a"], done: false)
        XCTAssertEqual(a.media(matching: MediaFilter(), reviewOnly: true).count, 2)
        XCTAssertEqual(a.media.count, 2)
    }

    func testNamingManyAtOnce() {
        var a = Archive()
        a.media = ["1": photo("1", "IMG_1.HEIC", on: "res"), "2": photo("2", "IMG_2.HEIC", on: "res"), "3": photo("3", "IMG_3.MOV", on: "res"),
                   "4": photo("4", "IMG_4.HEIC", on: "dam"), "taken": photo("taken", "Valve.heic", on: "res")]
        let names = a.newNames([("1", "Valve"), ("2", "valve"), ("3", "Valve"), ("4", "Valve"), ("gone", "Valve")])
        XCTAssertEqual(names, ["1": "Valve-2.HEIC", "2": "valve-3.HEIC", "3": "Valve.MOV", "4": "Valve.HEIC"])
        a.rename(media: names)
        XCTAssertEqual(a.media["2"]?.fileName, "valve-3.HEIC")
        XCTAssertEqual(a.media.count, 5)
        XCTAssertEqual(a.newNames([("4", "Valve")]), ["4": "Valve.HEIC"], "its own name isn't in its way")
    }

    func testCameraNames() {
        for n in ["IMG_0042.HEIC", "DSC01234.JPG", "PXL_20261002_031500123.jpg", "DJI_0007.MP4", "20261002_091500.jpg", "IMG-20261002-WA0003.jpg",
                  "Reservoir 2 2026-10-02 0930.jpg", "0F8FAD5B-D9CB-469F-A165-70867728950E.jpg", "Screenshot 2026-10-02 at 9.15.02.png"] {
            XCTAssertTrue(FileNames.isAutomatic(n), n)
        }
        for n in ["Valve chamber.jpg", "2026-10-02_093000_blue-gate-valve.jpg", "Pump 2 bearing.heic", "Sample 4 cracked.jpg"] {
            XCTAssertFalse(FileNames.isAutomatic(n), n)
        }
    }
}
