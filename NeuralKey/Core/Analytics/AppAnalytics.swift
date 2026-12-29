import FirebaseAnalytics
import Foundation

/// Firebase Analytics: the new user's setup funnel, Premium, ads, the keyboard's features, and
/// the app's main actions. Firebase also records installs, sessions and (through AdMob) ad
/// impressions by itself; `PremiumStore` sends each purchase's revenue (`logTransaction`).
///
/// Debug builds (simulator tests on CI) send nothing, so the numbers are real users only; they
/// print each event instead ("Analytics: …").
enum AppAnalytics {
    static func start() {
        #if DEBUG
        Analytics.setAnalyticsCollectionEnabled(false)
        #else
        Analytics.setAnalyticsCollectionEnabled(true)
        #endif
    }

    static func log(_ event: String, _ parameters: [String: Any]? = nil) {
        Analytics.logEvent(event, parameters: parameters)
        #if DEBUG
        let text = (parameters ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
        NSLog("Analytics: %@ %@", event, text)
        // UI tests read them in the hidden log element too.
        let line = text.isEmpty ? event : "\(event) \(text)"
        Task { @MainActor in AdDebugLog.note("Analytics", line) }
        #endif
    }

    // MARK: - Setup

    static func languageChosen(_ code: String) {
        log("language_chosen", ["language": code])
    }

    static func onboardingStep(_ step: OnboardingStep) {
        let name = switch step {
        case .welcome: "welcome"
        case .addKeyboard: "add_keyboard"
        case .allowFullAccess: "allow_full_access"
        }
        log("onboarding_step", ["step": name])
    }

    static func onboardingComplete(_ state: KeyboardSetupState) {
        log("onboarding_complete", ["keyboard_added": state != .notAdded ? 1 : 0, "full_access": state == .fullAccess ? 1 : 0])
    }

    static func fullAccessChanged(_ isOn: Bool) {
        log("full_access_changed", ["on": isOn ? 1 : 0])
        Analytics.setUserProperty(isOn ? "yes" : "no", forName: "full_access")
    }

    /// iOS's notifications prompt is on screen.
    static func notificationPromptShown() {
        log("notification_prompt_shown")
    }

    static func notificationPermission(_ granted: Bool) {
        log("notification_permission", ["granted": granted ? 1 : 0])
        Analytics.setUserProperty(granted ? "yes" : "no", forName: "notifications")
    }

    /// The sheet that comes before one of iOS's questions (notifications or tracking) is on screen.
    static func permissionExplained(_ topic: PermissionTopic) {
        log("permission_explained", ["topic": topic.rawValue])
    }

    /// The answer to iOS's tracking question.
    static func trackingPermission(_ granted: Bool) {
        log("tracking_permission", ["granted": granted ? 1 : 0])
    }

    static func screen(_ name: String) {
        log(AnalyticsEventScreenView, [AnalyticsParameterScreenName: name, AnalyticsParameterScreenClass: name])
    }

    // MARK: - Premium

    /// Where the Premium screen was opened from, or its offer (Home's Get More sheet).
    enum PaywallSource: String {
        case homeCrown = "home_crown"
        case menu
        case getMore = "get_more"
    }

    static func paywallView(from source: PaywallSource) {
        log("paywall_view", ["source": source.rawValue])
    }

    static func planSelected(_ plan: PremiumPlan) {
        log("plan_selected", ["plan": plan.rawValue])
    }

    static func paywallClose(plan: PremiumPlan) {
        log("paywall_close", ["plan": plan.rawValue])
    }

    static func purchaseStart(_ plan: PremiumPlan) {
        log("purchase_start", ["plan": plan.rawValue])
    }

    static func purchaseSuccess(_ plan: PremiumPlan, price: Decimal, currency: String?, isTrial: Bool) {
        var parameters: [String: Any] = [
            "plan": plan.rawValue,
            "trial": isTrial ? 1 : 0,
            AnalyticsParameterValue: NSDecimalNumber(decimal: price).doubleValue,
        ]
        if let currency {
            parameters[AnalyticsParameterCurrency] = currency
        }
        log("purchase_success", parameters)
        Analytics.setUserProperty("yes", forName: "premium")
    }

    static func purchasePending(_ plan: PremiumPlan) {
        log("purchase_pending", ["plan": plan.rawValue])
    }

    static func purchaseCancel(_ plan: PremiumPlan) {
        log("purchase_cancel", ["plan": plan.rawValue])
    }

    static func purchaseFail(_ plan: PremiumPlan, reason: String) {
        log("purchase_fail", ["plan": plan.rawValue, "reason": String(reason.prefix(100))])
    }

    static func restore(found: Bool) {
        log("restore", ["found": found ? 1 : 0])
    }

    // MARK: - Ads

    /// An ad's kind in Analytics.
    enum AdType: String {
        case interstitial
        case native
        case rewarded
    }

    /// Where an ad was shown.
    enum AdPlacement: String {
        /// The interstitial between the splash and Home.
        case splash
        /// The interstitial after setup reaches Home.
        case afterSetup = "after_setup"
        /// The interstitial before the menu opens.
        case menu
        /// Home's native ad.
        case home
        /// The rewarded ad from Home's Get More.
        case getMore = "get_more"
        /// The rewarded ad from the reward dialog's Get More (watched another).
        case rewardDialog = "reward_dialog"
        /// The rewarded ad from the keyboard's "No rewrites left" › Get More (or Refill).
        case keyboard
    }

    static func adShown(_ type: AdType, at placement: AdPlacement) {
        log("ad_shown", ["ad_type": type.rawValue, "placement": placement.rawValue])
    }

    static func adClicked(_ type: AdType, at placement: AdPlacement) {
        log("ad_clicked", ["ad_type": type.rawValue, "placement": placement.rawValue])
    }

    /// No ad came back (no fill, or an error): AdMob's error code.
    static func adFailed(_ type: AdType, error: Error?) {
        let code = (error as NSError?)?.code ?? -1
        log("ad_failed", ["ad_type": type.rawValue, "code": code])
    }

    static func rewardEarned(_ amount: Int, at placement: AdPlacement) {
        log("reward_earned", ["amount": amount, "placement": placement.rawValue])
    }

    // MARK: - App settings

    static func toneAdded(_ tone: AITone) {
        log("tone_added", ["tone": tone.rawValue])
    }

    static func keyboardLanguageAdded(_ language: KeyboardLanguage) {
        log("keyboard_language_added", ["language": language.rawValue])
    }

    // MARK: - Guide videos

    private static func video(_ video: GuideVideo, language: String, _ extra: [String: Any] = [:]) -> [String: Any] {
        extra.merging(["video_type": video.rawValue, "language": language]) { $1 }
    }

    private static func seconds(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }

    static func videoPreloadStarted(_ video: GuideVideo, language: String) {
        log("video_preload_started", self.video(video, language: language))
    }

    static func videoPreloadReady(_ video: GuideVideo, language: String, loadingDuration: Double) {
        log("video_preload_ready", self.video(video, language: language, ["loading_duration": seconds(loadingDuration)]))
    }

    static func videoStarted(_ video: GuideVideo, language: String, loadingDuration: Double) {
        log("video_started", self.video(video, language: language, ["loading_duration": seconds(loadingDuration)]))
    }

    static func videoCompleted(_ video: GuideVideo, language: String, playbackDuration: Double) {
        log("video_completed", self.video(video, language: language, ["playback_duration": seconds(playbackDuration)]))
    }

    static func videoSkipped(_ video: GuideVideo, language: String, playbackDuration: Double) {
        log("video_skipped", self.video(video, language: language, ["playback_duration": seconds(playbackDuration)]))
    }

    /// `category` is a short name (offline, timeout, http_404 …), never a link.
    static func videoFailed(_ video: GuideVideo, language: String, category: String) {
        log("video_failed", self.video(video, language: language, ["error_category": category]))
    }

    static func videoFallbackUsed(_ video: GuideVideo, from language: String, to fallback: String) {
        log("video_fallback_used", self.video(video, language: fallback, ["from_language": language]))
    }

    // MARK: - Keyboard

    /// Sends what was used in the keyboard since the app last sent it (`UsageEvents`).
    static func sendKeyboardEvents() {
        for event in UsageEvents.takeAll() {
            log(event.name, event.parameters.isEmpty ? nil : event.parameters)
        }
    }
}

/// How far each new user gets through setup, step by step: one event per step, sent once per
/// install, so Firebase's funnel shows how many reach each step and where they leave
/// (`setup_left` names the screen they left from).
///
/// Only a new user's setup counts: it starts at the first splash before setup is done, so
/// people who set up an earlier version send none of these.
@MainActor
enum SetupFunnel {
    enum Step: Int, CaseIterable {
        case splash = 1
        case languageScreen
        case languageChosen
        case welcome
        case addKeyboard
        case addKeyboardTap
        case keyboardAdded
        case fullAccess
        case fullAccessTap
        case fullAccessOn
        case home

