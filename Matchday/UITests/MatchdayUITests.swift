import XCTest

final class MatchdayUITests: XCTestCase {
    func testConfiguredGatewayShowsRealDelayedData() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-sport"]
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
    func testRealBasketballAndFootballFeeds() {
        let app=XCUIApplication()
        app.launchArguments=["--reset-sport"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Delayed scores"].waitForExistence(timeout:110))
        app.buttons["Choose sport"].tap()
        let basketball=app.buttons["choose-sport-basketball"]
        XCTAssertTrue(basketball.waitForExistence(timeout:30))
        basketball.tap()
        XCTAssertTrue(app.staticTexts["Best-effort live scores"].waitForExistence(timeout:110))
        XCTAssertTrue(app.navigationBars["NBA"].exists)
        let nba=XCTAttachment(screenshot:app.screenshot());nba.name="Verified real NBA score feed";nba.lifetime = .keepAlways;add(nba)
        app.buttons["Choose sport"].tap()
        let nfl=app.buttons["choose-sport-americanFootball"]
        XCTAssertTrue(nfl.waitForExistence(timeout:20));nfl.tap()
        XCTAssertTrue(app.staticTexts["Best-effort live scores"].waitForExistence(timeout:110))
        XCTAssertTrue(app.navigationBars["NFL"].exists)
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Verified real NFL score feed";shot.lifetime = .keepAlways;add(shot)
        app.buttons["Choose sport"].tap()
        let mlb=app.buttons["choose-sport-baseball"]
        XCTAssertTrue(mlb.waitForExistence(timeout:20));mlb.tap()
        XCTAssertTrue(app.staticTexts["Best-effort live scores"].waitForExistence(timeout:110))
        XCTAssertTrue(app.navigationBars["MLB"].exists)
        app.buttons["Choose sport"].tap()
        app.buttons["choose-sport-football"].tap()
        XCTAssertTrue(app.staticTexts["Delayed scores"].waitForExistence(timeout:110))
    }
    func testVerifiedFootballLineupsAndStats() throws {
        let app=XCUIApplication()
        app.launchArguments=["--reset-sport"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Delayed scores"].waitForExistence(timeout:110))
        // The completed Coventry-Chelsea fixture was verified against both APIs on Dec 27.
        // On other days, skip this data-dependent screenshot test rather than assert synthetic content.
        let match=app.descendants(matching:.any)["match-560706"].firstMatch
        guard match.waitForExistence(timeout:8) else{throw XCTSkip("Verified fixture is not on this day’s scoreboard")}
        match.tap()
        let lineups=app.buttons["Lineups"]
        XCTAssertTrue(lineups.waitForExistence(timeout:15))
        lineups.tap()
        XCTAssertTrue(app.staticTexts["Confirmed starting XI"].waitForExistence(timeout:35))
        XCTAssertTrue(app.staticTexts["Starting XI"].waitForExistence(timeout:10))
        let lineupShot=XCTAttachment(screenshot:app.screenshot());lineupShot.name="Actual confirmed soccer lineup";lineupShot.lifetime = .keepAlways;add(lineupShot)
        app.buttons["Stats"].tap()
        XCTAssertTrue(app.staticTexts["Defence"].waitForExistence(timeout:20))
        let statsShot=XCTAttachment(screenshot:app.screenshot());statsShot.name="Actual soccer match statistics";statsShot.lifetime = .keepAlways;add(statsShot)
        app.buttons["Players"].tap()
        XCTAssertTrue(app.buttons["Lineups"].exists)
        let player=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@", "player-profile-")).firstMatch
        XCTAssertTrue(player.waitForExistence(timeout:10));player.tap()
        XCTAssertTrue(app.navigationBars["Player profile"].waitForExistence(timeout:10))
        let stats=app.staticTexts["Match statistics"]
        if !stats.exists{app.swipeUp()}
        XCTAssertTrue(stats.waitForExistence(timeout:10))
        let playerShot=XCTAttachment(screenshot:app.screenshot());playerShot.name="Verified soccer player profile";playerShot.lifetime = .keepAlways;add(playerShot)
    }
    @MainActor func testVerifiedFootballLiveSnapshot() async throws {
        let app=XCUIApplication()
        app.launchArguments=["--reset-sport"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Delayed scores"].waitForExistence(timeout:110))
        let match=app.descendants(matching:.any)["match-560704"].firstMatch
        guard match.waitForExistence(timeout:8) else{throw XCTSkip("Verified fixture is not on this date's scoreboard")}
        guard match.label.localizedCaseInsensitiveContains("IN PLAY")||match.label.localizedCaseInsensitiveContains("LIVE")||match.label.contains("'") else{throw XCTSkip("Verified live fixture is not in progress")}
        match.tap()
        if !app.staticTexts["Live snapshot • PitchAPI"].waitForExistence(timeout:35) {
            // Verify the upstream independently: a delayed scoreboard can say in-play
            // after the actual live snapshot is stale or the game has ended.
            let url=URL(string:"https://football-leagues-gateway-toto1949.onrender.com/v2/football/560704/details?date=2026-12-27")!
            let (data,response)=try await URLSession.shared.data(from:url)
            let http=try XCTUnwrap(response as? HTTPURLResponse)
            XCTAssertEqual(http.statusCode,200)
            let payload=try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
            if payload["live"] as? Bool == false || payload["stale"] as? Bool == true {
                XCTAssertTrue(app.staticTexts["Delayed scores"].exists,"Do not mislabel stale data as live")
                throw XCTSkip("Provider independently confirmed stale or ended live snapshot; safe delayed fallback shown")
            }
            XCTFail("Fresh provider snapshot was not displayed")
            return
        }
        let liveShot=XCTAttachment(screenshot:app.screenshot());liveShot.name="Verified PitchAPI live soccer snapshot";liveShot.lifetime = .keepAlways;add(liveShot)
    }
    func testProfileNavigationAndSportContextAcrossTabs() throws {
        let app=XCUIApplication()
        app.launchArguments=["--reset-sport"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Delayed scores"].waitForExistence(timeout:110))
        app.tabBars.buttons["Tables"].tap()
        XCTAssertTrue(app.staticTexts["PTS"].waitForExistence(timeout:110))
        let club=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@", "table-team-")).firstMatch
        XCTAssertTrue(club.waitForExistence(timeout:10));club.tap()
        XCTAssertTrue(app.navigationBars["Team profile"].waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["club-profile-follow"].exists)
        let country=app.staticTexts["Country"]
        if !country.waitForExistence(timeout:12){app.swipeUp()}
        XCTAssertTrue(country.waitForExistence(timeout:45))
        let clubShot=XCTAttachment(screenshot:app.screenshot());clubShot.name="Verified soccer club profile";clubShot.lifetime = .keepAlways;add(clubShot)
        app.navigationBars["Team profile"].buttons.firstMatch.tap()
        app.buttons["Choose sport"].tap()
        XCTAssertTrue(app.buttons["choose-sport-basketball"].waitForExistence(timeout:25))
        app.buttons["choose-sport-basketball"].tap()
        XCTAssertTrue(app.navigationBars["NBA Tables"].waitForExistence(timeout:20))
        let noTable=app.staticTexts["Standings unavailable"]
        if !noTable.exists{app.swipeUp()}
        XCTAssertTrue(noTable.waitForExistence(timeout:15))
        XCTAssertFalse(app.staticTexts["PTS"].exists)
        let teams=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@", "directory-team-basketball:"))
        if !teams.firstMatch.waitForExistence(timeout:15){app.swipeUp()}
        XCTAssertTrue(teams.firstMatch.waitForExistence(timeout:45))
        let compShot=XCTAttachment(screenshot:app.screenshot());compShot.name="Sport-synchronized NBA competition profile";compShot.lifetime = .keepAlways;add(compShot)
        if !teams.firstMatch.isHittable{app.swipeUp()}
        teams.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Team profile"].waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["sports-profile-follow"].exists)
        let conference=app.staticTexts["Conference / league"]
        if !conference.waitForExistence(timeout:5){app.swipeUp()}
        XCTAssertTrue(conference.waitForExistence(timeout:10))
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Real NBA team profile";shot.lifetime = .keepAlways;add(shot)
        app.tabBars.buttons["Following"].tap()
        XCTAssertTrue(app.staticTexts["NBA following"].waitForExistence(timeout:15))
        XCTAssertFalse(app.staticTexts["Your clubs"].exists)
        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["Basketball"].firstMatch.exists)
        let profileShot=XCTAttachment(screenshot:app.screenshot());profileShot.name="Sport-synchronized user profile";profileShot.lifetime = .keepAlways;add(profileShot)
        app.buttons["Choose sport"].tap()
        app.buttons["choose-sport-football"].tap()
        app.tabBars.buttons["Tables"].tap()
        XCTAssertTrue(app.staticTexts["PTS"].waitForExistence(timeout:110))
        app.tabBars.buttons["Following"].tap()
        XCTAssertTrue(app.staticTexts["Football following"].waitForExistence(timeout:10))
    }
    func testVerifiedEditorialPhotoAndClubHonours() throws {
        let app=XCUIApplication();app.launchArguments=["--reset-sport"];app.launch()
        XCTAssertTrue(app.staticTexts["Delayed scores"].waitForExistence(timeout:110))
        let match=app.descendants(matching:.any)["match-560706"].firstMatch
        guard match.waitForExistence(timeout:10) else{throw XCTSkip("Verified Dec 27 fixture is not on the scoreboard")}
        match.tap()
        XCTAssertTrue(app.buttons["home-team-profile"].waitForExistence(timeout:10))
        app.buttons["home-team-profile"].tap()
        XCTAssertTrue(app.navigationBars["Team profile"].waitForExistence(timeout:10))
        let credit=app.descendants(matching:.any)["profile-photo-credit"].firstMatch
        XCTAssertTrue(credit.waitForExistence(timeout:85),"A real, attributed club photo should load")
        let photo=app.descendants(matching:.any)["profile-editorial-photo"].firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout:30),"Real image bytes must render")
        let imageShot=XCTAttachment(screenshot:app.screenshot());imageShot.name="Licensed Coventry stadium photo";imageShot.lifetime = .keepAlways;add(imageShot)
        let achievement=app.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS[c] %@", "FA Cup")).firstMatch
        for _ in 0..<5 where !achievement.isHittable {app.swipeUp()}
        XCTAssertTrue(achievement.waitForExistence(timeout:30),"Source-backed FA Cup achievement should appear")
        let honoursShot=XCTAttachment(screenshot:app.screenshot());honoursShot.name="Source-linked Coventry honours";honoursShot.lifetime = .keepAlways;add(honoursShot)
    }
    func testVerifiedPlayerPortraitAndCompetitionPhoto() throws {
        let app=XCUIApplication();app.launchArguments=["--reset-sport"];app.launch()
        XCTAssertTrue(app.staticTexts["Delayed scores"].waitForExistence(timeout:110))
        let match=app.descendants(matching:.any)["match-560706"].firstMatch
        guard match.waitForExistence(timeout:10) else{throw XCTSkip("Verified Dec 27 fixture is not on the scoreboard")}
        match.tap()
        XCTAssertTrue(app.buttons["match-competition-profile"].waitForExistence(timeout:10))
        app.buttons["match-competition-profile"].tap()
        XCTAssertTrue(app.navigationBars["Competition profile"].waitForExistence(timeout:10))
        let credit=app.descendants(matching:.any)["profile-photo-credit"].firstMatch
        XCTAssertTrue(credit.waitForExistence(timeout:85))
        XCTAssertTrue(app.descendants(matching:.any)["profile-editorial-photo"].firstMatch.waitForExistence(timeout:30))
        let competition=XCTAttachment(screenshot:app.screenshot());competition.name="Licensed Premier League editorial photo";competition.lifetime = .keepAlways;add(competition)
        app.navigationBars["Competition profile"].buttons.firstMatch.tap()
        app.buttons["Players"].tap()
        let away=app.segmentedControls.buttons["Chelsea"].firstMatch
        XCTAssertTrue(away.waitForExistence(timeout:30));away.tap()
        let palmer=app.buttons["player-profile-p_2t8CbN"]
        guard palmer.waitForExistence(timeout:15) else{throw XCTSkip("Cole Palmer not in the current verified lineup")}
        for _ in 0..<4 where !palmer.isHittable{app.swipeUp()}
        palmer.tap()
        XCTAssertTrue(app.navigationBars["Player profile"].waitForExistence(timeout:10))
        XCTAssertTrue(credit.waitForExistence(timeout:85))
        let playerPhoto=app.descendants(matching:.any).matching(NSPredicate(format:"identifier == %@ OR label == %@","profile-editorial-photo","Editorial photo of Cole Palmer")).firstMatch
        XCTAssertTrue(playerPhoto.waitForExistence(timeout:30))
        let portrait=XCTAttachment(screenshot:app.screenshot());portrait.name="Licensed Cole Palmer portrait";portrait.lifetime = .keepAlways;add(portrait)
        let award=app.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS[c] %@", "FIFA Club World Cup Golden Ball")).firstMatch
        for _ in 0..<8 where !award.isHittable{app.swipeUp()}
        XCTAssertTrue(award.waitForExistence(timeout:30))
        let awards=XCTAttachment(screenshot:app.screenshot());awards.name="Official Cole Palmer awards";awards.lifetime = .keepAlways;add(awards)
    }
}
