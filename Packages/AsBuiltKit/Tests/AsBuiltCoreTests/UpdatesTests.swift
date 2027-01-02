import XCTest
@testable import AsBuiltCore

final class UpdatesTests: XCTestCase {
    let all = ["0.105.0", "0.104.5", "0.104.3", "0.99.10", "0.99.9", "0.18.0"]

    func testWhatsNewCoversEveryVersionMissed() {
        XCTAssertEqual(Updates.since("0.99.9", current: "0.105.0", in: all), ["0.105.0", "0.104.5", "0.104.3", "0.99.10"])
        XCTAssertEqual(Updates.since("0.104.5", current: "0.105.0", in: all.reversed()), ["0.105.0"])
        XCTAssertEqual(Updates.since("0.104.4", current: "0.105.0", in: all), ["0.105.0", "0.104.5"], "a version with no notes of its own")
    }

    func testWhatsNewHasNothingWhenUpToDate() {
        XCTAssertEqual(Updates.since("0.105.0", current: "0.105.0", in: all), [])
        XCTAssertEqual(Updates.since("0.105.0", current: "0.104.5", in: all), [], "an older build put back")
        XCTAssertEqual(Updates.since("0.104.3", current: "0.104.5", in: all), ["0.104.5"], "nothing newer than this app")
        XCTAssertEqual(Updates.since("?", current: "0.104.5", in: all), ["0.104.5"])
        XCTAssertEqual(Updates.since("0.104.5", current: "", in: all), [])
    }
}
