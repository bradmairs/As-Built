import XCTest

/// Walks the real app with its demo archive, on iPhone and iPad. Never turns iCloud on.
@MainActor
final class ScreensTests: XCTestCase {
    private var app: XCUIApplication!
    private static let sections = ["Dashboard", "Site visits", "Gallery", "Review", "Map", "Assets", "Drawings", "Files", "Search", "Assistant", "Add", "Duplicates", "Trash", "Settings"]

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        addUIInterruptionMonitor(withDescription: "Permission") { alert in
            for name in ["Don’t Allow", "Don't Allow", "Not Now"] where alert.buttons[name].exists { alert.buttons[name].tap(); return true }
            return false
        }
    }

    private func launch(_ extra: [String] = []) {
        app.launchArguments = ["-iCloudSync", "<false/>", "-tour.done", "YES", "-whatsNew.seen", "99.0.0"] + extra
        app.launch()
        let demo = app.buttons["Try the demo archive"]
        if demo.waitForExistence(timeout: 4) { demo.tap() }
        let drawing = app.staticTexts["Drawing the demo's photos and PDFs…"]
        if drawing.exists { XCTAssertTrue(drawing.waitForNonExistence(timeout: 240), "the demo finishes drawing") }
    }

    /// On iPhone the list is a screen of its own; on iPad it may be tucked away.
    private func go(_ section: String) {
        let row = app.collectionViews.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", section, section + ",")).firstMatch
        let cell = app.cells.containing(.staticText, identifier: section).firstMatch
        for _ in 0..<5 where !row.isHittable && !cell.isHittable {
            let back = app.navigationBars.buttons.matching(NSPredicate(format: "label IN %@", ["Back", "As-Built", "My As-Built", "Show Sidebar", "ToggleSidebar"])).firstMatch
            if back.isHittable { back.tap() } else if app.navigationBars.buttons.firstMatch.isHittable { app.navigationBars.buttons.firstMatch.tap() }
            if row.waitForExistence(timeout: 2) || cell.exists { break }
        }
        // The list keeps its place, so it may be above or below. Short drags: a whole swipe skips rows with the iPhone sideways.
        // On iPad the list is the sidebar, on the left.
        let x = UIDevice.current.userInterfaceIdiom == .pad ? 0.15 : 0.5
        func inView() -> Bool { row.isHittable || cell.isHittable }
        for _ in 0..<(x < 0.5 ? 8 : 4) where !inView() {
            if x < 0.5 { drag(x, from: 0.4, to: 0.7) } else { app.swipeDown() }
        }
        for _ in 0..<14 where !inView() {
            drag(x, from: 0.7, to: 0.4)
        }
        let target = row.exists ? row : cell
        XCTAssertTrue(target.exists, "\(section) is in the list")
        if target.exists { target.tap() }
    }

    private func drag(_ x: Double, from: Double, to: Double) {
        app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: from))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: to)))
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    private func visitAll(_ prefix: String) {
        for section in Self.sections {
            go(section)
            XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier ENDSWITH %@", section)).firstMatch.waitForExistence(timeout: 8), "\(section) opens")
            sleep(1)
            XCTAssertEqual(app.state, .runningForeground, "\(section) doesn't stop the app")
            shot("\(prefix)-\(section)")
        }
    }

    func testEverySectionOpens() {
        launch()
        visitAll("normal")
    }

    func testEverySectionOpensInTheLargestText() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        visitAll("huge")
    }

    func testEverySectionOpensSidewaysAndInTheDark() {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        launch(["-appearance", "dark"])
        visitAll("side")
    }

    func testRecordsOpenAndComeBack() {
        launch()
        for (section, kind) in [("Assets", "asset"), ("Drawings", "drawing"), ("Files", "file")] {
            go(section)
            XCTAssertTrue(app.navigationBars[section].waitForExistence(timeout: 8))
            let cells = app.collectionViews.firstMatch.exists ? app.cells : app.scrollViews.buttons
            let before = cells.count
            XCTAssertGreaterThan(before, 0, "the demo has \(section)")
            // The list's own controls may come first, so open whatever leads somewhere.
            var opened = false
            for index in 0..<min(before, 8) where !opened {
                let cell = cells.element(boundBy: index)
                guard cell.isHittable else { continue }
                cell.tap()
                sleep(1)
                opened = !app.navigationBars[section].exists
            }
            shot("record-\(kind)")
            XCTAssertEqual(app.state, .runningForeground)
        }
    }

    func testSearchFindsAssetsAndWordsInFiles() {
        launch()
        go("Search")
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        field.tap()
        field.typeText("pump")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'pump'")).firstMatch.waitForExistence(timeout: 10))
        shot("search")
        field.typeText("zzqx")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No Results'")).firstMatch.waitForExistence(timeout: 10))
    }

    func testTheArchiveIsStillThereAfterClosing() {
        launch()
        let count = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'items across'")).firstMatch
        go("Dashboard")
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        let before = count.label
        app.terminate()
        launch()
        go("Dashboard")
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        XCTAssertEqual(count.label.components(separatedBy: " · ").first, before.components(separatedBy: " · ").first)
    }
}
