import Foundation

/// Remembers which keyboard setup step the user reached, so onboarding can resume
/// after iOS terminates the app (it does that when Full Access is switched on).
enum OnboardingProgress {
    private static let storageKey = "NKOnboardingProgress"
    private static let languageChosenKey = "NKLanguageChosen"
    private static let onboardingDoneKey = "NKOnboardingDone"

    /// Where the app goes after the splash: the language screen only until a language was
    /// chosen once (English is the default), then onboarding only until it was finished once, and
    /// onboarding starts at the first setup step that isn't done yet.
    static func routeAfterSplash(defaults: UserDefaults = .standard) -> AppRoute {
        if let resumed = resumeRoute(defaults: defaults) {
            return resumed
        }
        if defaults.bool(forKey: onboardingDoneKey) {
            return .home
        }
        // A new install always starts with the language screen, even if the keyboard is
        // already set up (installed again).
        guard hasChosenLanguage(defaults: defaults) else {
            return .languageSelection
        }
        let status = KeyboardSetupStatus.current
        if status == .fullAccess {
            return .home
        }
        return status == .added ? .onboarding(.allowFullAccess) : .onboarding(.first)
    }

    /// Setup reached Home once (on this install).
    static func isSetupDone(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: onboardingDoneKey)
    }

    static func recordLanguageChosen(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: languageChosenKey)
    }

    /// Chosen on the language screen, or (from before this was recorded) picked in the app.
    private static func hasChosenLanguage(defaults: UserDefaults) -> Bool {
        if defaults.bool(forKey: languageChosenKey) {
            return true
        }
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        return defaults.persistentDomain(forName: bundleID)?["NKSelectedLanguage"] != nil
    }

    #if DEBUG
    /// UI tests that walk the first-launch flow start as a new install.
    static func resetFirstLaunch(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: languageChosenKey)
        defaults.removeObject(forKey: onboardingDoneKey)
        defaults.removeObject(forKey: storageKey)
        defaults.removeObject(forKey: "NKSelectedLanguage")
    }
    #endif

    static func record(_ route: AppRoute, defaults: UserDefaults = .standard) {
        switch route {
        case .onboarding(let step) where step.opensKeyboardSettings:
            defaults.set(step.rawValue, forKey: storageKey)
        case .home:
            defaults.removeObject(forKey: storageKey)
            defaults.set(true, forKey: onboardingDoneKey)
        default:
            break
        }
    }

    /// The route to resume at when a keyboard setup step was in progress.
    static func resumeRoute(defaults: UserDefaults = .standard) -> AppRoute? {
        guard let rawValue = defaults.object(forKey: storageKey) as? Int,
              let step = OnboardingStep(rawValue: rawValue),
              step.opensKeyboardSettings else {
            return nil
        }
        switch (step, KeyboardSetupStatus.current) {
        case (_, .fullAccess):
            return .home
        case (.allowFullAccess, .added):
            // iOS restarts the app when Full Access is switched on, and the keyboard can only
            // report it the next time it opens. Being restarted on this step means it was
            // switched on, so Home shows it as allowed straight away.
            KeyboardSharedState.recordFullAccess(true)
            return .home
        case (_, .added):
            return .onboarding(.allowFullAccess)
        case (_, .notAdded):
            return .onboarding(.addKeyboard)
        }
    }
}
