import Foundation
import Observation

/// A page that opens over Settings, sliding in from the right.
enum SettingsPage: Equatable {
    case tones
    case language
}

enum AppRoute: Equatable {
    case splash
    case languageSelection
    case onboarding(OnboardingStep)
    case home
}

@MainActor
@Observable
final class AppRouter {
    private(set) var route: AppRoute {
        didSet {
            AdDebugLog.note("Route", "\(oldValue) → \(route)")
            SetupFunnel.routeChanged(route)
        }
    }
    var isPremiumPresented = false
    /// The guide video on screen, over everything (onboarding, Home's after setup, or the
    /// calculator's in place of the first rewarded ad).
    private(set) var presentedVideo: GuideVideo?
    /// What comes after Home's video (its interstitial ad).
    @ObservationIgnored private var afterVideo: (@MainActor () -> Void)?
    /// What comes after the calculator video: whether it was watched to the end.
    @ObservationIgnored private var afterCalculatorVideo: (@MainActor (Bool) -> Void)?
    /// It could not play: ads only, until the next launch.
    @ObservationIgnored private var didCalculatorVideoFail = false
    /// The sheet on Home that says what iOS asks next, and why.
    private(set) var permissionSheet: PermissionSheetContent?
    /// iOS's question, that the sheet's button opens over the sheet.
    @ObservationIgnored private var permissionQuestion: (@MainActor () -> Void)?
    /// When the button opened it.
    @ObservationIgnored private var permissionQuestionTime = Date.distantPast
    /// What comes after the answer.
    @ObservationIgnored private var afterPermissionAnswer: (@MainActor () -> Void)?
    var isSettingsPresented = false
    /// Home's sheet with the keyboard's languages is up.
    var isKeyboardsPresented = false
    /// Goes up each time something asks Home to show the rewarded ad (the keyboard's Get More).
    private(set) var rewardRequests = 0
    /// The page open over Settings, if any.
    var settingsPage: SettingsPage?
    /// A link that arrived before the home screen was ready (for example during the splash).
    @ObservationIgnored private var pendingLink: AppDeepLink?
    /// The splash finished and its interstitial is up: a second finish is ignored.
    @ObservationIgnored private var isLeavingSplash = false

    #if DEBUG
    /// UI tests' `-NKResetPreferences YES` was done.
    private static var didResetForLaunch = false
    #endif

    init(initialRoute: AppRoute = .splash) {
        #if DEBUG
        // Once per launch, as in `SettingsStore`: SwiftUI may create another router later (when the app
        // goes to Settings), which must not wipe the setup step saved in the meantime.
        if !Self.didResetForLaunch {
            Self.didResetForLaunch = true
            if LaunchOverrides.skipsKeyboardSetup || LaunchOverrides.shouldResetPreferences {
                OnboardingProgress.resetFirstLaunch()
                SetupFunnel.resetForTests()
            }
            if LaunchOverrides.shouldResetPreferences {
                GuideVideo.resetForTests()
            }
        }
        #endif
        if initialRoute == .splash, !FullAccessTrip.didRestartFromSettings {
            SetupFunnel.start(isSetupDone: OnboardingProgress.isSetupDone())
            // A new user: the onboarding video starts loading while the splash is up.
            if !OnboardingProgress.isSetupDone() {
                GuideVideoPlayer.shared.preloadAtLaunch(language: LanguageStore().selectedLanguage)
            } else {
                // Few rewrites left: the video for the first Get More loads from the splash, with
                // the saved links (again after Remote Config's answer, if they changed). Not while
                // SwiftUI is building the views: right after.
                Task { @MainActor in GuideVideoPlayer.shared.preloadCalculatorIfRunningLow() }
            }
        }
        if case .onboarding = initialRoute, let resumed = OnboardingProgress.resumeRoute() {
            route = resumed
        } else if initialRoute == .splash, FullAccessTrip.didRestartFromSettings {
            // Back from Settings after switching Full Access (iOS restarted the app): no splash
            // again, straight on to the next step (Home once Full Access is on).
            let next = OnboardingProgress.routeAfterSplash()
            route = next
            OnboardingProgress.record(next)
            if next == .home {
                // As when setup reaches Home: the notifications prompt, then an ad.
                // The app has only just started: Home shows, then the prompt right away.
                Task { @MainActor [weak self] in self?.arrivedHome(fromSetup: true, after: .milliseconds(500)) }
            }
        } else {
            route = initialRoute
        }
        SetupFunnel.routeChanged(route)
    }

    func completeSplash() {
        guard route == .splash, !isLeavingSplash else { return }
        isLeavingSplash = true
        // Refill came from Home, so it goes back to Home (whatever the saved setup step says).
        let next: AppRoute = pendingLink == .rewrites ? .home : OnboardingProgress.routeAfterSplash()
        // Splash to Home (every launch, and the keyboard's Refill): an interstitial ad first,
        // loaded during the splash; then Home, which for Refill opens the rewarded ad.
        if next == .home {
            InterstitialAdManager.shared.showWhenReady(at: .splash, underClosingAd: true) { [weak self] in self?.navigate(to: next) }
        } else {
            navigate(to: next)
            // A new user: Home's after-setup video loads in the background during setup.
            GuideVideoPlayer.shared.preload(.afterSetup, language: LanguageStore().selectedLanguage)
        }
    }

