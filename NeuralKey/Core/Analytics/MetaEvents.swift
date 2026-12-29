import AppTrackingTransparency
import FacebookCore
import UIKit

/// Meta (Facebook) app events, so ads for the app on Facebook and Instagram can count the installs
/// they bring and find people who are likely to use it.
///
/// What Meta gets: the install and app opens, purchases and free trials (the SDK logs these by
/// itself), and that setup is finished (`setupComplete`). Never anything typed: the SDK is only in
/// the app, not in the keyboard, and Info.plist switches off its collection of screen titles, links
/// and screen layouts. In Events Manager, keep Automatic Advanced Matching off for the same
/// reason: it reads the app's text fields.
///
/// It starts only when the user answered iOS's tracking question with "Allow" (`TrackingPermission`).
/// After "Ask App Not to Track" nothing is sent, and it stops at the next launch if tracking is
/// switched off later. Apple still counts those installs, as totals (`AdInstallReport`).
///
/// Needs META_CLIENT_TOKEN (Config/Base.xcconfig). Without one, nothing starts. Debug builds send
/// nothing either, except the test of this (`-NKMetaEvents YES`).
@MainActor
enum MetaEvents {
    private static var isStarted = false
    private static let setupDueKey = "NKMetaSetupDue"
    /// A link that arrived before the SDK started.
    private static var pendingLink: URL?

    private static var isOn: Bool {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: "NKMetaEvents") else { return false }
        #endif
        let token = Bundle.main.object(forInfoDictionaryKey: "FacebookClientToken") as? String ?? ""
        if token.isEmpty {
            AdDebugLog.note("Meta", "off, no client token in this build")
        }
        return !token.isEmpty
    }

    /// At launch and after the tracking question. Does nothing unless the user allowed tracking.
    static func startIfAllowed() {
        guard !isStarted, isOn, ATTrackingManager.trackingAuthorizationStatus == .authorized else { return }
        isStarted = true
        #if DEBUG
        Settings.shared.enableLoggingBehavior(.appEvents)
        #endif
        ApplicationDelegate.shared.application(UIApplication.shared, didFinishLaunchingWithOptions: nil)
        AdDebugLog.note("Meta", "started, tracking \(Settings.shared.isAdvertiserTrackingEnabled ? "allowed" : "not allowed")")
        if let link = pendingLink {
            pendingLink = nil
            opened(link)
        }
        if UserDefaults.standard.bool(forKey: setupDueKey) {
            setupComplete()
        }
        #if DEBUG
        noteInstallAnswer()
        #endif
    }

    /// The keyboard is added with Full Access: the new user is ready to use Neural Key.
    /// Meta's "Complete tutorial", once per install. A new user gets here before the tracking question
    /// (Home asks it): it is kept until then, and sent only after "Allow".
    static func setupComplete() {
        guard isStarted else {
            UserDefaults.standard.set(true, forKey: setupDueKey)
            return
        }
        UserDefaults.standard.removeObject(forKey: setupDueKey)
        AppEvents.shared.logEvent(.completedTutorial)
        AdDebugLog.note("Meta", "setup complete")
    }

    /// A link that opened the app. Meta only gets its own (`fb…://`, or one with the data an ad's
    /// link carries), to know that an ad brought the user back.
    static func opened(_ url: URL) {
        guard isOn, isFromMeta(url) else { return }
        guard isStarted else {
            pendingLink = url
            return
        }
        ApplicationDelegate.shared.application(UIApplication.shared, open: url, options: [:])
    }

    private static func isFromMeta(_ url: URL) -> Bool {
        if url.scheme?.lowercased().hasPrefix("fb") == true { return true }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return items.contains { $0.name == "al_applink_data" }
    }

    #if DEBUG
    /// Whether Meta took the install event, for the test of this: the SDK keeps Meta's answer.
    private static func noteInstallAnswer() {
        guard let appID = Settings.shared.appID else { return }
        Task { @MainActor in
            for _ in 0..<60 {
                if let answer = UserDefaults.standard.object(forKey: "com.facebook.sdk:lastInstallResponse\(appID)") {
                    AdDebugLog.note("Meta", "install accepted \(answer)")
                    return
                }
                try? await Task.sleep(for: .seconds(1))
            }
            AdDebugLog.note("Meta", "install not accepted")
        }
    }
    #endif
}
