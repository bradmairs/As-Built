import XCTest
@testable import AsBuiltCore

final class MeasureTests: XCTestCase {
    typealias P = SiteMeasurement.Point
    private func m(_ kind: SiteMeasurement.Kind, _ p: [P], _ label: String? = nil) -> SiteMeasurement { .init(kind: kind, points: p, label: label) }

    func testValues() {
        XCTAssertEqual(m(.distance, [P(0, 0, 0), P(3, 0, 4)]).value, 5, accuracy: 1e-9)
        XCTAssertEqual(m(.height, [P(0, 0.2, 0), P(3, 2, 4)]).value, 1.8, accuracy: 1e-9)
        XCTAssertEqual(m(.path, [P(0, 0, 0), P(1, 0, 0), P(1, 0, 2)]).value, 3, accuracy: 1e-9)
        let square = [P(0, 0, 0), P(2, 0, 0), P(2, 0, 3), P(0, 0, 3)]
        XCTAssertEqual(m(.area, square).value, 6, accuracy: 1e-9)
        // The same shape stood up, moved and leaning, and the other way round.
        let k = 0.5.squareRoot()
        XCTAssertEqual(m(.area, square.map { P($0.x + 9, $0.z * k - 4, $0.z * k + 7) }.reversed()).value, 6, accuracy: 1e-9)
        // An L, which isn't convex.
        XCTAssertEqual(m(.area, [P(0, 0, 0), P(2, 0, 0), P(2, 0, 1), P(1, 0, 1), P(1, 0, 2), P(0, 0, 2)]).value, 3, accuracy: 1e-9)
        for kind in SiteMeasurement.Kind.allCases { XCTAssertEqual(m(kind, [P(1, 1, 1)]).value, 0); XCTAssertNil(m(kind, []).detail()); XCTAssertEqual(m(kind, []).value, 0) }
        XCTAssertFalse(m(.area, [P(0, 0, 0), P(1, 0, 0)]).isComplete)
    }

    func testWords() {
        XCTAssertEqual(SiteMeasurement.length(0.8447), "845 mm"); XCTAssertEqual(SiteMeasurement.length(0.9985), "1.00 m"); XCTAssertEqual(SiteMeasurement.length(12.345), "12.35 m")
        XCTAssertEqual(SiteMeasurement.length(0), "0 mm")
        XCTAssertEqual(SiteMeasurement.length(1.2446, imperial: true), "4 ft 1 in"); XCTAssertEqual(SiteMeasurement.length(0.3, imperial: true), "1 ft 0 in"); XCTAssertEqual(SiteMeasurement.length(0.1143, imperial: true), "4.5 in")
        XCTAssertEqual(SiteMeasurement.length(0.3046, imperial: true), "1 ft 0 in", "never 12 inches")
        XCTAssertEqual(SiteMeasurement.area(3.2), "3.20 m²"); XCTAssertEqual(SiteMeasurement.area(1, imperial: true), "10.8 ft²")
    }

    func testFallAndGrade() {
        XCTAssertEqual(m(.distance, [P(0, 0.05, 0), P(4, 0, 0)]).detail(), "Falls 50 mm, 1 in 80")
        XCTAssertEqual(m(.distance, [P(0, 0, 0), P(1, 0.4, 0)]).detail(), "Rises 400 mm, 1 in 2.5")
        XCTAssertEqual(m(.distance, [P(0, 0, 0), P(1, 1, 0)]).detail(), "Rises 1.00 m, 1 in 1")
        XCTAssertEqual(m(.distance, [P(0, 2, 0), P(1, 0, 0)]).detail(), "Falls 2.00 m, 63°")
        XCTAssertEqual(m(.distance, [P(0, 0, 0), P(3, 0.004, 0)]).detail(), "Level")
        XCTAssertEqual(m(.distance, [P(0, 0, 0), P(0.01, 2, 0)]).detail(), "Straight up")
        XCTAssertEqual(m(.area, [P(0, 0, 0), P(1, 0, 0), P(1, 0, 1), P(0, 0, 1)]).detail(), "4.00 m around")
        XCTAssertNil(m(.height, [P(0, 0, 0), P(0, 1, 0)]).detail())
    }

