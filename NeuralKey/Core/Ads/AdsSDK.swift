import GoogleMobileAds

/// Starts Google Mobile Ads, the app's only ad network: Meta's ads SDK (Audience Network) is not in the
/// app, only its SDK for our own ads on Facebook and Instagram (`MetaEvents`).
///
/// Nothing starts, and no ad is requested, before the user has answered iOS's tracking question
/// (`TrackingPermission`): the first ad can then already use the answer.
@MainActor
enum AdsSDK {
    /// Started and ready: ads can be requested.
    private(set) static var isReady = false
    private static var isStarted = false
    /// Remote Config has answered (or failed, leaving the last values).
    private static var hasAdUnits = false

    /// Started and not ready yet: an ad may still come.
    static var isStarting: Bool { isStarted && !isReady }

    /// At launch, and after the tracking question. Does nothing while the question is unanswered.
    static func startIfAnswered() {
        guard !isStarted, !TrackingPermission.isPending else { return }
        isStarted = true
        let appID = Bundle.main.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String ?? "missing"
        AdDebugLog.note("SDK", "started, app id \(appID)")
        MobileAds.shared.start { status in
            let networks = status.adapterStatusesByClassName
                .map { "\($0.key)=\($0.value.state == .ready ? "ready" : "not ready")" }
                .sorted()
                .joined(separator: " ")
            Task { @MainActor in
                AdDebugLog.note("SDK", "ready, \(networks)")
                isReady = true
                preloadAll()
            }
        }
    }

    static func adUnitsKnown() {
        hasAdUnits = true
        preloadAll()
    }

    private static func preloadAll() {
        guard isReady, hasAdUnits else { return }
        NativeAdManager.shared.preload()
        InterstitialAdManager.shared.preload()
        RewardedAdManager.shared.preload()
    }
}
