import Foundation
import XCTest
@testable import AsBuiltCore

final class TypeSymbolTests: XCTestCase {
    /// The Engineering Archive's own types, which arrive with no icon.
    func testEveryStandardTypeHasItsOwnPicture() {
        let expected = [
            "Reservoir": "asset.reservoir", "Pipeline": "asset.pipeline", "Valve Chamber": "asset.valvechamber",
            "Meter": "asset.meter", "Manhole / Pit": "asset.manhole", "Bridge / Culvert": "asset.bridge",
            "Water Treatment Plant": "asset.treatment", "Water Tower / Elevated Tank": "asset.watertower",
            "Pump Station (Water)": "asset.pump", "Booster Pump Station": "asset.booster", "Bore / Well": "asset.bore",
            "Intake Structure": "asset.intake", "Air Valve": "asset.airvalve", "Scour Valve / Washout": "asset.scour",
            "Fire Hydrant": "asset.hydrant", "Backflow Prevention Device": "asset.backflow",
            "Chlorination / Dosing Station": "asset.dosing", "Wastewater Treatment Plant": "asset.clarifier",
            "Pump Station (Sewer)": "asset.sewerpump", "Odor Control Unit": "wind", "Screening / Grit Chamber": "asset.screen",
            "Sludge Handling Facility": "asset.sludge", "Stormwater Detention Basin": "asset.basin",
            "Stormwater Outlet / Headwall": "asset.outlet", "Weir": "asset.weir", "Gross Pollutant Trap": "trash",
            "SCADA / Telemetry Site": "antenna.radiowaves.left.and.right", "Generator / Backup Power": "bolt", "Dam": "asset.dam",
        ]
        for (label, symbol) in expected { XCTAssertEqual(TypeSymbol.suggested(for: label), symbol, label) }
        XCTAssertEqual(Set(expected.values).count, expected.count, "no two of them look the same")
    }

    func testOtherNames() {
        XCTAssertEqual(TypeSymbol.suggested(for: "PUMP STATIONS"), "asset.pump")
        XCTAssertEqual(TypeSymbol.suggested(for: "Sewage pumping station"), "asset.sewerpump")
        XCTAssertEqual(TypeSymbol.suggested(for: "WWTP"), "asset.clarifier")
        XCTAssertEqual(TypeSymbol.suggested(for: "Clear water storage"), "asset.reservoir")
        XCTAssertEqual(TypeSymbol.suggested(for: "Water main"), "asset.pipeline")
        XCTAssertEqual(TypeSymbol.suggested(for: "Gate valve"), "asset.valve")
        XCTAssertEqual(TypeSymbol.suggested(for: "Electrical"), "bolt")
        // A short word only counts as a whole one.
        for label in ["Damaged", "Wellness centre", "Remains", "Office", "", "???"] {
            XCTAssertEqual(TypeSymbol.suggested(for: label), TypeSymbol.fallback, label)
        }
    }

    func testAPickedSymbolWins() {
        XCTAssertEqual(AssetType(label: "Dam", symbol: "leaf").glyph, "leaf")
        XCTAssertEqual(AssetType(label: "Dam").glyph, "asset.dam")
        XCTAssertEqual(AssetType(label: "Dam", symbol: "building.2").glyph, "asset.dam", "the old default was never picked")
        XCTAssertEqual(AssetType(label: "Dam", symbol: "building.2.fill").glyph, "building.2.fill")
    }

    /// Every symbol of our own that can be shown is in the asset catalog, and all of them can be picked.
    func testOwnSymbolsExist() throws {
        let catalog = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../../AsBuilt/Resources/TypeSymbols.xcassets").standardized
        let drawn = try FileManager.default.contentsOfDirectory(atPath: catalog.path)
            .filter { $0.hasSuffix(".symbolset") }.map { String($0.dropLast(".symbolset".count)) }
        XCTAssertEqual(Set(drawn), Set(TypeSymbol.choices.map(\.symbol).filter(TypeSymbol.isOwn)))
        XCTAssertTrue(TypeSymbol.isOwn(TypeSymbol.assistant))
        XCTAssertTrue(FileManager.default.fileExists(atPath: catalog.deletingLastPathComponent()
            .appendingPathComponent("BrandSymbols.xcassets/\(TypeSymbol.assistant).symbolset/\(TypeSymbol.assistant).svg").path))
        XCTAssertEqual(Set(TypeSymbol.choices.map(\.symbol)).count, TypeSymbol.choices.count)
    }
}
