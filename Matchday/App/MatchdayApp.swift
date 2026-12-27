import SwiftUI
import UIKit
import UserNotifications

@main struct MatchdayApp: App {
    @UIApplicationDelegateAdaptor(FootballAppDelegate.self) private var delegate
    @StateObject private var store=MatchdayStore()
    @StateObject private var alerts=AlertManager()
    @StateObject private var multi=MultiSportsStore()
    @AppStorage("matchdayAppearance") private var appearance="System"
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            RootTabs()
                .environmentObject(store).environmentObject(alerts).environmentObject(multi)
                .tint(Theme.accent)
                .preferredColorScheme(appearance == "Dark" ? .dark : appearance == "Light" ? .light : nil)
                .task { if alerts.enabled { await alerts.start(teams:store.favoriteIDs) } }
                .onReceive(NotificationCenter.default.publisher(for:.footballToken)){notification in if let token=notification.object as? String{Task{await alerts.receiveToken(token)}}}
                .onReceive(NotificationCenter.default.publisher(for:.footballRegistrationFailed)){_ in alerts.registrationFailed()}
                .onChange(of:store.favoriteIDs){_,ids in Task{await alerts.updateTeams(ids)}}
        }
    }
}
enum Theme {
    static let dark=Color(uiColor:.systemGroupedBackground)
    static let panel=Color(uiColor:.secondarySystemGroupedBackground)
    static let inset=Color(uiColor:.tertiarySystemFill)
    static let accent=Color(uiColor:UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red:0.34,green:0.91,blue:0.66,alpha:1) : UIColor(red:0.00,green:0.43,blue:0.27,alpha:1)
    })
    static let muted=Color.secondary
}
struct RootTabs:View {
    @EnvironmentObject private var store:MatchdayStore
    @EnvironmentObject private var multi:MultiSportsStore
    @Environment(\.scenePhase) private var phase
    @State private var tab=0
    var body:some View {
        TabView(selection:$tab) {
            NavigationStack{if multi.selected == .football {ScoresView()}else{MultiScoresView()}}.id(multi.selected).tabItem{Label("Matches",systemImage:"sportscourt")}.tag(0)
            NavigationStack{if multi.selected == .football{StandingsView().sportContextPicker()}else{SportCompetitionProfileView(sport:multi.selected,root:true).sportContextPicker()}}.id(multi.selected).tabItem{Label("Tables",systemImage:"list.number")}.tag(1)
            NavigationStack{FavoritesView().sportContextPicker()}.id(multi.selected).tabItem{Label("Following",systemImage:"star")}.tag(2)
            NavigationStack{SettingsView().sportContextPicker()}.id(multi.selected).tabItem{Label("Profile",systemImage:"person.crop.circle")}.tag(3)
        }
        .task {await multi.refreshCapabilities()}
        .task(id:multi.selected.rawValue+":"+MatchDate.key(store.date)) {
            if multi.selected == .football {await store.load()}else{await multi.load(on:store.date)}
        }
        .task(id:"\(phase)-\(tab)-\(multi.selected.rawValue)-\(MatchDate.key(store.date))") {
            guard phase == .active,tab == 0,MatchDate.key(store.date)==MatchDate.key(Date()) else{return}
            let seconds = multi.selected == .football ? 60 : 30
            while !Task.isCancelled {
                do{try await Task.sleep(for:.seconds(seconds))}catch{return}
                guard phase == .active,tab==0 else{return}
                if multi.selected == .football {await store.load()}else{await multi.load(on:store.date)}
            }
        }

    }
}
struct EmptyPanel:View {
    let icon:String;let title:String;let detail:String
    var body:some View {
        VStack(spacing:10){
            Image(systemName:icon).font(.system(size:31,weight:.medium)).foregroundStyle(Theme.accent)
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }.frame(maxWidth:.infinity).padding(28).background(Theme.panel,in:RoundedRectangle(cornerRadius:16))
    }
}
struct SportPicker:View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var multi:MultiSportsStore
    @EnvironmentObject private var store:MatchdayStore
    var body:some View {
        NavigationStack {
            List {
                Section("Available now"){
                    ForEach(SportKind.allCases.filter{multi.enabled.contains($0)}){sport in
                        Button{
                            if multi.selected != sport {store.selectDate(Date());multi.select(sport)}
                            dismiss()
                        }label:{
                            HStack{
                                Label(sport.title,systemImage:sport.icon)
                                Spacer()
                                if sport != .football{Text(sport.leagueTitle).font(.caption).foregroundStyle(.secondary)}
                                if multi.selected == sport{Image(systemName:"checkmark.circle.fill").foregroundStyle(Theme.accent)}
                            }
                        }.foregroundStyle(Color.primary).accessibilityIdentifier("choose-sport-"+sport.rawValue)
                    }
                }
                Section {
                    ForEach(SportKind.allCases.filter{!multi.enabled.contains($0)}){sport in
                        HStack{Label(sport.title,systemImage:sport.icon);Spacer();Text("Planned").font(.caption).foregroundStyle(Theme.muted)}
                            .foregroundStyle(.secondary)
                    }
                } header: {Text("Future sports")} footer: {Text("Additional sports will require separate licensed data providers. No scores are available for these sports yet.")}
            }.navigationTitle("Sports")
                .toolbar{ToolbarItem(placement:.confirmationAction){Button("Done"){dismiss()}}}
        }
    }
}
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
            ToolbarItem(placement:.topBarTrailing){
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
                ToolbarItem(placement:.topBarTrailing){Button("Today"){store.selectDate(Date(),limit:366)}}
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
            Text(team.initials).font(.system(size:8,weight:.bold,design:.rounded)).foregroundStyle(Theme.accent).frame(width:24,height:24).background(Theme.accent.opacity(0.12),in:RoundedRectangle(cornerRadius:6)).accessibilityHidden(true)
            Text(team.name).font(.subheadline.weight(.medium)).lineLimit(2)
            Spacer(minLength:6)
            if let score{Text(String(score)).font(.body.monospacedDigit().weight(.semibold)).foregroundStyle(game.isInPlay ? Theme.accent:Color.primary)}
        }
    }
}
struct SportGameDetail:View {
    @EnvironmentObject private var multi:MultiSportsStore
    let game:SportGame
    var current:SportGame{multi.games.first(where:{$0.id==game.id}) ?? multi.saved[game.id] ?? game}
    var body:some View{
        ScrollView{
            VStack(alignment:.leading,spacing:16){
                VStack(spacing:12){
                    NavigationLink{SportCompetitionProfileView(sport:current.sport)}label:{Label(current.league,systemImage:"chevron.right").font(.headline)}.buttonStyle(.plain)
                    HStack(alignment:.center,spacing:8){
                        NavigationLink{SportTeamProfileView(team:current.home,sport:current.sport)}label:{VStack{Text(current.home.initials).font(.title3.bold()).foregroundStyle(Theme.accent);Text(current.home.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)}}.buttonStyle(.plain).frame(maxWidth:.infinity).accessibilityIdentifier("sport-home-profile")
                        VStack{
                            if let h=current.homeScore,let a=current.awayScore{Text("\(h) : \(a)").font(.title.monospacedDigit().bold())}
                            else{Text(current.startsAt,format:.dateTime.hour().minute()).font(.title3.monospacedDigit().bold())}
                            Text(current.statusLabel).font(.caption).foregroundStyle(.secondary)
                        }
                        NavigationLink{SportTeamProfileView(team:current.away,sport:current.sport)}label:{VStack{Text(current.away.initials).font(.title3.bold()).foregroundStyle(Theme.accent);Text(current.away.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)}}.buttonStyle(.plain).frame(maxWidth:.infinity).accessibilityIdentifier("sport-away-profile")
                    }
                    Button{multi.toggleSaved(current)}label:{Label(multi.isSaved(current) ? "Game saved":"Save game",systemImage:multi.isSaved(current) ? "star.fill":"star").frame(maxWidth:.infinity)}.buttonStyle(.bordered)
                }.padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:16))
                Text("Game information").font(.headline)
                Label(current.startsAt.formatted(date:.abbreviated,time:.shortened),systemImage:"calendar")
                if let venue=current.venue{Label(venue,systemImage:"mappin")}
                Text(multi.games.contains(where:{$0.id==current.id}) && !multi.stale ? "Best-effort score updates; provider data can lag." : "Saved or cached snapshot • scores may be outdated.").font(.footnote).foregroundStyle(.secondary)
                Text("Additional statistics and push alerts are not enabled for this feed.").font(.caption).foregroundStyle(.secondary)
            }.padding()
        }.background(Theme.dark.ignoresSafeArea()).navigationTitle("Game details").navigationBarTitleDisplayMode(.inline)
    }
}
struct CompetitionSection:View {
    @EnvironmentObject private var store:MatchdayStore
    let group:MatchCompetitionGroup
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:10){
                Image(systemName:group.competition.hasLeagueTable ? "trophy.fill" : "globe.europe.africa.fill")
                    .font(.system(size:15)).foregroundStyle(Theme.accent)
                    .frame(width:32,height:32).background(Theme.accent.opacity(0.10),in:RoundedRectangle(cornerRadius:8))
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
        Text(team.initials).font(.system(size:compact ? 8:12,weight:.bold,design:.rounded))
            .lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Theme.accent)
            .frame(width:compact ? 24:46,height:compact ? 24:46)
            .background(Theme.accent.opacity(0.12),in:RoundedRectangle(cornerRadius:compact ? 6:12))
            .accessibilityHidden(true)
    }
}
struct MatchCard:View {
    @EnvironmentObject private var store:MatchdayStore
    let match:FootballMatch
    private var status:String {
        if match.isLive && store.dataMode != "live" {return "IN PLAY"}
        return match.statusLabel
    }
    var body:some View {
        HStack(spacing:10){
            VStack(spacing:4){
                if match.isFinal || match.isLive{Text(status).font(.caption2.weight(.semibold)).foregroundStyle(match.isLive ? Theme.accent : Theme.muted)}
                else {Text(match.utcDate,format:.dateTime.hour().minute()).font(.caption.weight(.semibold)).monospacedDigit();Text(match.isUpcoming ? "Upcoming":status).font(.caption2).foregroundStyle(Theme.muted).lineLimit(1)}
            }.frame(width:55)
            Rectangle().fill(Color.secondary.opacity(0.18)).frame(width:1,height:44)
            VStack(spacing:6){
                teamRow(match.home,score:match.homeScore)
                teamRow(match.away,score:match.awayScore)
            }
        }.padding(.vertical,9).padding(.horizontal,10).frame(minHeight:72)
            .contentShape(Rectangle()).accessibilityElement(children:.combine)
    }
    private func teamRow(_ team:FootballTeam,score:Int?)->some View {
        HStack(spacing:8){
            ClubBadge(team:team,compact:true)
            Text(team.name).font(.subheadline.weight(.medium)).lineLimit(2)
            Spacer(minLength:6)
            if let score{Text(String(score)).font(.body.monospacedDigit().weight(.semibold)).foregroundStyle(match.isLive ? Theme.accent : Color.primary)}
        }
    }
}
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
    @State private var message=""
    @State private var reminder=false
    @State private var tab=FootballDetailTab.summary
    var current:FootballMatch{store.matches.first(where:{$0.id==match.id}) ?? store.savedMatches[match.id] ?? match}
    var currentIsFresh:Bool{store.matches.contains(where:{$0.id==match.id}) && !store.stale && store.dataMode != "demo"}
    private var scoreHome:Int?{detail.freshLive ? detail.data?.homeScore ?? current.homeScore:current.homeScore}
    private var scoreAway:Int?{detail.freshLive ? detail.data?.awayScore ?? current.awayScore:current.awayScore}
    private var status:String{
        if detail.freshLive{return detail.data?.clock ?? "In play"}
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
            .task(id:current.id){reminder=await alerts.hasKickoffReminder(current)}
            .task(id:"\(current.id)-\(phase)"){
                guard phase == .active else{return}
                await detail.load(current)
                while !Task.isCancelled&&detail.shouldRefresh(current){
                    do{try await Task.sleep(for:.seconds(15))}catch{return}
                    guard phase == .active else{return}
                    await detail.load(current)
                }
            }
            .refreshable{await detail.load(current)}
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
            if detail.freshLive,let at=detail.data?.sourceFetchedAt{
                HStack(spacing:5){Circle().fill(Theme.accent).frame(width:7,height:7);Text("Live snapshot • PitchAPI").font(.caption.weight(.semibold));Spacer();Text(at,style:.relative).font(.caption2)}.foregroundStyle(Theme.accent)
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
        if reminder || (current.isUpcoming && currentIsFresh){
            Button{if reminder{alerts.cancelKickoff(current);reminder=false;message="Reminder canceled"}else{Task{let result=await alerts.scheduleKickoff(current);message=result;reminder=result=="Reminder set"}}}label:{Label(reminder ? "Cancel kickoff reminder":"Remind me 10 minutes before",systemImage:reminder ? "bell.slash":"bell").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent)
        }
        if !message.isEmpty{Text(message).font(.subheadline).foregroundStyle(Theme.muted)}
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
                HStack(spacing:11){Text(p.number ?? "–").font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(Theme.accent).frame(width:34,height:32).background(Theme.accent.opacity(0.12),in:RoundedRectangle(cornerRadius:7))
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
                            Text(p.number ?? "–").font(.caption.monospacedDigit().bold()).frame(width:27,height:27).background(.white,in:Circle()).foregroundStyle(.black)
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
                        HStack{Text(player.number ?? "–").font(.caption.monospacedDigit().bold()).foregroundStyle(Theme.accent).frame(width:28);Text(player.name).font(.subheadline.weight(.medium));Spacer();Image(systemName:"chevron.right").foregroundStyle(.secondary)}
                            .padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
                    }.buttonStyle(.plain).accessibilityIdentifier("player-profile-"+player.id)
                }
            }else{EmptyPanel(icon:"person",title:"Player statistics unavailable",detail:"This team has no published data yet.")}
        }
    }
}
struct StandingsView:View {
    @EnvironmentObject private var store:MatchdayStore
    @State private var league="PL"
    var body:some View {
        ScrollView{LazyVStack(alignment:.leading,spacing:10){
            HStack{
                VStack(alignment:.leading,spacing:3){
                    Text("FOOTBALL STANDINGS").font(.caption.weight(.semibold)).tracking(1.2).foregroundStyle(Theme.accent)
                    Picker("League",selection:$league){ForEach(LeagueOption.supported){Text($0.title).tag($0.id)}}.pickerStyle(.menu)
                    if let competition=FootballCompetition.catalog.first(where:{$0.code==league}){
                        NavigationLink{FootballCompetitionProfileView(competition:competition)}label:{Label("Competition profile",systemImage:"chevron.right").font(.caption.weight(.semibold))}
                    }
                }
                Spacer()
                Button{
                    if let c=FootballCompetition.catalog.first(where:{$0.code==league}){store.togglePin(c)}
                }label:{Image(systemName:store.pinnedCompetitions[league] != nil ? "pin.fill":"pin").padding(8)}
                    .accessibilityLabel(store.pinnedCompetitions[league] != nil ? "Unpin league":"Pin league")
            }.padding(12).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
            if store.standingsLoading{ProgressView("Loading standings…").frame(maxWidth:.infinity).padding(40)}
            if let error=store.standingsError{EmptyPanel(icon:"chart.bar.xaxis",title:"Standings",detail:error)}
            if !store.standings.isEmpty{
                HStack{Text("#").frame(width:29);Text("Club");Spacer();Text("P").frame(width:35);Text("GD").frame(width:35);Text("PTS").frame(width:42)}.font(.caption.weight(.semibold)).foregroundStyle(Theme.muted).padding(.horizontal,8)
                ForEach(store.standings){row in
                    NavigationLink{FootballTeamProfileView(team:row.team,competition:FootballCompetition.catalog.first(where:{$0.code==league}),standing:row)}label:{StandingRowView(row:row)}
                        .buttonStyle(.plain).accessibilityIdentifier("table-team-"+String(row.team.id))
                }
            }else if !store.standingsLoading && store.standingsError==nil{EmptyPanel(icon:"list.number",title:"No standings available",detail:"Try selecting another competition.")}
            Text("Football data provided by the Football-Data.org API").font(.caption).foregroundStyle(Theme.muted)
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Tables").task(id:league){await store.loadStandings(league)}.refreshable{await store.loadStandings(league)}
    }
}
struct FavoritesView:View{
    @EnvironmentObject private var store:MatchdayStore
    @EnvironmentObject private var multi:MultiSportsStore
    var body:some View{
        ScrollView{LazyVStack(alignment:.leading,spacing:12){
            Label(multi.selected == .football ? "Football following" : multi.selected.leagueTitle+" following",systemImage:multi.selected.icon)
                .font(.headline).foregroundStyle(Theme.accent).accessibilityIdentifier("following-sport")
            if multi.selected == .football{footballContent}else{multiContent}
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Following")
            .navigationDestination(for:FootballMatch.self){MatchDetail(match:$0)}
            .navigationDestination(for:SportGame.self){SportGameDetail(game:$0)}
    }
    @ViewBuilder private var footballContent:some View {
        if store.favorites.isEmpty && store.pinnedCompetitions.isEmpty && store.savedMatches.isEmpty {
            EmptyPanel(icon:"star",title:"Make matchday yours",detail:"Save a football match, pin a league, or follow your favorite clubs.")
        }else{
            if !store.pinnedCompetitions.isEmpty{
                Text("Pinned leagues").font(.headline)
                ForEach(store.pinnedCompetitions.keys.sorted(),id:\.self){code in
                    let c=FootballCompetition(code:code,name:store.pinnedCompetitions[code] ?? code)
                    HStack{NavigationLink{FootballCompetitionProfileView(competition:c)}label:{Label(c.name,systemImage:"trophy")}.buttonStyle(.plain);Spacer();Button{store.togglePin(c)}label:{Image(systemName:"pin.slash")}.accessibilityLabel("Unpin league")}
                        .padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
                }
            }
            if !store.savedMatches.isEmpty{
                Text("Saved matches").font(.headline)
                Text("Saved fixtures may be older than the selected day's scores.").font(.caption).foregroundStyle(.secondary)
                ForEach(store.savedMatches.values.sorted{$0.utcDate<$1.utcDate}){m in
                    HStack{NavigationLink(value:m){MatchCard(match:m)}.buttonStyle(.plain);Button{store.toggleSaved(m)}label:{Image(systemName:"star.fill").padding(8)}.accessibilityLabel("Unsave match")}
                        .background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
                }
            }
            if !store.favorites.isEmpty{Text("Your clubs").font(.headline)}
            ForEach(store.favorites.keys.sorted(),id:\.self){id in
                let club=FootballTeam(id:id,name:store.favorites[id] ?? "Club",code:"")
                HStack{NavigationLink{FootballTeamProfileView(team:club,competition:nil)}label:{Text(club.name)}.buttonStyle(.plain);Spacer();Button{store.toggle(club)}label:{Image(systemName:"star.slash")}.accessibilityLabel("Unfollow club")}
                    .padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
            }
            Text("Selected day's matches").font(.headline)
            if store.followedMatches.isEmpty{Text("No matches for your follows on this day.").foregroundStyle(Theme.muted)}
            ForEach(store.followedMatches){m in NavigationLink(value:m){MatchCard(match:m)}.buttonStyle(.plain).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
        }
    }
    @ViewBuilder private var multiContent:some View{
        let sport=multi.selected
        if multi.savedForSelected.isEmpty && multi.followedTeamsForSelected.isEmpty && !multi.pinnedSports.contains(sport){
            EmptyPanel(icon:"star",title:"Follow "+sport.leagueTitle,detail:"Save a game, follow a team, or pin the competition. Other sports' follows are kept separately.")
        }else{
            if multi.pinnedSports.contains(sport){
                Text("Pinned leagues").font(.headline)
                HStack{NavigationLink{SportCompetitionProfileView(sport:sport)}label:{Label(sport.leagueTitle,systemImage:"trophy")}.buttonStyle(.plain);Spacer();Button{multi.togglePin(sport)}label:{Image(systemName:"pin.slash")}.accessibilityLabel("Unpin league")}
                    .padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
            }
            if !multi.followedTeamsForSelected.isEmpty{Text("Your teams").font(.headline)}
            ForEach(multi.followedTeamsForSelected){team in
                HStack{NavigationLink{SportTeamProfileView(team:team,sport:sport)}label:{Text(team.name)}.buttonStyle(.plain);Spacer();Button{multi.toggleFollow(team)}label:{Image(systemName:"star.slash")}.accessibilityLabel("Unfollow team")}
                    .padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
            }
            if !multi.savedForSelected.isEmpty{Text("Saved sports games").font(.headline)}
            ForEach(multi.savedForSelected){g in HStack{
                NavigationLink(value:g){SportGameRow(game:g)}.buttonStyle(.plain)
                Button{multi.toggleSaved(g)}label:{Image(systemName:"star.fill").padding(8)}.accessibilityLabel("Unsave game")
            }.background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
            Text("Selected day's games").font(.headline)
            if multi.followedGames.isEmpty{Text("No games for your follows on this day.").foregroundStyle(.secondary)}
            ForEach(multi.followedGames){g in NavigationLink(value:g){SportGameRow(game:g)}.buttonStyle(.plain).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
        }
    }
}
struct SettingsView:View {
    @EnvironmentObject private var store:MatchdayStore
    @EnvironmentObject private var multi:MultiSportsStore
    @AppStorage("matchdayDisplayName") private var displayName=""
    @EnvironmentObject private var alerts:AlertManager
    @AppStorage("matchdayAppearance") private var appearance="System"
    var body:some View{
        List{
            Section("Your profile"){
                HStack(spacing:14){Image(systemName:"person.crop.circle.fill").font(.system(size:52)).foregroundStyle(Theme.accent)
                    VStack(alignment:.leading){Text(displayName.isEmpty ? "Sports fan":displayName).font(.title3.bold());Text(multi.selected.title).font(.caption).foregroundStyle(.secondary)}}
                TextField("Display name (optional)",text:$displayName).textContentType(.nickname)
                LabeledContent("Followed teams",value:String(multi.selected == .football ? store.favorites.count:multi.followedTeamsForSelected.count))
                LabeledContent("Saved games",value:String(multi.selected == .football ? store.savedMatches.count:multi.savedForSelected.count))
                LabeledContent("Pinned competitions",value:String(multi.selected == .football ? store.pinnedCompetitions.count:multi.pinnedSports.contains(multi.selected) ? 1:0))
                Text("Your profile and preferences stay on this device.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Appearance"){
                Picker("Theme",selection:$appearance){ForEach(["System","Light","Dark"],id:\.self){Text($0)}}
            }
            Section("Match alerts"){
                if multi.selected != .football {
                    Text("Live score alerts are not enabled for "+multi.selected.leagueTitle+".")
                }else{
                Text("Kickoff reminders are available for upcoming fixtures. Live score alerts require a live data plan and an available push service.")
                Text(alerts.status).foregroundStyle(Theme.muted)
                Button(alerts.enabled ? "Turn off live alerts":"Enable live alerts"){Task{if alerts.enabled{await alerts.stop()}else{await alerts.start(teams:store.favoriteIDs)}}}.disabled(!alerts.enabled && store.dataMode != "live")
                Button("Open notification settings"){if let url=URL(string:UIApplication.openSettingsURLString){UIApplication.shared.open(url)}}
                }
            }
            Section("Data and privacy"){
                Text("Club favorites, pinned competitions and saved matches and sports games are stored on your device. If you opt into live alerts, your device token and followed club IDs are stored on the alert server. Turning alerts off removes that subscription.")
                Text("Football scores are delayed on the current plan. NBA, NFL and MLB use best-effort updates when available; no real-time push alerts for these leagues.")
                Text("Optional profile photographs are requested from Wikimedia Commons and credited with their individual licenses. Official logos are not included. Honours use selected sourced records and may be incomplete.")
                Link("Wikidata and Wikimedia Commons",destination:URL(string:"https://www.wikidata.org/wiki/Wikidata:Licensing")!)
                Link("Football data provided by the Football-Data.org API",destination:URL(string:"https://www.football-data.org")!)
                Link("Other sports data: BALLDONTLIE",destination:URL(string:"https://www.balldontlie.io")!)
                if let url=URL(string:Bundle.main.object(forInfoDictionaryKey:"FOOTBALL_PRIVACY_URL") as? String ?? ""),url.scheme=="https"{Link("Privacy policy",destination:url)}
            }
            Section("About"){Text("Football Leagues");Text("Version "+(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1.0"));Link("Support and feedback",destination:URL(string:"https://github.com/toto1949/Football-Leagues/issues")!)}
        }.navigationTitle("Profile")
    }
}

private struct SportContextModifier:ViewModifier {
    @EnvironmentObject private var multi:MultiSportsStore
    @State private var showing=false
    func body(content:Content)->some View {
        content.toolbar {
            ToolbarItem(placement:.topBarLeading){
                Button{showing=true}label:{Label(multi.selected.title,systemImage:multi.selected.icon).font(.subheadline.weight(.semibold))}
                    .accessibilityLabel("Choose sport")
            }
        }.sheet(isPresented:$showing){SportPicker()}
    }
}
private extension View {
    func sportContextPicker()->some View{modifier(SportContextModifier())}
}
struct ProfileHeader:View {
    let name:String
    let subtitle:String
    let icon:String
    var abbreviation:String?=nil
    var photo:LicensedProfilePhoto?=nil
    var photoLoading=false
    var body:some View{
        VStack(spacing:10){
            if let photo,let url=photo.imageURL{
                AsyncImage(url:url){phase in
                    switch phase{
                    case .success(let picture):
                        picture.resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:235)
                            .accessibilityLabel("Editorial photo of "+name).accessibilityIdentifier("profile-editorial-photo")
                    case .empty:placeholder.overlay(alignment:.bottomTrailing){ProgressView().controlSize(.small)}
                    case .failure:placeholder
                    @unknown default:placeholder
                    }
                }.frame(maxWidth:.infinity)
                VStack(spacing:3){
                    if let source=photo.creditURL{Link("Photo: "+photo.author,destination:source).accessibilityIdentifier("profile-photo-credit")}
                    else{Text("Photo: "+photo.author)}
                    if let terms=photo.termsURL{Link(photo.license,destination:terms)}else{Text(photo.license)}
                    Text("Wikimedia Commons · "+photo.title).lineLimit(2)
                }.font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }else{
                placeholder
                if photoLoading{ProgressView().controlSize(.small).accessibilityLabel("Loading verified photo")}
            }
            Text(name).font(.title2.bold()).multilineTextAlignment(.center)
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(maxWidth:.infinity).padding(18).background(Theme.panel,in:RoundedRectangle(cornerRadius:18))
    }
    private var placeholder:some View{
        ZStack{
            RoundedRectangle(cornerRadius:20).fill(Theme.accent.opacity(0.12)).frame(width:80,height:80)
            if let abbreviation{Text(abbreviation).font(.title2.bold()).foregroundStyle(Theme.accent).lineLimit(1).minimumScaleFactor(0.5)}
            else{Image(systemName:icon).font(.system(size:34,weight:.medium)).foregroundStyle(Theme.accent)}
        }.accessibilityHidden(true)
    }
}
struct ProfileHonours:View{
    @ObservedObject var enrichment:ProfileEnrichmentStore
    let player:Bool
    var retry:()->Void
    @State private var expanded=false
    var body:some View{
        VStack(alignment:.leading,spacing:10){
            Label(player ? "Player achievements":"Honours & achievements",systemImage:"trophy.fill")
                .font(.headline).foregroundStyle(Theme.accent).accessibilityIdentifier("profile-achievements-heading")
            if enrichment.loading && enrichment.data==nil{
                ProgressView("Checking recorded honours…").frame(maxWidth:.infinity).padding(16)
            }else if let data=enrichment.data,!data.achievements.isEmpty{
                ForEach(Array(data.achievements.prefix(expanded ? data.achievements.count:5))){record in
                    if let url=record.link{
                        Link(destination:url){honourRow(record)}.buttonStyle(.plain)
                    }else{honourRow(record)}
                }
                if data.achievements.count>5{Button(expanded ? "Show fewer":"Show more recorded honours"){expanded.toggle()}.font(.subheadline.weight(.semibold))}
                Text(data.partial==true ? "Selected records; some sources are temporarily unavailable.":"Selected verified records, not a complete trophy count. Tap a record to view its source.").font(.caption).foregroundStyle(.secondary)
            }else{
                Text(enrichment.error != nil ? "Achievement records are temporarily unavailable." : "No verified achievement records are available for this profile yet.").font(.subheadline).foregroundStyle(.secondary)
                if enrichment.error != nil{Button("Retry achievements",action:retry).font(.caption.weight(.semibold))}
            }
        }.padding(14).frame(maxWidth:.infinity,alignment:.leading).background(Theme.panel,in:RoundedRectangle(cornerRadius:14))
    }
    private func honourRow(_ record:ProfileAchievement)->some View{
        HStack(alignment:.top,spacing:12){
            Image(systemName:player ? "medal.fill":"trophy.fill").foregroundStyle(.orange).font(.title3).frame(width:30,height:30)
            VStack(alignment:.leading,spacing:4){Text(record.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                if let period=record.period{Text(period).font(.caption).foregroundStyle(.secondary)}
                Text(record.source).font(.caption2).foregroundStyle(.secondary)}
            Spacer();Image(systemName:"arrow.up.right").font(.caption2).foregroundStyle(.secondary)
        }.padding(.vertical,8).accessibilityElement(children:.combine)
    }
}
struct ProfileFact:View {
    let title:String
    let value:String
    var body:some View{
        HStack{Text(title).foregroundStyle(.secondary);Spacer();Text(value).fontWeight(.semibold).multilineTextAlignment(.trailing)}
            .font(.subheadline).padding(12).background(Theme.panel,in:RoundedRectangle(cornerRadius:10))
    }
}
struct StandingRowView:View{
    let row:Standing
    var body:some View{
        HStack(spacing:8){
            Text(String(row.position)).frame(width:29)
            Text(row.team.name).font(.subheadline.weight(.medium))
            Spacer(minLength:3)
            Text(String(row.played)).frame(width:35)
            Text(String(row.goalDifference)).frame(width:35)
            Text(String(row.points)).fontWeight(.bold).foregroundStyle(Theme.accent).frame(width:42)
        }.font(.subheadline.monospacedDigit()).padding(.vertical,13).padding(.horizontal,8)
            .background(Theme.panel,in:RoundedRectangle(cornerRadius:12)).accessibilityElement(children:.combine)
    }
}
struct FootballCompetitionProfileView:View {
    @EnvironmentObject private var store:MatchdayStore
    @StateObject private var enrichment=ProfileEnrichmentStore()
    let competition:FootballCompetition
    private var enrichmentQuery:ProfileEnrichmentQuery{.competition(.football,code:competition.code)}
    @State private var table:StandingsEnvelope?
    @State private var loading=false
    @State private var error:String?
    private var matches:[FootballMatch]{store.matches.filter{$0.competition.code==competition.code}}
    private var teams:[FootballTeam] {
        var seen=Set<Int>()
        return ((table?.standings.map(\.team) ?? [])+matches.flatMap{[$0.home,$0.away]}).filter{$0.id>0 && seen.insert($0.id).inserted}.sorted{$0.name<$1.name}
    }
    var body:some View{
        ScrollView{LazyVStack(alignment:.leading,spacing:12){
            ProfileHeader(name:competition.name,subtitle:competition.region+" · Football",icon:"trophy.fill",photo:enrichment.data?.image,photoLoading:enrichment.loading)
            Button{store.togglePin(competition)}label:{Label(store.isPinned(competition) ? "Competition pinned":"Pin competition",systemImage:store.isPinned(competition) ? "pin.fill":"pin").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent)
            Text("Standings").font(.headline)
            tableSection
            Text("Matches on "+store.date.formatted(date:.abbreviated,time:.omitted)).font(.headline)
            if matches.isEmpty{Text("No matches on the selected date.").foregroundStyle(.secondary)}
            ForEach(matches){match in NavigationLink{MatchDetail(match:match)}label:{MatchCard(match:match)}.buttonStyle(.plain).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
            Text("Teams").font(.headline)
            if teams.isEmpty{Text("No teams available from this competition yet.").foregroundStyle(.secondary)}
            ForEach(teams){team in
                NavigationLink{FootballTeamProfileView(team:team,competition:competition,standing:table?.standings.first(where:{$0.team.id==team.id}))}label:{
                    HStack{ClubBadge(team:team,compact:true);Text(team.name);Spacer();Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)}.padding(12).background(Theme.panel,in:RoundedRectangle(cornerRadius:10))
                }.buttonStyle(.plain)
            }
            Text("Football data: Football-Data.org").font(.caption2).foregroundStyle(.secondary)
        }.padding()}.background(Theme.dark.ignoresSafeArea())
            .navigationTitle("Competition profile").navigationBarTitleDisplayMode(.inline).task(id:competition.code){await load()}.task(id:enrichmentQuery){await enrichment.load(enrichmentQuery)}.refreshable{await load();await enrichment.load(enrichmentQuery,force:true)}
    }
    @ViewBuilder private var tableSection:some View {
        if loading{ProgressView("Loading standings…").frame(maxWidth:.infinity).padding()}
        if let error{Text(error).foregroundStyle(.secondary).font(.footnote)}
        if let rows=table?.standings,!rows.isEmpty{
            if table?.stale==true{Text("Cached standings").font(.caption).foregroundStyle(.secondary)}
            HStack{Text("#").frame(width:29);Text("Club");Spacer();Text("P").frame(width:35);Text("GD").frame(width:35);Text("PTS").frame(width:42)}.font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(rows){row in
                NavigationLink{FootballTeamProfileView(team:row.team,competition:competition,standing:row)}label:{StandingRowView(row:row)}.buttonStyle(.plain)
            }
        }else if !loading && error==nil{Text("No league table available for this competition.").foregroundStyle(.secondary)}
    }
    private func load() async {
        guard competition.hasLeagueTable, store.dataMode != "demo" else{return}
        loading=true;error=nil;defer{loading=false}
        do{let result=try await FootballAPI().standings(competition.code);if !Task.isCancelled{table=result}}
        catch{if !Task.isCancelled{self.error=error.localizedDescription}}
    }
}
struct FootballTeamProfileView:View {
    @EnvironmentObject private var store:MatchdayStore
    @StateObject private var enrichment=ProfileEnrichmentStore()
    let team:FootballTeam
    private var enrichmentQuery:ProfileEnrichmentQuery{.club(team.name)}
    let competition:FootballCompetition?
    var standing:Standing?=nil
    @State private var profile:ClubProfileEnvelope?
    @State private var loading=false
    @State private var error:String?
    private var games:[FootballMatch]{store.matches.filter{$0.involves([team.id])}}
    var body:some View{
        ScrollView{LazyVStack(alignment:.leading,spacing:12){
            ProfileHeader(name:profile?.name ?? team.name,subtitle:profile?.region ?? competition?.name ?? "Football",icon:"sportscourt",abbreviation:team.initials,photo:enrichment.data?.image,photoLoading:enrichment.loading)
            Button{store.toggle(team)}label:{Label(store.favoriteIDs.contains(team.id) ? "Following team":"Follow team",systemImage:store.favoriteIDs.contains(team.id) ? "star.fill":"star").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).accessibilityIdentifier("club-profile-follow")
            if loading{ProgressView("Loading team profile…").frame(maxWidth:.infinity)}
            if let error{Text(error).font(.footnote).foregroundStyle(.secondary);Button("Retry team details"){Task{await load()}}}
            if let p=profile{
                if p.stale{Text("Cached club information").font(.caption).foregroundStyle(.secondary)}
                if let region=p.region{ProfileFact(title:"Country",value:region)}
                if let venue=p.venue{ProfileFact(title:"Stadium",value:venue)}
                if let founded=p.founded{ProfileFact(title:"Founded",value:String(founded))}
            }
            if let standing{
                Text("Current league table").font(.headline)
                ProfileFact(title:"Position",value:String(standing.position))
                ProfileFact(title:"Played",value:String(standing.played))
                ProfileFact(title:"Won / Drawn / Lost",value:"\\(standing.won) / \\(standing.draw) / \\(standing.lost)")
                ProfileFact(title:"Points",value:String(standing.points))
            }
            ProfileHonours(enrichment:enrichment,player:false,retry:{Task{await enrichment.load(enrichmentQuery,force:true)}})
            Text("Competitions").font(.headline)
            let competitions=profile?.competitions.isEmpty==false ? (profile?.competitions ?? []):competition.map{[$0]} ?? []
            if competitions.isEmpty{Text("Competition details not available.").foregroundStyle(.secondary)}
            ForEach(competitions){c in
                NavigationLink{FootballCompetitionProfileView(competition:c)}label:{HStack{Label(c.name,systemImage:"trophy");Spacer();Image(systemName:"chevron.right").font(.caption)}.padding(12).background(Theme.panel,in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain)
            }
            Text("Selected day's matches").font(.headline)
            if games.isEmpty{Text("No matches on the currently selected date.").foregroundStyle(.secondary)}
            ForEach(games){match in NavigationLink{MatchDetail(match:match)}label:{MatchCard(match:match)}.buttonStyle(.plain).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
            if let squad=profile?.squad,!squad.isEmpty{
                Text("Squad").font(.headline)
                ForEach(squad){player in NavigationLink{SquadPlayerProfileView(player:player,team:team.name)}label:{HStack{VStack(alignment:.leading){Text(player.name).fontWeight(.medium);if let position=player.position{Text(position).font(.caption).foregroundStyle(.secondary)}};Spacer();Image(systemName:"chevron.right").font(.caption)}.padding(12).background(Theme.panel,in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain)}
            }else if !loading{Text("Squad details are available when supplied by the data provider. Open a match to see confirmed lineups.").font(.caption).foregroundStyle(.secondary)}
            Text("Club data: Football-Data.org").font(.caption2).foregroundStyle(.secondary)
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Team profile").navigationBarTitleDisplayMode(.inline).task(id:team.id){await load()}.task(id:enrichmentQuery){await enrichment.load(enrichmentQuery)}.refreshable{await load();await enrichment.load(enrichmentQuery,force:true)}
    }
    private func load() async {
        guard store.dataMode != "demo" else{return}
        loading=true;error=nil;defer{loading=false}
        do{let result=try await FootballAPI().teamProfile(team.id);if !Task.isCancelled{profile=result}}
        catch{if !Task.isCancelled{self.error=error.localizedDescription}}
    }
}
struct SquadPlayerProfileView:View {
    @StateObject private var enrichment=ProfileEnrichmentStore()
    let player:SquadPlayer;let team:String
    private var enrichmentQuery:ProfileEnrichmentQuery{.player(player.name,team:team)}
    var body:some View{
        ScrollView{VStack(alignment:.leading,spacing:12){
            ProfileHeader(name:player.name,subtitle:team,icon:"person.crop.circle",photo:enrichment.data?.image,photoLoading:enrichment.loading)
            if let position=player.position{ProfileFact(title:"Position",value:position)}
            if let nationality=player.nationality{ProfileFact(title:"Nationality",value:nationality)}
            ProfileHonours(enrichment:enrichment,player:true,retry:{Task{await enrichment.load(enrichmentQuery,force:true)}})
            Text("Squad information from Football-Data.org. Open an individual match for available match statistics.").font(.caption).foregroundStyle(.secondary)
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Player profile").navigationBarTitleDisplayMode(.inline).task(id:enrichmentQuery){await enrichment.load(enrichmentQuery)}
    }
}
struct PlayerMatchProfileView:View {
    @StateObject private var enrichment=ProfileEnrichmentStore()
    let player:PitchPlayer;let team:String
    private var enrichmentQuery:ProfileEnrichmentQuery{.player(player.name,team:team)}
    var body:some View{
        ScrollView{VStack(alignment:.leading,spacing:12){
            ProfileHeader(name:player.name,subtitle:team+" · Football",icon:"person.crop.circle",abbreviation:player.number,photo:enrichment.data?.image,photoLoading:enrichment.loading)
            if let number=player.number{ProfileFact(title:"Shirt number",value:number)}
            if player.captain{ProfileFact(title:"Role",value:"Captain")}
            if let status=player.status{ProfileFact(title:"Match status",value:status.replacingOccurrences(of:"_",with:" ").capitalized)}
            Text("Match statistics").font(.headline)
            if player.stats.isEmpty{EmptyPanel(icon:"chart.bar",title:"Not available yet",detail:"Player statistics are shown when published by PitchAPI.")}
            ForEach(player.stats){stat in ProfileFact(title:stat.title,value:stat.value)}
            Text("PitchAPI · stats for this match, not season totals.").font(.caption).foregroundStyle(.secondary)
            ProfileHonours(enrichment:enrichment,player:true,retry:{Task{await enrichment.load(enrichmentQuery,force:true)}})
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Player profile").navigationBarTitleDisplayMode(.inline).task(id:enrichmentQuery){await enrichment.load(enrichmentQuery)}
    }
}
struct SportCompetitionProfileView:View {
    @StateObject private var enrichment=ProfileEnrichmentStore()
    @EnvironmentObject private var multi:MultiSportsStore
    @EnvironmentObject private var store:MatchdayStore
    let sport:SportKind
    var root=false
    private var enrichmentQuery:ProfileEnrichmentQuery{.competition(sport)}
    @State private var query=""
    @State private var includeArchive=false
    private var directory:SportTeamDirectory?{multi.directories[sport]}
    private var hasArchive:Bool{sport == .basketball && directory?.teams.contains(where:{$0.conference==nil||$0.division==nil})==true}
    private var displayedTeams:[SportTeamProfile]{
        let all=directory?.teams ?? []
        if sport == .basketball && !includeArchive{return all.filter{$0.conference != nil && $0.division != nil}}
        return all
    }
    private var teams:[SportTeamProfile] {
        displayedTeams.filter{query.isEmpty||$0.name.localizedCaseInsensitiveContains(query)}.sorted{$0.name<$1.name}
    }
    var body:some View{
        ScrollView{LazyVStack(alignment:.leading,spacing:12){
            ProfileHeader(name:sport.leagueTitle,subtitle:sport.title+" · United States",icon:sport.icon,photo:enrichment.data?.image,photoLoading:enrichment.loading)
            Button{multi.togglePin(sport)}label:{Label(multi.pinnedSports.contains(sport) ? "Competition pinned":"Pin competition",systemImage:multi.pinnedSports.contains(sport) ? "pin.fill":"pin").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent)
            if root{EmptyPanel(icon:"list.number",title:"Standings unavailable",detail:"The current BALLDONTLIE free plan provides games and team directories, not official "+sport.leagueTitle+" standings.")}
            HStack{Text(sport.leagueTitle+" teams").font(.headline);Spacer();if directory != nil{Text(String(displayedTeams.count)).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)}}
            if multi.directoryLoading.contains(sport)&&directory==nil{ProgressView("Loading teams…").frame(maxWidth:.infinity).padding()}
            if let error=multi.directoryErrors[sport]{Text(error).font(.footnote).foregroundStyle(.secondary);Button("Retry team directory"){Task{await multi.loadDirectory(sport,force:true)}}}
            if let directory, directory.stale{Text("Cached team directory").font(.caption).foregroundStyle(.secondary)}
            if hasArchive{
                Toggle("Include historical franchises",isOn:$includeArchive).font(.caption).tint(Theme.accent)
                if !includeArchive{Text("Showing teams with a current conference and division.").font(.caption2).foregroundStyle(.secondary)}
            }
            if directory != nil{TextField("Search "+sport.leagueTitle+" teams",text:$query).textFieldStyle(.roundedBorder)}
            ForEach(teams){team in
                NavigationLink{SportTeamProfileView(team:team.participant,sport:sport)}label:{
                    HStack(spacing:12){Text(team.participant.initials).font(.caption.bold()).foregroundStyle(Theme.accent).frame(width:38,height:38).background(Theme.accent.opacity(0.12),in:RoundedRectangle(cornerRadius:9))
                        VStack(alignment:.leading,spacing:3){Text(team.name).font(.subheadline.weight(.semibold));Text([team.conference,team.division].compactMap{$0}.joined(separator:" · ")).font(.caption2).foregroundStyle(.secondary)}
                        Spacer();Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.padding(10).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
                }.buttonStyle(.plain).accessibilityIdentifier("directory-team-"+team.id)
            }
            if multi.selected==sport{
                Text("Selected day's games").font(.headline)
                if multi.games.isEmpty{Text("No games on the selected date.").foregroundStyle(.secondary)}
                ForEach(multi.games){game in NavigationLink{SportGameDetail(game:game)}label:{SportGameRow(game:game)}.buttonStyle(.plain).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
            }
            Text("Sports data: BALLDONTLIE. Team directory is not a league ranking.").font(.caption2).foregroundStyle(.secondary)
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle(root ? sport.leagueTitle+" Tables":"Competition profile")
            .navigationBarTitleDisplayMode(.inline).task(id:sport){await multi.loadDirectory(sport)}.task(id:enrichmentQuery){await enrichment.load(enrichmentQuery)}.refreshable{await multi.loadDirectory(sport,force:true);await enrichment.load(enrichmentQuery,force:true)}
    }
}
struct SportTeamProfileView:View{
    @StateObject private var enrichment=ProfileEnrichmentStore()
    @EnvironmentObject private var multi:MultiSportsStore
    let team:SportParticipant
    let sport:SportKind
    private var enrichmentQuery:ProfileEnrichmentQuery{.club(team.name,sport:sport)}
    private var metadata:SportTeamProfile?{multi.directories[sport]?.teams.first(where:{$0.id==team.id})}
    private var games:[SportGame]{multi.games.filter{$0.sport==sport&&($0.home.id==team.id||$0.away.id==team.id)}}
    var body:some View{
        ScrollView{LazyVStack(alignment:.leading,spacing:12){
            ProfileHeader(name:team.name,subtitle:sport.leagueTitle+" · "+sport.title,icon:sport.icon,abbreviation:team.initials,photo:enrichment.data?.image,photoLoading:enrichment.loading)
            Button{multi.toggleFollow(team)}label:{Label(multi.isFollowing(team) ? "Following team":"Follow team",systemImage:multi.isFollowing(team) ? "star.fill":"star").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).accessibilityIdentifier("sports-profile-follow")
            if let metadata{
                if let region=metadata.region{ProfileFact(title:"Location",value:region)}
                if let conference=metadata.conference{ProfileFact(title:"Conference / league",value:conference)}
                if let division=metadata.division{ProfileFact(title:"Division",value:division)}
            }else if multi.directoryLoading.contains(sport){ProgressView("Loading team details…").frame(maxWidth:.infinity)}
            else if let error=multi.directoryErrors[sport]{Text(error).font(.caption).foregroundStyle(.secondary);Button("Retry team details"){Task{await multi.loadDirectory(sport,force:true)}}}
            ProfileHonours(enrichment:enrichment,player:false,retry:{Task{await enrichment.load(enrichmentQuery,force:true)}})
            NavigationLink{SportCompetitionProfileView(sport:sport)}label:{HStack{Label(sport.leagueTitle,systemImage:"trophy");Spacer();Image(systemName:"chevron.right")}.padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain)
            Text("Selected day's games").font(.headline)
            if games.isEmpty{Text("No games on the selected date.").foregroundStyle(.secondary)}
            ForEach(games){game in NavigationLink{SportGameDetail(game:game)}label:{SportGameRow(game:game)}.buttonStyle(.plain).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
            Text("Team data: BALLDONTLIE. League standings and extended player stats are not on the current free plan.").font(.caption2).foregroundStyle(.secondary)
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Team profile").navigationBarTitleDisplayMode(.inline)
            .task(id:sport){await multi.loadDirectory(sport)}.task(id:enrichmentQuery){await enrichment.load(enrichmentQuery)}
    }
}
