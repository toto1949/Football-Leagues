import SwiftUI
import UIKit

struct ScoreStatus:View {
    @EnvironmentObject private var store:MatchdayStore
    var label:String {
        if store.dataMode == "demo" {return "DEMO • fictional clubs, not real results"}
        if store.stale{return "Cached scores • may be outdated"}
        switch store.dataMode {
        case "live": return "Live data · refreshes every minute"
        case "delayed": return "Delayed scores"
        default: return "Connecting to match service"
        }
    }
    var body:some View {
        HStack(spacing:6){
            Circle().fill(store.dataMode=="live" && !store.stale ? Theme.accent:Theme.muted).frame(width:7,height:7)
            Text(label).font(.caption.weight(.medium))
            Spacer(minLength:4)
            if let updated=store.updatedAt{Text(updated,style:.relative).font(.caption2).accessibilityLabel("Last updated")}
        }.foregroundStyle(Theme.muted)
    }
}
struct DateRail:View {
    @EnvironmentObject private var store:MatchdayStore
    var dayLimit=14
    var leagueSchedule=false
    @State private var calendarOpen=false
    private var today:Date{MatchDate.calendar.startOfDay(for:Date())}
    private var range:ClosedRange<Date>{MatchDate.shifted(today,-dayLimit)...MatchDate.shifted(today,dayLimit)}
    private var selectedOffset:Int{MatchDate.calendar.dateComponents([.day],from:today,to:MatchDate.calendar.startOfDay(for:store.date)).day ?? 0}
    private var offsets:[Int]{
        let start=max(-dayLimit,min(dayLimit-4,selectedOffset-2));return Array(start...start+4)
    }
    private func dayTitle(_ date:Date)->String{
        if MatchDate.key(date)==MatchDate.key(today){return "Today"}
        let f=DateFormatter();f.calendar=MatchDate.calendar;f.timeZone=MatchDate.calendar.timeZone;f.setLocalizedDateFormatFromTemplate("EEE");return f.string(from:date)
    }
    private func dayNumber(_ date:Date)->String{
        let f=DateFormatter();f.calendar=MatchDate.calendar;f.timeZone=MatchDate.calendar.timeZone;f.setLocalizedDateFormatFromTemplate("d MMM");return f.string(from:date)
    }
    var body:some View {
        HStack(spacing:2){
            Button{store.selectDate(MatchDate.shifted(store.date,-1),limit:dayLimit)}label:{Image(systemName:"chevron.left").frame(width:30,height:44)}
                .accessibilityLabel("Previous match day").disabled(selectedOffset <= -dayLimit)
            ForEach(offsets,id:\.self){offset in
                let date=MatchDate.shifted(today,offset), selected=MatchDate.key(date)==MatchDate.key(store.date)
                Button{store.selectDate(date,limit:dayLimit)}label:{
                    VStack(spacing:4){
                        Text(dayTitle(date)).font(.caption2.weight(.medium))
                        Text(dayNumber(date)).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }.frame(maxWidth:.infinity,minHeight:48)
                        .foregroundStyle(selected ? Theme.accent : Color.primary)
                        .background(selected ? Theme.accent.opacity(0.13) : Color.clear,in:RoundedRectangle(cornerRadius:10))
                }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : []).accessibilityLabel(dayTitle(date)+" "+dayNumber(date))
            }
            Button{calendarOpen=true}label:{Image(systemName:"calendar").frame(width:36,height:44)}
                .accessibilityLabel("Choose match date")
            Button{store.selectDate(MatchDate.shifted(store.date,1),limit:dayLimit)}label:{Image(systemName:"chevron.right").frame(width:30,height:44)}
                .accessibilityLabel("Next match day").disabled(selectedOffset >= dayLimit)
        }.padding(6).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
            .sheet(isPresented:$calendarOpen){
                NavigationStack{
                    VStack{
                        DatePicker("Match date",selection:Binding(get:{store.date},set:{store.selectDate($0,limit:dayLimit)}),in:range,displayedComponents:.date)
                            .datePickerStyle(.graphical).environment(\.timeZone,MatchDate.calendar.timeZone).padding()
                        Text(leagueSchedule ? "Games are grouped by the provider’s schedule date. Start times use your local time." : "Match dates are shown in UTC. Kickoff times use your local time.").font(.footnote).foregroundStyle(.secondary).padding()
                        Spacer()
                    }.navigationTitle("Choose date").toolbar{ToolbarItem(placement:.confirmationAction){Button("Done"){calendarOpen=false}}}
                }.presentationDetents([.medium,.large])
            }
    }
}
struct ScoresView: View {
    @EnvironmentObject private var store:MatchdayStore
    @State private var sportsOpen=false
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12){
                ScoreStatus()
                if store.liveScores.values.contains(where:{$0.isFresh()}){
                    Label("Live match snapshots where available",systemImage:"bolt.circle.fill").font(.caption).foregroundStyle(Theme.accent)
                }
                DateRail()
                Picker("Match status",selection:$store.filter){
                    ForEach(MatchFilter.allCases){filter in
                        Text(filter == .live && store.dataMode != "live" ? "In play" : filter.rawValue).tag(filter)
                    }
                }.pickerStyle(.segmented)
                HStack {
                    Text(store.visibleMatches.count == 1 ? "1 match" : "\(store.visibleMatches.count) matches").font(.subheadline.weight(.semibold))
                    Spacer()
                    Menu{
                        Button("All competitions"){store.competition=""}
                        ForEach(store.options){c in Button(c.name){store.competition=c.code}}
                    }label:{Label(store.options.first(where:{$0.code==store.competition})?.name ?? "All leagues",systemImage:"line.3.horizontal.decrease").font(.subheadline).lineLimit(1)}
                    Button{Task{await store.load()}}label:{Image(systemName:"arrow.clockwise").frame(width:36,height:36)}.accessibilityLabel("Refresh matches")
                }
                if store.loading && store.matches.isEmpty {ProgressView("Loading matches…").frame(maxWidth:.infinity).padding(36)}
                if let error=store.error {
                    VStack(alignment:.leading,spacing:8){Label(error,systemImage:"wifi.exclamationmark").font(.subheadline);Button("Try again"){Task{await store.load()}}.buttonStyle(.bordered)}
                        .frame(maxWidth:.infinity,alignment:.leading).padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
                }
                if store.visibleMatches.isEmpty && !store.loading && store.error==nil {
                    EmptyPanel(icon:"sportscourt",title:"No matches to show",detail:"Choose another date or league, or clear your filters.")
                    if !store.competition.isEmpty || store.filter != .all || !store.search.isEmpty{
                        Button("Clear filters"){store.competition="";store.filter = .all;store.search=""}.frame(maxWidth:.infinity)
                    }
                }
                ForEach(store.groups){group in
                    CompetitionSection(group:group)
                }
                Text("Football data provided by the Football-Data.org API").font(.caption2).foregroundStyle(Theme.muted).padding(.vertical,8)
            }.padding(.horizontal,14).padding(.vertical,10)
        }.background(Theme.dark.ignoresSafeArea())
        .navigationTitle("Matches").navigationBarTitleDisplayMode(.inline)
        .toolbar{
            ToolbarItem(placement:.topBarLeading){
                Button{sportsOpen=true}label:{Label(store.sport.title,systemImage:store.sport.icon).font(.subheadline.weight(.semibold))}
                    .accessibilityLabel("Choose sport")
            }
            ToolbarItemGroup(placement:.topBarTrailing){
                NavigationLink{AlertsView()}label:{Image(systemName:"bell")}.accessibilityLabel("Match reminders")
                Button{store.selectDate(Date())}label:{Text("Today").font(.subheadline.weight(.semibold))}
            }
        }
        .sheet(isPresented:$sportsOpen){SportPicker()}
        .searchable(text:$store.search,prompt:"Search clubs or leagues")
        .navigationDestination(for:FootballMatch.self){MatchDetail(match:$0)}
        .refreshable{await store.load()}
    }
}
struct MultiScoresView:View {
    @EnvironmentObject private var store:MatchdayStore
    @EnvironmentObject private var multi:MultiSportsStore
    @State private var sportsOpen=false
    var body:some View{
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12){
                HStack(spacing:6){
                    Circle().fill(multi.stale ? Color.secondary:Theme.accent).frame(width:7,height:7)
                    Text(multi.stale ? "Cached scores • may be outdated" : multi.updatedAt == nil ? "Connecting to scores" : "Best-effort live scores").font(.caption.weight(.medium))
                    Spacer()
                    if let at=multi.updatedAt{Text(at,style:.relative).font(.caption2).accessibilityLabel("Last updated")}
                }.foregroundStyle(Theme.muted)
                DateRail(dayLimit:366,leagueSchedule:true)
                Picker("Game status",selection:$multi.filter){ForEach(SportGameFilter.allCases){Text($0.rawValue).tag($0)}}.pickerStyle(.segmented)
                HStack{
                    Text("\(multi.visible.count) games").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("Provider updates may lag").font(.caption2).foregroundStyle(.secondary)
                    Button{Task{await multi.load(on:store.date)}}label:{Image(systemName:"arrow.clockwise").frame(width:36,height:36)}.accessibilityLabel("Refresh games")
                }
                if multi.loading&&multi.games.isEmpty{ProgressView("Loading games…").frame(maxWidth:.infinity).padding(36)}
                if let error=multi.error {
                    VStack(alignment:.leading,spacing:8){Label(error,systemImage:"wifi.exclamationmark").font(.subheadline);Button("Try again"){Task{await multi.load(on:store.date)}}.buttonStyle(.bordered)}
                        .frame(maxWidth:.infinity,alignment:.leading).padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
                }
                if multi.visible.isEmpty && !multi.loading && multi.error==nil{
                    EmptyPanel(icon:multi.selected.icon,title:"No games to show",detail:"Try another date or filter. Some leagues have off-season breaks.")
                }
                if !multi.visible.isEmpty{
                    VStack(spacing:0){
                        NavigationLink{SportCompetitionProfileView(sport:multi.selected)}label:{
                            HStack{Image(systemName:multi.selected.icon).foregroundStyle(Theme.accent);Text(multi.selected.leagueTitle).font(.headline);Spacer();Text("UNITED STATES").font(.caption2).foregroundStyle(.secondary);Image(systemName:"chevron.right").font(.caption)}
                        }.buttonStyle(.plain).padding(12).accessibilityIdentifier("sport-competition-profile")
                        Divider()
                        ForEach(multi.visible){game in
                            HStack(spacing:0){
                                NavigationLink(value:game){SportGameRow(game:game)}.buttonStyle(.plain).accessibilityIdentifier("sport-game-"+game.id)
                                Button{multi.toggleSaved(game)}label:{Image(systemName:multi.isSaved(game) ? "star.fill":"star").frame(width:44,height:58)}
                                    .buttonStyle(.plain).foregroundStyle(multi.isSaved(game) ? Theme.accent : Color.secondary)
                                    .accessibilityLabel((multi.isSaved(game) ? "Unsave ":"Save ")+game.home.name+" versus "+game.away.name)
                            }
                            if game.id != multi.visible.last?.id{Divider().padding(.leading,12)}
                        }
                    }.background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
                }
                Text("Sports data: BALLDONTLIE. Best-effort updates; not an official league feed.").font(.caption2).foregroundStyle(.secondary)
            }.padding(.horizontal,14).padding(.vertical,10)
        }.background(Theme.dark.ignoresSafeArea())
            .navigationTitle(multi.selected.leagueTitle).navigationBarTitleDisplayMode(.inline)
            .toolbar{
                ToolbarItem(placement:.topBarLeading){Button{sportsOpen=true}label:{Label(multi.selected.title,systemImage:multi.selected.icon)}.accessibilityLabel("Choose sport")}
                ToolbarItemGroup(placement:.topBarTrailing){
                    NavigationLink{AlertsView()}label:{Image(systemName:"bell")}.accessibilityLabel("Match reminders")
                    Button("Today"){store.selectDate(Date(),limit:366)}
                }
            }
            .sheet(isPresented:$sportsOpen){SportPicker()}
            .searchable(text:$multi.search,prompt:"Search teams")
            .navigationDestination(for:SportGame.self){SportGameDetail(game:$0)}
            .refreshable{await multi.load(on:store.date)}
    }
}
struct SportGameRow:View {
    let game:SportGame
    var body:some View{
        HStack(spacing:10){
            VStack(spacing:4){
                if game.isScheduled{Text(game.startsAt,format:.dateTime.hour().minute()).font(.caption.weight(.semibold)).monospacedDigit()}
                Text(game.statusLabel).font(.caption2.weight(.semibold)).foregroundStyle(game.isInPlay ? Theme.accent:Theme.muted)
                    .lineLimit(2).minimumScaleFactor(0.75)
            }.frame(width:58)
            Rectangle().fill(Color.secondary.opacity(0.18)).frame(width:1,height:44)
            VStack(spacing:6){teamRow(game.home,game.homeScore);teamRow(game.away,game.awayScore)}
        }.padding(.vertical,9).padding(.horizontal,10).frame(minHeight:72)
            .contentShape(Rectangle()).accessibilityElement(children:.combine)
    }
    private func teamRow(_ team:SportParticipant,_ score:Int?)->some View {
        HStack(spacing:8){
            SportBadge(team:team,compact:true)
            Text(team.name).font(.subheadline.weight(.medium)).lineLimit(2)
            Spacer(minLength:6)
            if let score{Text(String(score)).font(.body.monospacedDigit().weight(.semibold)).foregroundStyle(game.isInPlay ? Theme.accent:Color.primary)}
        }
    }
}
struct SportGameDetail:View {
    @EnvironmentObject private var multi:MultiSportsStore
    @EnvironmentObject private var store:MatchdayStore
    @EnvironmentObject private var alerts:AlertManager
    let game:SportGame
    private var target:ReminderTarget{.init(game:current)}
    private var fresh:Bool{multi.selected==game.sport&&multi.games.contains(where:{$0.id==game.id})&&multi.scheduleIsFresh(on:store.date)}
    var current:SportGame{multi.games.first(where:{$0.id==game.id}) ?? multi.saved[game.id] ?? game}
    var body:some View{
        ScrollView{
            VStack(alignment:.leading,spacing:16){
                VStack(spacing:12){
                    NavigationLink{SportCompetitionProfileView(sport:current.sport)}label:{Label(current.league,systemImage:"chevron.right").font(.headline)}.buttonStyle(.plain)
                    HStack(alignment:.center,spacing:8){
                        NavigationLink{SportTeamProfileView(team:current.home,sport:current.sport)}label:{VStack{SportBadge(team:current.home);Text(current.home.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)}}.buttonStyle(.plain).frame(maxWidth:.infinity).accessibilityIdentifier("sport-home-profile")
                        VStack{
                            if let h=current.homeScore,let a=current.awayScore{Text("\(h) : \(a)").font(.title.monospacedDigit().bold())}
                            else{Text(current.startsAt,format:.dateTime.hour().minute()).font(.title3.monospacedDigit().bold())}
                            Text(current.statusLabel).font(.caption).foregroundStyle(.secondary)
                        }
                        NavigationLink{SportTeamProfileView(team:current.away,sport:current.sport)}label:{VStack{SportBadge(team:current.away);Text(current.away.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)}}.buttonStyle(.plain).frame(maxWidth:.infinity).accessibilityIdentifier("sport-away-profile")
                    }
                    Button{multi.toggleSaved(current)}label:{Label(multi.isSaved(current) ? "Game saved":"Save game",systemImage:multi.isSaved(current) ? "star.fill":"star").frame(maxWidth:.infinity)}.buttonStyle(.bordered)
                }.padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:16))
                if alerts.hasReminder(target)||(current.isScheduled&&fresh){GameReminderButton(target:target,fresh:fresh)}
                Text("Game information").font(.headline)
                Label(current.startsAt.formatted(date:.abbreviated,time:.shortened),systemImage:"calendar")
                if let venue=current.venue{Label(venue,systemImage:"mappin")}
                Text(multi.games.contains(where:{$0.id==current.id}) && !multi.stale ? "Best-effort score updates; provider data can lag." : "Saved or cached snapshot • scores may be outdated.").font(.footnote).foregroundStyle(.secondary)
                Text("Kickoff reminders are delivered locally. Continuous background score alerts are not enabled for this feed.").font(.caption).foregroundStyle(.secondary)
            }.padding()
        }.background(Theme.dark.ignoresSafeArea()).navigationTitle("Game details").navigationBarTitleDisplayMode(.inline).task{await alerts.refreshPending()}
    }
}
struct CompetitionSection:View {
    @EnvironmentObject private var store:MatchdayStore
    let group:MatchCompetitionGroup
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:10){
                CompetitionBadge(media:group.competition.officialMedia,symbol:group.competition.hasLeagueTable ? "trophy.fill":"globe.europe.africa.fill")
                NavigationLink{FootballCompetitionProfileView(competition:group.competition)}label:{
                    VStack(alignment:.leading,spacing:2){
                        HStack{Text(group.competition.name).font(.subheadline.weight(.semibold));Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.secondary)}
                        Text(group.competition.region.uppercased()).font(.caption2).tracking(0.6).foregroundStyle(Theme.muted)
                    }
                }.buttonStyle(.plain).accessibilityIdentifier("competition-profile-\(group.id)")
                Spacer()
                Button{store.togglePin(group.competition)}label:{
                    Image(systemName:store.isPinned(group.competition) ? "pin.fill":"pin").frame(width:40,height:44)
                }.buttonStyle(.plain).foregroundStyle(store.isPinned(group.competition) ? Theme.accent : Color.secondary)
                    .accessibilityIdentifier("pin-\(group.id)")
                    .accessibilityLabel((store.isPinned(group.competition) ? "Unpin ":"Pin ")+group.competition.name)
            }.padding(.horizontal,12)
            Divider()
            ForEach(group.matches){match in
                HStack(spacing:0){
                    NavigationLink(value:match){MatchCard(match:match)}.buttonStyle(.plain).accessibilityIdentifier("match-\(match.id)")
                    Button{store.toggleSaved(match)}label:{
                        Image(systemName:store.isSaved(match) ? "star.fill":"star").frame(width:44,height:58)
                    }.buttonStyle(.plain).foregroundStyle(store.isSaved(match) ? Theme.accent : Color.secondary)
                        .accessibilityIdentifier("save-\(match.id)")
                        .accessibilityLabel((store.isSaved(match) ? "Unsave ":"Save ")+match.home.name+" versus "+match.away.name)
                }
                if match.id != group.matches.last?.id {Divider().padding(.leading,14)}
            }
        }.background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
    }
}
struct ClubBadge:View{
    let team:FootballTeam
    var compact=false
    var body:some View{
        OfficialImage(media:team.officialMedia){
            Text(team.initials).font(.system(size:compact ? 8:12,weight:.bold,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Theme.accent)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(Theme.accent.opacity(0.12),in:RoundedRectangle(cornerRadius:compact ? 6:12))
        }.frame(width:compact ? 24:46,height:compact ? 24:46).accessibilityHidden(true)
    }
}
struct SportBadge:View{
    let team:SportParticipant
    var compact=false
    var body:some View{
        OfficialImage(media:team.officialMedia){
            Text(team.initials).font(.system(size:compact ? 8:13,weight:.bold,design:.rounded))
                .foregroundStyle(Theme.accent).frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(Theme.accent.opacity(0.12),in:RoundedRectangle(cornerRadius:8))
        }.frame(width:compact ? 24:46,height:compact ? 24:46).accessibilityHidden(true)
    }
}
struct CompetitionBadge:View{
    let media:OfficialMedia?
    let symbol:String
    var body:some View{
        OfficialImage(media:media){Image(systemName:symbol).font(.system(size:15)).foregroundStyle(Theme.accent).frame(maxWidth:.infinity,maxHeight:.infinity).background(Theme.accent.opacity(0.10),in:RoundedRectangle(cornerRadius:8))}
            .frame(width:32,height:32).accessibilityHidden(true)
    }
}
struct MatchCard:View {
    @EnvironmentObject private var store:MatchdayStore
    let match:FootballMatch
    private var current:FootballMatch{store.resolved(match)}
    private var status:String {
        if let score=store.score(for:match.id){return score.live ? (score.clock ?? "LIVE") : "FT"}
        if current.isLive && store.dataMode != "live" {return "IN PLAY"}
        return current.statusLabel
    }
    var body:some View {
        HStack(spacing:10){
            VStack(spacing:4){
                if current.isFinal || current.isLive{Text(status).font(.caption2.weight(.semibold)).foregroundStyle(current.isLive ? Theme.accent : Theme.muted)}
                else {Text(current.utcDate,format:.dateTime.hour().minute()).font(.caption.weight(.semibold)).monospacedDigit();Text(current.isUpcoming ? "Upcoming":status).font(.caption2).foregroundStyle(Theme.muted).lineLimit(1)}
            }.frame(width:55)
            Rectangle().fill(Color.secondary.opacity(0.18)).frame(width:1,height:44)
            VStack(spacing:6){
                teamRow(current.home,score:current.homeScore)
                teamRow(current.away,score:current.awayScore)
            }
        }.padding(.vertical,9).padding(.horizontal,10).frame(minHeight:72)
            .contentShape(Rectangle()).accessibilityElement(children:.combine)
    }
    private func teamRow(_ team:FootballTeam,score:Int?)->some View {
        HStack(spacing:8){
            ClubBadge(team:team,compact:true)
            Text(team.name).font(.subheadline.weight(.medium)).lineLimit(2)
            Spacer(minLength:6)
            if let score{Text(String(score)).font(.body.monospacedDigit().weight(.semibold)).foregroundStyle(current.isLive ? Theme.accent : Color.primary)}
        }
    }
}