    func testOnAPhoto() throws {
        var a = Archive()
        a.assets["ps"] = Asset(id: "ps", name: "PS4"); a.assets["well"] = Asset(id: "well", name: "Wet well", typeID: nil, parentID: "ps")
        var p = MediaItem(id: "p", fileName: "p.jpg", kind: .photo); p.assetID = "well"; a.media["p"] = p
        let old = try JSONEncoder().encode(p)
        XCTAssertNil(try JSONDecoder().decode(MediaItem.self, from: old).measurements)
        let pipe = m(.distance, [P(0, 0.05, 0), P(4, 0, 0)], " Inlet pipe "), lid = m(.area, [P(0, 0, 0), P(1, 0, 0), P(1, 0, 1), P(0, 0, 1)])
        a.measure([pipe, lid], on: "p", note: "Looking north"); a.measure([pipe], on: "gone"); a.measure([], on: "p")
        XCTAssertEqual(a.media["p"]?.caption, "Looking north: Inlet pipe 4.00 m · Area 1.00 m²")
        XCTAssertEqual(a.media["p"]?.tags, ["Measured"]); XCTAssertEqual(a.untagged, ["p"]); XCTAssertEqual(a.media.count, 1)
        XCTAssertEqual(a.measured(on: "ps").map(\.id), ["p"]); XCTAssertTrue(a.measured(on: "ps", includingParts: false).isEmpty)
        XCTAssertEqual(a.search("inlet 4.00").media.map(\.id), ["p"])
        XCTAssertEqual(try JSONDecoder().decode(Archive.self, from: JSONEncoder().encode(a)), a)
    }

    func testInTheReport() throws {
        var a = Archive(); a.assets["ps"] = Asset(id: "ps", name: "PS4")
        let v = try a.startVisit(on: "ps")
        for id in ["p", "q"] { var p = MediaItem(id: id, fileName: "\(id).jpg", kind: .photo); p.assetID = "ps"; a.media[id] = p; a.capture(id, on: v) }
        a.measure([m(.distance, [P(0, 0.05, 0), P(4, 0, 0)], "Inlet")], on: "p")
        let c = a.counts(of: a.visits[v]!)
        XCTAssertEqual(c.measurements, 1); XCTAssertEqual(c.summary(), "2 photos · 1 measurement")
        let draft = a.visitDraft(a.visits[v]!)
        XCTAssertTrue(draft.contains("recorded 2 photos and 1 measurement."), draft)
        XCTAssertTrue(draft.contains("## Measurements\n- Inlet: 4.00 m (falls 50 mm, 1 in 80) [media:p]"), draft)
        XCTAssertFalse(draft.contains("## Observations"), "the figures aren't said twice")
        a.media["p"]?.caption = "Inlet has moved"
        XCTAssertTrue(a.visitDraft(a.visits[v]!).contains("- Inlet has moved [media:p]"))
    }
}

