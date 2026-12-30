import StoreKit
import SwiftUI

struct HomeView: View {
    var onPremium: @MainActor () -> Void = {}
    var onMenu: @MainActor () -> Void = {}
    /// The menu or Premium is over Home: its ad comes down, and a fresh one shows on return.
    var isCovered = false
    /// Goes up when the keyboard's "No rewrites left" › Get More asks for the rewarded ad.
    var rewardRequests = 0
    /// Opens Home › Keyboards.
    var onKeyboards: @MainActor () -> Void = {}
    /// Shows the calculator video in place of the user's first rewarded ad, then says whether it
    /// was watched to the end; false when it isn't due.
    var onCalculatorVideo: @MainActor (_ then: @escaping @MainActor (Bool) -> Void) -> Bool = { _ in false }

    @State private var viewModel = HomeViewModel()
    @State private var keyboardPresenter = InAppKeyboardPresenter()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview
    private let nativeAd = NativeAdManager.shared
    private let rewardedAd = RewardedAdManager.shared
    private let premiumStore = PremiumStore.shared
    /// Rewrites added by the last rewarded ad: the congratulations dialog shows while set.
    @State private var rewardAmount: Int?
    /// What Get More's sheet offers, once the App Store's price is there.
    @State private var offer: PremiumOffer?
    @State private var isOfferShown = false
    @State private var toast: LocalizedStringKey?
    @State private var handledRewardRequests = 0
    @State private var isUpdateShown = false
    /// Later on the update dialog: not again until the next launch.
    private static var isUpdateDeferred = false

