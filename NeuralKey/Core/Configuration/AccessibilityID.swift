enum AccessibilityID {
    static let splashBrand = "splash.brand"
    static let languageTitle = "language.title"
    static let languageDone = "language.done"
    static let onboardingPageIndicator = "onboarding.pageIndicator"
    static let onboardingPrimaryAction = "onboarding.primaryAction"
    static let homeTitle = "home.title"
    static let homePremiumButton = "home.premiumButton"
    static let homeMenuButton = "home.menuButton"
    static let homeEnableKeyboard = "home.enableKeyboard"
    static let homeAllowFullAccess = "home.allowFullAccess"
    static let homeTestField = "home.testField"
    static let homeNativeAd = "home.nativeAd"
    static let homeGetMore = "home.getMore"
    static let homeToast = "home.toast"
    static let homeKeyboards = "home.keyboards"
    static let keyboardsTitle = "keyboards.title"
    static let keyboardsDone = "keyboards.done"
    static let rewardDialog = "reward.dialog"
    static let rewardGetMore = "reward.getMore"
    static let rewardDone = "reward.done"
    static let rewardTotal = "reward.total"
    static let updateDialog = "update.dialog"
    static let updateNow = "update.now"
    static let updateLater = "update.later"
    static let homeNativeAdLoading = "home.nativeAdLoading"
    static let settingsTitle = "settings.title"
    static let settingsUpgrade = "settings.upgrade"
    static let settingsToneAdjustment = "settings.toneAdjustment"
    static let settingsHaptics = "settings.haptics"
    static let settingsLanguage = "settings.language"
    static let settingsRate = "settings.rate"
    static let settingsShare = "settings.share"
    static let settingsPrivacy = "settings.privacy"
    static let settingsSupport = "settings.support"
    static let premiumTerms = "premium.terms"
    static let premiumPrivacy = "premium.privacy"
    static let tonesTitle = "tones.title"
    static let tonesBack = "tones.back"
    static let tonesUpdate = "tones.update"
    static let premiumTitle = "premium.title"
    static let premiumClose = "premium.close"
    static let premiumSubscribe = "premium.subscribe"
    static let premiumDisclaimer = "premium.disclaimer"
    static let premiumBusy = "premium.busy"
    static let offerSheet = "offer.sheet"
    static let offerPrice = "offer.price"
    static let offerTerms = "offer.terms"
    static let offerSubscribe = "offer.subscribe"
    static let offerWatchAd = "offer.watchAd"
    static let offerClose = "offer.close"

    static let permissionSheet = "permission.sheet"
    static let permissionTitle = "permission.title"
    static let permissionStep = "permission.step"
    static let permissionContinue = "permission.continue"
    static let homeRewritesUnlimited = "home.rewrites.unlimited"

    static func premiumPlan(_ plan: PremiumPlan) -> String {
        "premium.plan.\(plan.rawValue)"
    }

    static func keyboardAppearance(_ appearance: KeyboardAppearance) -> String {
        "settings.appearance.\(appearance.rawValue)"
    }

    static func tone(_ tone: AITone) -> String {
        "tones.option.\(tone.rawValue)"
    }

    static func languageOption(_ language: AppLanguage) -> String {
        "language.option.\(language.rawValue)"
    }

    static func keyboardOption(_ keyboard: KeyboardLanguage) -> String {
        "keyboards.option.\(keyboard.rawValue)"
    }
}