    /// A `neuralkey://` link from the keyboard. Refill (`rewrites`) comes in through the splash
    /// screen, even when the app was already open; the others open their place at once.
    func openFromKeyboard(_ link: AppDeepLink) {
        if link == .rewrites {
            // The video for the first refill is needed right after the splash: it loads from now.
            GuideVideoPlayer.shared.preload(.calculator, language: LanguageStore().selectedLanguage)
        }
        guard link == .rewrites, route == .home else {
            open(link)
            return
        }
        // Already watching the video that gives the rewrites: it goes on.
        guard presentedVideo != .calculator else { return }
        isSettingsPresented = false
        settingsPage = nil
        isKeyboardsPresented = false
        isPremiumPresented = false
        // Home shows it again after the splash.
        permissionSheet = nil
        permissionQuestion = nil
        afterPermissionAnswer = nil
        pendingLink = link
        isLeavingSplash = false
        AppAnalytics.log("refill_opened")
        route = .splash
    }

    /// Home › Keyboards: the keyboard's languages, in a sheet over Home.
    func openKeyboards() {
        isPremiumPresented = false
        isSettingsPresented = false
        settingsPage = nil
        isKeyboardsPresented = true
    }

    func completeLanguageSelection() {
        OnboardingProgress.recordLanguageChosen()
        AppAnalytics.languageChosen(LanguageStore().selectedLanguage.localizationCode)
        SetupFunnel.reach(.languageChosen)
        navigate(to: .onboarding(.first))
    }

    func continueOnboarding() {
        guard case .onboarding(let step) = route else { return }
        // Welcome to the setup steps: the onboarding video first (once, for a new user).
        if step == .welcome, presentedVideo == nil, GuideVideo.onboarding.isDue, !OnboardingProgress.isSetupDone() {
            GuideVideo.onboarding.markShown()
            presentedVideo = .onboarding
            return
        }
        navigate(to: step.next.map(AppRoute.onboarding) ?? .home)
    }

    func finishOnboarding() {
        navigate(to: .home)
    }

    private func navigate(to newRoute: AppRoute) {
        let previous = route
        isLeavingSplash = false
        route = newRoute
        OnboardingProgress.record(newRoute)
        if newRoute == .home, previous != .home {
            arrivedHome(fromSetup: previous != .splash)
        }
        if newRoute == .home, let link = pendingLink {
            pendingLink = nil
            open(link)
        }
    }

    /// Our sheet about the topic. Its button opens iOS's question (`ask`) over it, and the sheet stays
    /// until the answer; then `next`.
    private func explain(
        _ content: PermissionSheetContent,
        ask: @escaping @MainActor (@escaping @MainActor () -> Void) -> Void,
        then next: @escaping @MainActor () -> Void
    ) {
        guard route == .home else {
            ask(next)
            return
        }
        permissionQuestion = { [weak self] in
            ask { [weak self] in self?.permissionAnswered(content.topic) }
        }
        afterPermissionAnswer = next
        permissionSheet = content
        AppAnalytics.permissionExplained(content.topic)
    }

    /// The sheet's button: iOS asks, over the sheet.
    func continueFromPermissionSheet() {
        guard let topic = permissionSheet?.topic else { return }
        if let question = permissionQuestion {
            permissionQuestion = nil
            permissionQuestionTime = .now
            question()
            return
        }
        // iOS's question covers the button, so a tap now means that it did not come (iOS sometimes
        // shows it late or never): nobody gets stuck here, on without the answer.
        guard Date.now.timeIntervalSince(permissionQuestionTime) > 2 else { return }
        permissionAnswered(topic)
    }

    /// Once per sheet: a late answer, after the user went on without it, changes nothing here.
    private func permissionAnswered(_ topic: PermissionTopic) {
        guard permissionSheet?.topic == topic, let next = afterPermissionAnswer else { return }
        afterPermissionAnswer = nil
        next()
    }

