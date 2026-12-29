import GoogleMobileAds

/// Starts Google Mobile Ads and, with it, the ad networks AdMob's mediation can choose from: Google and
/// Meta Audience Network (through Google's Meta adapter). Which of them fills an ad is decided in AdMob
/// (Mediation), so the ad managers ask for ads as before.
///
/// Nothing starts, and no ad is requested, before the user has answered iOS's tracking question
/// (`TrackingPermission`), because Meta's SDK uses the answer. From iOS 17 it reads the answer
/// from iOS by itself: Meta's old "Advertiser Tracking Enabled" setting has nothing left to set.
@MainActor
enum AdsSDK {
    /// Started, with every network ready (or given up on): ads can be requested. A request sent
    /// earlier would reach Google only.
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
        AdDebugLog.note("SDK", "Meta adapter \(NSClassFromString("GADMediationAdapterFacebook") == nil ? "missing" : "linked")")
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
