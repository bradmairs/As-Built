import XCTest
@testable import AsBuiltCore

final class LookTests: XCTestCase {
    func testAssetCounts() {
        var a = Archive()
        for (i, asset) in ["x", "x", "y", nil].enumerated() {
            var m = MediaItem(fileName: "\(i).jpg", kind: .photo); m.assetID = asset; a.media[m.id] = m
        }
        var gone = MediaItem(fileName: "gone.jpg", kind: .photo); gone.assetID = "x"; gone.deletedAt = Date(); a.media[gone.id] = gone
        var f = FileDocument(); f.assetID = "x"; a.files[f.id] = f
        XCTAssertEqual(a.assetCounts(), ["x": AssetCounts(photos: 2, files: 1), "y": AssetCounts(photos: 1)])
        XCTAssertEqual(a.assetCounts()["x"]?.summary, "2 photos · 1 file")
        XCTAssertEqual(AssetCounts(photos: 1).summary, "1 photo")
        XCTAssertNil(AssetCounts().summary)
    }

    func testTextOnColour() {
        XCTAssertFalse(Contrast.needsDarkText(r: 0.055, g: 0.647, b: 0.914))   // #0ea5e9
        XCTAssertFalse(Contrast.needsDarkText(r: 0.545, g: 0.361, b: 0.965))   // #8b5cf6
        XCTAssertTrue(Contrast.needsDarkText(r: 0.961, g: 0.620, b: 0.043))    // #f59e0b
        XCTAssertTrue(Contrast.needsDarkText(r: 1, g: 1, b: 1))
    }
}