    var body: some View {
        content
            .background { HomeBackground() }
            .overlay(alignment: .bottom) {
                if let toast {
                    HomeToast(message: toast)
                        .padding(.bottom, 150)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .overlay {
                if let rewardAmount {
                    RewardDialog(
                        amount: rewardAmount,
                        total: viewModel.rewritesLeft,
                        isLoadingAd: rewardedAd.isWaiting,
                        onGetMore: { watchForRewrites(from: .rewardDialog) },
                        onClose: closeReward
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
                }
            }
            .overlay {
                if isUpdateShown {
                    let settings = RemoteSettings.current
                    UpdateDialog(
                        versionName: settings.latestVersionName,
                        isForced: isUpdateForced,
                        onUpdate: openAppStore,
                        onLater: {
                            Self.isUpdateDeferred = true
                            withAnimation(.easeOut(duration: 0.2)) { isUpdateShown = false }
                        }
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
                }
            }
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: isUpdateShown)
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: rewardAmount)
            .animation(.easeInOut(duration: 0.25), value: toast != nil)
            .inAppKeyboardHost(keyboardPresenter)
            .premiumOffer(offer, isPresented: $isOfferShown) {
                watchForRewrites(from: .getMore)
            }
            // Again after a subscription ends: its free trial is used up.
            .task(id: OfferSource(plansLoaded: premiumStore.products.count, isPremium: premiumStore.isPremium)) {
                offer = await PremiumOffer.load(from: premiumStore)
            }
            // Over everything, the keyboard too: nothing can be tapped while the ad loads.
            .adLoadingDialog(isPresented: rewardedAd.isWaiting)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    viewModel.refreshSetupStatus()
                    // Rewrites used in the keyboard meanwhile.
                    GuideVideoPlayer.shared.preloadCalculatorIfRunningLow()
                }
                updateNativeAd()
            }
            .onChange(of: isCovered) { _, isCovered in
                updateNativeAd()
                // The keyboard's languages may have changed in their sheet.
                if !isCovered { viewModel.refreshSetupStatus() }
            }
            .onChange(of: rewardRequests) { _, _ in handleRewardRequest() }
            .onReceive(NotificationCenter.default.publisher(for: RewriteBalance.didChange)) { _ in
                viewModel.refreshRewrites()
                GuideVideoPlayer.shared.preloadCalculatorIfRunningLow()
            }
            .onReceive(NotificationCenter.default.publisher(for: RemoteConfigSync.didSave)) { _ in
                checkForUpdate()
            }
            .onAppear {
                updateNativeAd()
                // Opened from the keyboard before Home was on screen.
                handleRewardRequest()
                checkForUpdate()
            }
            .onDisappear { nativeAd.hide() }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HomeHeader(onPremium: onPremium, onMenu: onMenu)
                    .padding(.leading, Layout.headerLeading)
                    .padding(.trailing, Layout.headerTrailing)
                    .padding(.top, Layout.headerTop)

                hero
                    .padding(.horizontal, Layout.heroLeading)
                    .padding(.top, Layout.headerToTitle)

                Text("TEST YOUR KEYBOARD")
                    .textStyle(.sectionLabel)
                    .foregroundStyle(AppColor.homeTextSecondary)
                    .padding(.leading, Layout.testLabelLeading)
                    .padding(.top, Layout.subtitleToTestLabel)

                KeyboardTestField(text: $viewModel.testText)
                    .padding(.horizontal, Layout.fieldHorizontal)
                    .padding(.top, Layout.testLabelToField)

                Text("SETUP")
                    .textStyle(.sectionLabelStrong)
                    .foregroundStyle(AppColor.textPrimary)
                    .padding(.leading, Layout.setupLabelLeading)
                    .padding(.top, Layout.fieldToSetupLabel)

                HomeSettingsCard(
                    viewModel: viewModel,
                    isLoadingReward: rewardedAd.isWaiting && rewardAmount == nil,
                    onKeyboards: onKeyboards,
                    onGetMore: getMore
                )
                    .padding(.horizontal, Layout.cardHorizontal)
                    .padding(.top, Layout.setupLabelToCard)
            }
            .padding(.bottom, Layout.bottomPadding)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HomeNativeAd(manager: nativeAd)
                .padding(.horizontal, Layout.adHorizontal)
                .padding(.top, Layout.adVertical)
                .padding(.bottom, Layout.adVertical)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    private enum Layout {
        static let headerTop: CGFloat = 14.narrowScaled
        static let headerLeading: CGFloat = 20.narrowScaled
        static let headerTrailing: CGFloat = 14.narrowScaled
        static let headerToTitle: CGFloat = 27.9.narrowScaled
        static let heroLeading: CGFloat = 16.narrowScaled
        static let titleToSubtitle: CGFloat = 8.7.narrowScaled
        static let subtitleToTestLabel: CGFloat = 30.9.narrowScaled
        static let testLabelLeading: CGFloat = 15.5.narrowScaled
        static let testLabelToField: CGFloat = 13.1.narrowScaled
        static let fieldHorizontal: CGFloat = 16.5.narrowScaled
        static let fieldToSetupLabel: CGFloat = 32.1.narrowScaled
        static let setupLabelLeading: CGFloat = 14.5.narrowScaled
        static let setupLabelToCard: CGFloat = 8.1.narrowScaled
        static let cardHorizontal: CGFloat = 12.5.narrowScaled
        static let bottomPadding: CGFloat = 24.narrowScaled
        static let adHorizontal: CGFloat = 12.narrowScaled
        static let adVertical: CGFloat = 8.narrowScaled
    }

    /// What the offer is made from: it is worked out again when either changes.
    private struct OfferSource: Equatable {
        let plansLoaded: Int
        let isPremium: Bool
    }

    /// Get More on Home: the Premium offer, with the rewarded ad as its other choice.
    private func getMore() {
        premiumStore.loadMissingProducts()
        // Ready by the time "Watch an ad" is tapped, however many rewrites are left.
        GuideVideoPlayer.shared.preload(.calculator, language: LanguageStore().selectedLanguage)
        AppAnalytics.paywallView(from: .getMore)
        isOfferShown = true
    }

    /// Remote Config's `latest_version_code` is above this build: "New update available".
    private func checkForUpdate() {
        #if DEBUG
        guard !LaunchOverrides.disablesUpdatePrompt else { return }
        let latest = LaunchOverrides.latestVersionCode ?? RemoteSettings.current.latestVersionCode
        #else
        let latest = RemoteSettings.current.latestVersionCode
        #endif
        guard !Self.isUpdateDeferred || isUpdateForced else { return }
        isUpdateShown = latest > AppVersion.code
    }

