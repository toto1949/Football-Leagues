import SwiftUI
import UIKit
import UserNotifications

@main struct MatchdayApp: App {
    @UIApplicationDelegateAdaptor(FootballAppDelegate.self) private var delegate
    @StateObject private var store=MatchdayStore()
    @StateObject private var alerts=AlertManager()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            RootTabs()
                .environmentObject(store).environmentObject(alerts)
                .tint(Theme.accent)
                .task { if alerts.enabled { await alerts.start(teams:store.favoriteIDs) } }
                .onReceive(NotificationCenter.default.publisher(for:.footballToken)){notification in if let token=notification.object as? String{Task{await alerts.receiveToken(token)}}}
                .onReceive(NotificationCenter.default.publisher(for:.footballRegistrationFailed)){_ in alerts.registrationFailed()}
                .onChange(of:store.favoriteIDs){_,ids in Task{await alerts.updateTeams(ids)}}
        }
    }
}
enum Theme {
    static let dark=Color(red:0.04,green:0.07,blue:0.10)
    static let panel=Color(red:0.08,green:0.13,blue:0.17)
    static let accent=Color(red:0.29,green:0.90,blue:0.61)
    static let muted=Color(red:0.64,green:0.71,blue:0.75)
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
        .preferredColorScheme(.dark)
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
        VStack(spacing:10){Image(systemName:icon).font(.system(size:32)).foregroundStyle(Theme.accent);Text(title).font(.headline);Text(detail).font(.subheadline).foregroundStyle(Theme.muted).multilineTextAlignment(.center)}
            .frame(maxWidth:.infinity).padding(30).background(Theme.panel,in:RoundedRectangle(cornerRadius:18))
    }
}
struct ScoresView: View {
    @EnvironmentObject private var store:MatchdayStore
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:16){
                VStack(alignment:.leading,spacing:5){
                    Text("MATCHDAY").font(.caption.weight(.semibold)).tracking(3).foregroundStyle(Theme.accent)
                    Text("The game\nis on.").font(.system(.largeTitle,design:.rounded,weight:.bold)).accessibilityAddTraits(.isHeader)
                    HStack{Circle().fill(store.dataMode=="live" && !store.stale ? Theme.accent : Theme.muted).frame(width:8,height:8);Text(store.dataMode=="demo" ? "DEMO • fictional clubs, not real results" : store.stale ? "Cached scores • may be outdated" : store.dataMode=="live" ? "Live data · refreshes every minute" : store.dataMode=="delayed" ? "Delayed scores" : "Match service").font(.caption).foregroundStyle(Theme.muted)}
                }.padding(.bottom,4)
                dateBar
                Picker("Match status",selection:$store.filter){ForEach(MatchFilter.allCases){Text($0.rawValue).tag($0)}}.pickerStyle(.segmented)
                HStack {
                    Menu{Button("All competitions"){store.competition=""};ForEach(store.options,id:\.code){c in Button(c.name){store.competition=c.code}}}label:{Label(store.options.first(where:{$0.code==store.competition})?.name ?? "All leagues",systemImage:"line.3.horizontal.decrease.circle")}
                    Spacer()
                    if let date=store.updatedAt{Text(date,style:.relative).font(.caption).foregroundStyle(Theme.muted).accessibilityLabel("Last updated")}
                    Button{Task{await store.load()}}label:{Image(systemName:"arrow.clockwise").padding(8)}.accessibilityLabel("Refresh matches")
                }
                if store.loading && store.matches.isEmpty {ProgressView("Loading matches…").frame(maxWidth:.infinity).padding(40)}
                if let error=store.error {
                    VStack(alignment:.leading,spacing:8){Label(error,systemImage:"wifi.exclamationmark").font(.subheadline);Button("Try again"){Task{await store.load()}}.buttonStyle(.bordered)}
                        .frame(maxWidth:.infinity,alignment:.leading).padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:14))
                }
                if store.visibleMatches.isEmpty && !store.loading && store.error==nil {EmptyPanel(icon:"sportscourt",title:"No matches to show",detail:"Try another day, league or match status.")}
                ForEach(store.visibleMatches){m in NavigationLink(value:m){MatchCard(match:m)}.buttonStyle(.plain).accessibilityIdentifier("match-\(m.id)")}
                Text("Football data provided by the Football-Data.org API").font(.caption).foregroundStyle(Theme.muted)
            }.padding()
        }.background(Theme.dark.ignoresSafeArea())
        .navigationTitle("Matches").navigationBarTitleDisplayMode(.inline)
        .searchable(text:$store.search,prompt:"Search clubs or leagues")
        .navigationDestination(for:FootballMatch.self){MatchDetail(match:$0)}
        .refreshable{await store.load()}
    }
    var dateBar:some View{
        HStack{
            Button{store.date=MatchDate.shifted(store.date,-1);store.competition=""}label:{Image(systemName:"chevron.left").frame(width:44,height:44)}.disabled((MatchDate.calendar.dateComponents([.day],from:MatchDate.calendar.startOfDay(for:Date()),to:MatchDate.calendar.startOfDay(for:store.date)).day ?? 0) <= -14).accessibilityLabel("Previous match day")
            Spacer()
            VStack(spacing:3){Text(MatchDate.key(store.date)==MatchDate.key(Date()) ? "Today" : MatchDate.key(store.date)).font(.headline);Text("Schedule dates in UTC").font(.caption2).foregroundStyle(Theme.muted)}
            Spacer()
            Button{store.date=MatchDate.shifted(store.date,1);store.competition=""}label:{Image(systemName:"chevron.right").frame(width:44,height:44)}.disabled((MatchDate.calendar.dateComponents([.day],from:MatchDate.calendar.startOfDay(for:Date()),to:MatchDate.calendar.startOfDay(for:store.date)).day ?? 0) >= 14).accessibilityLabel("Next match day")
        }.background(Theme.panel,in:RoundedRectangle(cornerRadius:16))
    }
}
struct ClubBadge:View{
    let team:FootballTeam
    var body:some View{Text(team.initials).font(.caption.weight(.bold)).foregroundStyle(Theme.accent).frame(width:46,height:46).background(Theme.accent.opacity(0.13),in:RoundedRectangle(cornerRadius:12)).accessibilityHidden(true)}
}
struct MatchCard:View {
    @EnvironmentObject private var store:MatchdayStore
    let match:FootballMatch
    var body:some View {
        VStack(spacing:15){
            HStack{Text(match.competition.name).font(.caption.weight(.medium)).foregroundStyle(Theme.muted);Spacer();Text(match.isLive && store.dataMode != "live" ? "IN PLAY" : match.statusLabel).font(.caption2.weight(.bold)).padding(.horizontal,9).padding(.vertical,5).background(match.isLive ? Theme.accent.opacity(0.2):Color.white.opacity(0.08),in:Capsule()).foregroundStyle(match.isLive ? Theme.accent : .white)}
            HStack(alignment:.top,spacing:8){
                VStack(spacing:8){ClubBadge(team:match.home);Text(match.home.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)}.frame(maxWidth:.infinity)
                VStack(spacing:6){
                    if let h=match.homeScore,let a=match.awayScore{Text("\(h) – \(a)").font(.title2.monospacedDigit().bold());Text(match.isLive ? "Score":match.isFinal ? "Result":"Score").font(.caption).foregroundStyle(Theme.muted)}
                    else{Text(match.utcDate,format:.dateTime.hour().minute()).font(.headline.monospacedDigit());Text("Local time").font(.caption2).foregroundStyle(Theme.muted)}
                }.frame(maxWidth:.infinity)
                VStack(spacing:8){ClubBadge(team:match.away);Text(match.away.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)}.frame(maxWidth:.infinity)
            }
        }.padding(16).background(Theme.panel,in:RoundedRectangle(cornerRadius:18)).accessibilityElement(children:.combine)
    }
}
struct MatchDetail:View {
    @EnvironmentObject private var store:MatchdayStore
    @EnvironmentObject private var alerts:AlertManager
    let match:FootballMatch
    @State private var message=""
    @State private var reminder=false
    var current:FootballMatch{store.matches.first(where:{$0.id==match.id}) ?? match}
    var body:some View {
        ScrollView{VStack(alignment:.leading,spacing:20){
            MatchCard(match:current)
            Text("Kickoff").font(.headline)
            Text(current.utcDate,format:.dateTime.weekday(.wide).month().day().hour().minute()).foregroundStyle(Theme.muted)
            Text("Follow clubs").font(.headline)
            ForEach([current.home,current.away]){team in
                Button{store.toggle(team)}label:{HStack{ClubBadge(team:team);Text(team.name);Spacer();Image(systemName:store.favoriteIDs.contains(team.id) ? "star.fill":"star").foregroundStyle(Theme.accent)}.padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:14))}.buttonStyle(.plain).accessibilityIdentifier("follow-\(team.id)").accessibilityLabel((store.favoriteIDs.contains(team.id) ? "Unfollow ":"Follow ")+team.name)
            }
            if current.isUpcoming && !store.stale && store.dataMode != "demo" {
                Button{if reminder{alerts.cancelKickoff(current);reminder=false;message="Reminder canceled"}else{Task{let result=await alerts.scheduleKickoff(current);message=result;reminder=result=="Reminder set"}}}label:{Label(reminder ? "Cancel kickoff reminder":"Remind me 10 minutes before",systemImage:reminder ? "bell.slash":"bell").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).foregroundStyle(.black)
            }
            if !message.isEmpty{Text(message).font(.subheadline).foregroundStyle(Theme.muted)}
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Match details").navigationBarTitleDisplayMode(.inline)
    }
}
struct StandingsView:View {
    @EnvironmentObject private var store:MatchdayStore
    @State private var league="PL"
    var body:some View {
        ScrollView{LazyVStack(alignment:.leading,spacing:10){
            Picker("League",selection:$league){ForEach(LeagueOption.supported){Text($0.title).tag($0.id)}}.pickerStyle(.menu)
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
            if store.favorites.isEmpty{EmptyPanel(icon:"star",title:"Build your matchday",detail:"Tap a match, then follow the clubs you care about.")}
            else{
                Text("Your clubs").font(.headline)
                ForEach(store.favorites.keys.sorted(),id:\.self){id in HStack{Text(store.favorites[id] ?? "Club");Spacer();Button{store.toggle(.init(id:id,name:store.favorites[id] ?? "Club",code:""))}label:{Image(systemName:"star.slash")}.accessibilityLabel("Unfollow club")}.padding().background(Theme.panel,in:RoundedRectangle(cornerRadius:12))}
                Text("Selected day's matches").font(.headline)
                if store.followedMatches.isEmpty{Text("No matches for followed clubs on this day.").foregroundStyle(Theme.muted)}
                ForEach(store.followedMatches){m in NavigationLink(value:m){MatchCard(match:m)}.buttonStyle(.plain)}
            }
        }.padding()}.background(Theme.dark.ignoresSafeArea()).navigationTitle("Following").navigationDestination(for:FootballMatch.self){MatchDetail(match:$0)}
    }
}
struct SettingsView:View {
    @EnvironmentObject private var store:MatchdayStore
    @EnvironmentObject private var alerts:AlertManager
    var body:some View{
        List{
            Section("Match alerts"){
                Text("Kickoff reminders are available for upcoming fixtures. Live score alerts require a live data plan and an available push service.")
                Text(alerts.status).foregroundStyle(Theme.muted)
                Button(alerts.enabled ? "Turn off live alerts":"Enable live alerts"){Task{if alerts.enabled{await alerts.stop()}else{await alerts.start(teams:store.favoriteIDs)}}}.disabled(!alerts.enabled && store.dataMode != "live")
                Button("Open notification settings"){if let url=URL(string:UIApplication.openSettingsURLString){UIApplication.shared.open(url)}}
            }
            Section("Data and privacy"){
                Text("Club favorites are stored on your device. If you opt into live alerts, your device token and followed club IDs are stored on the alert server. Turning alerts off removes that subscription.")
                Text("Scores may be delayed depending on the data plan.")
                Link("Football data provided by the Football-Data.org API",destination:URL(string:"https://www.football-data.org")!)
                if let url=URL(string:Bundle.main.object(forInfoDictionaryKey:"FOOTBALL_PRIVACY_URL") as? String ?? ""),url.scheme=="https"{Link("Privacy policy",destination:url)}
            }
            Section("About"){Text("Football Leagues");Text("Version "+(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1.0"));Link("Support and feedback",destination:URL(string:"https://github.com/toto1949/Football-Leagues/issues")!)}
        }.navigationTitle("Settings")
    }
}
