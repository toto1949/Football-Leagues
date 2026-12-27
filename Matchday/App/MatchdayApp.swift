import SwiftUI
import UIKit
import UserNotifications

@main struct MatchdayApp: App {
    @UIApplicationDelegateAdaptor(FootballAppDelegate.self) private var delegate
    @StateObject private var store=MatchdayStore()
    @StateObject private var alerts=AlertManager()
    @AppStorage("matchdayAppearance") private var appearance="System"
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            RootTabs()
                .environmentObject(store).environmentObject(alerts)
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
    @Environment(\.scenePhase) private var phase
    @State private var tab=0
    var body:some View {
        TabView(selection:$tab) {
            NavigationStack{ScoresView()}.tabItem{Label("Matches",systemImage:"sportscourt")}.tag(0)
            NavigationStack{StandingsView()}.tabItem{Label("Tables",systemImage:"list.number")}.tag(1)
            NavigationStack{FavoritesView()}.tabItem{Label("Following",systemImage:"star")}.tag(2)
            NavigationStack{SettingsView()}.tabItem{Label("Settings",systemImage:"gearshape")}.tag(3)
        }
        .task(id:MatchDate.key(store.date)) {await store.load()}
        .task(id:phase) {
            guard phase == .active else{return}
            while !Task.isCancelled {
                do{try await Task.sleep(for:.seconds(60))}catch{return}
                guard phase == .active,tab==0 || tab==2 else{continue}
                await store.load()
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
    var body:some View {
        NavigationStack {
            List {
                Section("Available now"){
                    Button{dismiss()}label:{
                        HStack{Label(SportKind.football.title,systemImage:SportKind.football.icon);Spacer();Image(systemName:"checkmark.circle.fill").foregroundStyle(Theme.accent)}
                    }.foregroundStyle(Color.primary)
                }
                Section {
                    ForEach(SportKind.allCases.filter{!$0.available}){sport in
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
    @State private var calendarOpen=false
    private var today:Date{MatchDate.calendar.startOfDay(for:Date())}
    private var range:ClosedRange<Date>{MatchDate.shifted(today,-14)...MatchDate.shifted(today,14)}
    private var selectedOffset:Int{MatchDate.calendar.dateComponents([.day],from:today,to:MatchDate.calendar.startOfDay(for:store.date)).day ?? 0}
    private var offsets:[Int]{
        let start=max(-14,min(10,selectedOffset-2));return Array(start...start+4)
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
            Button{store.selectDate(MatchDate.shifted(store.date,-1))}label:{Image(systemName:"chevron.left").frame(width:30,height:44)}
                .accessibilityLabel("Previous match day").disabled(selectedOffset <= -14)
            ForEach(offsets,id:\.self){offset in
                let date=MatchDate.shifted(today,offset), selected=MatchDate.key(date)==MatchDate.key(store.date)
                Button{store.selectDate(date)}label:{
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
            Button{store.selectDate(MatchDate.shifted(store.date,1))}label:{Image(systemName:"chevron.right").frame(width:30,height:44)}
                .accessibilityLabel("Next match day").disabled(selectedOffset >= 14)
        }.padding(6).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
            .sheet(isPresented:$calendarOpen){
                NavigationStack{
                    VStack{
                        DatePicker("Match date",selection:Binding(get:{store.date},set:{store.selectDate($0)}),in:range,displayedComponents:.date)
                            .datePickerStyle(.graphical).environment(\.timeZone,MatchDate.calendar.timeZone).padding()
                        Text("Match dates are shown in UTC. Kickoff times use your local time.").font(.footnote).foregroundStyle(.secondary).padding()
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
struct CompetitionSection:View {
    @EnvironmentObject private var store:MatchdayStore
    let group:MatchCompetitionGroup
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:10){
                Image(systemName:group.competition.hasLeagueTable ? "trophy.fill" : "globe.europe.africa.fill")
                    .font(.system(size:15)).foregroundStyle(Theme.accent)
                    .frame(width:32,height:32).background(Theme.accent.opacity(0.10),in:RoundedRectangle(cornerRadius:8))
                VStack(alignment:.leading,spacing:2){
                    Text(group.competition.name).font(.subheadline.weight(.semibold))
                    Text(group.competition.region.uppercased()).font(.caption2).tracking(0.6).foregroundStyle(Theme.muted)
                }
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
struct MatchDetail:View {
    @EnvironmentObject private var store:MatchdayStore
    @EnvironmentObject private var alerts:AlertManager
    let match:FootballMatch
    @State private var message=""
    @State private var reminder=false
    var current:FootballMatch{store.matches.first(where:{$0.id==match.id}) ?? store.savedMatches[match.id] ?? match}
    var currentIsFresh:Bool{store.matches.contains(where:{$0.id==match.id}) && !store.stale && store.dataMode != "demo"}
    var body:some View {
        ScrollView{VStack(alignment:.leading,spacing:20){
            VStack(spacing:14){
                Text(current.competition.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.muted)
                HStack(alignment:.top,spacing:12){
                    VStack(spacing:8){ClubBadge(team:current.home);Text(current.home.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)}.frame(maxWidth:.infinity)
                    VStack(spacing:6){
                        if let h=current.homeScore,let a=current.awayScore{Text("\(h) : \(a)").font(.system(.largeTitle,design:.rounded,weight:.bold)).monospacedDigit()}
                        else{Text(current.utcDate,format:.dateTime.hour().minute()).font(.title2.monospacedDigit().bold())}
                        Text(current.isLive && store.dataMode != "live" ? "In play":current.statusLabel).font(.caption.weight(.medium)).foregroundStyle(Theme.muted)
                    }.frame(maxWidth:.infinity)
                    VStack(spacing:8){ClubBadge(team:current.away);Text(current.away.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)}.frame(maxWidth:.infinity)
                }
                if store.matches.contains(where:{$0.id==current.id}){ScoreStatus()}
                else{Label("Saved snapshot • may be outdated",systemImage:"clock.arrow.circlepath").font(.caption).foregroundStyle(.secondary)}
                Button{store.toggleSaved(current)}label:{Label(store.isSaved(current) ? "Match saved":"Save match",systemImage:store.isSaved(current) ? "star.fill":"star").frame(maxWidth:.infinity)}
                    .buttonStyle(.bordered)
            }.padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:16))
            Text("Match information").font(.headline)
            Text("Kickoff").font(.subheadline.weight(.semibold))
            Text(current.utcDate,format:.dateTime.weekday(.wide).month().day().hour().minute()).foregroundStyle(Theme.muted)
            Text("Follow clubs").font(.headline)
            ForEach([current.home,current.away]){team in
                Button{store.toggle(team)}label:{HStack{ClubBadge(team:team);Text(team.name);Spacer();Image(systemName:store.favoriteIDs.contains(team.id) ? "star.fill":"star").foregroundStyle(Theme.accent)}.padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:14))}.buttonStyle(.plain).accessibilityIdentifier("follow-\(team.id)").accessibilityLabel((store.favoriteIDs.contains(team.id) ? "Unfollow ":"Follow ")+team.name)
            }
            if reminder || (current.isUpcoming && currentIsFresh) {
                Button{if reminder{alerts.cancelKickoff(current);reminder=false;message="Reminder canceled"}else{Task{let result=await alerts.scheduleKickoff(current);message=result;reminder=result=="Reminder set"}}}label:{Label(reminder ? "Cancel kickoff reminder":"Remind me 10 minutes before",systemImage:reminder ? "bell.slash":"bell").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent)
            }
            if !message.isEmpty{Text(message).font(.subheadline).foregroundStyle(Theme.muted)}
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Match details").navigationBarTitleDisplayMode(.inline).task(id:current.id){reminder=await alerts.hasKickoffReminder(current)}
    }
}
struct StandingsView:View {
    @EnvironmentObject private var store:MatchdayStore
    @State private var league="PL"
    var body:some View {
        ScrollView{LazyVStack(alignment:.leading,spacing:10){
            HStack{
                VStack(alignment:.leading,spacing:3){
                    Text("LEAGUE STANDINGS").font(.caption.weight(.semibold)).tracking(1.2).foregroundStyle(Theme.accent)
                    Picker("League",selection:$league){ForEach(LeagueOption.supported){Text($0.title).tag($0.id)}}.pickerStyle(.menu)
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
                ForEach(store.standings){row in HStack(spacing:8){Text(String(row.position)).frame(width:29);Text(row.team.name).font(.subheadline.weight(.medium));Spacer(minLength:3);Text(String(row.played)).frame(width:35);Text(String(row.goalDifference)).frame(width:35);Text(String(row.points)).fontWeight(.bold).foregroundStyle(Theme.accent).frame(width:42)}.font(.subheadline.monospacedDigit()).padding(.vertical,13).padding(.horizontal,8).background(Theme.panel,in:RoundedRectangle(cornerRadius:12)).accessibilityElement(children:.combine)}
            }else if !store.standingsLoading && store.standingsError==nil{EmptyPanel(icon:"list.number",title:"No standings available",detail:"Try selecting another competition.")}
            Text("Football data provided by the Football-Data.org API").font(.caption).foregroundStyle(Theme.muted)
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Tables").task(id:league){await store.loadStandings(league)}.refreshable{await store.loadStandings(league)}
    }
}
struct FavoritesView:View{
    @EnvironmentObject private var store:MatchdayStore
    var body:some View{
        ScrollView{LazyVStack(alignment:.leading,spacing:12){
            if store.favorites.isEmpty && store.pinnedCompetitions.isEmpty && store.savedMatches.isEmpty{EmptyPanel(icon:"star",title:"Make matchday yours",detail:"Save a match, pin a league, or follow your favorite clubs.")}
            else{
                if !store.pinnedCompetitions.isEmpty {
                    Text("Pinned leagues").font(.headline)
                    ForEach(store.pinnedCompetitions.keys.sorted(),id:\.self){code in
                        HStack{Label(store.pinnedCompetitions[code] ?? code,systemImage:"trophy");Spacer();Button{store.togglePin(.init(code:code,name:store.pinnedCompetitions[code] ?? code))}label:{Image(systemName:"pin.slash")}.accessibilityLabel("Unpin league")}
                            .padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
                    }
                }
                if !store.savedMatches.isEmpty {
                    Text("Saved matches").font(.headline)
                    Text("Saved fixtures may be older than the selected day's scores.").font(.caption).foregroundStyle(.secondary)
                    ForEach(store.savedMatches.values.sorted{$0.utcDate<$1.utcDate}){m in
                        HStack{NavigationLink(value:m){MatchCard(match:m)}.buttonStyle(.plain);Button{store.toggleSaved(m)}label:{Image(systemName:"star.fill").padding(8)}.accessibilityLabel("Unsave match")}
                            .background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
                    }
                }
                if !store.favorites.isEmpty {Text("Your clubs").font(.headline)}
                ForEach(store.favorites.keys.sorted(),id:\.self){id in HStack{Text(store.favorites[id] ?? "Club");Spacer();Button{store.toggle(.init(id:id,name:store.favorites[id] ?? "Club",code:""))}label:{Image(systemName:"star.slash")}.accessibilityLabel("Unfollow club")}.padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
                Text("Selected day's matches").font(.headline)
                if store.followedMatches.isEmpty{Text("No matches for your follows on this day.").foregroundStyle(Theme.muted)}
                ForEach(store.followedMatches){m in NavigationLink(value:m){MatchCard(match:m)}.buttonStyle(.plain).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
            }
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Following").navigationDestination(for:FootballMatch.self){MatchDetail(match:$0)}
    }
}
struct SettingsView:View {
    @EnvironmentObject private var store:MatchdayStore
    @EnvironmentObject private var alerts:AlertManager
    @AppStorage("matchdayAppearance") private var appearance="System"
    var body:some View{
        List{
            Section("Appearance"){
                Picker("Theme",selection:$appearance){ForEach(["System","Light","Dark"],id:\.self){Text($0)}}
            }
            Section("Match alerts"){
                Text("Kickoff reminders are available for upcoming fixtures. Live score alerts require a live data plan and an available push service.")
                Text(alerts.status).foregroundStyle(Theme.muted)
                Button(alerts.enabled ? "Turn off live alerts":"Enable live alerts"){Task{if alerts.enabled{await alerts.stop()}else{await alerts.start(teams:store.favoriteIDs)}}}.disabled(!alerts.enabled && store.dataMode != "live")
                Button("Open notification settings"){if let url=URL(string:UIApplication.openSettingsURLString){UIApplication.shared.open(url)}}
            }
            Section("Data and privacy"){
                Text("Club favorites, pinned competitions and saved matches are stored on your device. If you opt into live alerts, your device token and followed club IDs are stored on the alert server. Turning alerts off removes that subscription.")
                Text("Scores may be delayed depending on the data plan.")
                Link("Football data provided by the Football-Data.org API",destination:URL(string:"https://www.football-data.org")!)
                if let url=URL(string:Bundle.main.object(forInfoDictionaryKey:"FOOTBALL_PRIVACY_URL") as? String ?? ""),url.scheme=="https"{Link("Privacy policy",destination:url)}
            }
            Section("About"){Text("Football Leagues");Text("Version "+(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1.0"));Link("Support and feedback",destination:URL(string:"https://github.com/toto1949/Football-Leagues/issues")!)}
        }.navigationTitle("Settings")
    }
}
