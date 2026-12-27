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
                .task {await alerts.activate(teams:store.favoriteIDs)}
                .onChange(of:scenePhase){_,phase in if phase == .active{Task{await alerts.activate(teams:store.favoriteIDs)}}}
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
    @EnvironmentObject private var alerts:AlertManager
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var router=ReminderRouter.shared
    @State private var tab=0
    @State private var matchPath=NavigationPath()
    @State private var routeRevision=UUID()
    @State private var pendingRoute:ReminderRoute?
    @State private var routeError=false
    var body:some View {
        TabView(selection:$tab) {
            NavigationStack(path:$matchPath){if multi.selected == .football {ScoresView()}else{MultiScoresView()}}.id(multi.selected).tabItem{Label("Matches",systemImage:"sportscourt")}.tag(0)
            NavigationStack{if multi.selected == .football{StandingsView().sportContextPicker()}else{SportCompetitionProfileView(sport:multi.selected,root:true).sportContextPicker()}}.id(multi.selected).tabItem{Label("Tables",systemImage:"list.number")}.tag(1)
            NavigationStack{FavoritesView().sportContextPicker()}.id(multi.selected).tabItem{Label("Following",systemImage:"star")}.tag(2)
            NavigationStack{SettingsView().sportContextPicker()}.id(multi.selected).tabItem{Label("Profile",systemImage:"person.crop.circle")}.tag(3)
        }
        .task {await multi.refreshCapabilities();store.prepareDate(for:multi.selected)}
        .onChange(of:multi.selected){_,sport in matchPath=NavigationPath();store.prepareDate(for:sport)}
        .task(id:"\(multi.selected.rawValue):\(MatchDate.key(store.date)):\(routeRevision)") {
            await loadSelected()
            openPendingRoute()
        }
        .task(id:"\(phase)-\(tab)-\(multi.selected.rawValue)-\(MatchDate.key(store.date))") {
            guard phase == .active,tab != 3 else{return}
            if multi.selected == .football {
                if !store.scheduleIsFresh{await loadSelected()}
            }else if !multi.scheduleIsFresh(on:store.date){await loadSelected()}
            guard MatchDate.key(store.date)==MatchDate.key(Date()) else{return}
            let seconds=multi.selected == .football ? 45:30
            while !Task.isCancelled {
                do{try await Task.sleep(for:.seconds(seconds))}catch{return}
                guard phase == .active,tab != 3 else{return}
                await loadSelected()
            }
        }
        .task(id:router.pending){
            guard let route=router.pending else{return}
            if !multi.enabled.contains(route.sport){await multi.refreshCapabilities()}
            guard multi.enabled.contains(route.sport),let date=MatchDate.parse(route.scheduleDate) else{router.consume();routeError=true;return}
            multi.select(route.sport);store.selectDate(date,limit:route.sport == .football ? 14:366)
            guard MatchDate.key(store.date)==route.scheduleDate else{router.consume();routeError=true;return}
            tab=0;matchPath=NavigationPath();pendingRoute=route;routeRevision=UUID();router.consume()
        }
        .alert("Game unavailable",isPresented:$routeError){Button("OK",role:.cancel){}}message:{Text("The game may not be available for this date. Choose a match from the refreshed schedule.")}
    }
    private func loadSelected() async {
        let sport=multi.selected,date=store.date
        if sport == .football {
            await store.load()
            guard multi.selected==sport,!Task.isCancelled else{return}
            await alerts.reconcile(store.matches.map{ReminderTarget(match:$0)},fresh:store.scheduleIsFresh)
        }else{
            await multi.load(on:date)
            guard multi.selected==sport,!Task.isCancelled else{return}
            await alerts.reconcile(multi.games.map{ReminderTarget(game:$0)},fresh:multi.scheduleIsFresh(on:date))
        }
        openPendingRoute()
    }
    private func openPendingRoute(){
        guard let route=pendingRoute,route.sport==multi.selected,route.scheduleDate==MatchDate.key(store.date) else{return}
        if route.sport == .football,let id=Int(route.gameID),let match=store.matches.first(where:{$0.id==id}){
            matchPath.append(store.resolved(match));pendingRoute=nil
        }else if route.sport != .football,let game=multi.games.first(where:{$0.id==route.gameID}){
            matchPath.append(game);pendingRoute=nil
        }else if !(store.loading||multi.loading){routeError=true;pendingRoute=nil}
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
                            if multi.selected != sport {store.prepareDate(for:sport);multi.select(sport)}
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
struct SportContextModifier:ViewModifier {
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
extension View {
    func sportContextPicker()->some View{modifier(SportContextModifier())}
}