    /// iOS's two questions, each over our sheet about it: notifications, then tracking (the ads wait
    /// for that answer). The first sheet turns into the second; after the last answer it slides away, then
    /// `next`. A question already answered is skipped, with its sheet.
    private func askPermissions(then next: @escaping @MainActor () -> Void) async {
        let asksNotifications = await NotificationPermission.isDue()
        let isOneOfTwo = asksNotifications && TrackingPermission.isDue
        let finish: @MainActor () -> Void = { [weak self] in
            guard let self, self.permissionSheet != nil else {
                next()
                return
            }
            self.permissionSheet = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                next()
            }
        }
        let askTracking: @MainActor () -> Void = { [weak self] in
            guard let self, TrackingPermission.isDue else {
                finish()
                return
            }
            self.explain(PermissionSheetContent(topic: .ads, isOneOfTwo: isOneOfTwo), ask: TrackingPermission.ask, then: finish)
        }
        guard asksNotifications else {
            NotificationPermission.ask(then: askTracking)
            return
        }
        explain(
            PermissionSheetContent(topic: .notifications, isOneOfTwo: isOneOfTwo),
            ask: NotificationPermission.ask,
            then: askTracking
        )
    }

    /// The first time Home opens, iOS asks about notifications and tracking (`askPermissions`); after the
    /// answers, an ad (the splash already showed one when Home came from it).
    ///
    /// After setup: the questions (unless answered before), then, once they are gone and the app is
    /// active again, the after-setup video (whatever the answers), then the ad. Never two at once:
    /// each waits for the one before.
    private func arrivedHome(fromSetup: Bool, after delay: Duration = .milliseconds(400)) {
        if fromSetup {
            AppAnalytics.onboardingComplete(KeyboardSetupStatus.current)
            // Loads while the prompt is up.
            GuideVideoPlayer.shared.preload(.afterSetup, language: LanguageStore().selectedLanguage)
        }
        Task { @MainActor [weak self] in
            // Home first, then the prompt over it.
            try? await Task.sleep(for: delay)
            await self?.askPermissions {
                // The welcome notification comes once all of this is over (after the ad closes).
                guard fromSetup, let self else {
                    NotificationPermission.sendWelcomeIfDue()
                    return
                }
                self.presentAfterSetupVideo {
                    // `isAdShown` in guide_videos' after_setup can switch this first-time ad off.
                    guard RemoteSettings.current.afterSetupAdShown else {
                        AdDebugLog.note("Interstitial", "after setup: off (isAdShown false)")
                        NotificationPermission.sendWelcomeIfDue()
                        return
                    }
                    InterstitialAdManager.shared.showWhenReady(at: .afterSetup, timeout: 8) {
                        NotificationPermission.sendWelcomeIfDue()
                    }
                }
            }
        }
    }

    /// Home's video after setup (once), then `next`; just `next` when it isn't due.
    private func presentAfterSetupVideo(then next: @escaping @MainActor () -> Void) {
        guard route == .home, presentedVideo == nil, GuideVideo.afterSetup.isDue else {
            next()
            return
        }
        GuideVideo.afterSetup.markShown()
        afterVideo = next
        presentedVideo = .afterSetup
    }

    /// The calculator video in place of the first rewarded ad. False when it isn't due (switched
    /// off, no link, seen before, or it could not play a moment ago): then the ad shows.
    /// `then` says whether it was watched to the end.
    func presentCalculatorVideo(then finished: @escaping @MainActor (Bool) -> Void) -> Bool {
        guard presentedVideo == nil, !didCalculatorVideoFail, !PremiumStatus.isActive, GuideVideo.calculator.isDue else {
            return false
        }
        afterCalculatorVideo = finished
        presentedVideo = .calculator
        return true
    }

    /// The video finished, was skipped or could not play: on with the flow.
    func finishVideo(_ outcome: GuideVideoPlayer.Outcome) {
        guard let video = presentedVideo else { return }
        presentedVideo = nil
        switch video {
        case .onboarding:
            if case .onboarding(let step) = route {
                navigate(to: step.next.map(AppRoute.onboarding) ?? .home)
            }
            // Home's video loads ahead (a new user who will see it).
            GuideVideoPlayer.shared.preload(.afterSetup, language: LanguageStore().selectedLanguage)
        case .afterSetup:
            let next = afterVideo
            afterVideo = nil
            Task { @MainActor in
                // The video fades out first.
                try? await Task.sleep(for: .milliseconds(450))
                next?()
            }
        case .calculator:
            var isWatched = false
            if case .completed = outcome { isWatched = true }
            // Shown once; one that could not play is tried again at the next launch.
            if isWatched {
                GuideVideo.calculator.markShown()
            } else {
                didCalculatorVideoFail = true
            }
            let finished = afterCalculatorVideo
            afterCalculatorVideo = nil
            Task { @MainActor in
                // The video fades out first.
                try? await Task.sleep(for: .milliseconds(450))
                finished?(isWatched)
            }
        }
    }

    func presentPremium(from source: AppAnalytics.PaywallSource) {
        AppAnalytics.paywallView(from: source)
        isPremiumPresented = true
    }

    func dismissPremium() {
        isPremiumPresented = false
    }

    func presentSettings() {
        AppAnalytics.log("menu_opened")
        isSettingsPresented = true
    }

    func dismissSettings() {
        isSettingsPresented = false
        settingsPage = nil
    }

    /// Shows the place a `neuralkey://` link names (from the keyboard's Add Tone or Settings
    /// buttons). Before onboarding is finished the link waits until the home screen opens.
    func open(_ link: AppDeepLink) {
        guard route == .home else {
            pendingLink = link
            return
        }
        isPremiumPresented = false
        isKeyboardsPresented = false
        switch link {
        case .tones:
            isSettingsPresented = true
            settingsPage = .tones
        case .settings:
            isSettingsPresented = true
            settingsPage = nil
        case .rewrites:
            isSettingsPresented = false
            settingsPage = nil
            rewardRequests += 1
        case .keyboards:
            openKeyboards()
        }
    }
}
