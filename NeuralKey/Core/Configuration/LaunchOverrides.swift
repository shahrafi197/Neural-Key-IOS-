#if DEBUG
import UIKit

enum LaunchOverrides {
    private static let frozenSplashProgressKey = "NKSplashFrozenProgress"
    private static let initialRouteKey = "NKInitialRoute"
    private static let resetPreferencesKey = "NKResetPreferences"

    /// `-NKNoUpdatePrompt YES` (UI tests): no "New update available" dialog, whatever Remote
    /// Config says, so a test of another screen isn't covered by it.
    static var disablesUpdatePrompt: Bool {
        UserDefaults.standard.bool(forKey: "NKNoUpdatePrompt")
    }

    /// `-NKLatestVersionCode <n>` (UI tests): stands in for Remote Config's `latest_version_code`.
    static var latestVersionCode: Int? {
        UserDefaults.standard.string(forKey: "NKLatestVersionCode").flatMap(Int.init)
    }

    /// `-NKForceUpdate YES` (UI tests): Remote Config says a forced update to build 99 is out,
    /// saved with the other values so the keyboard sees it too.
    /// `-NKTestAds YES` (UI tests of ads): ads on and Google's test ad units with the usual wait
    /// between ads, whatever the live Remote Config says (real ad units don't fill on the simulator).
    static var remoteValueOverrides: [String: String] {
        var values: [String: String] = [:]
        if UserDefaults.standard.bool(forKey: "NKForceUpdate") {
            values[RemoteSettings.Key.isForceUpdate.rawValue] = "true"
            values[RemoteSettings.Key.latestVersionCode.rawValue] = "99"
        }
        // `-NKPredictionVersions en:2,ur:1` (UI tests): Remote Config's prediction_versions
        // (launch arguments can't carry JSON braces, which read as a property list).
        if let versions = UserDefaults.standard.string(forKey: "NKPredictionVersions") {
            let pairs = versions.split(separator: ",").compactMap { pair -> String? in
                let parts = pair.split(separator: ":")
                guard parts.count == 2 else { return nil }
                return "\"\(parts[0])\": \(parts[1])"
            }
            values[RemoteSettings.Key.predictionVersions.rawValue] = "{" + pairs.joined(separator: ", ") + "}"
        }
        if UserDefaults.standard.bool(forKey: "NKTestAds") {
            for key in [RemoteSettings.Key.adsEnabled, .bannerAdID, .interstitialAdID, .rewardedAdID, .nativeAdID] {
                values[key.rawValue] = key.testAdUnitID ?? key.defaultValue
            }
            values[RemoteSettings.Key.adIntervalTime.rawValue] = RemoteSettings.Key.adIntervalTime.defaultValue
        }
        // `-NKGuideVideos YES` (tests of the guide videos): the app's own video values, each
        // replaced by `-NKRemote.<key> <value>` when given (a missing video, an unreachable host).
        if UserDefaults.standard.bool(forKey: "NKGuideVideos") {
            let videoKeys: [RemoteSettings.Key] = [
                .onboardingVideoEnabled, .afterSetupVideoEnabled, .videoPreloadEnabled, .onboardingVideoURL,
                .afterSetupVideoURL, .videoSupportedLanguages, .videoDefaultLanguage, .videoPreloadTimeoutSeconds, .videoVersion,
            ] + (UserDefaults.standard.bool(forKey: "NKLiveGuideVideos") ? [] : [.guideVideos])
            for key in videoKeys {
                values[key.rawValue] = UserDefaults.standard.string(forKey: "NKRemote.\(key.rawValue)") ?? key.defaultValue
            }
            // An object given as a plist dictionary ({onboarding = {en = "https://…";};}), as
            // launch arguments read braces: back to JSON.
            if let object = UserDefaults.standard.dictionary(forKey: "NKRemote.\(RemoteSettings.Key.guideVideos.rawValue)"),
               let data = try? JSONSerialization.data(withJSONObject: object) {
                values[RemoteSettings.Key.guideVideos.rawValue] = String(decoding: data, as: UTF8.self)
            }
        }
        return values
    }

