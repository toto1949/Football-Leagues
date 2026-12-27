import Foundation

/// Sport identifiers are stable; availability is supplied by the gateway capabilities response.
enum SportKind: String, CaseIterable, Identifiable, Codable {
    case football, basketball, tennis, baseball, iceHockey, americanFootball
    var id: String { rawValue }
    var title: String {
        switch self {
        case .football: "Football"
        case .basketball: "Basketball"
        case .tennis: "Tennis"
        case .baseball: "Baseball"
        case .iceHockey: "Ice hockey"
        case .americanFootball: "American football"
        }
    }
    var icon: String {
        switch self {
        case .football: "soccerball"
        case .basketball: "basketball"
        case .tennis: "tennisball"
        case .baseball: "baseball"
        case .iceHockey: "hockey.puck"
        case .americanFootball: "football"
        }
    }
    var leagueTitle: String {
        switch self {
        case .basketball: "NBA"
        case .americanFootball: "NFL"
        case .baseball: "MLB"
        default: title
        }
    }
}

struct FootballTeam: Codable, Hashable, Identifiable {
    let id: Int
    let name: String
    let code: String
    var officialMedia:OfficialMedia?=nil
    var initials: String { code.isEmpty ? String(name.prefix(3)).uppercased() : code }
    var withoutMedia:Self{.init(id:id,name:name,code:code)}
}
struct FootballCompetition: Codable, Hashable, Identifiable {
    let code: String
    let name: String
    var officialMedia:OfficialMedia?=nil
    var id: String { code }
    var withoutMedia:Self{.init(code:code,name:name)}
    var region: String {
        switch code {
        case "PL", "ELC": "England"
        case "PD": "Spain"
        case "SA": "Italy"
        case "BL1": "Germany"
        case "FL1": "France"
        case "DED": "Netherlands"
        case "PPL": "Portugal"
        case "BSA": "Brazil"
        case "CL", "EC": "Europe"
        case "WC": "International"
        case "CLI": "South America"
        default: "Football"
        }
    }
    var hasLeagueTable: Bool { LeagueOption.supported.contains { $0.id == code } }
    static var catalog: [Self] {
        LeagueOption.supported.map { .init(code: $0.id, name: $0.title) } + [
            .init(code: "CL", name: "Champions League"),
            .init(code: "CLI", name: "Copa Libertadores"),
            .init(code: "WC", name: "World Cup"),
            .init(code: "EC", name: "European Championship")
        ]
    }
}
struct MatchCompetitionGroup: Identifiable {
    let competition: FootballCompetition
    let matches: [FootballMatch]
    var id: String { competition.code }
}

struct FootballMatch: Codable, Hashable, Identifiable {
    let id: Int
    let utcDate: Date
    let status: String
    let competition: FootballCompetition
    let home: FootballTeam
    let away: FootballTeam
    let homeScore: Int?
    let awayScore: Int?
    var isLive: Bool { ["IN_PLAY", "PAUSED", "EXTRA_TIME", "PENALTY_SHOOTOUT"].contains(status) }
    var isFinal: Bool { ["FINISHED", "AWARDED"].contains(status) }
    var isUpcoming: Bool { ["SCHEDULED", "TIMED"].contains(status) && utcDate > Date() }
    var statusLabel: String {
        switch status {
        case "IN_PLAY": return "LIVE"
        case "PAUSED": return "HT"
        case "EXTRA_TIME": return "ET"
        case "PENALTY_SHOOTOUT": return "PENS"
        case "FINISHED": return "FT"
        case "AWARDED": return "AWARDED"
        case "TIMED", "SCHEDULED": return "UPCOMING"
        default: return status.replacingOccurrences(of: "_", with: " ")
        }
    }
    func involves(_ ids: Set<Int>) -> Bool { ids.contains(home.id) || ids.contains(away.id) }
    var withoutMedia:Self{.init(id:id,utcDate:utcDate,status:status,competition:competition.withoutMedia,home:home.withoutMedia,away:away.withoutMedia,homeScore:homeScore,awayScore:awayScore)}
}
struct MatchEnvelope: Codable {
    let matches: [FootballMatch]
    let updatedAt: Date
    let dataMode: String
    let stale: Bool
}
struct Standing: Codable, Identifiable {
    let position: Int
    let team: FootballTeam
    let played: Int
    let won: Int
    let draw: Int
    let lost: Int
    let goalDifference: Int
    let points: Int
    var id: Int { team.id }
}
struct StandingsEnvelope: Codable {
    let standings: [Standing]
    var competitionMedia:OfficialMedia?=nil
    let updatedAt: Date
    let dataMode: String
    let stale: Bool
}
struct GatewayHealth: Codable {
    let ok: Bool
    let configured: Bool
    let dataMode: String
    let pushEnabled: Bool
}
enum MatchFilter: String, CaseIterable, Identifiable {
    case all = "All", live = "Live", upcoming = "Upcoming", finished = "Finished"
    var id: String { rawValue }
    func includes(_ m: FootballMatch) -> Bool {
        switch self { case .all: true; case .live: m.isLive; case .upcoming: m.isUpcoming; case .finished: m.isFinal }
    }
}
struct LeagueOption: Identifiable {
    let id: String
    let title: String
    static let supported: [Self] = [
        .init(id: "PL", title: "Premier League"), .init(id: "PD", title: "La Liga"),
        .init(id: "SA", title: "Serie A"), .init(id: "BL1", title: "Bundesliga"),
        .init(id: "FL1", title: "Ligue 1"), .init(id: "DED", title: "Eredivisie"),
        .init(id: "PPL", title: "Primeira Liga"), .init(id: "ELC", title: "Championship"),
        .init(id: "BSA", title: "Brasileirão")
    ]
}
enum MatchDate {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!; return c
    }
    static func key(_ date: Date) -> String {
        let f=DateFormatter(); f.calendar=calendar; f.locale=Locale(identifier:"en_US_POSIX"); f.timeZone=calendar.timeZone; f.dateFormat="yyyy-MM-dd"; return f.string(from:date)
    }
    static func parse(_ value:String)->Date?{
        let f=DateFormatter();f.calendar=calendar;f.locale=Locale(identifier:"en_US_POSIX");f.timeZone=calendar.timeZone;f.dateFormat="yyyy-MM-dd";f.isLenient=false
        guard let date=f.date(from:value),key(date)==value else{return nil}
        return date
    }
    static func shifted(_ date: Date, _ days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }
}

