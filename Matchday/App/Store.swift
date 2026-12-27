import Foundation
import Combine

@MainActor final class MatchdayStore: ObservableObject {
    @Published var date=Date()
    @Published var filter=MatchFilter.all
    @Published var search=""
    @Published var competition=""
    @Published private(set) var matches:[FootballMatch]=[]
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
        if let d=defaults.data(forKey:"footballSavedMatches"),let v=try? JSONDecoder().decode([Int:FootballMatch].self,from:d){savedMatches=v}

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
        guard abs(offset)<=limit else{return}
        date=day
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
        else if savedMatches.count<100 {savedMatches[match.id]=match}
        persistSaved()
    }
    private func persistSaved() {
        if let data=try? JSONEncoder().encode(savedMatches){defaults.set(data,forKey:"footballSavedMatches")}
    }
    var visibleMatches:[FootballMatch] {
        let q=search.trimmingCharacters(in:.whitespacesAndNewlines)
        return matches.filter{m in filter.includes(m) && (competition.isEmpty || m.competition.code==competition) && (q.isEmpty || "\(m.home.name) \(m.away.name) \(m.competition.name)".localizedCaseInsensitiveContains(q))}
    }
    var followedMatches:[FootballMatch]{matches.filter{$0.involves(favoriteIDs)||pinnedCompetitions[$0.competition.code] != nil||isSaved($0)}}
    func toggle(_ team:FootballTeam) {
        guard team.id>0 else{return}
        if favorites[team.id] != nil {favorites.removeValue(forKey:team.id)} else if favorites.count<50{favorites[team.id]=team.name}
        if let d=try? JSONEncoder().encode(favorites){defaults.set(d,forKey:"footballFavorites")}
    }
    func load() async {
        let key=MatchDate.key(date),id=UUID();requestID=id;loading=true;error=nil
        defer{if requestID==id{loading=false}}
        #if DEBUG
        if DemoFixtures.enabled { apply(DemoFixtures.matches(date),local:false);loading=false;return }
        #endif
        if let cached=cache.read(key){apply(cached,local:true)}else{matches=[];updatedAt=nil;stale=false;dataMode="unknown"}
        do {
            let result=try await api.matches(on:date);guard !Task.isCancelled,requestID==id else{return}
            apply(result,local:false);cache.write(result,key:key)
        } catch {
            guard !Task.isCancelled,requestID==id else{return}
            self.error=error.localizedDescription
        }
        if requestID==id{loading=false}
    }
    private func apply(_ envelope:MatchEnvelope,local:Bool){matches=envelope.matches.sorted{$0.utcDate<$1.utcDate};updatedAt=envelope.updatedAt;dataMode=envelope.dataMode;stale=local || envelope.stale
        if !local && envelope.dataMode != "demo" && !envelope.stale {
            var changed=false
            for m in envelope.matches where savedMatches[m.id] != nil && savedMatches[m.id] != m {savedMatches[m.id]=m;changed=true}
            if changed{persistSaved()}
        }
    }
    func loadStandings(_ code:String) async {
        let id=UUID();standingsID=id;standingsLoading=true;standings=[];standingsError=nil
        defer{if standingsID==id{standingsLoading=false}}
        do{let value=try await api.standings(code);guard !Task.isCancelled,standingsID==id else{return};standings=value.standings;if value.stale{standingsError="Showing cached standings."}}
        catch{guard !Task.isCancelled,standingsID==id else{return};standingsError=error.localizedDescription}
        if standingsID==id{standingsLoading=false}
    }
}

@MainActor final class MultiSportsStore:ObservableObject {
    @Published private(set) var enabled:Set<SportKind>=[.football]
    @Published private(set) var selected:SportKind = .football
    @Published private(set) var games:[SportGame]=[]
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
    init(defaults providedDefaults:UserDefaults?=nil,enabledSports:Set<SportKind>=[.football]){
        enabled=enabledSports.union([.football])
        #if DEBUG
        defaults=providedDefaults ?? (DemoFixtures.enabled ? (UserDefaults(suiteName:"Matchday.DebugDemo") ?? .standard):.standard)
        #else
        defaults = providedDefaults ?? .standard
        #endif
        if let d=defaults.data(forKey:"otherSportSavedGames"),let v=try? JSONDecoder().decode([String:SportGame].self,from:d){saved=v}
        if let d=defaults.data(forKey:"otherSportFollowedTeams"),let v=try? JSONDecoder().decode([String:SportParticipant].self,from:d){followedTeams=v}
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
            if !enabled.contains(selected){select(.football)}
        }catch{} // keep football working even if the multi-sport service is unavailable
    }
    func select(_ sport:SportKind){
        guard enabled.contains(sport) else{return}
        generation=UUID();selected=sport;games=[];updatedAt=nil;error=nil;stale=false;loading=false;currentKey="";search="";filter = .all
    }
    func load(on date:Date) async {
        let sport=selected
        guard sport != .football else{return}
        let key=sport.rawValue+":"+MatchDate.key(date)
        if loading && key==currentKey{return}
        if key != currentKey {games=[];updatedAt=nil;stale=false}
        currentKey=key;let id=UUID();generation=id;loading=true;error=nil
        defer{if generation==id{loading=false}}
        do{
            let response=try await api.sportGames(sport,on:date)
            guard generation==id,!Task.isCancelled else{return}
            games=response.games.sorted{$0.startsAt<$1.startsAt};updatedAt=response.updatedAt;stale=response.stale
            if !response.stale {
                var changed=false
                for g in games where saved[g.id] != nil && saved[g.id] != g {saved[g.id]=g;changed=true}
                if changed{persist()}
            }
        }catch{
            guard generation==id,!Task.isCancelled else{return}
            stale=updatedAt != nil;self.error=error.localizedDescription
        }
    }
    var savedForSelected:[SportGame]{saved.values.filter{$0.sport==selected}.sorted{$0.startsAt<$1.startsAt}}
    var followedTeamsForSelected:[SportParticipant]{followedTeams.values.filter{$0.id.hasPrefix(selected.rawValue+":")}.sorted{$0.name<$1.name}}
    var followedGames:[SportGame]{games.filter{g in g.sport==selected && (pinnedSports.contains(g.sport)||isSaved(g)||followedTeams[g.home.id] != nil||followedTeams[g.away.id] != nil)}}
    func isFollowing(_ team:SportParticipant)->Bool{followedTeams[team.id] != nil}
    func toggleFollow(_ team:SportParticipant){
        guard team.id.hasPrefix(selected.rawValue+":") else{return}
        if isFollowing(team){followedTeams.removeValue(forKey:team.id)}
        else if followedTeams.count<200{followedTeams[team.id]=team}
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
        else if saved.count<100 {saved[game.id]=game}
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
    var freshLive:Bool {
        guard error==nil,let d=data,d.live==true,d.stale != true,
              let fetched=d.sourceFetchedAt else{return false}
        return Date().timeIntervalSince(fetched)<=90
    }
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