    /// Remote Config's forced update; a test's `-NKLatestVersionCode` shows the normal dialog.
    private var isUpdateForced: Bool {
        #if DEBUG
        if LaunchOverrides.latestVersionCode != nil {
            return false
        }
        #endif
        return RemoteSettings.current.isForceUpdate
    }

    private func openAppStore() {
        if let url = RemoteSettings.current.appStoreOpenURL {
            openURL(url)
        }
    }

    /// The keyboard's "No rewrites left" › Get More: the rewarded ad, once per request.
    private func handleRewardRequest() {
        guard rewardRequests != handledRewardRequests else { return }
        handledRewardRequests = rewardRequests
        isOfferShown = false
        watchForRewrites(from: .keyboard)
    }

    /// What gives the rewrites: the first time our calculator video (when Remote Config has it
    /// on), then always the rewarded ad. The ad also shows when the video can't play.
    private func watchForRewrites(from placement: AppAnalytics.AdPlacement) {
        let isShown = onCalculatorVideo { isWatched in
            guard isWatched else {
                watchRewardedAd(from: placement)
                return
            }
            let amount = RewriteBalance.addReward()
            AppAnalytics.rewardEarned(amount, at: placement)
            viewModel.refreshRewrites()
            rewardAmount = amount
        }
        if !isShown {
            watchRewardedAd(from: placement)
        }
    }

    /// The rewarded ad, then the congratulations dialog.
    private func watchRewardedAd(from placement: AppAnalytics.AdPlacement) {
        rewardedAd.show(at: placement) { outcome in
            viewModel.refreshRewrites()
            switch outcome {
            case .rewarded(let amount):
                rewardAmount = amount
            case .closedEarly:
                break
            case .unavailable:
                showToast("Ad not available right now. Please try again in a moment.", for: 4)
            }
        }
    }

    /// Done on the congratulations dialog. Someone who just got rewrites is happy, so Apple's rating
    /// dialog follows every time. iOS decides whether it really shows: at most three times in 365
    /// days for each person, and never in TestFlight builds.
    private func closeReward() {
        withAnimation(.easeOut(duration: 0.2)) { rewardAmount = nil }
        #if DEBUG
        guard LaunchOverrides.showsReviewPrompt || !LaunchOverrides.freezesHomeHeadline else { return }
        #endif
        Task {
            // The congratulations dialog fades out first.
            try? await Task.sleep(for: .milliseconds(600))
            requestReview()
        }
    }

    private func showToast(_ message: LocalizedStringKey, for seconds: TimeInterval = 2.5) {
        toast = message
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            toast = nil
        }
    }

    /// Like Android's onResume: Home on screen (not covered, app active) shows the ad,
    /// otherwise it comes down and the next one preloads.
    private func updateNativeAd() {
        if scenePhase == .active, !isCovered {
            nativeAd.show()
        } else {
            nativeAd.hide()
        }
    }

    private var headlineRotates: Bool {
        #if DEBUG
        !LaunchOverrides.freezesHomeHeadline
        #else
        true
        #endif
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: Layout.titleToSubtitle) {
            HomeHeadline(rotates: headlineRotates)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.homeTitle)
            Text("Smart Typing. AI Powered.\nPerfectly Personalized.")
                .textStyle(.homeSubtitle)
                .foregroundStyle(AppColor.homeTextSecondary)
        }
    }
}

private struct HomeBackground: View {
    var body: some View {
        AppColor.homeBackground
            .overlay(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: Layout.glowCornerRadius)
                    .fill(AppColor.royal.opacity(Layout.glowOpacity))
                    .frame(width: Layout.glowSize.width, height: Layout.glowSize.height)
                    .offset(Layout.glowOffset)
                    .blur(radius: Layout.glowBlur)
            }
            .dithered()
            .ignoresSafeArea()
    }

    private enum Layout {
        static let glowSize = CGSize(width: 273.scaled, height: 477.5.scaled)
        static let glowOffset = CGSize(width: (-78).scaled, height: (-191).scaled)
        static let glowCornerRadius: CGFloat = 136.5.scaled
        static let glowOpacity: Double = 0.19
        static let glowBlur: CGFloat = 50.scaled
    }
}

#Preview {
    HomeView()
        .preferredColorScheme(.dark)
}
