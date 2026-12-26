import FirebaseCore
import FirebaseRemoteConfig
import Foundation
import UIKit

/// Fetches Firebase Remote Config and saves every value in the App Group (`RemoteSettings`),
/// where the app and the keyboard extension read them:
/// - every launch of the app (while the splash shows): fresh from Firebase, no cache;
/// - on returning to the app: once a day (Firebase's cache in between);
/// - at once when the urgent version in the Realtime Database (`UrgentRemoteConfig`) is above
///   the saved one.
/// Nothing waits for it: until the fetch finishes, the saved values (or the defaults) are used.
@MainActor
enum RemoteConfigSync {
    private static var isRunning = false
    private static var foregroundObserver: NSObjectProtocol?
    /// Posted after a fetch saved the values (Home checks for an update).
    static let didSave = Notification.Name("NKRemoteConfigDidSave")

    /// `fresh`: skip Firebase's cache (the app's launch); otherwise once a day.
    static func start(fresh: Bool = true) {
        guard !isRunning else { return }
        isRunning = true
        if foregroundObserver == nil {
            foregroundObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
            ) { _ in
                MainActor.assumeIsolated { start(fresh: false) }
            }
        }
        let options = saveClientOptions()

        let config = RemoteConfig.remoteConfig()
        let settings = RemoteConfigSettings()
#if DEBUG
        // Debug builds always fetch, so a change in the Firebase console shows on the next launch.
        settings.minimumFetchInterval = 0
#else
        // Back in the app: once a day; a launch and the urgent version fetch fresh.
        settings.minimumFetchInterval = 24 * 60 * 60
#endif
        config.configSettings = settings
        config.setDefaults(RemoteSettings.Key.defaults.mapValues { $0 as NSString })
#if DEBUG
        // UI tests: the overridden values are there before the keyboard first opens.
        if !LaunchOverrides.remoteValueOverrides.isEmpty {
            RemoteSettings.save(RemoteSettings.current.values.merging(LaunchOverrides.remoteValueOverrides) { $1 })
        }
#endif

        Task {
            var urgentVersion: Int?
            if let options {
                urgentVersion = await UrgentRemoteConfig.remoteVersion(databaseURL: options.databaseURL)
            }
            let isUrgent = (urgentVersion ?? 0) > UrgentRemoteConfig.savedVersion
            do {
                if isUrgent || fresh {
                    // Skip the once-a-day cache: a launch, or values changed for something urgent.
                    _ = try await config.fetch(withExpirationDuration: 0)
                    _ = try await config.activate()
                    if let urgentVersion, urgentVersion > UrgentRemoteConfig.savedVersion {
                        UrgentRemoteConfig.savedVersion = urgentVersion
                    }
                    NSLog("Remote Config: fetched fresh (%@, urgent version %d)", isUrgent ? "urgent" : "launch", urgentVersion ?? 0)
                } else {
                    let status = try await config.fetchAndActivate()
                    NSLog("Remote Config: fetched (%@)", status == .successFetchedFromRemote ? "new values" : "cached values")
                }
            } catch {
                NSLog("Remote Config: fetch failed, keeping the last values (%@)", error.localizedDescription)
            }
            // The active values: just fetched, or the last activated ones. Only the iOS JSON
            // (`remote_config_ios`) counts; the top-level parameters are Android's. A key missing
            // from the JSON keeps the app's default.
            var values = RemoteSettings.merged([
                RemoteSettings.iOSParametersKey: config.configValue(forKey: RemoteSettings.iOSParametersKey).stringValue
            ])
#if DEBUG
            values.merge(LaunchOverrides.remoteValueOverrides) { $1 }
#endif
            RemoteSettings.save(values)
            let saved = RemoteSettings.current
            // Never log the key itself.
            NSLog(
                "Remote Config: saved %d values from %@; AI model %@, %@, collection %@",
                values.count, RemoteSettings.iOSParametersKey,
                saved.aiModelName, AIConfiguration.Gemini.apiKeySummary, saved.dbCollection
            )
            NSLog(
                "Remote Config: build %d, latest_version_code %d, is_force_update %@, minimum_rewrite %d, rewrites left %d",
                AppVersion.code, saved.latestVersionCode, saved.isForceUpdate ? "true" : "false",
                saved.minimumRewrite, RewriteBalance.current
            )
            NSLog(
                "Remote Config: prediction_versions %@",
                saved.predictionVersions.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
            )
            // Each video's switch, ad switch and per-language files (file names only, no links).
            for video in GuideVideo.allCases {
                let links = saved.guideVideoLinks[video.rawValue] ?? [:]
                let files = links.sorted { $0.key < $1.key }.map { language, link -> String in
                    let host = URL(string: link)?.host ?? "?"
                    let name = URL(string: link)?.lastPathComponent.removingPercentEncoding ?? "?"
                    return "\(language)=\(host == "firebasestorage.googleapis.com" ? "firebase" : host):\(name)"
                }
                NSLog("Remote Config: guide_videos %@ enabled=%@ %@ links: %@", video.rawValue,
                      saved.guideVideoEnabled(video.rawValue).map { $0 ? "true" : "false" } ?? "-",
                      video == .afterSetup ? "isAdShown=\(saved.afterSetupAdShown)" : "",
                      files.joined(separator: " | "))
            }
            isRunning = false
            // The ad unit is known now: preload Home's native ad while the splash is up.
            NativeAdManager.shared.preload()
            InterstitialAdManager.shared.preload()
            RewardedAdManager.shared.preload()
            // A language's version raised in prediction_versions: its pack downloads again.
            LanguagePackSync.startIfVersionsRaised()
            // A new user: the onboarding video with the fresh link (nothing new when it is the same).
            if !OnboardingProgress.isSetupDone() {
                let language = LanguageStore().selectedLanguage
                GuideVideoPlayer.shared.preload(.onboarding, language: language)
                // Home's video too, once it is the turn (it waits for the onboarding download).
                GuideVideoPlayer.shared.preload(.afterSetup, language: language)
            }
            // Rewrites nearly used up: the video Get More shows first.
            GuideVideoPlayer.shared.preloadCalculatorIfRunningLow()
            NotificationCenter.default.post(name: didSave, object: nil)
        }
    }

    /// Saves what the keyboard needs for its own urgent fetch (it has no Firebase SDK).
    private static func saveClientOptions() -> UrgentRemoteConfig.ClientOptions? {
        guard let firebase = FirebaseApp.app()?.options,
              let apiKey = firebase.apiKey,
              let projectID = firebase.projectID,
              let databaseURL = firebase.databaseURL else {
            return nil
        }
        let options = UrgentRemoteConfig.ClientOptions(
            apiKey: apiKey,
            appID: firebase.googleAppID,
            projectID: projectID,
            projectNumber: firebase.gcmSenderID,
            bundleID: firebase.bundleID,
            databaseURL: databaseURL
        )
        if UrgentRemoteConfig.clientOptions != options {
            UrgentRemoteConfig.clientOptions = options
        }
        return options
    }
}
