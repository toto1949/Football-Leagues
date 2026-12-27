import Foundation
import Combine

@MainActor final class MatchdayStore: ObservableObject {
    @Published var date=Date()
    @Published var filter=MatchFilter.all
    @Published var search=""
    @Published var competition=""
    @Published private(set) var matches:[FootballMatch]=[]
    @Published private(set) var liveScores:[Int:FootballLiveScore]=[:]
    @Published private(set) var loadedDateKey:String?
    @Published private(set) var standingsMedia:OfficialMedia?
    @Published private(set) var favorites:[Int:String]=[:]
    @Published private(set) var pinnedCompetitions:[String:String]=[:]
    @Published private(set) var savedMatches:[Int:FootballMatch]=[:]
    @Published private(set) var loading=false
    @Published private(set) var error:String?
    @Published private(set) var updatedAt:Date?
    @Published private(set) var dataMode="unknown"
    @Published private(set) var stale=false
    @Published private(set) var standings:[Standing]=[]
    @Published private(set) var standingsError:String?
    @Published private(set) var standingsLoading=false
    private let api:any FootballScheduleProviding
    private let cache:MatchCache
    private var requestID=UUID()
    private var loadingKey:String?
    private var standingsID=UUID()
    private let defaults:UserDefaults
    init(api:any FootballScheduleProviding=FootballAPI(),cache:MatchCache=MatchCache(),defaults providedDefaults:UserDefaults?=nil) {
        let defaults:UserDefaults
        #if DEBUG
        defaults=providedDefaults ?? (DemoFixtures.enabled ? (UserDefaults(suiteName:"Matchday.DebugDemo") ?? .standard) : .standard)
        #else
        defaults=providedDefaults ?? .standard
        #endif
        self.api=api;self.cache=cache;self.defaults=defaults
        if let d=defaults.data(forKey:"footballFavorites"),let f=try? JSONDecoder().decode([Int:String].self,from:d){favorites=f}
        if let d=defaults.data(forKey:"footballPinnedCompetitions"),let v=try? JSONDecoder().decode([String:String].self,from:d){pinnedCompetitions=v}
        if let d=defaults.data(forKey:"footballSavedMatches"),let v=try? JSONDecoder().decode([Int:FootballMatch].self,from:d){savedMatches=v.mapValues(\.withoutMedia)}

    }
    var favoriteIDs:Set<Int>{Set(favorites.keys)}
    var sport:SportKind { api.sport }
    var options:[FootballCompetition] {
        var seen=Set<String>()
        return (matches.map(\.competition) + FootballCompetition.catalog)
            .filter{seen.insert($0.code).inserted}.sorted{$0.name<$1.name}
    }
    var groups:[MatchCompetitionGroup] {
        Dictionary(grouping:visibleMatches,by:{ $0.competition.code }).values
            .compactMap { values in values.first.map { MatchCompetitionGroup(competition:$0.competition,matches:values) } }
            .sorted { a,b in
                let ap=pinnedCompetitions[a.id] != nil, bp=pinnedCompetitions[b.id] != nil
                return ap != bp ? ap : a.competition.name < b.competition.name
            }
    }
    func selectDate(_ value:Date,limit:Int=14) {
        let c=MatchDate.calendar
        let day=c.startOfDay(for:value), today=c.startOfDay(for:Date())
        let offset=c.dateComponents([.day],from:today,to:day).day ?? 0
        guard abs(offset)<=limit,MatchDate.key(day) != MatchDate.key(date) else{return}
        requestID=UUID();loading=false;loadingKey=nil;matches=[];liveScores=[:];loadedDateKey=nil;updatedAt=nil;error=nil;dataMode="unknown";stale=false
        date=day
    }
    func prepareDate(for sport:SportKind){
        let day=MatchDate.calendar.startOfDay(for:date),today=MatchDate.calendar.startOfDay(for:Date())
        let distance=abs(MatchDate.calendar.dateComponents([.day],from:today,to:day).day ?? 0)
        if sport == .football && distance>14{selectDate(Date(),limit:14)}
    }
    var scheduleIsFresh:Bool{
        guard loadedDateKey==MatchDate.key(date),!stale,error==nil,dataMode != "demo",let updatedAt else{return false}
        let age=Date().timeIntervalSince(updatedAt);return age>=(-10)&&age<180
    }
    func score(for matchID:Int)->FootballLiveScore?{
        guard let score=liveScores[matchID],score.isFresh() else{return nil};return score
    }
    func resolved(_ match:FootballMatch)->FootballMatch{
        let base=matches.first(where:{$0.id==match.id}) ?? savedMatches[match.id] ?? match
        guard let score=score(for:base.id) else{return base}
        return .init(id:base.id,utcDate:base.utcDate,status:score.status,competition:base.competition,home:base.home,away:base.away,homeScore:score.homeScore,awayScore:score.awayScore)
    }
    var displayedMatches:[FootballMatch]{matches.map(resolved)}
    func acceptDetail(_ data:FootballDetailEnvelope,match:FootballMatch){
        guard matches.contains(where:{$0.id==match.id}),data.matchId==match.id,data.stale != true,
              let source=data.sourceFetchedAt,let status=data.status,let home=data.homeScore,let away=data.awayScore else{return}
        let snapshot=FootballLiveScore(matchId:match.id,status:status,clock:data.clock,homeScore:home,awayScore:away,sourceFetchedAt:source,live:data.live==true)
        guard snapshot.isFresh(),snapshot.sourceFetchedAt >= (liveScores[snapshot.matchId]?.sourceFetchedAt ?? .distantPast) else{return}
        liveScores[snapshot.matchId]=snapshot
    }
    func isPinned(_ competition:FootballCompetition)->Bool { pinnedCompetitions[competition.code] != nil }
    func togglePin(_ competition:FootballCompetition) {
        if isPinned(competition) {pinnedCompetitions.removeValue(forKey:competition.code)}
        else if pinnedCompetitions.count<32 {pinnedCompetitions[competition.code]=competition.name}
        if let data=try? JSONEncoder().encode(pinnedCompetitions){defaults.set(data,forKey:"footballPinnedCompetitions")}
    }
    func isSaved(_ match:FootballMatch)->Bool {savedMatches[match.id] != nil}
    func toggleSaved(_ match:FootballMatch) {
        if isSaved(match){savedMatches.removeValue(forKey:match.id)}
        else if savedMatches.count<100 {savedMatches[match.id]=(matches.first(where:{$0.id==match.id}) ?? match).withoutMedia}
        persistSaved()
    }
    private func persistSaved() {
        if let data=try? JSONEncoder().encode(savedMatches.mapValues(\.withoutMedia)){defaults.set(data,forKey:"footballSavedMatches")}
    }
    var visibleMatches:[FootballMatch] {
        let q=search.trimmingCharacters(in:.whitespacesAndNewlines)
        return displayedMatches.filter{m in filter.includes(m) && (competition.isEmpty || m.competition.code==competition) && (q.isEmpty || "\(m.home.name) \(m.away.name) \(m.competition.name)".localizedCaseInsensitiveContains(q))}
    }
    var followedMatches:[FootballMatch]{displayedMatches.filter{$0.involves(favoriteIDs)||pinnedCompetitions[$0.competition.code] != nil||isSaved($0)}}
    func toggle(_ team:FootballTeam) {
        guard team.id>0 else{return}
        if favorites[team.id] != nil {favorites.removeValue(forKey:team.id)} else if favorites.count<50{favorites[team.id]=team.name}
        if let d=try? JSONEncoder().encode(favorites){defaults.set(d,forKey:"footballFavorites")}
    }
    func load() async {
        let selectedDate=date,key=MatchDate.key(selectedDate)
        if loading&&loadingKey==key{return}
        let id=UUID();requestID=id;loadingKey=key;loading=true;error=nil
        defer{if requestID==id{loading=false;loadingKey=nil}}
        #if DEBUG
        if DemoFixtures.enabled {apply(DemoFixtures.matches(selectedDate),local:false);loadedDateKey=key;return}
        #endif
        if loadedDateKey != key {
            matches=[];liveScores=[:];updatedAt=nil;stale=false;dataMode="unknown"
            if let cached=cache.read(key){apply(cached,local:true);loadedDateKey=key}
        }
        do{
            let result=try await api.matches(on:selectedDate)
            guard !Task.isCancelled,requestID==id,MatchDate.key(date)==key else{return}
            apply(result,local:false);loadedDateKey=key;cache.write(result,key:key)
            liveScores=liveScores.filter{it in it.value.isFresh()&&matches.contains(where:{$0.id==it.key})}
            if key==MatchDate.key(Date()),!result.stale {
                do{
                    let overlay=try await api.liveOverlays(on:selectedDate)
                    guard !Task.isCancelled,requestID==id,MatchDate.key(date)==key else{return}
                    let valid=overlay.snapshots.filter{snapshot in snapshot.isFresh()&&matches.contains(where:{$0.id==snapshot.matchId})}
                    for score in valid where score.sourceFetchedAt >= (liveScores[score.matchId]?.sourceFetchedAt ?? .distantPast){liveScores[score.matchId]=score}
                }catch{/* Football-data schedule remains available; no invented live score. */}
            }
        }catch{
            guard !Task.isCancelled,requestID==id else{return}
            self.error=error.localizedDescription;stale=updatedAt != nil
        }
    }
    private func apply(_ envelope:MatchEnvelope,local:Bool){matches=envelope.matches.sorted{$0.utcDate<$1.utcDate};updatedAt=envelope.updatedAt;dataMode=envelope.dataMode;stale=local || envelope.stale
        if !local && envelope.dataMode != "demo" && !envelope.stale {
            var changed=false
            for m in envelope.matches where savedMatches[m.id] != nil && savedMatches[m.id] != m {savedMatches[m.id]=m.withoutMedia;changed=true}
            if changed{persistSaved()}
        }
    }
    func loadStandings(_ code:String) async {
        let id=UUID();standingsID=id;standingsLoading=true;standings=[];standingsMedia=nil;standingsError=nil
        defer{if standingsID==id{standingsLoading=false}}
        do{let value=try await api.standings(code);guard !Task.isCancelled,standingsID==id else{return};standings=value.standings;standingsMedia=value.competitionMedia;if value.stale{standingsError="Showing cached standings."}}
        catch{guard !Task.isCancelled,standingsID==id else{return};standingsError=error.localizedDescription}
        if standingsID==id{standingsLoading=false}
    }
}

