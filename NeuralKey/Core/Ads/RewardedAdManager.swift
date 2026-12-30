import Foundation
import GoogleMobileAds
import Observation
import UIKit

/// The rewarded ad behind Home's Get More button: watching it to the end adds
/// `rewarded_ad_words` rewrites (Remote Config) to the balance.
///
/// It is preloaded in the background (once Remote Config is ready, and again after each one),
/// so Get More usually shows it at once; otherwise Home waits under "Loading Ad.." while one
/// loads, at most `waitLimit`, then says none is available.
@MainActor
@Observable
final class RewardedAdManager {
    static let shared = RewardedAdManager()

    enum Outcome: Equatable {
        /// Watched to the end: this many rewrites were added.
        case rewarded(Int)
        /// Closed before the reward.
        case closedEarly
        /// No ad could be loaded or shown.
        case unavailable
    }

    /// Get More was tapped and the ad is still loading.
    private(set) var isWaiting = false
    /// An ad is on screen (Home's native ad stays down meanwhile).
    private(set) var isShowing = false

    @ObservationIgnored private var ad: RewardedAd?
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var isLoading = false
    @ObservationIgnored private var earnedReward = false
    /// Ends a wait that takes too long.
    @ObservationIgnored private var waitTimeout: Task<Void, Never>?
    @ObservationIgnored private var onFinish: (@MainActor (Outcome) -> Void)?
    @ObservationIgnored private let delegate = RewardedPresentationDelegate()
    /// Where the ad was asked for (Analytics).
    @ObservationIgnored private var placement: AppAnalytics.AdPlacement = .getMore

    /// Rewarded ads must be shown within an hour of loading; older ones are dropped.
    private static let maxAge: TimeInterval = 55 * 60
    /// The longest the user waits for an ad. One that comes later is kept for the next tap.
    private static let waitLimit: TimeInterval = 35

    private init() {
        delegate.onDismiss = { [weak self] in self?.finish() }
        delegate.onClick = { [weak self] in
            guard let self else { return }
            AppAnalytics.adClicked(.rewarded, at: self.placement)
        }
        delegate.onFail = { [weak self] error in
            AdDebugLog.note("Rewarded", "could not show (\(error.localizedDescription))")
            self?.finish()
        }
    }

    private var adsEnabled: Bool {
        #if DEBUG
        if LaunchOverrides.holdsRewardedAd { return true }
        if LaunchOverrides.disablesAds || LaunchOverrides.disablesRewardedAds { return false }
        #endif
        // Premium: no ads at all.
        return RemoteSettings.current.adsEnabled && !PremiumStatus.isActive
    }

    /// Loads the next ad in the background, unless one is ready or already on its way.
    func preload() {
        guard adsEnabled else { return }
        dropStaleAd()
        // Not ready yet: `AdsSDK` calls this again once it is.
        guard ad == nil, !isLoading, AdsSDK.isReady else { return }
        isLoading = true
        #if DEBUG
        // A request AdMob never answers.
        if LaunchOverrides.holdsRewardedAd { return }
        #endif
        let unitID = RemoteSettings.current.rewardedAdID
        AdDebugLog.loading("Rewarded", unit: unitID)
        RewardedAd.load(with: unitID, request: Request()) { [weak self] ad, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isLoading = false
                if let ad {
                    ad.fullScreenContentDelegate = self.delegate
                    self.ad = ad
                    self.loadedAt = Date()
                    AdDebugLog.loaded("Rewarded", responseInfo: ad.responseInfo)
                    if self.isWaiting {
                        self.stopWaiting()
                        self.present()
                    }
                } else {
                    AdDebugLog.failed("Rewarded", error: error)
                    AppAnalytics.adFailed(.rewarded, error: error)
                    if self.isWaiting {
                        self.stopWaiting()
                        self.complete(with: .unavailable)
                    }
                }
            }
        }
    }

    /// Shows the ad (loading it first if needed); `onFinish` says how it went.
    func show(at placement: AppAnalytics.AdPlacement, onFinish: @escaping @MainActor (Outcome) -> Void) {
        guard !isShowing, !isWaiting else { return }
        self.placement = placement
        self.onFinish = onFinish
        #if DEBUG
        if LaunchOverrides.skipsRewardedAd {
            complete(with: .rewarded(RewriteBalance.addReward()))
            return
        }
        #endif
        guard adsEnabled else {
            complete(with: .unavailable)
            return
        }
        dropStaleAd()
        if ad != nil {
            present()
        } else {
            startWaiting()
            preload()
        }
    }

    private func startWaiting() {
        isWaiting = true
        waitTimeout = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.waitLimit))
            guard !Task.isCancelled, let self, self.isWaiting else { return }
            AdDebugLog.note("Rewarded", "still loading after \(Int(Self.waitLimit)) s: gave up waiting")
            self.stopWaiting()
            self.complete(with: .unavailable)
        }
    }

    private func stopWaiting() {
        isWaiting = false
        waitTimeout?.cancel()
        waitTimeout = nil
    }

    private func present() {
        guard let ad, let viewController = Self.topViewController() else {
            complete(with: .unavailable)
            return
        }
        self.ad = nil
        loadedAt = nil
        earnedReward = false
        isShowing = true
        AdDebugLog.note("Rewarded", "shown")
        AppAnalytics.adShown(.rewarded, at: placement)
        ad.present(from: viewController) { [weak self] in
            MainActor.assumeIsolated {
                self?.earnedReward = true
            }
        }
    }

    private func finish() {
        isShowing = false
        let amount = earnedReward ? RewriteBalance.addReward() : nil
        earnedReward = false
        if let amount {
            AdDebugLog.note("Rewarded", "earned \(amount) rewrites")
            AppAnalytics.rewardEarned(amount, at: placement)
        }
        complete(with: amount.map(Outcome.rewarded) ?? .closedEarly)
        preload()
    }

    private func complete(with outcome: Outcome) {
        let action = onFinish
        onFinish = nil
        action?(outcome)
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
private final class RewardedPresentationDelegate: NSObject, FullScreenContentDelegate {
    var onDismiss: (@MainActor () -> Void)?
    var onFail: (@MainActor (Error) -> Void)?
    var onClick: (@MainActor () -> Void)?

    func adDidRecordClick(_ ad: FullScreenPresentingAd) {
        MainActor.assumeIsolated { onClick?() }
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        MainActor.assumeIsolated { onDismiss?() }
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        MainActor.assumeIsolated { onFail?(error) }
    }
}