    /// `-NKPremium YES` / `NO` (UI tests): Premium on (monthly) or off, without the App Store.
    /// Saved in the App Group like a real purchase, so the keyboard follows it too.
    static var premium: Bool? {
        UserDefaults.standard.object(forKey: "NKPremium") == nil ? nil : UserDefaults.standard.bool(forKey: "NKPremium")
    }

    static var skipsKeyboardSetup: Bool {
        UserDefaults.standard.bool(forKey: "NKSkipKeyboardSetup")
    }

    /// Keeps the Home headline on its first phrase, for stable screenshots.
    static var freezesHomeHeadline: Bool {
        UserDefaults.standard.bool(forKey: "NKFreezeHomeHeadline")
    }

    /// `-NKDisableAds YES`: no ads (and no ad requests), for screenshots that need a still page.
    static var disablesAds: Bool {
        UserDefaults.standard.bool(forKey: "NKDisableAds")
    }

    /// `-NKDisableRewarded YES`: no rewarded ad (Home says none is available), for tests whose
    /// screen must stay readable after Refill (the test video keeps the app busy).
    static var disablesRewardedAds: Bool {
        UserDefaults.standard.bool(forKey: "NKDisableRewarded")
    }

    /// `-NKSkipRewarded YES`: the rewarded ad counts as watched at once, for tests of what follows it
    /// (Google's test ad isn't always there).
    static var skipsRewardedAd: Bool {
        UserDefaults.standard.bool(forKey: "NKSkipRewarded")
    }

    /// `-NKReviewPrompt YES`: Apple's rating dialog after a reward also in UI tests (off there by
    /// default: a debug build always shows it, over the screen under test).
    static var showsReviewPrompt: Bool {
        UserDefaults.standard.bool(forKey: "NKReviewPrompt")
    }

    /// `-NKHoldRewarded YES`: a rewarded ad that never finishes loading, for the test of the wait.
    static var holdsRewardedAd: Bool {
        UserDefaults.standard.bool(forKey: "NKHoldRewarded")
    }

    // Read where they are used: `-NKAsksNotifications YES`, `-NKAsksTracking YES` (iOS's two questions,
    // which would cover the screen under test) and `-NKMetaEvents YES` (Meta's app events).

    /// `-NKShowShine YES`: the shine on Get More and on its sheet's button also runs in UI tests (off there by default: an
    /// endless animation keeps the tests waiting for the app to settle).
    static var showsShine: Bool {
        UserDefaults.standard.bool(forKey: "NKShowShine")
    }

    /// `-NKDisableInterstitial YES`: the menu opens without the interstitial ad.
    static var disablesInterstitialAds: Bool {
        UserDefaults.standard.bool(forKey: "NKDisableInterstitial")
    }

    static var usesSystemKeyboard: Bool {
        UserDefaults.standard.bool(forKey: "NKUseSystemKeyboard")
    }

    static var systemKeyboardAppearance: UIKeyboardAppearance {
        UserDefaults.standard.string(forKey: "NKSystemKeyboardAppearance") == "light" ? .light : .dark
    }

    /// `-NKSystemKeyboardType email|url|search|number|decimal|phone|numbers`: the test field asks
    /// for that kind of keyboard, as an app's e-mail, address, search or number field does.
    static var systemKeyboardType: (UIKeyboardType, UIReturnKeyType) {
        switch UserDefaults.standard.string(forKey: "NKSystemKeyboardType") {
        case "email": (.emailAddress, .default)
        case "url": (.URL, .go)
        case "search": (.webSearch, .search)
        case "number": (.numberPad, .default)
        case "decimal": (.decimalPad, .default)
        case "phone": (.phonePad, .default)
        case "numbers": (.numbersAndPunctuation, .default)
        default: (.default, .default)
        }
    }