@MainActor final class MultiSportsStore:ObservableObject {
    @Published private(set) var enabled:Set<SportKind>=[.football]
    @Published private(set) var selected:SportKind = .football
    @Published private(set) var games:[SportGame]=[]
    @Published private(set) var loadedDateKey:String?
    @Published private(set) var saved:[String:SportGame]=[:]
    @Published private(set) var followedTeams:[String:SportParticipant]=[:]
    @Published private(set) var pinnedSports:Set<SportKind>=[]
    @Published private(set) var directories:[SportKind:SportTeamDirectory]=[:]
    @Published private(set) var directoryErrors:[SportKind:String]=[:]
    @Published private(set) var directoryLoading:Set<SportKind>=[]

    @Published private(set) var updatedAt:Date?
    @Published private(set) var stale=false
    @Published private(set) var loading=false
    @Published private(set) var error:String?
    @Published var search=""
    @Published var filter=SportGameFilter.all
    private let api=FootballAPI()
    private let defaults:UserDefaults
    private var generation=UUID()
    private var currentKey=""
    private var restoredPreference=false
    init(defaults providedDefaults:UserDefaults?=nil,enabledSports:Set<SportKind>=[.football]){
        enabled=enabledSports.union([.football])
        #if DEBUG
        defaults=providedDefaults ?? (DemoFixtures.enabled ? (UserDefaults(suiteName:"Matchday.DebugDemo") ?? .standard):.standard)
        #else
        defaults = providedDefaults ?? .standard
        #endif
        if let d=defaults.data(forKey:"otherSportSavedGames"),let v=try? JSONDecoder().decode([String:SportGame].self,from:d){saved=v.mapValues(\.withoutMedia)}
        if let d=defaults.data(forKey:"otherSportFollowedTeams"),let v=try? JSONDecoder().decode([String:SportParticipant].self,from:d){followedTeams=v.mapValues(\.withoutMedia)}
        if let d=defaults.data(forKey:"otherSportPinnedLeagues"),let v=try? JSONDecoder().decode(Set<SportKind>.self,from:d){pinnedSports=v}
    }
    var visible:[SportGame]{
        let q=search.trimmingCharacters(in:.whitespacesAndNewlines)
        return games.filter{filter.includes($0) && (q.isEmpty||("\($0.home.name) \($0.away.name)").localizedCaseInsensitiveContains(q))}
    }
    func refreshCapabilities() async {
        #if DEBUG
        if DemoFixtures.enabled{return}
        #endif
        do {
            let response=try await api.supportedSports()
            // The gateway keeps disabled/unsupported feeds out of this set.
            enabled=Set(response.sports).union([.football])
            if !restoredPreference {
                #if DEBUG
                let preferred=ProcessInfo.processInfo.arguments.contains("--reset-sport") ? nil:defaults.string(forKey:"matchdaySelectedSport").flatMap(SportKind.init(rawValue:))
                #else
                let preferred=defaults.string(forKey:"matchdaySelectedSport").flatMap(SportKind.init(rawValue:))
                #endif
                restoredPreference=true
                if let preferred,enabled.contains(preferred),selected != preferred{select(preferred)}
            }
            if !enabled.contains(selected){select(.football)}
        }catch{} // keep football working even if the multi-sport service is unavailable
    }
    func select(_ sport:SportKind){
        guard enabled.contains(sport),sport != selected else{return}
        restoredPreference=true
        #if DEBUG
        if !ProcessInfo.processInfo.arguments.contains("--reset-sport"){defaults.set(sport.rawValue,forKey:"matchdaySelectedSport")}
        #else
        defaults.set(sport.rawValue,forKey:"matchdaySelectedSport")
        #endif
        generation=UUID();selected=sport;games=[];updatedAt=nil;loadedDateKey=nil;error=nil;stale=false;loading=false;currentKey="";search="";filter = .all
    }
    func load(on date:Date) async {
        let sport=selected
        guard sport != .football else{return}
        let key=sport.rawValue+":"+MatchDate.key(date)
        if loading && key==currentKey{return}
        if key != currentKey {games=[];updatedAt=nil;loadedDateKey=nil;stale=false}
        currentKey=key;let id=UUID();generation=id;loading=true;error=nil
        defer{if generation==id{loading=false}}
        do{
            let response=try await api.sportGames(sport,on:date)
            guard generation==id,!Task.isCancelled else{return}
            games=response.games.sorted{$0.startsAt<$1.startsAt};loadedDateKey=MatchDate.key(date);updatedAt=response.updatedAt;stale=response.stale
            if !response.stale {
                var changed=false
                for g in games where saved[g.id] != nil && saved[g.id] != g {saved[g.id]=g.withoutMedia;changed=true}
                if changed{persist()}
            }
        }catch{
            guard generation==id,!Task.isCancelled else{return}
            stale=updatedAt != nil;self.error=error.localizedDescription
        }
    }
    func scheduleIsFresh(on date:Date)->Bool{
        guard loadedDateKey==MatchDate.key(date),!stale,error==nil,let updatedAt else{return false}
        let age=Date().timeIntervalSince(updatedAt);return age>=(-10)&&age<180
    }
    var savedForSelected:[SportGame]{saved.values.filter{$0.sport==selected}.sorted{$0.startsAt<$1.startsAt}}
    var followedTeamsForSelected:[SportParticipant]{followedTeams.values.filter{$0.id.hasPrefix(selected.rawValue+":")}.sorted{$0.name<$1.name}}
    var followedGames:[SportGame]{games.filter{g in g.sport==selected && (pinnedSports.contains(g.sport)||isSaved(g)||followedTeams[g.home.id] != nil||followedTeams[g.away.id] != nil)}}
    func isFollowing(_ team:SportParticipant)->Bool{followedTeams[team.id] != nil}
    func toggleFollow(_ team:SportParticipant){
        guard team.id.hasPrefix(selected.rawValue+":") else{return}
        if isFollowing(team){followedTeams.removeValue(forKey:team.id)}
        else if followedTeams.count<200{followedTeams[team.id]=team.withoutMedia}
        if let d=try? JSONEncoder().encode(followedTeams){defaults.set(d,forKey:"otherSportFollowedTeams")}
    }
    func togglePin(_ sport:SportKind){
        if pinnedSports.contains(sport){pinnedSports.remove(sport)}else{pinnedSports.insert(sport)}
        if let d=try? JSONEncoder().encode(pinnedSports){defaults.set(d,forKey:"otherSportPinnedLeagues")}
    }
    func loadDirectory(_ sport:SportKind,force:Bool=false) async {
        guard sport != .football,enabled.contains(sport),!directoryLoading.contains(sport) else{return}
        if !force,let existing=directories[sport],Date().timeIntervalSince(existing.updatedAt)<3600,!existing.stale{return}
        directoryLoading.insert(sport);directoryErrors[sport]=nil
        defer{directoryLoading.remove(sport)}
        do{let result=try await api.teamDirectory(sport);guard !Task.isCancelled else{return};directories[sport]=result}
        catch{guard !Task.isCancelled else{return};directoryErrors[sport]=error.localizedDescription}
    }
    func isSaved(_ game:SportGame)->Bool{saved[game.id] != nil}
    func toggleSaved(_ game:SportGame){
        if isSaved(game){saved.removeValue(forKey:game.id)}
        else if saved.count<100 {saved[game.id]=game.withoutMedia}
        persist()
    }
    private func persist(){if let d=try? JSONEncoder().encode(saved){defaults.set(d,forKey:"otherSportSavedGames")}}
}

