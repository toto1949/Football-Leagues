import XCTest
@testable import FootballLeagues
final class FootballTests:XCTestCase {
    func testFixtureDecodingPreservesUnknownScores() throws {
        let json="""
        {"matches":[{"id":1,"utcDate":"2026-12-27T15:00:00Z","status":"TIMED","competition":{"code":"PL","name":"League"},"home":{"id":1,"name":"A","code":"A"},"away":{"id":2,"name":"B","code":"B"},"homeScore":null,"awayScore":null}],"updatedAt":"2026-12-27T12:00:00.000Z","dataMode":"delayed","stale":false}
        """
        let result=try FootballAPI.decoder.decode(MatchEnvelope.self,from:Data(json.utf8))
        XCTAssertNil(result.matches[0].homeScore)
        XCTAssertFalse(result.matches[0].isLive)
        XCTAssertEqual(result.dataMode,"delayed")
        XCTAssertTrue(result.matches[0].involves([2]))
        XCTAssertEqual(MatchDate.key(result.updatedAt),"2026-12-27")
    }
    func testPreviewConfigurationUsesHTTPS() {
        XCTAssertEqual(FootballAPI().baseURL?.scheme,"https")
        XCTAssertEqual(FootballAPI().baseURL?.host,"football-leagues-gateway-toto1949.onrender.com")
    }
    func testUnknownStatusIsNotTreatedAsLive(){
        XCTAssertFalse(MatchFilter.live.includes(.init(id:1,utcDate:Date(),status:"POSTPONED",competition:.init(code:"PL",name:"League"),home:.init(id:1,name:"A",code:"A"),away:.init(id:2,name:"B",code:"B"),homeScore:nil,awayScore:nil)))
    }
}