final class VisitTimelineTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_798_102_800)

    private func site() -> Archive {
        var a = Archive()
        func put(_ id: ID, _ name: String, _ la: Double?, _ lo: Double?, in p: ID? = nil) { var x = Asset(id: id, name: name, typeID: nil, parentID: p); x.latitude = la; x.longitude = lo; a.assets[id] = x }
        put("ps", "PS4", -27.5, 153); put("well", "Wet well", -27.5001, 153, in: "ps"); put("far part", "Outfall", -27.51, 153, in: "ps")
        put("res", "Reservoir", -27.6, 153); put("none", "Nowhere", nil, nil); put("zero", "Zero", 0, 0)
        return a
    }

    func testMomentsAndCounts() throws {
        var a = site(); let v = try a.startVisit(on: "ps", now: t0)
        a.addNote("One", to: v, now: t0.addingTimeInterval(60)); a.move(visit: v, to: "well"); a.addNote("Two", to: v, now: t0.addingTimeInterval(180))
        var p = MediaItem(id: "p", fileName: "p.jpg", kind: .photo, capturedAt: t0.addingTimeInterval(120)); p.assetID = "well"; a.media["p"] = p; a.capture("p", on: v)
        try a.recordInspection(on: "ps", at: t0.addingTimeInterval(200), now: t0.addingTimeInterval(200))
        let all = a.moments(of: a.visits[v]!)
        XCTAssertEqual(all.count, 4); XCTAssertEqual(all.map(\.place), [nil, "Wet well", "Wet well", nil]); XCTAssertEqual(all[2].id, "media-p")
        XCTAssertEqual(a.counts(of: a.visits[v]!).summary(), "1 photo · 2 notes · 1 inspection"); XCTAssertTrue(VisitCounts().isEmpty); XCTAssertEqual(VisitCounts().summary(), "")
        XCTAssertFalse(a.needsReport(a.visits[v]!)); a.finishVisit(v, now: t0.addingTimeInterval(300)); XCTAssertTrue(a.needsReport(a.visits[v]!))
        a.files["r"] = FileDocument(id: "r", fileName: "r.pdf"); a.visits[v]?.reportFileID = "r"; XCTAssertFalse(a.needsReport(a.visits[v]!))
        a.trash(file: "r"); XCTAssertTrue(a.needsReport(a.visits[v]!))
        let w = try a.startVisit(on: "res", now: t0.addingTimeInterval(-999)); XCTAssertEqual(a.allVisits.map(\.id), [w, v], "under way first")
    }

    func testNearby() {
        let a = site(), near = a.nearby(latitude: -27.5, longitude: 153.0001)
        XCTAssertEqual(near.map(\.id), ["ps", "far part", "res"], "the well is where PS4 is")
        XCTAssertEqual(near.map(\.text), ["Here", "1.1 km", "11 km"])
        XCTAssertEqual(a.nearby(latitude: -27.5, longitude: 153, within: 500).map(\.id), ["ps"]); XCTAssertTrue(a.nearby(latitude: 0, longitude: 0).isEmpty)
        XCTAssertEqual(NearbyAsset(asset: Asset(id: "x", name: "x"), distance: 44).text, "40 m")
    }

    func testArrivals() throws {
        var a = site()
        for i in 0..<30 { var x = Asset(id: "n\(i)", name: "N\(i)"); x.latitude = -28 - Double(i) / 10; x.longitude = 153; a.assets[x.id] = x }
        a.assets["demo-x"] = { var x = Asset(id: "demo-x", name: "Demo"); x.latitude = -27.5; x.longitude = 153; return x }()
        let near = a.arrivalAlerts(latitude: -27.6, longitude: 153)
        XCTAssertEqual(near.count, 20); XCTAssertEqual(near.first?.assetID, "res"); XCTAssertFalse(near.contains { $0.assetID == "demo-x" })
        XCTAssertTrue(near.allSatisfy { $0.id.hasPrefix(ArrivalAlert.prefix) && (100...500).contains($0.radius) })
        _ = try a.startVisit(on: "n29"); XCTAssertEqual(a.arrivalAlerts().first?.assetID, "n29", "the last visited, when it's not known where they are")
    }

    /// 0.17.2: where the ring's drawn as the phone moves, until the sensor's next reading.
    func testTheRingFollowsTheSurfaceBetweenReadings() {
        typealias P = SiteMeasurement.Point
        let eye = P(0, 1.5, 0), floor = P(0, 0, 0), up = P(0, 1, 0)
        XCTAssertEqual(eye.reach(toward: P(0, -1, 0), surface: floor, facing: up), 1.5, accuracy: 1e-9)
        XCTAssertEqual(eye.reach(toward: P(0.6, -0.8, 0), surface: floor, facing: up), 1.875, accuracy: 1e-9, "farther along the floor as it tips up")
        XCTAssertEqual(eye.reach(toward: P(0.6, -0.8, 0), surface: floor, facing: P(0, -1, 0)), 1.875, accuracy: 1e-9, "whichever side it faces")
        XCTAssertEqual(P(0, 1.2, 0).reach(toward: P(0, -1, 0), surface: floor, facing: up), 1.2, accuracy: 1e-9, "nearer as the phone's lowered")
        XCTAssertEqual(eye.reach(toward: P(1, 0, 0), surface: floor, facing: up), 1.5, "edge on")
        XCTAssertEqual(eye.reach(toward: P(0, 1, 0), surface: floor, facing: up), 1.5, "behind")
        XCTAssertEqual(eye.reach(toward: P(0.96, -0.28, 0), surface: floor, facing: up), 1.5, "it would jump away")
    }
}
