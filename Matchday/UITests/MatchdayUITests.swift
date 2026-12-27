import XCTest
final class MatchdayUITests:XCTestCase {
    func testDemoScoresAndFollow() {
        let app=XCUIApplication()
        app.launchArguments=["--demo-fixtures"]
        app.launch()
        XCTAssertTrue(app.staticTexts["DEMO • fictional clubs, not real results"].waitForExistence(timeout:15))
        XCTAssertTrue(app.staticTexts["Following"].exists)
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Matchday demo";shot.lifetime = .keepAlways;add(shot)
        app.tabBars.buttons["Following"].tap()
        XCTAssertTrue(app.staticTexts["Build your matchday"].exists || app.staticTexts["Your clubs"].exists)
    }
}
