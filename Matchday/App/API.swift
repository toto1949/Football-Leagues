import Foundation

enum GatewayError: LocalizedError {
    case notConfigured, invalidResponse, server(Int), invalidURL
    var errorDescription: String? {
        switch self {
        case .notConfigured: return "The data service is not configured yet."
        case .invalidResponse: return "The match service returned an unexpected response."
        case .invalidURL: return "The data service address is invalid."
        case .server(429): return "Too many refreshes. Please try again shortly."
        case .server: return "The match service is temporarily unavailable."
        }
    }
}
/// Adapter boundary: each future sport gets its own licensed schedule adapter and sport-specific detail model.
protocol FootballScheduleProviding {
    var sport: SportKind { get }
    func matches(on date: Date) async throws -> MatchEnvelope
    func standings(_ code: String) async throws -> StandingsEnvelope
    func liveOverlays(on date:Date) async throws -> FootballLiveOverlayEnvelope
}
extension FootballScheduleProviding {
    func liveOverlays(on date:Date) async throws -> FootballLiveOverlayEnvelope{.init(snapshots:[],partial:false)}
}
struct FootballAPI: FootballScheduleProviding {
    var sport: SportKind { .football }

    let baseURL: URL?
    init(baseURL: URL? = nil) {
        if let baseURL { self.baseURL=baseURL; return }
        let value=Bundle.main.object(forInfoDictionaryKey:"FOOTBALL_API_BASE_URL") as? String ?? ""
        if let url=URL(string:value), url.scheme=="https", url.host != nil { self.baseURL=url }
        else { self.baseURL=nil }
    }
    static var decoder: JSONDecoder {
        let d=JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let s=try decoder.singleValueContainer().decode(String.self)
            let a=ISO8601DateFormatter(); a.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
            let b=ISO8601DateFormatter(); if let date=a.date(from:s) ?? b.date(from:s) { return date }
            throw DecodingError.dataCorruptedError(in:try decoder.singleValueContainer(),debugDescription:"Invalid UTC date")
        }
        return d
    }
    func request<T: Decodable>(_ path: String, query: [URLQueryItem]=[], method: String="GET", auth: String?=nil, body: Data?=nil) async throws -> T {
        guard let baseURL else { throw GatewayError.notConfigured }
        guard var components=URLComponents(url:path.split(separator:"/").reduce(baseURL){$0.appendingPathComponent(String($1))},resolvingAgainstBaseURL:false) else { throw GatewayError.invalidURL }
        if !query.isEmpty { components.queryItems=query }
        guard let url=components.url else { throw GatewayError.invalidURL }
        var request=URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:method == "GET" ? 90 : 15);request.httpMethod=method
        request.setValue("application/json",forHTTPHeaderField:"Accept")
        if let body {request.httpBody=body;request.setValue("application/json",forHTTPHeaderField:"Content-Type")}
        if let auth {request.setValue("Bearer "+auth,forHTTPHeaderField:"Authorization")}
        let (data,response)=try await URLSession.shared.data(for:request)
        guard let response=response as? HTTPURLResponse else {throw GatewayError.invalidResponse}
        guard (200..<300).contains(response.statusCode) else {throw GatewayError.server(response.statusCode)}
        return try Self.decoder.decode(T.self,from:data)
    }
    func matches(on date: Date) async throws -> MatchEnvelope { try await request("v1/matches",query:[URLQueryItem(name:"date",value:MatchDate.key(date))]) }
    func standings(_ code: String) async throws -> StandingsEnvelope { try await request("v1/standings/"+code) }
    func liveOverlays(on date:Date) async throws -> FootballLiveOverlayEnvelope {try await request("v2/football/live-overlays",query:[.init(name:"date",value:MatchDate.key(date))])}
    func health() async throws -> GatewayHealth { try await request("health") }
    func footballDetails(_ match:FootballMatch) async throws -> FootballDetailEnvelope {
        try await request("v2/football/\(match.id)/details",query:[.init(name:"date",value:MatchDate.key(match.utcDate))])
    }
    func profileEnrichment(_ query:ProfileEnrichmentQuery) async throws -> ProfileEnrichment {
        try await request("v2/profile-enrichment",query:[
            .init(name:"kind",value:query.kind),.init(name:"sport",value:query.sport.rawValue),
            .init(name:"name",value:query.name),.init(name:"team",value:query.team),.init(name:"code",value:query.code)
        ])
    }
    func teamProfile(_ id:Int) async throws -> ClubProfileEnvelope {try await request("v2/football/teams/\(id)")}
    func teamDirectory(_ sport:SportKind) async throws -> SportTeamDirectory {try await request("v2/sports/"+sport.rawValue+"/teams")}
    func supportedSports() async throws -> SportCapabilities { try await request("v2/sports") }
    func sportGames(_ sport:SportKind,on date:Date) async throws -> SportGamesEnvelope {
        try await request("v2/sports/"+sport.rawValue+"/games",query:[.init(name:"date",value:MatchDate.key(date))])
    }
}
struct MatchCache {
    private let folder: URL
    init(folder: URL?=nil) { self.folder=folder ?? FileManager.default.urls(for:.cachesDirectory,in:.userDomainMask)[0].appendingPathComponent("matchday",isDirectory:true) }
    func read(_ key:String) -> MatchEnvelope? {
        guard let d=try? Data(contentsOf:folder.appendingPathComponent(key+".json")),let value=try? JSONDecoder().decode(MatchEnvelope.self,from:d),Date().timeIntervalSince(value.updatedAt)<86400 else{return nil}
        return .init(matches:value.matches.map(\.withoutMedia),updatedAt:value.updatedAt,dataMode:value.dataMode,stale:value.stale)
    }
    func write(_ value: MatchEnvelope,key:String) {
        try? FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let cacheable=MatchEnvelope(matches:value.matches.map(\.withoutMedia),updatedAt:value.updatedAt,dataMode:value.dataMode,stale:value.stale)
        if let d=try? JSONEncoder().encode(cacheable){try? d.write(to:folder.appendingPathComponent(key+".json"),options:.atomic)}
        if let files=try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.contentModificationDateKey]) {
            for f in files where f.pathExtension=="json" {
                if let date=(try? f.resourceValues(forKeys:[.contentModificationDateKey]))?.contentModificationDate,Date().timeIntervalSince(date)>86400 { try? FileManager.default.removeItem(at:f) }
            }
        }
    }
}
