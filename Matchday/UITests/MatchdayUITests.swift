import XCTest

final class MatchdayUITests: XCTestCase {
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
}
