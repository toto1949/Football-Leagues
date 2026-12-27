import XCTest

final class MatchdayUITests: XCTestCase {
    func testConfiguredGatewayShowsRealDelayedData() {
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        // The preview host may be asleep; allow its cold-start window.
        XCTAssertTrue(app.staticTexts["Delayed scores"].waitForExistence(timeout: 110))
        XCTAssertFalse(app.staticTexts["DEMO • fictional clubs, not real results"].exists)
        let fixtures = XCTAttachment(screenshot: app.screenshot())
        fixtures.name = "Verified delayed-data match screen"
        fixtures.lifetime = .keepAlways
        add(fixtures)
        app.tabBars.buttons["Tables"].tap()
        XCTAssertTrue(app.staticTexts["PTS"].waitForExistence(timeout: 110))
        let table = XCTAttachment(screenshot: app.screenshot())
        table.name = "Verified real Premier League table"
        table.lifetime = .keepAlways
        add(table)
    }

    func testDemoScoresAndFollow() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-fixtures"]
        app.launch()
        XCTAssertTrue(app.staticTexts["DEMO • fictional clubs, not real results"].waitForExistence(timeout: 20))
        let following = app.tabBars.buttons["Following"]
        XCTAssertTrue(following.waitForExistence(timeout: 10))

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Matchday demo"
        shot.lifetime = .keepAlways
        add(shot)

        // Open the first chronologically sorted fictional fixture and follow its club.
        let match = app.descendants(matching: .any)["match-3"].firstMatch
        if !match.isHittable { app.swipeUp() }
        XCTAssertTrue(match.waitForExistence(timeout: 10))
        match.tap()
        let follow = app.buttons["follow-105"]
        XCTAssertTrue(follow.waitForExistence(timeout: 10))
        // Isolate the intended state even if a simulator retains prior preferences.
        if follow.label.hasPrefix("Follow ") { follow.tap() }
        XCTAssertTrue(follow.label.hasPrefix("Unfollow "))

        following.tap()
        XCTAssertTrue(app.staticTexts["Summit FC"].firstMatch.waitForExistence(timeout: 10))
        let clubs = XCTAttachment(screenshot: app.screenshot())
        clubs.name = "Followed club demo"
        clubs.lifetime = .keepAlways
        add(clubs)
    }
    func testSportPickerPinsAndSavedMatches() {
        let app=XCUIApplication()
        app.launchArguments=["--demo-fixtures"]
        app.launch()
        XCTAssertTrue(app.staticTexts["DEMO • fictional clubs, not real results"].waitForExistence(timeout:20))
        app.buttons["Choose sport"].tap()
        XCTAssertTrue(app.staticTexts["Basketball"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["Planned"].firstMatch.exists)
        app.buttons["Done"].tap()
        let pin=app.buttons["pin-DEMO"]
        XCTAssertTrue(pin.waitForExistence(timeout:10))
        if pin.label.hasPrefix("Pin "){pin.tap()}
        XCTAssertTrue(pin.label.hasPrefix("Unpin "))
        let save=app.buttons["save-3"]
        XCTAssertTrue(save.waitForExistence(timeout:10))
        if save.label.hasPrefix("Save "){save.tap()}
        XCTAssertTrue(save.label.hasPrefix("Unsave "))
        app.tabBars.buttons["Following"].tap()
        XCTAssertTrue(app.staticTexts["Pinned leagues"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["Saved matches"].waitForExistence(timeout:10))
        let shot=XCTAttachment(screenshot:app.screenshot())
        shot.name="Pinned leagues and saved matches";shot.lifetime = .keepAlways;add(shot)
    }
}
