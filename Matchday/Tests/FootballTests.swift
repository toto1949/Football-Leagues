import XCTest
import UserNotifications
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
    @MainActor func testGatewayCapabilitiesControlAvailableSports() {
        XCTAssertEqual(MultiSportsStore().enabled, [.football])
        XCTAssertEqual(FootballCompetition.catalog.count, 13)
        XCTAssertTrue(FootballCompetition.catalog.contains { $0.code == "CLI" })
    }
    @MainActor func testPinsAndSavedMatchesPersist() throws {
        let suite="MatchdayTests.\(UUID().uuidString)"
        let defaults=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { defaults.removePersistentDomain(forName:suite) }
        let store=MatchdayStore(defaults:defaults)
        let competition=FootballCompetition(code:"PL",name:"Premier League")
        let match=FootballMatch(id:123,utcDate:Date(),status:"FINISHED",competition:competition,home:.init(id:1,name:"Home",code:"H"),away:.init(id:2,name:"Away",code:"A"),homeScore:1,awayScore:0)
        store.togglePin(competition)
        store.toggleSaved(match)
        let restored=MatchdayStore(defaults:defaults)
        XCTAssertTrue(restored.isPinned(competition))
        XCTAssertTrue(restored.isSaved(match))
        restored.togglePin(competition)
        restored.toggleSaved(match)
        XCTAssertFalse(restored.isPinned(competition))
        XCTAssertFalse(restored.isSaved(match))
    }
    func testUnknownStatusIsNotTreatedAsLive(){
        XCTAssertFalse(MatchFilter.live.includes(.init(id:1,utcDate:Date(),status:"POSTPONED",competition:.init(code:"PL",name:"League"),home:.init(id:1,name:"A",code:"A"),away:.init(id:2,name:"B",code:"B"),homeScore:nil,awayScore:nil)))
    }
    func testSportGameDecodingPreservesUnknownPregameScores(){
        let raw="""
        {"games":[{"id":"basketball:1","sport":"basketball","league":"NBA","startsAt":"2026-12-27T19:00:00Z","scheduleDate":"2026-12-27","status":"scheduled","detail":null,"home":{"id":"basketball:7","name":"Example home","code":"H"},"away":{"id":"basketball:8","name":"Example away","code":"A"},"homeScore":null,"awayScore":null,"venue":null}],"updatedAt":"2026-12-27T18:00:00.000Z","dataMode":"bestEffort","stale":false,"refreshSeconds":30,"provider":"BALLDONTLIE"}
        """
        let result=try? FootballAPI.decoder.decode(SportGamesEnvelope.self,from:Data(raw.utf8))
        XCTAssertEqual(result?.games.first?.sport,.basketball)
        XCTAssertNil(result?.games.first?.homeScore)
        XCTAssertEqual(result?.games.first?.statusLabel,"Upcoming")
    }
    func testPitchDetailsDecodeConfirmedLineupAndMissingStats() throws {
        let raw="""
        {"available":true,"matchId":12,"source":"PitchAPI","updatedAt":"2026-12-27T18:00:00Z","live":false,"stale":false,"status":"TIMED","lineups":{"home":{"formation":"4-3-3","confirmed":true,"coach":"Example Coach","starters":[{"id":"p_1","name":"Example Player","number":"9","captain":false,"x":0.7,"y":0.5,"status":null,"stats":[]}],"substitutes":[]},"away":null},"events":[],"stats":[],"partial":true}
        """
        let d=try FootballAPI.decoder.decode(FootballDetailEnvelope.self,from:Data(raw.utf8))
        XCTAssertTrue(d.available)
        XCTAssertEqual(d.lineups?.home?.starters.first?.x,0.7)
        XCTAssertEqual(d.lineups?.home?.formation,"4-3-3")
        XCTAssertNil(d.homeScore)
        XCTAssertEqual(d.stats?.count,0)
    }
    @MainActor func testFollowingAndSavedGamesAreIsolatedBySport() throws {
        let suite="MatchdaySportTests.\(UUID().uuidString)"
        let defaults=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer{defaults.removePersistentDomain(forName:suite)}
        // Namespaced team IDs protect even when upstream sports reuse the same numeric ID.
        let store=MultiSportsStore(defaults:defaults,enabledSports:[.basketball,.americanFootball,.baseball])
        let nba=SportParticipant(id:"basketball:1",name:"Example NBA",code:"NBA")
        let nfl=SportParticipant(id:"americanFootball:1",name:"Example NFL",code:"NFL")
        let game=SportGame(id:"basketball:2",sport:.basketball,league:"NBA",startsAt:Date(),scheduleDate:"2026-12-27",status:"final",detail:nil,home:nba,away:.init(id:"basketball:3",name:"Other NBA",code:"ON"),homeScore:100,awayScore:98,venue:nil)
        store.select(.basketball);store.toggleFollow(nba);store.toggleSaved(game);store.togglePin(.basketball)
        XCTAssertEqual(store.followedTeamsForSelected.map(\.id),[nba.id])
        XCTAssertEqual(store.savedForSelected.map(\.id),[game.id])
        store.select(.americanFootball);store.toggleFollow(nfl)
        XCTAssertEqual(store.followedTeamsForSelected.map(\.id),[nfl.id]);XCTAssertTrue(store.savedForSelected.isEmpty)
        XCTAssertFalse(store.pinnedSports.contains(.americanFootball))
        store.select(.basketball);XCTAssertEqual(store.followedTeamsForSelected.map(\.id),[nba.id])
        XCTAssertEqual(store.savedForSelected.map(\.id),[game.id])
        let restored=MultiSportsStore(defaults:defaults,enabledSports:[.basketball,.americanFootball])
        restored.select(.basketball);XCTAssertTrue(restored.isFollowing(nba));XCTAssertTrue(restored.pinnedSports.contains(.basketball))
    }
    func testTeamProfileDecodingDoesNotInventSquadOrRanking() throws {
        let raw="""
        {"teams":[{"id":"basketball:1","name":"Example","code":"EX","region":"City","conference":"East","division":"Central"}],"updatedAt":"2026-12-27T18:00:00Z","stale":false,"provider":"BALLDONTLIE","standingsAvailable":false}
        """
        let directory=try FootballAPI.decoder.decode(SportTeamDirectory.self,from:Data(raw.utf8))
        XCTAssertFalse(directory.standingsAvailable)
        XCTAssertEqual(directory.teams.first?.participant.id,"basketball:1")
        XCTAssertEqual(directory.teams.first?.conference,"East")
    }
    func testEnrichmentDecodingRequiresTrustedPhotoHostAndShowsSource() throws {
        let raw="""
        {"available":true,"entityId":"Q99760796","source":"Wikidata / Wikimedia Commons","image":{"url":"https://upload.wikimedia.org/wikipedia/commons/9/9f/image.jpg","title":"Editorial portrait.jpg","author":"Photographer","license":"CC BY 4.0","licenseUrl":"https://creativecommons.org/licenses/by/4.0","sourceUrl":"https://commons.wikimedia.org/wiki/File:Editorial_portrait.jpg"},"achievements":[{"id":"official:1","title":"Example award","period":"2025","sourceUrl":"https://www.fifa.com/en/awards","source":"Official record","kind":"award"}],"partial":false,"updatedAt":"2026-12-27T18:00:00Z"}
        """
        let verified=try FootballAPI.decoder.decode(ProfileEnrichment.self,from:Data(raw.utf8))
        XCTAssertNotNil(verified.image?.imageURL)
        XCTAssertNotNil(verified.image?.termsURL)
        XCTAssertEqual(verified.achievements.first?.source,"Official record")
        let untrusted=try FootballAPI.decoder.decode(ProfileEnrichment.self,from:Data(raw.replacingOccurrences(of:"https://upload.wikimedia.org",with:"https://example.org").utf8))
        XCTAssertNil(untrusted.image?.imageURL)
    }
    @MainActor func testRealReminderPolicyHandlesSportNamespaceAndScheduleChanges() async throws {
        let suite="AlertTests.\(UUID().uuidString)"
        let defaults=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer{defaults.removePersistentDomain(forName:suite)}
        let scheduler=TestReminderScheduler()
        let now=Date()
        let manager=AlertManager(scheduler:scheduler,defaults:defaults,clock:{now})
        let team=FootballTeam(id:1,name:"Home",code:"H"),away=FootballTeam(id:2,name:"Away",code:"A")
        let comp=FootballCompetition(code:"PL",name:"League")
        let match=FootballMatch(id:7,utcDate:now.addingTimeInterval(3600),status:"TIMED",competition:comp,home:team,away:away,homeScore:nil,awayScore:nil)
        let nba=SportGame(id:"basketball:7",sport:.basketball,league:"NBA",startsAt:now.addingTimeInterval(3600),scheduleDate:MatchDate.key(now),status:"scheduled",detail:nil,home:.init(id:"basketball:1",name:"Home NBA",code:"H"),away:.init(id:"basketball:2",name:"Away NBA",code:"A"),homeScore:nil,awayScore:nil,venue:nil)
        let football=ReminderTarget(match:match),basketball=ReminderTarget(game:nba)
        XCTAssertNotEqual(football.id,basketball.id)
        let rejected=await manager.schedule(football,fresh:false)
        XCTAssertTrue(rejected.contains("Refresh"));XCTAssertTrue(scheduler.items.isEmpty)
        let first=await manager.schedule(football,fresh:true)
        XCTAssertEqual(first,"Reminder set")
        manager.changeLead(30)
        let second=await manager.schedule(basketball,fresh:true)
        XCTAssertEqual(second,"Reminder set");XCTAssertEqual(scheduler.items.count,2)
        XCTAssertEqual(scheduler.records[basketball.id]?.leadMinutes,30)
        let shifted=FootballMatch(id:7,utcDate:now.addingTimeInterval(5400),status:"TIMED",competition:comp,home:team,away:away,homeScore:nil,awayScore:nil)
        await manager.reconcile([.init(match:shifted)],fresh:false)
        XCTAssertEqual(scheduler.records[football.id]?.target.startAt,match.utcDate)
        await manager.reconcile([.init(match:shifted)],fresh:true)
        XCTAssertEqual(scheduler.records[football.id]?.target.startAt,shifted.utcDate)
        XCTAssertEqual(scheduler.records[football.id]?.leadMinutes,10)
        let canceled=FootballMatch(id:7,utcDate:shifted.utcDate,status:"CANCELLED",competition:comp,home:team,away:away,homeScore:nil,awayScore:nil)
        await manager.reconcile([.init(match:canceled)],fresh:true)
        XCTAssertNil(scheduler.records[football.id]);XCTAssertNotNil(scheduler.records[basketball.id])
        await manager.cancel(basketball);XCTAssertTrue(scheduler.items.isEmpty)
    }
    func testReminderPayloadAndFreshness() throws {
        XCTAssertNil(ReminderRoute(info:["sport":"other","gameID":"1","scheduleDate":"2026-12-27"]))
        XCTAssertNil(ReminderRoute(info:["sport":"football","gameID":"1","scheduleDate":"2026-02-30"]))
        let route=try XCTUnwrap(ReminderRoute(info:["sport":"baseball","gameID":"baseball:1","scheduleDate":"2026-12-27"]))
        XCTAssertEqual(route.sport,.baseball)
        let now=Date()
        let live=FootballLiveScore(matchId:1,status:"IN_PLAY",clock:"55'",homeScore:0,awayScore:1,sourceFetchedAt:now.addingTimeInterval(-2),live:true)
        XCTAssertTrue(live.isFresh(now:now));XCTAssertEqual(live.homeScore,0)
        XCTAssertFalse(live.isFresh(now:now.addingTimeInterval(120)))
    }
    func testOfficialAssetFailsClosedAfterExpiryOrNonHTTPS() throws {
        let yesterday=MatchDate.key(MatchDate.shifted(Date(),-1)),tomorrow=MatchDate.key(MatchDate.shifted(Date(),1))
        let good=OfficialMedia(url:"https://licensed.example.com/crest.png",sourceUrl:"https://licensed.example.com/rights",title:"Approved reference",credit:"Rights holder",validFrom:yesterday,validUntil:tomorrow,provider:"football-data",sport:"football",kind:"team",entityId:"1",teamId:nil,season:nil,official:true)
        XCTAssertNotNil(good.imageURL)
        let expired=OfficialMedia(url:good.url,sourceUrl:good.sourceUrl,title:good.title,credit:good.credit,validFrom:yesterday,validUntil:yesterday,provider:good.provider,sport:good.sport,kind:good.kind,entityId:good.entityId,teamId:nil,season:nil,official:true)
        XCTAssertNil(expired.imageURL)
    }
}

@MainActor private final class TestReminderScheduler:LocalReminderScheduling {
    var records:[String:ReminderRecord]=[:]
    var items:[PendingGameReminder]{records.values.map{.init(id:$0.id,title:$0.target.title,date:$0.fireAt,route:$0.target.route)}}
    func status() async -> UNAuthorizationStatus{.authorized}
    func requestAuthorization() async throws -> Bool{true}
    func schedule(_ record:ReminderRecord) async throws{records[record.id]=record}
    func pending() async -> [PendingGameReminder]{items}
    func remove(_ ids:[String]){for id in ids{records.removeValue(forKey:id)}}
}
