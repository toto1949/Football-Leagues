import SwiftUI
import UIKit

enum FootballDetailTab:String,CaseIterable,Identifiable {
    case summary="Summary",lineups="Lineups",stats="Stats",players="Players"
    var id:String{rawValue}
}
struct MatchDetail:View {
    @EnvironmentObject private var store:MatchdayStore
    @EnvironmentObject private var alerts:AlertManager
    @Environment(\.scenePhase) private var phase
    @StateObject private var detail=FootballDetailStore()
    let match:FootballMatch
    @State private var tab=FootballDetailTab.summary
    var current:FootballMatch{store.resolved(match)}
    var currentIsFresh:Bool{store.matches.contains(where:{$0.id==match.id}) && store.scheduleIsFresh}
    private var target:ReminderTarget{.init(match:current)}
    private var scoreHome:Int?{detail.freshScore ? detail.data?.homeScore ?? current.homeScore:current.homeScore}
    private var scoreAway:Int?{detail.freshScore ? detail.data?.awayScore ?? current.awayScore:current.awayScore}
    private var status:String{
        if detail.freshScore{return detail.freshLive ? (detail.data?.clock ?? "In play"):"FT"}
        if let overlay=store.score(for:current.id){return overlay.live ? (overlay.clock ?? "In play"):"FT"}
        return current.isLive && store.dataMode != "live" ? "In play":current.statusLabel
    }
    var body:some View {
        ScrollView{
            LazyVStack(alignment:.leading,spacing:16){
                scoreHeader
                Picker("Match information",selection:$tab){ForEach(FootballDetailTab.allCases){Text($0.rawValue).tag($0)}}.pickerStyle(.segmented)
                if detail.loading&&detail.data==nil&&tab != .summary{ProgressView("Loading match data…").frame(maxWidth:.infinity).padding(30)}
                if let error=detail.error{Label(error,systemImage:"wifi.exclamationmark").font(.caption).foregroundStyle(.secondary);Button("Retry details"){Task{await detail.load(current)}}}
                if let data=detail.data,data.available==false,tab != .summary{EmptyPanel(icon:"sportscourt",title:"Details unavailable",detail:data.reason ?? "Not covered by the detailed soccer provider.")}
                else {
                    switch tab {
                    case .summary:summary
                    case .lineups:
                        if let lineup=detail.data?.lineups,lineup.home != nil || lineup.away != nil{
                            FootballLineupsView(lineups:lineup,home:current.home.name,away:current.away.name)
                        }else if !detail.loading{EmptyPanel(icon:"person.3",title:"Lineups not available yet",detail:"Confirmed team sheets appear when the provider publishes them.")}
                    case .stats:
                        if let stats=detail.data?.stats,!stats.isEmpty{FootballStatsView(stats:stats,home:current.home.name,away:current.away.name)}
                        else if !detail.loading{EmptyPanel(icon:"chart.bar",title:"Statistics not available",detail:"Match statistics appear as play progresses, when covered.")}
                    case .players:
                        if let lineup=detail.data?.lineups,lineup.home != nil || lineup.away != nil{FootballPlayersView(lineups:lineup,home:current.home.name,away:current.away.name)}
                        else if !detail.loading{EmptyPanel(icon:"person.crop.circle",title:"Players not available",detail:"Player names and statistics appear with confirmed lineups.")}
                    }
                }
                if detail.data?.available == true{Text("Detailed football data: PitchAPI. Live snapshots are best effort.").font(.caption2).foregroundStyle(.secondary)}
            }.padding()
        }.background(Theme.dark.ignoresSafeArea())
            .navigationTitle("Match details").navigationBarTitleDisplayMode(.inline)
            .task(id:current.id){await alerts.refreshPending()}
            .task(id:"\(current.id)-\(phase)"){
                guard phase == .active else{return}
                await detail.load(current)
                if let data=detail.data{store.acceptDetail(data,match:current)}
                while !Task.isCancelled&&detail.shouldRefresh(current){
                    do{try await Task.sleep(for:.seconds(15))}catch{return}
                    guard phase == .active else{return}
                    await detail.load(current)
                    if let data=detail.data{store.acceptDetail(data,match:current)}
                }
            }
            .refreshable{await detail.load(current);if let data=detail.data{store.acceptDetail(data,match:current)}}
    }
    private var scoreHeader:some View {
        VStack(spacing:12){
            NavigationLink{FootballCompetitionProfileView(competition:current.competition)}label:{Label(current.competition.name,systemImage:"chevron.right").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.muted)}.buttonStyle(.plain).accessibilityIdentifier("match-competition-profile")
            HStack(alignment:.top,spacing:12){
                NavigationLink{FootballTeamProfileView(team:current.home,competition:current.competition)}label:{VStack(spacing:8){ClubBadge(team:current.home);Text(current.home.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)}}.buttonStyle(.plain).frame(maxWidth:.infinity).accessibilityIdentifier("home-team-profile")
                VStack(spacing:6){
                    if let h=scoreHome,let a=scoreAway{Text("\(h) : \(a)").font(.system(.largeTitle,design:.rounded,weight:.bold)).monospacedDigit()}
                    else{Text(current.utcDate,format:.dateTime.hour().minute()).font(.title2.monospacedDigit().bold())}
                    Text(status).font(.caption.weight(.semibold)).foregroundStyle(detail.freshLive ? Theme.accent:Theme.muted)
                }.frame(maxWidth:.infinity)
                NavigationLink{FootballTeamProfileView(team:current.away,competition:current.competition)}label:{VStack(spacing:8){ClubBadge(team:current.away);Text(current.away.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)}}.buttonStyle(.plain).frame(maxWidth:.infinity).accessibilityIdentifier("away-team-profile")
            }
            if detail.freshScore,let at=detail.data?.sourceFetchedAt{
                HStack(spacing:5){Circle().fill(Theme.accent).frame(width:7,height:7);Text(detail.freshLive ? "Live snapshot • PitchAPI":"Verified final • PitchAPI").font(.caption.weight(.semibold));Spacer();Text(at,style:.relative).font(.caption2)}.foregroundStyle(Theme.accent)
            }else if let overlay=store.score(for:current.id){
                HStack(spacing:5){Circle().fill(Theme.accent).frame(width:7,height:7);Text(overlay.live ? "Live snapshot • PitchAPI":"Verified final • PitchAPI").font(.caption.weight(.semibold));Spacer();Text(overlay.sourceFetchedAt,style:.relative).font(.caption2)}.foregroundStyle(Theme.accent)
            }else if store.matches.contains(where:{$0.id==current.id}){ScoreStatus()}
            else{Label("Saved snapshot • may be outdated",systemImage:"clock.arrow.circlepath").font(.caption).foregroundStyle(.secondary)}
            Button{store.toggleSaved(current)}label:{Label(store.isSaved(current) ? "Match saved":"Save match",systemImage:store.isSaved(current) ? "star.fill":"star").frame(maxWidth:.infinity)}.buttonStyle(.bordered)
        }.padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:16))
    }
    @ViewBuilder private var summary:some View {
        Text("Match information").font(.headline)
        Text("Kickoff").font(.subheadline.weight(.semibold))
        Text(current.utcDate,format:.dateTime.weekday(.wide).month().day().hour().minute()).foregroundStyle(Theme.muted)
        Text("Follow clubs").font(.headline)
        ForEach([current.home,current.away]){team in
            Button{store.toggle(team)}label:{HStack{ClubBadge(team:team);Text(team.name);Spacer();Image(systemName:store.favoriteIDs.contains(team.id) ? "star.fill":"star").foregroundStyle(Theme.accent)}.padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:14))}.buttonStyle(.plain).accessibilityIdentifier("follow-\(team.id)").accessibilityLabel((store.favoriteIDs.contains(team.id) ? "Unfollow ":"Follow ")+team.name)
        }
        if alerts.hasReminder(target)||(current.isUpcoming&&currentIsFresh){
            GameReminderButton(target:target,fresh:currentIsFresh)
        }
        if let events=detail.data?.events,!events.isEmpty {
            Text("Match timeline").font(.headline)
            VStack(spacing:0){
                ForEach(events.sorted{($0.minute ?? 0)<($1.minute ?? 0)}){event in
                    HStack(alignment:.top,spacing:12){
                        Text(event.timeLabel).font(.caption.monospacedDigit().weight(.semibold)).frame(width:42,alignment:.leading).foregroundStyle(Theme.muted)
                        Image(systemName:event.type.contains("goal") ? "soccerball":event.type.contains("card") ? "rectangle.portrait.fill":event.type.contains("sub") ? "arrow.left.arrow.right":"circle.fill").font(.caption).foregroundStyle(event.type.contains("yellow") ? .orange:event.type.contains("red") ? .red:Theme.accent)
                        VStack(alignment:.leading,spacing:3){
                            Text(event.title).font(.subheadline.weight(.medium))
                            if let a=event.playerIn,let b=event.playerOut{Text("In: "+a+" · Out: "+b).font(.caption)}
                            else if let player=event.player{Text(player).font(.caption)}
                            if let assist=event.assist{Text("Assist: "+assist).font(.caption2).foregroundStyle(.secondary)}
                        }
                        Spacer()
                        Text(event.side == "home" ? current.home.initials:event.side == "away" ? current.away.initials:"").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    }.padding(12)
                    if event.id != events.last?.id{Divider().padding(.leading,12)}
                }
            }.background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
        }
    }
}
struct FootballLineupsView:View {
    let lineups:PitchLineups;let home:String;let away:String
    @State private var selected=0
    var body:some View{
        VStack(alignment:.leading,spacing:12){
            Picker("Team",selection:$selected){Text(home).tag(0);Text(away).tag(1)}.pickerStyle(.segmented)
            if let side=selected==0 ? lineups.home:lineups.away {
                HStack{Text(side.confirmed ? "Confirmed starting XI":"Lineup not confirmed").font(.subheadline.weight(.semibold));Spacer();Text(side.formation ?? "–").font(.headline.monospacedDigit()).foregroundStyle(Theme.accent)}
                if let coach=side.coach{Text("Coach: "+coach).font(.caption).foregroundStyle(.secondary)}
                if side.confirmed && side.starters.count==11 && side.starters.allSatisfy({$0.x != nil&&$0.y != nil}){LineupPitch(players:side.starters)}
                if !side.starters.isEmpty{Text("Starting XI").font(.headline);lineupList(side.starters,team:selected==0 ? home:away)}
                if !side.substitutes.isEmpty{Text("Substitutes").font(.headline);lineupList(side.substitutes,team:selected==0 ? home:away)}
            }else{EmptyPanel(icon:"person.3",title:"Team sheet unavailable",detail:"No confirmed lineup for this club.")}
        }
    }
    private func lineupList(_ players:[PitchPlayer],team:String)->some View {
        VStack(spacing:0){ForEach(players){p in
            NavigationLink{PlayerMatchProfileView(player:p,team:team)}label:{
                HStack(spacing:11){OfficialImage(media:p.officialMedia){Text(p.number ?? "–").font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(Theme.accent).frame(maxWidth:.infinity,maxHeight:.infinity).background(Theme.accent.opacity(0.12),in:RoundedRectangle(cornerRadius:7))}.frame(width:34,height:32)
                    Text(p.name).font(.subheadline.weight(.medium));if p.captain{Text("C").font(.caption2.weight(.bold)).foregroundStyle(.secondary)}
                    Spacer()
                    if let status=p.status{Text(status.replacingOccurrences(of:"_",with:" ").capitalized).font(.caption2).foregroundStyle(.secondary)}
                    Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.secondary)
                }.padding(9)
            }.buttonStyle(.plain)
            if p.id != players.last?.id{Divider().padding(.leading,12)}
        }}.background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
    }
}
struct LineupPitch:View {
    let players:[PitchPlayer]
    var body:some View {
        GeometryReader{g in
            let w=g.size.width,h=g.size.height
            ZStack{
                RoundedRectangle(cornerRadius:14).fill(Color(red:0.04,green:0.30,blue:0.18))
                RoundedRectangle(cornerRadius:3).stroke(.white.opacity(0.40),lineWidth:1).padding(12)
                Rectangle().fill(.white.opacity(0.40)).frame(height:1).padding(.horizontal,12)
                Circle().stroke(.white.opacity(0.4),lineWidth:1).frame(width:w*0.25)
                VStack{
                    Rectangle().stroke(.white.opacity(0.40),lineWidth:1).frame(width:w*0.49,height:h*0.16)
                    Spacer()
                    Rectangle().stroke(.white.opacity(0.40),lineWidth:1).frame(width:w*0.49,height:h*0.16)
                }.padding(.vertical,12)
                ForEach(players){p in
                    if let x=p.x,let y=p.y{
                        VStack(spacing:3){
                            OfficialImage(media:p.officialMedia){Text(p.number ?? "–").font(.caption.monospacedDigit().bold()).frame(maxWidth:.infinity,maxHeight:.infinity).background(.white,in:Circle()).foregroundStyle(.black)}.frame(width:27,height:27).clipShape(Circle())
                            Text(p.name.components(separatedBy:" ").last ?? p.name).font(.system(size:10,weight:.semibold)).lineLimit(1).foregroundStyle(.white)
                        }.frame(width:76).position(x:24+(w-48)*y,y:20+(h-40)*(1-x))
                    }
                }
            }
        }.frame(height:390).accessibilityHidden(true)
    }
}
struct FootballStatsView:View {
    let stats:[PitchTeamStat];let home:String;let away:String
    var body:some View {
        LazyVStack(alignment:.leading,spacing:12){
            HStack{Text(home).font(.subheadline.weight(.semibold));Spacer();Text(away).font(.subheadline.weight(.semibold))}
            ForEach(Array(Set(stats.map(\.group))).sorted(),id:\.self){group in
                VStack(alignment:.leading,spacing:0){
                    Text(group).font(.headline).padding(12)
                    ForEach(stats.filter{$0.group==group}){stat in
                        VStack(spacing:6){
                            HStack{Text(stat.home ?? "–").font(.subheadline.monospacedDigit().weight(.semibold));Spacer();Text(stat.title).font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary);Spacer();Text(stat.away ?? "–").font(.subheadline.monospacedDigit().weight(.semibold))}
                            if let h=Double((stat.home ?? "").replacingOccurrences(of:"%",with:"")),let a=Double((stat.away ?? "").replacingOccurrences(of:"%",with:"")),h>=0,a>=0,h+a>0{
                                GeometryReader{g in HStack(spacing:3){Capsule().fill(Theme.accent).frame(width:max(0,(g.size.width-3)*h/(h+a)));Capsule().fill(Color.blue.opacity(0.65)).frame(width:max(0,(g.size.width-3)*a/(h+a)))}}.frame(height:5)
                            }
                        }.padding(12)
                        Divider().padding(.leading,12)
                    }
                }.background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
            }
        }
    }
}
struct FootballPlayersView:View {
    let lineups:PitchLineups;let home:String;let away:String
    @State private var selected=0
    var body:some View{
        VStack(alignment:.leading,spacing:12){
            Picker("Team",selection:$selected){Text(home).tag(0);Text(away).tag(1)}.pickerStyle(.segmented)
            if let side=selected==0 ? lineups.home:lineups.away {
                ForEach(side.starters+side.substitutes){player in
                    NavigationLink{PlayerMatchProfileView(player:player,team:selected==0 ? home:away)}label:{
                        HStack{OfficialImage(media:player.officialMedia){Text(player.number ?? "–").font(.caption.monospacedDigit().bold()).foregroundStyle(Theme.accent)}.frame(width:28,height:28);Text(player.name).font(.subheadline.weight(.medium));Spacer();Image(systemName:"chevron.right").foregroundStyle(.secondary)}
                            .padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
                    }.buttonStyle(.plain).accessibilityIdentifier("player-profile-"+player.id)
                }
            }else{EmptyPanel(icon:"person",title:"Player statistics unavailable",detail:"This team has no published data yet.")}
        }
    }
}