    static var systemKeyboardAutocapitalization: UITextAutocapitalizationType {
        UserDefaults.standard.string(forKey: "NKSystemKeyboardAutocapitalization") == "none" ? .none : .sentences
    }

    static var shouldResetPreferences: Bool {
        UserDefaults.standard.bool(forKey: resetPreferencesKey)
    }

    /// `-NKSampleClipboard YES` (with `-NKResetPreferences YES`): the clipboard starts with
    /// sample texts of different lengths, for screenshots of the staggered layout.
    static var seedsSampleClipboard: Bool {
        UserDefaults.standard.bool(forKey: "NKSampleClipboard")
    }

    static var frozenSplashProgress: Double? {
        UserDefaults.standard.string(forKey: frozenSplashProgressKey).flatMap(Double.init)
    }

    /// `-NKNewInstall YES`: the keyboard's languages are set again as on a new install, from
    /// the phone's language and region.
    static var isNewInstall: Bool {
        UserDefaults.standard.bool(forKey: "NKNewInstall")
    }

    /// `-NKRegion PK`: the phone's region, for the language list's order and the keyboard's
    /// first languages.
    static var region: String? {
        UserDefaults.standard.string(forKey: "NKRegion")
    }

    /// `-NKKeyboardLanguage de`: the in-app keyboard's letters, whatever the app's language.
    static var keyboardLanguage: KeyboardLanguage? {
        UserDefaults.standard.string(forKey: "NKKeyboardLanguage").flatMap(KeyboardLanguage.init(rawValue:))
    }

    static func keyboardConfiguration(base: KeyboardConfiguration) -> KeyboardConfiguration {
        let defaults = UserDefaults.standard
        var configuration = base
        if let type = defaults.string(forKey: "NKKeyboardType").flatMap(KeyboardConfiguration.KeyboardType.init(rawValue:)) {
            configuration.type = type
        }
        if let returnKey = defaults.string(forKey: "NKKeyboardReturnKey").flatMap(KeyboardConfiguration.ReturnKey.init(rawValue:)) {
            configuration.returnKey = returnKey
        }
        if defaults.object(forKey: "NKKeyboardSuggestions") != nil {
            configuration.showsSuggestions = defaults.bool(forKey: "NKKeyboardSuggestions")
        }
        if defaults.object(forKey: "NKKeyboardSystemRow") != nil {
            configuration.showsSystemRow = defaults.bool(forKey: "NKKeyboardSystemRow")
        }
        if defaults.object(forKey: "NKKeyboardAutoCapitalize") != nil {
            configuration.autoCapitalizes = defaults.bool(forKey: "NKKeyboardAutoCapitalize")
        }
        if defaults.bool(forKey: "NKPreviewRewrites") {
            configuration.usesPreviewRewrites = true
        }
        if let language = keyboardLanguage {
            configuration.language = language
        }
        if let previewKey = defaults.string(forKey: "NKKeyboardPreviewKey") {
            configuration.previewKeyID = "key.\(previewKey)"
        }
        return configuration
    }

    /// `-NKTestKeyboardLanguages en,ur,es`: the keyboard's languages (UI tests), set at launch. (Not
    /// `NKKeyboardLanguages`, the stored setting's key: an argument would hide it in this process.)
    static var keyboardLanguages: [KeyboardLanguage]? {
        UserDefaults.standard.string(forKey: "NKTestKeyboardLanguages")
            .map { $0.split(separator: ",").compactMap { KeyboardLanguage(rawValue: String($0)) } }
    }

    static var initialRoute: AppRoute? {
        switch UserDefaults.standard.string(forKey: initialRouteKey) ?? "" {
        case "language": AppRoute.languageSelection
        case "onboarding": AppRoute.onboarding(.first)
        case "home": AppRoute.home
        default: nil
        }
    }
}
#endif
