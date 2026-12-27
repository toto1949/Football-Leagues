import SwiftUI
import UIKit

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
            Section("Notifications"){
                NavigationLink{AlertsView()}label:{HStack{Label("Game reminders",systemImage:"bell");Spacer();Text(String(alerts.pendingReminders.count)).foregroundStyle(.secondary)}}
                Text("Schedule kickoff reminders for any supported sport. Background live score pushes require a supported live feed and configured APNs service.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Data and privacy"){
                Text("Club favorites, pinned competitions and saved matches and sports games are stored on your device. If you opt into live alerts, your device token and followed club IDs are stored on the alert server. Turning alerts off removes that subscription.")
                Text("Football scores are delayed on the current plan. NBA, NFL and MLB use best-effort updates when available; no real-time push alerts for these leagues.")
                Text("Editorial profile photographs use individually credited Wikimedia Commons licenses. Official badges and current-team portraits display only when commercial App Store rights and identity are approved. Honours use sourced records and may be incomplete.")
                Link("Wikidata and Wikimedia Commons",destination:URL(string:"https://www.wikidata.org/wiki/Wikidata:Licensing")!)
                Link("Football data provided by the Football-Data.org API",destination:URL(string:"https://www.football-data.org")!)
                Link("Other sports data: BALLDONTLIE",destination:URL(string:"https://www.balldontlie.io")!)
                if let url=URL(string:Bundle.main.object(forInfoDictionaryKey:"FOOTBALL_PRIVACY_URL") as? String ?? ""),url.scheme=="https"{Link("Privacy policy",destination:url)}
            }
            Section("About"){Text("Football Leagues");Text("Version "+(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1.0"));Link("Support and feedback",destination:URL(string:"https://github.com/toto1949/Football-Leagues/issues")!)}
        }.navigationTitle("Profile")
    }
}

// MARK: - Real on-device notifications
struct GameReminderButton:View{
    @EnvironmentObject private var alerts:AlertManager
    let target:ReminderTarget
    let fresh:Bool
    @State private var message=""
    @State private var busy=false
    var body:some View{
        VStack(alignment:.leading,spacing:6){
            Button{
                busy=true
                Task{
                    if alerts.hasReminder(target){await alerts.cancel(target);message="Reminder canceled"}
                    else{message=await alerts.schedule(target,fresh:fresh)}
                    busy=false
                }
            }label:{Label(alerts.hasReminder(target) ? "Cancel reminder":"Remind me "+String(alerts.leadMinutes)+" minutes before",systemImage:alerts.hasReminder(target) ? "bell.slash":"bell").frame(maxWidth:.infinity)}
                .buttonStyle(.borderedProminent).disabled(busy).accessibilityIdentifier("game-reminder-toggle")
            if !message.isEmpty{Text(message).font(.caption).foregroundStyle(.secondary)}
        }
    }
}
struct AlertsView:View{
    @EnvironmentObject private var alerts:AlertManager
    @EnvironmentObject private var store:MatchdayStore
    @EnvironmentObject private var multi:MultiSportsStore
    @Environment(\.dismiss) private var dismiss
    @State private var allSports=true
    @State private var confirmClear=false
    private var shown:[PendingGameReminder]{
        allSports ? alerts.pendingReminders:alerts.pendingReminders.filter{$0.route?.sport==multi.selected || ($0.route==nil&&multi.selected == .football)}
    }
    var body:some View{
        List{
            Section("Device notifications"){
                LabeledContent("Permission",value:alerts.permissionStatus)
                if alerts.permissionStatus=="Not requested"{Button("Enable notifications"){Task{_ = await alerts.permission()}}}
                if alerts.permissionStatus=="Disabled in iOS Settings"{Button("Open iOS Settings"){if let url=URL(string:UIApplication.openSettingsURLString){UIApplication.shared.open(url)}}}
                Picker("Remind before start",selection:Binding(get:{alerts.leadMinutes},set:{alerts.changeLead($0)})){ForEach([5,10,30,60],id:\.self){Text(String($0)+" minutes").tag($0)}}
                Text("The lead time applies to newly scheduled reminders. They are based on the last verified fixture time and revised on your next successful schedule refresh.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Upcoming reminders"){
                Picker("Scope",selection:$allSports){Text("All sports").tag(true);Text(multi.selected.title).tag(false)}.pickerStyle(.segmented)
                if shown.isEmpty{Text("No scheduled reminders. Open any upcoming match or game to set one.").foregroundStyle(.secondary)}
                ForEach(shown){item in
                    HStack{
                        if let route=item.route{
                            Button{ReminderRouter.shared.open(route);dismiss()}label:{reminderRow(item)}.buttonStyle(.plain)
                        }else{reminderRow(item)}
                        Spacer()
                        Button(role:.destructive){Task{await alerts.cancelPending(item)}}label:{Image(systemName:"bell.slash")}.buttonStyle(.borderless).accessibilityLabel("Cancel "+item.title+" reminder")
                    }
                }
                if !alerts.pendingReminders.isEmpty{Button("Cancel all reminders",role:.destructive){confirmClear=true}}
            }
            Section("Background score updates"){
                LabeledContent("Football push alerts",value:alerts.status)
                if alerts.pendingRevocation{Button("Retry server removal"){Task{await alerts.retryRevocation()}}}
                else if alerts.enabled{Button("Turn off live push alerts",role:.destructive){Task{await alerts.stop()}}}
                else if alerts.remoteAvailable{Button("Enable live push alerts"){Task{await alerts.start(teams:store.favoriteIDs)}}.disabled(multi.selected != .football)}
                Text(alerts.remoteAvailable ? "Receive live football events for followed teams when the configured service is available." : "Local game reminders work on the free preview. Background score pushes require an always-on, licensed live-data worker and a configured Apple Push Notification service.").font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle("Notifications").task{await alerts.refreshPermission();await alerts.refreshPending()}
            .confirmationDialog("Cancel all scheduled game reminders?",isPresented:$confirmClear,titleVisibility:.visible){Button("Cancel all reminders",role:.destructive){Task{await alerts.cancelAll()}};Button("Keep reminders",role:.cancel){}}
    }
    private func reminderRow(_ item:PendingGameReminder)->some View{
        HStack(alignment:.top,spacing:10){
            Image(systemName:item.route?.sport.icon ?? "bell").foregroundStyle(Theme.accent)
            VStack(alignment:.leading,spacing:4){
                Text(item.title).font(.subheadline.weight(.semibold))
                if let date=item.date{Text(date,format:.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()).font(.caption).foregroundStyle(.secondary)}
            }
        }
    }
}
