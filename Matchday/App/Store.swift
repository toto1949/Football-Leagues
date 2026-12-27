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
    func selectDate(_ value:Date) {
        let c=MatchDate.calendar
        let day=c.startOfDay(for:value), today=c.startOfDay(for:Date())
        let offset=c.dateComponents([.day],from:today,to:day).day ?? 0
        guard abs(offset)<=14 else{return}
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
        do{let value=try await api.standings(code);guard !Task.isCancelled,standingsID==id else{return};standings=value.standings;if value.stale{standingsError="Showing cached standings."}}
        catch{guard !Task.isCancelled,standingsID==id else{return};standingsError=error.localizedDescription}
        if standingsID==id{standingsLoading=false}
    }
}