struct SportCapabilities: Codable {
    let sports:[SportKind]
    let mode:String
    let refreshSeconds:Int
    let provider:String
}
struct SportParticipant: Codable, Hashable, Identifiable {
    let id:String
    let name:String
    let code:String
    var officialMedia:OfficialMedia?=nil
    var initials:String {code.isEmpty ? String(name.prefix(3)).uppercased():code}
    var withoutMedia:Self{.init(id:id,name:name,code:code)}
}
struct SportGame: Codable, Hashable, Identifiable {
    let id:String
    let sport:SportKind
    let league:String
    let startsAt:Date
    let scheduleDate:String
    let status:String
    let detail:String?
    let home:SportParticipant
    let away:SportParticipant
    let homeScore:Int?
    let awayScore:Int?
    let venue:String?
    var competitionMedia:OfficialMedia?=nil
    var isInPlay:Bool {status=="in_progress"}
    var isFinal:Bool {status=="final"}
    var isScheduled:Bool {status=="scheduled"}
    var withoutMedia:Self{.init(id:id,sport:sport,league:league,startsAt:startsAt,scheduleDate:scheduleDate,status:status,detail:detail,home:home.withoutMedia,away:away.withoutMedia,homeScore:homeScore,awayScore:awayScore,venue:venue)}
    var statusLabel:String {
        switch status {
        case "in_progress": detail ?? "In play"
        case "final": "Final"
        case "scheduled": "Upcoming"
        case "unknown": "Status unavailable"
        default: status.replacingOccurrences(of:"_",with:" ").capitalized
        }
    }
}
struct SportGamesEnvelope:Codable {
    let games:[SportGame]
    let updatedAt:Date
    let dataMode:String
    let stale:Bool
    let refreshSeconds:Int
    let provider:String
}
enum SportGameFilter:String,CaseIterable,Identifiable {
    case all="All",inPlay="In play",upcoming="Upcoming",finished="Finished"
    var id:String{rawValue}
    func includes(_ game:SportGame)->Bool {
        switch self {case .all:true;case .inPlay:game.isInPlay;case .upcoming:game.isScheduled;case .finished:game.isFinal}
    }
}

struct FootballDetailEnvelope:Codable {
    let available:Bool
    let reason:String?
    let source:String?
    let matchId:Int?
    let updatedAt:Date?
    let live:Bool?
    let stale:Bool?
    let sourceFetchedAt:Date?
    let sourceAgeSeconds:Int?
    let status:String?
    let clock:String?
    let homeScore:Int?
    let awayScore:Int?
    let lineups:PitchLineups?
    let events:[PitchEvent]?
    let stats:[PitchTeamStat]?
    let partial:Bool?
}
struct PitchLineups:Codable {
    let home:PitchLineupSide?
    let away:PitchLineupSide?
}
struct PitchLineupSide:Codable {
    let formation:String?
    let confirmed:Bool
    let coach:String?
    let starters:[PitchPlayer]
    let substitutes:[PitchPlayer]
}
struct PitchPlayer:Codable,Identifiable {
    let id:String
    let name:String
    let number:String?
    let captain:Bool
    let x:Double?
    let y:Double?
    let status:String?
    let stats:[PitchPlayerStat]
    var officialMedia:OfficialMedia?=nil
}
struct PitchPlayerStat:Codable,Identifiable {
    let title:String
    let value:String
    var id:String{title}
}
struct PitchTeamStat:Codable,Identifiable {
    let id:String
    let group:String
    let title:String
    let home:String?
    let away:String?
}
struct PitchEvent:Codable,Identifiable {
    let id:String
    let type:String
    let minute:Int?
    let added:Int?
    let side:String?
    let player:String?
    let playerIn:String?
    let playerOut:String?
    let assist:String?
    let detail:String?
    var title:String{type.replacingOccurrences(of:"_",with:" ").capitalized}
    var timeLabel:String {
        guard let minute else{return "–"}
        if let added,added>0{return "\(minute)+\(added)'"}
        return "\(minute)'"
    }
}