        private var name: String {
            switch self {
            case .splash: "splash"
            case .languageScreen: "language_screen"
            case .languageChosen: "language_chosen"
            case .welcome: "welcome"
            case .addKeyboard: "add_keyboard"
            case .addKeyboardTap: "add_keyboard_tap"
            case .keyboardAdded: "keyboard_added"
            case .fullAccess: "full_access"
            case .fullAccessTap: "full_access_tap"
            case .fullAccessOn: "full_access_on"
            case .home: "home"
            }
        }

        /// "setup_01_splash" … "setup_11_home": in order in Firebase's lists.
        var eventName: String {
            "setup_" + (rawValue < 10 ? "0" : "") + "\(rawValue)_" + name
        }
    }

    private static let startedKey = "NKSetupFunnelStarted"
    private static let reachedKey = "NKSetupFunnelReached"

    /// Settings is opening from setup: leaving the app for it is part of setup.
    static var isOpeningSettings = false

    private static var defaults: UserDefaults { .standard }

    private static var isStarted: Bool { defaults.bool(forKey: startedKey) }

    private static var reached: Set<Int> {
        Set(defaults.array(forKey: reachedKey) as? [Int] ?? [])
    }

    #if DEBUG
    private static var didResetForTests = false

    /// Once per launch (SwiftUI may make the router more than once).
    static func resetForTests() {
        guard !didResetForTests else { return }
        didResetForTests = true
        defaults.removeObject(forKey: startedKey)
        defaults.removeObject(forKey: reachedKey)
    }
    #endif

