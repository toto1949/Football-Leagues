#if DEBUG
import Foundation

enum DemoFixtures {
    static var enabled:Bool {ProcessInfo.processInfo.arguments.contains("--demo-fixtures")}
    static func matches(_ date:Date)->MatchEnvelope {
        let base=MatchDate.calendar.startOfDay(for:date)
        let c=FootballCompetition(code:"DEMO",name:"Example competition")
        let teams=["North City","Harbor FC","Riverside","East Athletic","Summit FC","Lakeside"].enumerated().map{FootballTeam(id:$0.offset+101,name:$0.element,code:String($0.element.prefix(3)).uppercased())}
        return MatchEnvelope(matches:[
            .init(id:1,utcDate:base.addingTimeInterval(14*3600),status:"IN_PLAY",competition:c,home:teams[0],away:teams[1],homeScore:2,awayScore:1),
            .init(id:2,utcDate:base.addingTimeInterval(18*3600),status:"TIMED",competition:c,home:teams[2],away:teams[3],homeScore:nil,awayScore:nil),
            .init(id:3,utcDate:base.addingTimeInterval(11*3600),status:"FINISHED",competition:c,home:teams[4],away:teams[5],homeScore:0,awayScore:0)
        ],updatedAt:Date(),dataMode:"demo",stale:false)
    }
}
#endif
