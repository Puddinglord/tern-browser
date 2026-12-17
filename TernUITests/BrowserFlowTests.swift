import XCTest

nonisolated final class BrowserFlowTests: XCTestCase {
    @MainActor
    func testImportSwitchAndSearch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-TernEphemeral", "-showsSearchSuggestions", "NO"]
        app.launch()

        let settings = app.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        app.buttons["Import Tabs"].tap()
        let links = app.textViews.firstMatch
        links.tap()
        links.typeText("https://one.invalid/\nhttps://two.invalid/")
        app.buttons["Review Links"].tap()
        app.buttons["Import 2 Tabs"].tap()

        let tabs = app.buttons["Tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 5))
        let plus = app.buttons["New search"]
        let menu = app.buttons["Page menu"]
        if abs(tabs.frame.midY - menu.frame.midY) < 1 {
            let window = app.windows.firstMatch.frame
            XCTAssertEqual(plus.frame.midX, window.midX, accuracy: 0.5)
            XCTAssertEqual(tabs.frame.midX - window.minX, window.maxX - menu.frame.midX, accuracy: 0.5)
            XCTAssertEqual(tabs.value as? String, "2 open")
            let preview = XCTAttachment(screenshot: app.screenshot())
            preview.name = "Two tabs"
            preview.lifetime = .keepAlways
            add(preview)
        }
        tabs.tap()
        let card = app.buttons["two.invalid"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        app.buttons["New search"].tap()
        let field = app.textFields["searchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("one")
        let match = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Switch to Tab'")).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        match.tap()
        app.buttons["Page menu"].tap()
        XCTAssertTrue(app.buttons["one.invalid"].waitForExistence(timeout: 5))
        // Display Options opens and closes on the same panel. It stays the way it was left.
        let options = app.buttons["Display Options"], translate = app.buttons["Translate"]
        let wasOpen = options.value as? String == "Expanded"
        XCTAssertEqual(translate.exists, wasOpen)
        options.tap()
        XCTAssertTrue(wasOpen ? translate.waitForNonExistence(timeout: 5) : translate.waitForExistence(timeout: 5))
        options.tap()
        XCTAssertTrue(wasOpen ? translate.waitForExistence(timeout: 5) : translate.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Find on Page"].exists)
    }

    @MainActor
    func testPutsSearchAwayWithNoTabs() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-TernEphemeral", "-showsSearchSuggestions", "NO"]
        app.launch()
        let field = app.textFields["searchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // Beside the bird, where there's only sky.
        field.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 10, dy: -60)).tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        for name in ["Library", "New search", "Settings"] { XCTAssertTrue(app.buttons[name].isHittable, name) }
        app.buttons["New search"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
    }
}
