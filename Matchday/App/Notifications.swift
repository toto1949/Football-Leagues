import SwiftUI
import UIKit
import UserNotifications
import Security

final class FootballAppDelegate: NSObject, UIApplicationDelegate {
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
@MainActor final class AlertManager: ObservableObject {
    @Published private(set) var status="Off"
    @Published private(set) var enabled=false
    private let api=FootballAPI()
    private var token:String?
    private var teams=Set<Int>()
    private var registrationPending=false
    private let defaults=UserDefaults.standard
    init(){enabled=defaults.bool(forKey:"liveAlertsEnabled");status=enabled ? "Connecting" : "Off"}
    func permission() async -> Bool {
        let center=UNUserNotificationCenter.current()
        let settings=await center.notificationSettings()
        if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional {return true}
        if settings.authorizationStatus == .denied {status="Notifications disabled in Settings";return false}
        do{return try await center.requestAuthorization(options:[.alert,.sound,.badge])}catch{status="Notification permission unavailable";return false}
    }
    func start(teams:Set<Int>) async {
        self.teams=teams
        guard !teams.isEmpty else {status="Follow a team first";return}
        do {let h=try await api.health(); guard h.pushEnabled, h.dataMode=="live" else {status="Live alerts not configured";return}}
        catch {status="Live alerts unavailable";return}
        guard await permission() else{return}
        enabled=true;defaults.set(true,forKey:"liveAlertsEnabled");registrationPending=true
        status="Connecting";UIApplication.shared.registerForRemoteNotifications()
    }
    func receiveToken(_ token:String) async {self.token=token;registrationPending=false;if enabled{await sync()}}
    func registrationFailed(){registrationPending=false;status="Push registration unavailable"}
    func updateTeams(_ current:Set<Int>) async {teams=current;if enabled && token != nil{await sync()}}
    func sync() async {
        guard enabled,let token else{return}
        do {let identity=try IdentityStore.load();let body=try JSONEncoder().encode(DeviceSubscription(id:identity.id,token:token,teams:Array(teams.prefix(50))));let result:Ack=try await api.request("v1/device",method:"PUT",auth:identity.secret,body:body);status=result.ok ? "Live alerts on" : "Unable to subscribe"}
        catch{status="Alert sync failed. Try again."}
    }
    func stop() async {
        do {let identity=try IdentityStore.load();let body=try JSONEncoder().encode(DeviceSubscription(id:identity.id,token:nil,teams:nil));let _:Ack=try await api.request("v1/device",method:"DELETE",auth:identity.secret,body:body);enabled=false;defaults.set(false,forKey:"liveAlertsEnabled");UIApplication.shared.unregisterForRemoteNotifications();status="Off"}
        catch{status="Could not remove server subscription. Retry."}
    }
    func scheduleKickoff(_ match:FootballMatch) async -> String {
        guard match.isUpcoming else{return "This match has already started."}
        guard await permission() else{return "Enable notifications in iOS Settings."}
        let date=match.utcDate.addingTimeInterval(-600), delay=date.timeIntervalSinceNow
        guard delay>0 else{return "Kickoff is less than 10 minutes away."}
        let content=UNMutableNotificationContent();content.title="Kickoff in 10 minutes";content.body=match.home.name+" vs "+match.away.name;content.sound = .default
        let request=UNNotificationRequest(identifier:"kickoff-\(match.id)",content:content,trigger:UNTimeIntervalNotificationTrigger(timeInterval:delay,repeats:false))
        do{try await UNUserNotificationCenter.current().add(request);return "Reminder set"}catch{return "Could not set reminder"}
    }
    func hasKickoffReminder(_ match:FootballMatch) async -> Bool {
        let id="kickoff-\(match.id)"
        return await UNUserNotificationCenter.current().pendingNotificationRequests().contains { $0.identifier == id }
    }
    func cancelKickoff(_ match:FootballMatch){UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:["kickoff-\(match.id)"])}
}
