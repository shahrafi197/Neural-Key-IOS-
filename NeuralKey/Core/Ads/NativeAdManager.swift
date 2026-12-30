import Foundation
import GoogleMobileAds
import Observation

/// The Home screen's native ad (Google Mobile Ads), loaded like the Android app does it:
///
/// - It is preloaded in the background as soon as Remote Config is ready (during the splash),
///   so Home usually has an ad the moment it appears.
/// - Home shows a shimmer while a request is still out, and the ad once it arrives.
/// - When Home is covered (the menu, Premium) or the app leaves the foreground, the ad is taken
///   down and the next one is preloaded; when Home shows again it gets that fresh ad (the
///   Android onResume reload).
///
/// The ad unit and the on/off switch come from Remote Config (`native_ad_id`, `ads_enabled`),
/// read from the saved values in `RemoteSettings`.
@MainActor
@Observable
final class NativeAdManager {
    static let shared = NativeAdManager()

    /// The ad on Home now; nil while Home is covered or still waiting.
    private(set) var shownAd: NativeAd?
    /// Home is waiting for a request that is still out: it shows the shimmer.
    private(set) var isLoading = false

    @ObservationIgnored private var adLoader: AdLoader?
    @ObservationIgnored private var preloadedAd: NativeAd?
    @ObservationIgnored private var preloadedAt: Date?
    @ObservationIgnored private var wantsAd = false
    @ObservationIgnored private var isSDKStarted = false
    @ObservationIgnored private let delegate = LoaderDelegate()
    @ObservationIgnored private let clickDelegate = NativeClickDelegate()

    /// Native ads must be shown within an hour of loading; older ones are dropped.
    private static let maxAge: TimeInterval = 55 * 60

    private init() {
        delegate.onReceive = { [weak self] ad in self?.received(ad) }
        delegate.onFail = { [weak self] error in self?.failed(error) }
    }

    private var adsEnabled: Bool {
        #if DEBUG
        if LaunchOverrides.disablesAds { return false }
        #endif
        // Premium: no ads at all.
        return RemoteSettings.current.adsEnabled && !PremiumStatus.isActive
    }

    /// Starts the Google Mobile Ads SDK once, at launch.
    func startSDK() {
        guard !isSDKStarted else { return }
        isSDKStarted = true
        MobileAds.shared.start()
        AdDebugLog.note("SDK", "started, app id \(Bundle.main.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String ?? "missing")")
    }

    /// Loads the next ad in the background, unless one is ready or already on its way.
    func preload() {
        guard adsEnabled else { return }
        dropStalePreloadedAd()
        guard preloadedAd == nil, adLoader == nil else { return }
        request()
    }

    /// Home is on screen: show the preloaded ad, or the shimmer until one arrives.
    func show() {
        wantsAd = true
        guard adsEnabled else {
            AdDebugLog.note("Native", "not requested: ads_enabled \(RemoteSettings.current.adsEnabled), premium \(PremiumStatus.isActive)")
            shownAd = nil
            isLoading = false
            return
        }
        guard shownAd == nil else { return }
        dropStalePreloadedAd()
        if let ad = preloadedAd {
            preloadedAd = nil
            preloadedAt = nil
            shownAd = ad
            isLoading = false
            AdDebugLog.note("Native", "shown (preloaded)")
            shown(ad)
            return
        }
        isLoading = true
        if adLoader == nil {
            request()
        }
    }

    /// Home is covered or the app left the foreground: take the ad down and get the next one ready.
    func hide() {
        wantsAd = false
        shownAd = nil
        isLoading = false
        preload()
    }

    private func request() {
        let unitID = RemoteSettings.current.nativeAdID
        let loader = AdLoader(adUnitID: unitID, rootViewController: nil, adTypes: [.native], options: nil)
        loader.delegate = delegate
        adLoader = loader
        AdDebugLog.loading("Native", unit: unitID)
        loader.load(Request())
    }

    private func received(_ ad: NativeAd) {
        adLoader = nil
        if wantsAd, shownAd == nil {
            shownAd = ad
            isLoading = false
            AdDebugLog.loaded("Native", responseInfo: ad.responseInfo)
            shown(ad)
        } else {
            preloadedAd = ad
            preloadedAt = Date()
            AdDebugLog.loaded("Native", responseInfo: ad.responseInfo)
        }
    }

    private func failed(_ error: Error) {
        adLoader = nil
        // Home shows nothing in its place; the next show or resume tries again.
        isLoading = false
        AdDebugLog.failed("Native", error: error)
        AppAnalytics.adFailed(.native, error: error)
    }

    /// The ad is on Home: counted, and its taps too.
    private func shown(_ ad: NativeAd) {
        ad.delegate = clickDelegate
        AppAnalytics.adShown(.native, at: .home)
    }

    private func dropStalePreloadedAd() {
        if let loadedAt = preloadedAt, Date().timeIntervalSince(loadedAt) > Self.maxAge {
            preloadedAd = nil
            preloadedAt = nil
        }
    }
}

/// Receives the loader's callbacks (on the main thread) and passes them on.
private final class LoaderDelegate: NSObject, NativeAdLoaderDelegate {
    var onReceive: (@MainActor (NativeAd) -> Void)?
    var onFail: (@MainActor (Error) -> Void)?

    func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        MainActor.assumeIsolated { onReceive?(nativeAd) }
    }

    func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        MainActor.assumeIsolated { onFail?(error) }
    }
}

/// Counts taps on Home's native ad.
private final class NativeClickDelegate: NSObject, NativeAdDelegate {
    func nativeAdDidRecordClick(_ nativeAd: NativeAd) {
        AppAnalytics.adClicked(.native, at: .home)
    }
}