    /// The splash of a launch: starts the funnel for a new user (setup not done yet).
    static func start(isSetupDone: Bool) {
        guard !isStarted, !isSetupDone else { return }
        defaults.set(true, forKey: startedKey)
        reach(.splash)
    }

    /// Records a step the first time it is reached.
    static func reach(_ step: Step) {
        guard isStarted else { return }
        var reached = reached
        guard !reached.contains(Step.home.rawValue), !reached.contains(step.rawValue) else { return }
        reached.insert(step.rawValue)
        defaults.set(Array(reached).sorted(), forKey: reachedKey)
        AppAnalytics.log(step.eventName)
        // The same step counted in Firestore (user_funnel_ios).
        Task { await FunnelCounter.shared.count(step.eventName) }
        if step == .fullAccessOn {
            MetaEvents.setupComplete()
        }
    }

    /// A new screen: its step, and the keyboard steps done on the way (in Settings).
    static func routeChanged(_ route: AppRoute) {
        guard isStarted else { return }
        switch route {
        case .splash:
            break
        case .languageSelection:
            reach(.languageScreen)
        case .onboarding(.welcome):
            reach(.welcome)
        case .onboarding(.addKeyboard):
            reach(.addKeyboard)
        case .onboarding(.allowFullAccess):
            keyboardStatusChanged()
            reach(.fullAccess)
        case .home:
            keyboardStatusChanged()
            reach(.home)
        }
    }

    /// The keyboard was added, or Full Access switched on.
    static func keyboardStatusChanged() {
        let status = KeyboardSetupStatus.current
        if status != .notAdded {
            reach(.keyboardAdded)
        }
        if status == .fullAccess {
            reach(.fullAccessOn)
        }
    }

    /// The app went to the background during setup (not to Settings for it).
    static func appLeft(from route: AppRoute) {
        defer { isOpeningSettings = false }
        guard isStarted, !isOpeningSettings, !reached.contains(Step.home.rawValue), route != .home else { return }
        AppAnalytics.log("setup_left", ["screen": route.analyticsName])
    }
}

extension AppRoute {
    /// The screen's name in Analytics.
    var analyticsName: String {
        switch self {
        case .splash: "splash"
        case .languageSelection: "language_selection"
        case .onboarding(.welcome): "onboarding_welcome"
        case .onboarding(.addKeyboard): "onboarding_add_keyboard"
        case .onboarding(.allowFullAccess): "onboarding_full_access"
        case .home: "home"
        }
    }
}