struct ClubProfileEnvelope: Codable {
    let team:FootballTeam
    let name:String?
    let region:String?
    let venue:String?
    let founded:Int?
    let competitions:[FootballCompetition]
    let squad:[SquadPlayer]
    let updatedAt:Date
    let stale:Bool
    let provider:String
}
struct SquadPlayer:Codable,Identifiable {
    let id:Int
    let name:String
    let position:String?
    let nationality:String?
    var officialMedia:OfficialMedia?=nil
}
struct SportTeamProfile:Codable,Identifiable,Hashable {
    let id:String
    let name:String
    let code:String
    let region:String?
    let conference:String?
    let division:String?
    var officialMedia:OfficialMedia?=nil
    var participant:SportParticipant{.init(id:id,name:name,code:code,officialMedia:officialMedia)}
}
struct SportTeamDirectory:Codable {
    let teams:[SportTeamProfile]
    let updatedAt:Date
    let stale:Bool
    let provider:String
    let standingsAvailable:Bool
    var competitionMedia:OfficialMedia?=nil
}

// Optional editorial enrichment never substitutes for live match data.
struct ProfileEnrichmentQuery:Hashable {
    let kind:String
    let sport:SportKind
    var name:String=""
    var team:String=""
    var code:String=""
    static func club(_ name:String,sport:SportKind = .football)->Self{.init(kind:"team",sport:sport,name:name)}
    static func player(_ name:String,team:String)->Self{.init(kind:"player",sport:.football,name:name,team:team)}
    static func competition(_ sport:SportKind,code:String="")->Self{.init(kind:"competition",sport:sport,code:code)}
}
struct LicensedProfilePhoto:Codable {
    let url:String
    let title:String
    let author:String
    let license:String
    let licenseUrl:String?
    let sourceUrl:String
    var imageURL:URL? {
        guard let u=URL(string:url),u.scheme=="https",let host=u.host,
              ["upload.wikimedia.org","thumb.wikimedia.org"].contains(host),u.path.hasPrefix("/wikipedia/commons/"),u.user==nil,u.password==nil else{return nil}
        return u
    }
    var creditURL:URL? {
        guard let u=URL(string:sourceUrl),u.scheme=="https",u.host=="commons.wikimedia.org",u.path.hasPrefix("/wiki/File:") else{return nil}
        return u
    }
    var termsURL:URL? {
        guard let licenseUrl,let u=URL(string:licenseUrl),u.scheme=="https",u.host=="creativecommons.org" else{return nil}
        return u
    }
}
struct ProfileAchievement:Codable,Identifiable {
    let id:String
    let title:String
    let period:String?
    let sourceUrl:String
    let source:String
    let kind:String
    var link:URL?{
        guard let u=URL(string:sourceUrl),u.scheme=="https",u.host != nil,u.user==nil,u.password==nil else{return nil}
        return u
    }
}
struct ProfileEnrichment:Codable {
    let available:Bool
    let reason:String?
    let entityId:String?
    let source:String
    let sourceUrl:String?
    let image:LicensedProfilePhoto?
    let achievements:[ProfileAchievement]
    let partial:Bool?
    let updatedAt:Date?
}

struct OfficialMedia:Codable,Hashable {
    let url:String
    let sourceUrl:String
    let title:String
    let credit:String
    let validFrom:String
    let validUntil:String
    let provider:String
    let sport:String
    let kind:String
    let entityId:String
    let teamId:String?
    let season:String?
    let official:Bool
    var imageURL:URL?{
        let today=MatchDate.key(Date())
        guard official,validFrom<=today,today<=validUntil,MatchDate.parse(validFrom) != nil,MatchDate.parse(validUntil) != nil,
              let u=URL(string:url),u.scheme=="https",u.host != nil,u.user==nil,u.password==nil,u.query==nil,u.fragment==nil,
              ["png","jpg","jpeg","webp"].contains(u.pathExtension.lowercased()) else{return nil}
        return u
    }
    var creditURL:URL?{
        guard let u=URL(string:sourceUrl),u.scheme=="https",u.host != nil,u.user==nil,u.password==nil else{return nil};return u
    }
}
struct FootballLiveScore:Codable,Hashable,Identifiable {
    let matchId:Int
    let status:String
    let clock:String?
    let homeScore:Int
    let awayScore:Int
    let sourceFetchedAt:Date
    let live:Bool
    var id:Int{matchId}
    func isFresh(now:Date=Date())->Bool{
        let age=now.timeIntervalSince(sourceFetchedAt)
        return age>=(-10)&&age<=90&&(live||status=="FINISHED")
    }
}
struct FootballLiveOverlayEnvelope:Codable {
    let snapshots:[FootballLiveScore]
    let partial:Bool
}