@MainActor final class FootballDetailStore:ObservableObject {
    @Published private(set) var data:FootballDetailEnvelope?
    @Published private(set) var loading=false
    @Published private(set) var error:String?
    private let api=FootballAPI()
    private var generation=UUID()
    func load(_ match:FootballMatch) async {
        #if DEBUG
        if DemoFixtures.enabled{return}
        #endif
        guard !loading else{return}
        let id=UUID();generation=id;loading=true;error=nil
        defer{if generation==id{loading=false}}
        do{
            let response=try await api.footballDetails(match)
            guard generation==id,!Task.isCancelled else{return}
            data=response
        }catch{
            guard generation==id,!Task.isCancelled else{return}
            self.error=error.localizedDescription
        }
    }
    var freshScore:Bool {
        guard error==nil,let d=data,(d.live==true||d.status=="FINISHED"),d.stale != true,
              let fetched=d.sourceFetchedAt,d.homeScore != nil,d.awayScore != nil else{return false}
        let age=Date().timeIntervalSince(fetched);return age>=(-10)&&age<=90
    }
    var freshLive:Bool{freshScore&&data?.live==true}
    func shouldRefresh(_ match:FootballMatch)->Bool {
        if data?.status=="FINISHED" || match.isFinal{return false}
        let since=Date().timeIntervalSince(match.utcDate)
        return match.isLive||data?.live==true||(since>=(-30*60)&&since<=3*3600)
    }
}

@MainActor final class ProfileEnrichmentStore:ObservableObject {
    @Published private(set) var data:ProfileEnrichment?
    @Published private(set) var loading=false
    @Published private(set) var error:String?
    private var generation=UUID()
    private var lastQuery:ProfileEnrichmentQuery?
    func load(_ query:ProfileEnrichmentQuery,force:Bool=false) async {
        #if DEBUG
        if DemoFixtures.enabled{return}
        #endif
        if !force,query==lastQuery,data != nil{return}
        let id=UUID();generation=id;loading=true;error=nil
        if lastQuery != query{data=nil}
        lastQuery=query
        defer{if generation==id{loading=false}}
        do{
            let result=try await FootballAPI().profileEnrichment(query)
            guard generation==id,!Task.isCancelled else{return}
            data=result
        }catch{
            guard generation==id,!Task.isCancelled else{return}
            self.error="Media or honours are temporarily unavailable."
        }
    }
}
