import UIKit
import TipKit
import Capacitor

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // The Apple Watch may have started the app in the background only to ask for its reading: answer first.
        AcademicWatchLink.shared.activate()
        if #available(iOS 17.0, *) { try? Tips.configure() }
        // Widget buttons, Control Center controls and Siri open sections through the same validated link as a widget tap.
        AcademicIntentRouter.handler = { id in _ = AcademicCompanion.shared.handle(url: AcademicLink.url(id)) }
        // The morning brief: its words come from the app's data; a background refresh (registered now, as iOS requires)
        // tries fresher data shortly before it, and the last known data is used otherwise.
        AssistantBriefCenter.shared.source = AcademicAssistant.shared
        AssistantBriefCenter.shared.registerBackgroundRefresh(id: AcademicAssistant.refreshTaskID)
        // The deadline Live Activity: cleans up after a forced quit and receives the tokens of cards the server starts.
        AcademicLive.start()
        return true
    }

    // تنبيهات APNs: يُسلَّم توكن الجهاز (أو سبب الفشل) إلى إضافة Capacitor
    // PushNotifications، فتصل إلى الصفحة عبر حدث "registration".
    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        NotificationCenter.default.post(name: .capacitorDidRegisterForRemoteNotifications,
                                        object: deviceToken)
        // The Lock Screen cards' quiet hours and alert switch also silence this phone's ordinary notification sound: the server
        // links the choices to this token (only for the signed-in owner of the token's push record).
        UserDefaults.standard.set(deviceToken.map { String(format: "%02x", $0) }.joined(), forKey: "academic.apnsToken")
        AcademicLive.resendSettingsSoon()
        GlanceSilent.received(deviceToken: deviceToken)
    }

    /// The server's silent widget refresh (iOS 17 to 25). Any other push is left as it was.
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        guard GlanceSilent.isRefresh(userInfo) else { completionHandler(.noData); return }
        Task { @MainActor in completionHandler(await AcademicWidgetLink.shared.refresh(force: true) ? .newData : .noData) }
    }

    func application(_ application: UIApplication,
                     didFailToRegisterForRemoteNotificationsWithError error: Error) {
        NotificationCenter.default.post(name: .capacitorDidFailToRegisterForRemoteNotifications,
                                        object: error)
    }

    func applicationWillResignActive(_ application: UIApplication) {
        // Sent when the application is about to move from active to inactive state. This can occur for certain types of temporary interruptions (such as an incoming phone call or SMS message) or when the user quits the application and it begins the transition to the background state.
        // Use this method to pause ongoing tasks, disable timers, and invalidate graphics rendering callbacks. Games should use this method to pause the game.
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // Use this method to release shared resources, save user data, invalidate timers, and store enough application state information to restore your application to its current state in case it is terminated later.
        // If your application supports background execution, this method is called instead of applicationWillTerminate: when the user quits.
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        // Called as part of the transition from the background to the active state; here you can undo many of the changes made on entering the background.
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Restart any tasks that were paused (or not yet started) while the application was inactive. If the application was previously in the background, optionally refresh the user interface.
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // Called when the application is about to terminate. Save data if appropriate. See also applicationDidEnterBackground:.
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: "Default Configuration",
                                          sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }

    // Menu bar on the Mac and the ⌘ shortcut list on iPad: see ShellMenu.
    override func buildMenu(with builder: UIMenuBuilder) {
        super.buildMenu(with: builder)
        ShellMenu.build(builder)
    }

    @objc func shellOpen(_ sender: UICommand) {
        guard let id = sender.propertyList as? String else { return }
        ShellModel.shared.open(id)
    }
}
