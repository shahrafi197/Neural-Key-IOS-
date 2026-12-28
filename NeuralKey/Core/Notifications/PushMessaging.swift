import FirebaseMessaging
import UIKit
import UserNotifications

/// Firebase Cloud Messaging: messages sent from the Firebase console (Messaging) reach the
/// phone as iOS notifications, also while the app is in the background or closed (iOS shows
/// those itself), and as banners while it is open (`ForegroundBanners`).
///
/// Needs, once: an APNs authentication key (Apple Developer › Keys) uploaded in the Firebase
/// console › Project settings › Cloud Messaging › Apple app configuration.
final class PushMessaging: NSObject, MessagingDelegate, @unchecked Sendable {
    static let shared = PushMessaging()

    /// The topic every iOS user joins, for messages sent to a topic rather than to the app.
    static let allUsersTopic = "ios_all"

    /// At launch: the delegates, and the device's push address when notifications are allowed.
    @MainActor
    func start() {
        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().delegate = ForegroundBanners.shared
        Task { @MainActor in
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            if status == .authorized || status == .provisional || status == .ephemeral {
                self.register()
            }
        }
    }

    /// Asks iOS for the device's push address (APNs); Firebase turns it into its own token.
    @MainActor
    func register() {
        UIApplication.shared.registerForRemoteNotifications()
    }

    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken, !fcmToken.isEmpty else { return }
        let length = fcmToken.count
        Task { @MainActor in
            // Never the token itself.
            AdDebugLog.note("Push", "FCM token received (\(length) chars)")
        }
        Messaging.messaging().subscribe(toTopic: Self.allUsersTopic) { error in
            Task { @MainActor in
                AdDebugLog.note("Push", error == nil ? "topic \(Self.allUsersTopic) joined" : "topic failed: \(error!.localizedDescription)")
            }
        }
    }
}

/// The app's delegate, for the push address iOS gives the app, and to start Meta's SDK (which
/// needs `UIApplication`, not there yet in the app's `init`).
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        MetaEvents.startIfAnswered()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
        AdDebugLog.note("Push", "APNs registered")
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        AdDebugLog.note("Push", "APNs failed: \(error.localizedDescription)")
    }
}
