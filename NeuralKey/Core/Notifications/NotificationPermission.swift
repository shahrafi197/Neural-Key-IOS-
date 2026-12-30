import UIKit
import UserNotifications

/// Asks for permission to send notifications once: the first time Home opens, after our own sheet
/// that says what they are about (`PermissionSheet`, shown by `AppRouter`).
@MainActor
enum NotificationPermission {
    private static let askedKey = "NKNotificationPermissionAsked"
    /// Allowed, and the welcome notification not sent yet (it waits for the after-setup ad).
    private static let welcomeDueKey = "NKWelcomeNotificationDue"

    static var shouldAsk: Bool {
        #if DEBUG
        // UI tests: only the test of this prompt (`-NKAsksNotifications YES`) sees it.
        guard UserDefaults.standard.bool(forKey: "NKAsksNotifications") else { return false }
        #endif
        return !UserDefaults.standard.bool(forKey: askedKey)
    }

    /// iOS will really show its prompt: it does so only once per install.
    static func isDue() async -> Bool {
        guard shouldAsk else { return false }
        return await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined
    }

    /// Shows iOS's prompt (when not asked before), then runs `action` once it is answered.
    static func ask(then action: @escaping @MainActor () -> Void) {
        guard shouldAsk else {
            action()
            return
        }
        UserDefaults.standard.set(true, forKey: askedKey)
        AppAnalytics.notificationPromptShown()
        Task { @MainActor in
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) ?? false
            AppAnalytics.notificationPermission(granted)
            if granted {
                PushMessaging.shared.register()
                UserDefaults.standard.set(true, forKey: welcomeDueKey)
            }
            // iOS's prompt leaves the app inactive for a moment after the answer: an ad shown
            // then has no screen to go on.
            for _ in 0..<30 where UIApplication.shared.applicationState != .active {
                try? await Task.sleep(for: .milliseconds(100))
            }
            try? await Task.sleep(for: .milliseconds(300))
            action()
        }
    }

    /// The welcome notification, once the user allowed notifications and what follows the
    /// prompt is over (the after-setup video and its ad): a moment later, as a banner.
    static func sendWelcomeIfDue() {
        guard UserDefaults.standard.bool(forKey: welcomeDueKey) else { return }
        UserDefaults.standard.set(false, forKey: welcomeDueKey)
        sendWelcome()
    }

    private static func sendWelcome() {
        let center = UNUserNotificationCenter.current()
        center.delegate = ForegroundBanners.shared
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Welcome to Neural Key 👋")
        content.body = String(localized: "Your AI keyboard is ready. Tap 🌐 in any app to switch to Neural Key and write better replies.")
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "neuralkey.welcome",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        )
        center.add(request) { error in
            Task { @MainActor in
                AdDebugLog.note("Notifications", "welcome \(error == nil ? "scheduled" : "failed")")
            }
        }
        AppAnalytics.log("notification_welcome_sent")
    }
}

/// Shows notifications as banners while the app is open (its own, and Firebase Messaging's).
final class ForegroundBanners: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = ForegroundBanners()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
