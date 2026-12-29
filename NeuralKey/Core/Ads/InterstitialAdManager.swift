import Foundation
import GoogleMobileAds
import Observation
import SwiftUI
import UIKit

/// The interstitial ad shown when the Home menu button is tapped, like the Android app:
///
/// - It is preloaded in the background (as soon as Remote Config is ready, and again after each
///   one is shown), so it appears the moment the menu is tapped.
/// - After one is shown, taps within `ad_interval_time` seconds (Remote Config) open the menu
///   straight away; the first tap after the interval shows the next ad.
/// - The menu opens when the ad is closed (or at once when there is no ad to show).
///
/// The ad unit and the on/off switch come from Remote Config (`interstitial_ad_id`,
/// `ads_enabled`), read from the saved values in `RemoteSettings`.
@MainActor
@Observable
final class InterstitialAdManager {
    static let shared = InterstitialAdManager()

    /// An ad is on screen (Home's native ad stays down meanwhile).
    private(set) var isShowing = false

    @ObservationIgnored private var ad: InterstitialAd?
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var isLoading = false
    @ObservationIgnored private var lastShownAt: Date?
    @ObservationIgnored private var afterDismiss: (@MainActor () -> Void)?
    /// Run `afterDismiss` as the ad starts to close, so the next screen is already under it.
    @ObservationIgnored private var actsUnderClosingAd = false
    /// Where the ad on screen was shown (Analytics).
    @ObservationIgnored private var placement: AppAnalytics.AdPlacement = .menu
    @ObservationIgnored private let delegate = PresentationDelegate()

    /// Interstitials must be shown within an hour of loading; older ones are dropped.
    private static let maxAge: TimeInterval = 55 * 60

    private init() {
        delegate.onDismiss = { [weak self] in self?.finish() }
        delegate.onWillDismiss = { [weak self] in self?.willDismiss() }
        delegate.onClick = { [weak self] in
            guard let self else { return }
            AppAnalytics.adClicked(.interstitial, at: self.placement)
        }
        delegate.onFail = { [weak self] error in
            AdDebugLog.note("Interstitial", "could not show (\(error.localizedDescription))")
            self?.finish()
        }
    }

    private var adsEnabled: Bool {
        #if DEBUG
        if LaunchOverrides.disablesAds || LaunchOverrides.disablesInterstitialAds { return false }
        #endif
        // Premium: no ads at all.
        return RemoteSettings.current.adsEnabled && !PremiumStatus.isActive
    }

    /// Seconds after an ad during which no other one is shown.
    private var interval: TimeInterval {
        TimeInterval(max(0, RemoteSettings.current.adIntervalTime))
    }

    /// Loads the next ad in the background, unless one is ready or already on its way.
    func preload() {
        guard adsEnabled, AdsSDK.isReady else { return }
        dropStaleAd()
        guard ad == nil, !isLoading else { return }
        isLoading = true
        let unitID = RemoteSettings.current.interstitialAdID
        AdDebugLog.loading("Interstitial", unit: unitID)
        InterstitialAd.load(with: unitID, request: Request()) { [weak self] ad, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isLoading = false
                if let ad {
                    ad.fullScreenContentDelegate = self.delegate
                    self.ad = ad
                    self.loadedAt = Date()
                    AdDebugLog.loaded("Interstitial", responseInfo: ad.responseInfo)
                } else {
                    AdDebugLog.failed("Interstitial", error: error)
                    AppAnalytics.adFailed(.interstitial, error: error)
                }
            }
        }
    }

    /// Like `show(then:)`, but first waits up to `timeout` seconds for an ad that is still
    /// loading (the splash before the keyboard's Refill), so it can still be shown.
    /// - Parameter underClosingAd: go on (without animation) as the ad starts to close, so the
    ///   screen it covered (the splash) doesn't show again for a moment before the next one.
    func showWhenReady(
        at placement: AppAnalytics.AdPlacement,
        timeout: TimeInterval = 5,
        underClosingAd: Bool = false,
        then action: @escaping @MainActor () -> Void
    ) {
        guard adsEnabled else {
            action()
            return
        }
        preload()
        Task { @MainActor in
            let deadline = Date().addingTimeInterval(timeout)
            while ad == nil, isLoading || AdsSDK.isStarting, Date() < deadline {
                try? await Task.sleep(for: .milliseconds(200))
            }
            show(at: placement, underClosingAd: underClosingAd, then: action)
        }
    }

    /// Shows the ad if one is ready and the interval since the last one has passed, then runs
    /// `action` when it is closed; otherwise runs `action` at once.
    func show(
        at placement: AppAnalytics.AdPlacement,
        underClosingAd: Bool = false,
        then action: @escaping @MainActor () -> Void
    ) {
        dropStaleAd()
        guard adsEnabled, !isShowing,
              let ad,
              lastShownAt.map({ Date().timeIntervalSince($0) >= interval }) ?? true,
              let viewController = Self.topViewController() else {
            AdDebugLog.note("Interstitial", "not shown (ready: \(ad != nil), showing: \(isShowing), screen: \(Self.topViewController() != nil))")
            action()
            preload()
            return
        }
        self.ad = nil
        loadedAt = nil
        afterDismiss = action
        actsUnderClosingAd = underClosingAd
        isShowing = true
        lastShownAt = Date()
        self.placement = placement
        AdDebugLog.note("Interstitial", "shown")
        AppAnalytics.adShown(.interstitial, at: placement)
        ad.present(from: viewController)
    }

    private func willDismiss() {
        guard actsUnderClosingAd, let action = afterDismiss else { return }
        afterDismiss = nil
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { action() }
    }

    private func finish() {
        isShowing = false
        let action = afterDismiss
        afterDismiss = nil
        action?()
        preload()
    }

    private func dropStaleAd() {
        if let loadedAt, Date().timeIntervalSince(loadedAt) > Self.maxAge {
            ad = nil
            self.loadedAt = nil
        }
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

/// Receives the ad's full-screen callbacks (on the main thread) and passes them on.
private final class PresentationDelegate: NSObject, FullScreenContentDelegate {
    var onDismiss: (@MainActor () -> Void)?
    var onWillDismiss: (@MainActor () -> Void)?
    var onFail: (@MainActor (Error) -> Void)?
    var onClick: (@MainActor () -> Void)?

    func adDidRecordClick(_ ad: FullScreenPresentingAd) {
        MainActor.assumeIsolated { onClick?() }
    }

    func adWillDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        MainActor.assumeIsolated { onWillDismiss?() }
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        MainActor.assumeIsolated { onDismiss?() }
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        MainActor.assumeIsolated { onFail?(error) }
    }
}
