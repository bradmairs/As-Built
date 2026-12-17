@testable import AsBuiltCore
import XCTest

final class WidgetsTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_780_000_000)

    func testDemoIsRichAndConsistent() {
        let a = Demo.archive(now: now)
        XCTAssertGreaterThanOrEqual(a.liveAssets.count, 15)
        XCTAssertGreaterThanOrEqual(a.liveMedia.count, 40)
        XCTAssertGreaterThanOrEqual(a.liveDrawings.count, 15)
        XCTAssertTrue(a.inspectionsDue(now: now).contains(where: \.overdue))
        XCTAssertTrue(a.liveMedia.contains(where: \.needsReview))
        // Every reference points at a demo record that exists.
        for m in a.media.values { if let id = m.assetID { XCTAssertNotNil(a.assets[id], id) } }
        for f in a.files.values { if let id = f.assetID { XCTAssertNotNil(a.assets[id], id) } }
        for d in a.drawings.values {
            for id in d.assetIDs { XCTAssertNotNil(a.assets[id], id) }
            for id in d.assetTypeIDs { XCTAssertNotNil(a.assetTypes[id], id) }
            if let f = d.fileID { XCTAssertNotNil(a.files[f], f) }
        }
        for x in a.assets.values { if let p = x.parentID { XCTAssertNotNil(a.assets[p], p) } }
        XCTAssertTrue((a.assets.keys.map { $0 } + a.media.keys + a.files.keys + a.drawings.keys).allSatisfy(Demo.isDemo))
        // Revisions and the set read as they should.
        let ws = a.drawings["demo-dwg-ws001b"]!
        XCTAssertEqual(a.revisions(of: ws).map(\.revision), ["A"])
        XCTAssertEqual(a.sheets(of: "demo-set-r2roof").map(\.number), ["R2-C-101", "R2-C-102", "R2-C-103", "R2-C-104"])
        XCTAssertEqual(a.fileRevisions(of: "demo-file-om-b").count, 2)
    }

    func testDemoFileArt() {
        let a = Demo.archive(now: now)
        XCTAssertEqual(Demo.art(for: a.files["demo-file-report"]!, in: a), .document)
        XCTAssertEqual(Demo.art(for: a.files["demo-file-dwg-ws001b"]!, in: a), .sheet("demo-dwg-ws001b"))
        guard case .set(let sheets) = Demo.art(for: a.files["demo-file-set-r2roof"]!, in: a) else { return XCTFail() }
        XCTAssertEqual(sheets.count, 4)
    }

    func testDashboardWidgets() {
        let cal = Calendar(identifier: .gregorian)
        let a = Demo.archive(now: now)
        let s = a.dashboard(now: now, calendar: cal)
        XCTAssertEqual(s.storageBytes, s.mediaBytes + s.fileBytes)
        XCTAssertEqual(s.topAssets.count, 5)
        XCTAssertEqual(s.topAssets.map(\.bytes), s.topAssets.map(\.bytes).sorted(by: >))
        XCTAssertGreaterThan(s.addedThisWeek, 0)
        XCTAssertEqual(s.totalItems, s.totalMedia + s.files + s.drawings)
        XCTAssertLessThan(s.mediaReviewed, 1)
        XCTAssertLessThan(s.drawingsWithSheet, 1)  // two superseded revisions have no sheet
        XCTAssertEqual(DashboardStats.fraction(0, of: 0), 1)
        XCTAssertEqual(DashboardStats.fraction(3, of: 4), 0.75)
    }

    func testActivityFeed() {
        var a = Demo.archive(now: now)
        let feed = a.activity(limit: 10)
        XCTAssertEqual(feed.count, 10)
        XCTAssertEqual(feed.map(\.date), feed.map(\.date).sorted(by: >))
        // Sheets of a set show as the set, not one line each.
        XCTAssertFalse(a.activity(limit: 500).contains { if case .drawing(let id) = $0.target { a.drawings[id]?.setID != nil } else { false } })
        a.trash(media: ["demo-photo-roof"], at: now)
        let top = a.activity(limit: 1).first
        XCTAssertEqual(top?.kind, .trashed)
        XCTAssertEqual(top?.target, .trash)
    }

    func testMediaFilterAndSavedSearch() throws {
        let cal = Calendar(identifier: .gregorian)
        let a = Demo.archive(now: now)
        let all = a.media(matching: MediaFilter(), calendar: cal)
        XCTAssertEqual(all.count, a.liveMedia.count)
        let week = a.media(matching: MediaFilter(from: now.addingTimeInterval(-6 * 86_400), to: now), calendar: cal)
        XCTAssertTrue(week.allSatisfy { $0.date >= cal.startOfDay(for: now.addingTimeInterval(-6 * 86_400)) })
        XCTAssertFalse(week.isEmpty)
        XCTAssertLessThan(week.count, all.count)
        let valves = a.media(matching: MediaFilter(assetID: "demo-main-north", tag: "valve"), calendar: cal)
        XCTAssertFalse(valves.isEmpty)  // the scour and air valves are parts of the main
        XCTAssertTrue(valves.allSatisfy { $0.tags.contains("valve") })
        XCTAssertEqual(a.media(matching: MediaFilter(unassignedOnly: true), calendar: cal).count, 4)
        XCTAssertTrue(MediaFilter().isEmpty)
        XCTAssertTrue(MediaFilter(kind: .photo).hasFilters)
        XCTAssertFalse(MediaFilter(query: "x").hasFilters)

        let saved = try XCTUnwrap(a.savedSearches["demo-search-defects"])
        let data = try Records.encode(saved)
        XCTAssertEqual(try Records.decode(SavedSearch.self, from: data), saved)
        // An older or partial filter still reads.
        let partial = try Records.decode(SavedSearch.self, from: Data(#"{"id":"s","name":"x","filter":{"tag":"roof"}}"#.utf8))
        XCTAssertEqual(partial.filter, MediaFilter(tag: "roof"))
    }

    func testDossier() throws {
        let a = Demo.archive(now: now)
        let d = try XCTUnwrap(a.dossier(for: "demo-ps4", now: now))
        XCTAssertEqual(d.title, "Pump Station 4")
        XCTAssertEqual(d.typeLabel, "Pump station")
        XCTAssertEqual(d.details.first?.label, "Type")
        XCTAssertNotNil(d.inspection)
        // Its parts, named below the asset.
        XCTAssertEqual(Set(d.parts.map(\.label)), ["PS4 Pump 1 (duty)", "PS4 Pump 2 (standby)", "PS4 switchboard"])
        // Only the current revision of PS4-M-01 is appended; rev 1 sits in the register as superseded.
        let m01 = d.drawings.filter { $0.number == "PS4-M-01" }
        XCTAssertEqual(m01.map(\.revision), ["2"])
        XCTAssertEqual(d.supersededDrawings.filter { $0.number == "PS4-M-01" }.map(\.revision), ["1"])
        XCTAssertTrue(d.drawingsToAppend.allSatisfy { $0.fileID != nil })
        // The O&M manual appears once, as rev B; files on parts are included.
        XCTAssertEqual(d.files.filter { $0.fileName.contains("operation") }.map(\.revisionLabel), ["B"])
        XCTAssertTrue(d.files.contains { $0.fileName.contains("datasheet") })
        let sheetFiles = Set(a.liveDrawings.compactMap(\.fileID))
        XCTAssertTrue(d.files.allSatisfy { !sheetFiles.contains($0.id) }, "sheets are in the drawing register")
        // Photos come from the asset and its parts, newest first, and only photos.
        XCTAssertGreaterThan(d.photoTotal, 5)
        XCTAssertEqual(d.photos.map(\.date), d.photos.map(\.date).sorted(by: >))
        XCTAssertTrue(d.photos.allSatisfy { $0.kind == .photo })
        XCTAssertEqual(a.dossier(for: "demo-ps4", now: now, photoLimit: 2)?.photos.count, 2)
        XCTAssertNil(a.dossier(for: "missing", now: now))
    }
}
