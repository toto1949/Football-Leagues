import Foundation
import Combine

@MainActor final class MatchdayStore: ObservableObject {
    @Published var date=Date()
    @Published var filter=MatchFilter.all
    @Published var search=""
    @Published var competition=""
    @Published private(set) var matches:[FootballMatch]=[]
    @Published private(set) var favorites:[Int:String]=[:]
    @Published private(set) var loading=false
    @Published private(set) var error:String?
    @Published private(set) var updatedAt:Date?
    @Published private(set) var dataMode="unknown"
    @Published private(set) var stale=false
    @Published private(set) var standings:[Standing]=[]
    @Published private(set) var standingsError:String?
    @Published private(set) var standingsLoading=false
    private let api:FootballAPI
    private let cache:MatchCache
    private var requestID=UUID()
    private var standingsID=UUID()
    private let defaults:UserDefaults
    init(api:FootballAPI=FootballAPI(),cache:MatchCache=MatchCache(),defaults:UserDefaults = .standard) {
        self.api=api;self.cache=cache;self.defaults=defaults
        if let d=defaults.data(forKey:"footballFavorites"),let f=try? JSONDecoder().decode([Int:String].self,from:d){favorites=f}
    }
    var favoriteIDs:Set<Int>{Set(favorites.keys)}
    var options:[FootballCompetition]{var seen=Set<String>();return matches.map(\.competition).filter{seen.insert($0.code).inserted}.sorted{$0.name<$1.name}}
    var visibleMatches:[FootballMatch] {
        let q=search.trimmingCharacters(in:.whitespacesAndNewlines)
        return matches.filter{m in filter.includes(m) && (competition.isEmpty || m.competition.code==competition) && (q.isEmpty || "\(m.home.name) \(m.away.name) \(m.competition.name)".localizedCaseInsensitiveContains(q))}
    }
    var followedMatches:[FootballMatch]{matches.filter{$0.involves(favoriteIDs)}}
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
        if let cached=cache.read(key){apply(cached,local:true)}else{matches=[];updatedAt=nil;stale=false}
        do {
            let result=try await api.matches(on:date);guard !Task.isCancelled,requestID==id else{return}
            apply(result,local:false);cache.write(result,key:key)
        } catch {
            guard !Task.isCancelled,requestID==id else{return}
            self.error=error.localizedDescription
        }
        if requestID==id{loading=false}
    }
    private func apply(_ envelope:MatchEnvelope,local:Bool){matches=envelope.matches.sorted{$0.utcDate<$1.utcDate};updatedAt=envelope.updatedAt;dataMode=envelope.dataMode;stale=local || envelope.stale}
    func loadStandings(_ code:String) async {
        let id=UUID();standingsID=id;standingsLoading=true;standings=[];standingsError=nil
        do{let value=try await api.standings(code);guard !Task.isCancelled,standingsID==id else{return};standings=value.standings;if value.stale{standingsError="Showing cached standings."}}
        catch{guard !Task.isCancelled,standingsID==id else{return};standingsError=error.localizedDescription}
        if standingsID==id{standingsLoading=false}
    }
}
