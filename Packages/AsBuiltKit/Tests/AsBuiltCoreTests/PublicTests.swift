import AsBuiltCore
import XCTest

/// AsBuiltCore as the app sees it. Not `@testable`: what the app makes itself has to be public, or only Xcode notices.
final class PublicTests: XCTestCase {
    func testWhatTheAppMakesItself() {
        XCTAssertTrue(Archive.SearchResults().isEmpty)
        XCTAssertEqual(RestoreResult().total, 0)
        XCTAssertTrue(Markup().isEmpty)
        XCTAssertFalse(Visit().isFinished)
        XCTAssertNil(Archive().place(of: nil))
        XCTAssertEqual(AutoTags.tags(labels: ["fire_hydrant"], signs: nil), ["Hydrant"])
        XCTAssertTrue(Archive().untagged.isEmpty && Archive().newNames([]).isEmpty)
        XCTAssertFalse(AssistantSettings().tagsNewPhotos)
        XCTAssertFalse(MarkupHistory().canUndo)
        XCTAssertEqual(Markup.Shape(tool: .pen, points: [Markup.Point(0, 0)]).points.count, 1)
        XCTAssertEqual(Archive().markedUpFiles(of: "x").count + Archive().markedUpPhotos(of: "x").count, 0)
    }
}
