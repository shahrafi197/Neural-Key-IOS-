import SwiftUI

struct AppRootView: View {
    @State private var router = AppRouter(initialRoute: Self.initialRoute)
    @State private var languageStore = LanguageStore()
    @State private var settingsStore = SettingsStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            switch router.route {
            case .splash:
                SplashView(onFinish: router.completeSplash)
                    .transition(.opacity)
            case .languageSelection:
                LanguageSelectionView(store: languageStore, onDone: router.completeLanguageSelection)
                    .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading)))
            case .onboarding(let step):
                OnboardingView(step: step, onContinue: router.continueOnboarding, onFinish: router.finishOnboarding)
                    .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)))
            case .home:
                ZStack {
                    HomeView(
                        onPremium: { router.presentPremium(from: .homeCrown) },
                        // The interstitial ad first (when one is due), then the menu.
                        onMenu: { InterstitialAdManager.shared.show(at: .menu, then: router.presentSettings) },
                        isCovered: router.isSettingsPresented || router.isPremiumPresented
                            || router.isKeyboardsPresented
                            || router.presentedVideo != nil || router.permissionSheet != nil
                            || InterstitialAdManager.shared.isShowing
                            || RewardedAdManager.shared.isShowing,
                        rewardRequests: router.rewardRequests,
                        onKeyboards: router.openKeyboards,
                        onCalculatorVideo: router.presentCalculatorVideo
                    )
                    if router.isSettingsPresented {
                        SettingsDrawer(
                            store: settingsStore,
                            languageStore: languageStore,
                            onUpgrade: { router.presentPremium(from: .menu) },
                            onClose: router.dismissSettings,
                            page: $router.settingsPage
                        )
                        .transition(.move(edge: .trailing))
                        .zIndex(1)
                    }
                }
                .animation(AppAnimation.drawer, value: router.isSettingsPresented)
                .keyboardLanguagesSheet(isPresented: $router.isKeyboardsPresented)
                .permissionSheet(router.permissionSheet, onContinue: router.continueFromPermissionSheet)
                .transition(.opacity)
                .fullScreenCover(isPresented: $router.isPremiumPresented) {
                        PremiumView(onClose: router.dismissPremium)
                            .preferredColorScheme(.dark)
                            .appLanguage(languageStore.selectedLanguage)
                    }
            }
        }
        .overlay {
            // A guide video over everything (never under an ad: the ad waits for it).
            if let video = router.presentedVideo {
                GuideVideoView(video: video, language: languageStore.selectedLanguage, onFinish: router.finishVideo)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: router.presentedVideo)
        .animation(.easeInOut(duration: AppConfiguration.Transition.duration), value: router.route)
        .onChange(of: router.route, initial: true) { _, route in
            AppAnalytics.screen(route.analyticsName)
        }
        .onChange(of: languageStore.selectedLanguage) { _, language in
            // A language picked before the onboarding video: that one loads instead.
            switch router.route {
            case .languageSelection, .onboarding(.welcome):
                GuideVideoPlayer.shared.preload(.onboarding, language: language)
                GuideVideoPlayer.shared.preload(.afterSetup, language: language)
            default:
                break
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
                SetupFunnel.isOpeningSettings = false
                // What was used in the keyboard meanwhile.
                AppAnalytics.sendKeyboardEvents()
            case .background:
                SetupFunnel.appLeft(from: router.route)
                AppAnalytics.sendKeyboardEvents()
            default:
                break
            }
        }
        .background(AppColor.onboardingBackground.ignoresSafeArea())
        .environment(languageStore)
        .environment(settingsStore)
        // Links from the keyboard (Add Tone, Settings). The in-app keyboard opens them through
        // openURL, which lands here without leaving the app; the keyboard extension opens them
        // through iOS, which delivers them to onOpenURL.
        .environment(\.openURL, OpenURLAction { url in
            guard let link = AppDeepLink(url: url) else { return .systemAction }
            router.open(link)
            return .handled
        })
        .onOpenURL { url in
            AdDebugLog.note("URL", url.absoluteString)
            MetaEvents.opened(url)
            if let link = AppDeepLink(url: url) {
                router.openFromKeyboard(link)
            }
        }
        .appLanguage(languageStore.selectedLanguage)
        .preferredColorScheme(.dark)
        #if DEBUG
        .overlay(alignment: .topLeading) { AdDebugElement() }
        #endif
    }

    private static var initialRoute: AppRoute {
        #if DEBUG
        return LaunchOverrides.initialRoute ?? .splash
        #else
        return .splash
        #endif
    }
}

#Preview {
    AppRootView()
}

#if DEBUG
/// What AdMob answered (`AdDebugLog`), as a hidden element UI tests read on CI.
private struct AdDebugElement: View {
    private let log = AdDebugLog.shared

    var body: some View {
        Text(verbatim: " ")
            .font(.system(size: 1))
            .frame(width: 1, height: 1)
            .opacity(0.01)
            .allowsHitTesting(false)
            .accessibilityIdentifier("ads.debugLog")
            .accessibilityValue(Text(verbatim: log.lines.joined(separator: "\n")))
    }
}
#endif
