import SwiftUI
import UIKit
import UserNotifications
import Security

final class FootballAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application:UIApplication,didFinishLaunchingWithOptions launchOptions:[UIApplication.LaunchOptionsKey:Any]?=nil)->Bool{
        UNUserNotificationCenter.current().delegate=self
        return true
    }
    func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification,withCompletionHandler completionHandler:@escaping (UNNotificationPresentationOptions)->Void){
        completionHandler([.banner,.sound,.list])
    }
    func userNotificationCenter(_ center:UNUserNotificationCenter,didReceive response:UNNotificationResponse,withCompletionHandler completionHandler:@escaping ()->Void){
        let info=response.notification.request.content.userInfo
        if let route=ReminderRoute(info:info){Task{@MainActor in ReminderRouter.shared.open(route)}}
        completionHandler()
    }
    func application(_ application:UIApplication,didRegisterForRemoteNotificationsWithDeviceToken deviceToken:Data) {
        let token=deviceToken.map{String(format:"%02x",$0)}.joined()
        NotificationCenter.default.post(name:.footballToken,object:token)
    }
    func application(_ application:UIApplication,didFailToRegisterForRemoteNotificationsWithError error:Error) {
        NotificationCenter.default.post(name:.footballRegistrationFailed,object:nil)
    }
}
extension Notification.Name {
    static let footballToken=Notification.Name("FootballDeviceToken")
    static let footballRegistrationFailed=Notification.Name("FootballRegistrationFailed")
}
struct DeviceIdentity: Codable {let id:String;let secret:String}
enum IdentityStore {
    static func load() throws -> DeviceIdentity {
        let query:[String:Any]=[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"FootballLeagues.Alerts",kSecAttrAccount as String:"device",kSecReturnData as String:true]
        var result:CFTypeRef?
        let status=SecItemCopyMatching(query as CFDictionary,&result)
        if status==errSecSuccess,let data=result as? Data{return try JSONDecoder().decode(DeviceIdentity.self,from:data)}
        guard status==errSecItemNotFound else{throw GatewayError.invalidResponse}
        let value=DeviceIdentity(id:UUID().uuidString,secret:UUID().uuidString)
        var item=query;item.removeValue(forKey:kSecReturnData as String);item[kSecValueData as String]=try JSONEncoder().encode(value);item[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(item as CFDictionary,nil)==errSecSuccess else{throw GatewayError.invalidResponse}
        return value
    }
}
struct DeviceSubscription: Codable {let id:String;let token:String?;let teams:[Int]?}
struct Ack:Codable {let ok:Bool}
// Namespaced identifiers, provider schedule date, and real kickoff are kept together.
struct ReminderRoute:Codable,Equatable,Hashable {
    let sport:SportKind
    let gameID:String
    let scheduleDate:String
    init(sport:SportKind,gameID:String,scheduleDate:String){self.sport=sport;self.gameID=gameID;self.scheduleDate=scheduleDate}
    init?(info:[AnyHashable:Any]){
        let sport=SportKind(rawValue:info["sport"] as? String ?? "football")
        let id=(info["gameID"] as? String) ?? (info["matchID"] as? NSNumber)?.stringValue
        let date=info["scheduleDate"] as? String ?? info["providerDate"] as? String ?? MatchDate.key(Date())
        guard let sport,let id,!id.isEmpty,MatchDate.parse(date) != nil else{return nil}
        self.init(sport:sport,gameID:id,scheduleDate:date)
    }
    var userInfo:[String:Any]{["sport":sport.rawValue,"gameID":gameID,"scheduleDate":scheduleDate]}
}
@MainActor final class ReminderRouter:ObservableObject {
    static let shared=ReminderRouter()
    @Published private(set) var pending:ReminderRoute?
    func open(_ route:ReminderRoute){pending=route}
    func consume(){pending=nil}
}
struct ReminderTarget:Codable,Equatable,Hashable {
    let route:ReminderRoute
    let title:String
    let startAt:Date
    let scheduled:Bool
    var id:String{"reminder:"+route.sport.rawValue+":"+route.gameID}
    var legacyID:String?{route.sport == .football ? "kickoff-"+route.gameID:nil}
    init(match:FootballMatch){
        route=ReminderRoute(sport:.football,gameID:String(match.id),scheduleDate:MatchDate.key(match.utcDate))
        title=match.home.name+" vs "+match.away.name;startAt=match.utcDate
        scheduled=["TIMED","SCHEDULED"].contains(match.status)
    }
    init(game:SportGame){
        route=ReminderRoute(sport:game.sport,gameID:game.id,scheduleDate:game.scheduleDate)
        title=game.home.name+" vs "+game.away.name;startAt=game.startsAt;scheduled=game.isScheduled
    }
}
struct ReminderRecord:Codable,Equatable,Identifiable {
    let target:ReminderTarget
    let leadMinutes:Int
    var id:String{target.id}
    var fireAt:Date{target.startAt.addingTimeInterval(-Double(leadMinutes*60))}
    init?(target:ReminderTarget,leadMinutes:Int,now:Date){
        guard [5,10,30,60].contains(leadMinutes),target.scheduled,target.startAt.addingTimeInterval(-Double(leadMinutes*60))>now else{return nil}
        self.target=target;self.leadMinutes=leadMinutes
    }
}
struct PendingGameReminder:Identifiable,Equatable {
    let id:String
    let title:String
    let date:Date?
    let route:ReminderRoute?
}
@MainActor protocol LocalReminderScheduling {
    func status() async -> UNAuthorizationStatus
    func requestAuthorization() async throws -> Bool
    func schedule(_ record:ReminderRecord) async throws
    func pending() async -> [PendingGameReminder]
    func remove(_ ids:[String])
}
@MainActor struct AppleReminderCenter:LocalReminderScheduling {
    private let center=UNUserNotificationCenter.current()
    func status() async -> UNAuthorizationStatus{await center.notificationSettings().authorizationStatus}
    func requestAuthorization() async throws -> Bool{try await center.requestAuthorization(options:[.alert,.sound,.badge])}
    func schedule(_ record:ReminderRecord) async throws {
        let content=UNMutableNotificationContent()
        content.title=record.target.route.sport == .football ? "Kickoff in "+String(record.leadMinutes)+" minutes":"Game starts in "+String(record.leadMinutes)+" minutes"
        content.body=record.target.title;content.sound = .default
        content.userInfo=record.target.route.userInfo
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=TimeZone(secondsFromGMT:0)!
        var when=calendar.dateComponents([.year,.month,.day,.hour,.minute,.second],from:record.fireAt);when.timeZone=calendar.timeZone
        try await center.add(UNNotificationRequest(identifier:record.id,content:content,trigger:UNCalendarNotificationTrigger(dateMatching:when,repeats:false)))
    }
    func pending() async -> [PendingGameReminder]{
        let requests=await center.pendingNotificationRequests()
        return requests.filter{$0.identifier.hasPrefix("reminder:")||$0.identifier.hasPrefix("kickoff-")}.map{r in
            let next=(r.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? (r.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()
            return PendingGameReminder(id:r.identifier,title:r.content.body,date:next,route:ReminderRoute(info:r.content.userInfo))
        }.sorted{($0.date ?? .distantFuture)<($1.date ?? .distantFuture)}
    }
    func remove(_ ids:[String]){center.removePendingNotificationRequests(withIdentifiers:ids)}
}

@MainActor final class AlertManager: ObservableObject {
    @Published private(set) var status="Off"
    @Published private(set) var enabled=false
    @Published private(set) var remoteAvailable=false
    @Published private(set) var permissionStatus="Not requested"
    @Published private(set) var pendingRevocation=false
    @Published private(set) var pendingReminders:[PendingGameReminder]=[]
    @Published private(set) var leadMinutes=10
    private let api=FootballAPI()
    private let scheduler:any LocalReminderScheduling
    private let defaults:UserDefaults
    private let clock:()->Date
    private var records:[String:ReminderRecord]=[:]
    private var token:String?
    private var teams=Set<Int>()
    private var syncing=false
    private var revoking=false
    private var needsSync=false
    private var reconciling=false
    init(scheduler providedScheduler:(any LocalReminderScheduling)?=nil,defaults:UserDefaults = .standard,clock:@escaping ()->Date=Date.init){
        self.scheduler=providedScheduler ?? AppleReminderCenter();self.defaults=defaults;self.clock=clock
        enabled=defaults.bool(forKey:"liveAlertsEnabled")
        pendingRevocation=defaults.bool(forKey:"liveAlertsRevocationPending")
        let savedLead=defaults.integer(forKey:"matchdayReminderLeadMinutes")
        if [5,10,30,60].contains(savedLead){leadMinutes=savedLead}
        if let data=defaults.data(forKey:"gameReminderRecords"),let saved=try? JSONDecoder().decode([String:ReminderRecord].self,from:data){records=saved}
        status=pendingRevocation ? "Off · server removal pending":enabled ? "Connecting":"Off"
    }
    private var isDemo:Bool {
        #if DEBUG
        DemoFixtures.enabled
        #else
        false
        #endif
    }
    private func persist(){if let d=try? JSONEncoder().encode(records){defaults.set(d,forKey:"gameReminderRecords")}}
    func changeLead(_ value:Int){guard [5,10,30,60].contains(value) else{return};leadMinutes=value;defaults.set(value,forKey:"matchdayReminderLeadMinutes")}
    func refreshPermission() async {
        guard !isDemo else{return}
        switch await scheduler.status(){
        case .authorized:permissionStatus="Allowed"
        case .provisional:permissionStatus="Quiet delivery"
        case .denied:permissionStatus="Disabled in iOS Settings"
        case .notDetermined:permissionStatus="Not requested"
        case .ephemeral:permissionStatus="Temporary permission"
        @unknown default:permissionStatus="Unknown"
        }
    }
    func permission() async -> Bool {
        guard !isDemo else{return false}
        let settings=await scheduler.status()
        if settings == .authorized || settings == .provisional || settings == .ephemeral {await refreshPermission();return true}
        if settings == .denied {await refreshPermission();return false}
        do{let result=try await scheduler.requestAuthorization();await refreshPermission();return result}
        catch{permissionStatus="Permission unavailable";return false}
    }
    func activate(teams:Set<Int>) async {
        guard !isDemo else{return}
        self.teams=teams
        await refreshPermission();await refreshPending()
        if pendingRevocation{await retryRevocation()}
        do{let health=try await api.health();remoteAvailable=health.pushEnabled&&health.dataMode=="live"}
        catch{remoteAvailable=false}
        if enabled && remoteAvailable && !pendingRevocation{
            let os=await scheduler.status()
            if os == .authorized || os == .provisional || os == .ephemeral{
                status="Connecting";UIApplication.shared.registerForRemoteNotifications()
            }else{status="Enable notifications in iOS Settings"}
        }else if enabled{status="Live push unavailable"}
    }
    func start(teams:Set<Int>) async {
        guard !isDemo else{return}
        self.teams=teams
        if pendingRevocation{await retryRevocation();if pendingRevocation{return}}
        guard !teams.isEmpty else{status="Follow a football team first";return}
        do{let h=try await api.health();remoteAvailable=h.pushEnabled&&h.dataMode=="live";guard remoteAvailable else{status="Live alerts not configured";return}}
        catch{remoteAvailable=false;status="Live alerts unavailable";return}
        guard await permission() else{status="Enable notifications in iOS Settings";return}
        enabled=true;defaults.set(true,forKey:"liveAlertsEnabled")
        status="Connecting";UIApplication.shared.registerForRemoteNotifications()
    }
    func receiveToken(_ value:String) async {guard enabled && !pendingRevocation else{return};token=value;await sync()}
    func registrationFailed(){if enabled{status="Push registration unavailable"}}
    func updateTeams(_ current:Set<Int>) async {teams=current;if enabled&&token != nil{await sync()}}
    func sync() async {
        guard enabled,!pendingRevocation,token != nil else{return}
        if syncing{needsSync=true;return}
        syncing=true
        repeat{
            needsSync=false
            guard enabled,!pendingRevocation,let token else{break}
            let desired=teams
            do{
                let identity=try IdentityStore.load()
                let body=try JSONEncoder().encode(DeviceSubscription(id:identity.id,token:token,teams:Array(desired.sorted().prefix(50))))
                let result:Ack=try await api.request("v1/device",method:"PUT",auth:identity.secret,body:body)
                if enabled && !pendingRevocation{status=result.ok ? (desired.isEmpty ? "On · follow a football team":"Live alerts on"):"Unable to subscribe"}
            }catch{if enabled{status="Alert sync failed. Try again."}}
            if teams != desired{needsSync=true}
        }while needsSync && enabled && !pendingRevocation
        syncing=false
        if pendingRevocation{await retryRevocation()}
    }
    func stop() async {
        enabled=false;token=nil;defaults.set(false,forKey:"liveAlertsEnabled")
        pendingRevocation=true;defaults.set(true,forKey:"liveAlertsRevocationPending")
        UIApplication.shared.unregisterForRemoteNotifications()
        status="Off · server removal pending"
        if !syncing{await retryRevocation()}
    }
    func retryRevocation() async {
        guard pendingRevocation,!syncing,!revoking else{return}
        revoking=true;defer{revoking=false}
        do{
            let identity=try IdentityStore.load()
            let body=try JSONEncoder().encode(DeviceSubscription(id:identity.id,token:nil,teams:nil))
            let result:Ack=try await api.request("v1/device",method:"DELETE",auth:identity.secret,body:body)
            guard result.ok else{status="Off · server removal pending";return}
            pendingRevocation=false;defaults.set(false,forKey:"liveAlertsRevocationPending");status="Off"
        }catch{status="Off · server removal pending; will retry"}
    }
    func refreshPending() async {
        guard !isDemo else{return}
        let values=await scheduler.pending()
        pendingReminders=values
        let ids=Set(values.map(\.id)),now=clock()
        records=records.filter{ids.contains($0.key)&&$0.value.fireAt>now}
        persist()
    }
    func hasReminder(_ target:ReminderTarget)->Bool {
        pendingReminders.contains{$0.id==target.id || target.legacyID==$0.id}
    }
    func schedule(_ target:ReminderTarget,fresh:Bool) async -> String {
        guard fresh,!isDemo else{return "Refresh the schedule before setting a reminder."}
        guard let record=ReminderRecord(target:target,leadMinutes:leadMinutes,now:clock()) else{return "Game has started or is too close to the chosen reminder time."}
        guard await permission() else{return "Enable notifications in iOS Settings."}
        await refreshPending()
        if !hasReminder(target),pendingReminders.count>=48{return "You have 48 upcoming reminders. Remove one first."}
        do{
            try await scheduler.schedule(record)
            if let legacy=target.legacyID{scheduler.remove([legacy])}
            records[target.id]=record;persist();await refreshPending();return "Reminder set"
        }catch{return "Could not set reminder. Try again."}
    }
    func cancel(_ target:ReminderTarget) async {
        scheduler.remove([target.id,target.legacyID].compactMap{$0});records.removeValue(forKey:target.id);persist();await refreshPending()
    }
    func cancelPending(_ item:PendingGameReminder) async {
        scheduler.remove([item.id]);records.removeValue(forKey:item.id);persist();await refreshPending()
    }
    func cancelAll() async {
        await refreshPending();scheduler.remove(pendingReminders.map(\.id));records.removeAll();persist();await refreshPending()
    }
    // Only reconcile records whose exact fixture appears in a fresh successful provider envelope.
    // Do not infer that absent games are cancelled, and never opt a user in automatically.
    func reconcile(_ targets:[ReminderTarget],fresh:Bool) async {
        guard fresh,!isDemo,!reconciling else{return}
        reconciling=true;defer{reconciling=false}
        await refreshPending()
        let pendingIDs=Set(pendingReminders.map(\.id)),now=clock()
        for target in targets{
            guard let existing=records[target.id],pendingIDs.contains(target.id),existing.target != target else{continue}
            guard let replacement=ReminderRecord(target:target,leadMinutes:existing.leadMinutes,now:now) else{
                scheduler.remove([target.id]);records.removeValue(forKey:target.id);continue
            }
            // Remove an outdated request rather than leave a notification for an obsolete start time.
            scheduler.remove([target.id])
            do{try await scheduler.schedule(replacement);records[target.id]=replacement}
            catch{records.removeValue(forKey:target.id)}
        }
        persist();await refreshPending()
    }
}
