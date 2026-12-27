import Foundation

struct FootballTeam: Codable, Hashable, Identifiable {
    let id: Int
    let name: String
    let code: String
    var initials: String { code.isEmpty ? String(name.prefix(3)).uppercased() : code }
}
struct FootballCompetition: Codable, Hashable {
    let code: String
    let name: String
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
    static func shifted(_ date: Date, _ days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }
}
