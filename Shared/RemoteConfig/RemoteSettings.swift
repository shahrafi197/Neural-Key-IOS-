import Foundation

/// The values the app gets from Firebase Remote Config, saved in the App Group so the keyboard
/// extension (which has no Firebase) reads the same ones. The app fetches them at launch
/// (`RemoteConfigSync`); everything else only reads `RemoteSettings.current`.
///
/// Every key is listed once, in `Key`, with its Firebase name and the value used until the
/// first fetch (the same defaults as the iOS Remote Config template).
struct RemoteSettings: Equatable, Sendable {
    enum Key: String, CaseIterable, Sendable {
        // Ads (Google's iOS test ad units until the real ones are set in Firebase)
        case adsEnabled = "ads_enabled"
        case adIntervalTime = "ad_interval_time"
        case bannerAdID = "banner_ad_id"
        case interstitialAdID = "interstitial_ad_id"
        case rewardedAdID = "rewarded_ad_id"
        case nativeAdID = "native_ad_id"
        // AI
        case aiAPIKey = "ai_api_key"
        case aiModelName = "ai_model_name"
        case aiFallbackModels = "ai_fallback_models"
        // Words
        case initialFreeWords = "initial_free_words"
        case rewardedAdWords = "rewarded_ad_words"
        case minimumRewrite = "minimum_rewrite"
        case isFreeMode = "is_free_mode"
        // Updates
        case latestVersionCode = "latest_version_code"
        case latestVersionName = "latest_version_name"
        case isUpdateAvailable = "is_update_available"
        case isForceUpdate = "is_force_update"
        // Links
        case appStoreURL = "app_store_url"
        case privacyPolicyURL = "privacy_policy_url"
        case termsURL = "terms_url"
        case supportEmail = "support_email"
        // Data
        case predictionDataVersion = "prediction_data_version"
        case predictionVersions = "prediction_versions"
        case dbCollection = "db_collection"
        // Guide videos (HLS): the onboarding video before the keyboard setup steps, and the
        // after-setup video on Home. "{language}" in a URL becomes the video language's folder.
        case onboardingVideoEnabled = "onboarding_video_enabled"
        case afterSetupVideoEnabled = "after_setup_video_enabled"
        case videoPreloadEnabled = "video_preload_enabled"
        case onboardingVideoURL = "onboarding_video_url"
        case afterSetupVideoURL = "after_setup_video_url"
        case videoSupportedLanguages = "video_supported_languages"
        case videoDefaultLanguage = "video_default_language"
        case videoPreloadTimeoutSeconds = "video_preload_timeout_seconds"
        case videoVersion = "video_version"
        /// Each guide video's link per language, an object in remote_config_ios:
        /// {"onboarding": {"en": "https://…mp4", "ur": …}, "after_setup": {…}}. A video listed
        /// here uses these links (its URL key above is then not used).
        case guideVideos = "guide_videos"

        /// Google's demo ad unit for this kind of ad (UI tests with `-NKTestAds`): it always fills
        /// with a test ad, on any app ID.
        var testAdUnitID: String? {
            switch self {
            case .bannerAdID: "ca-app-pub-3940256099942544/2435281174"
            case .interstitialAdID: "ca-app-pub-3940256099942544/4411468910"
            case .rewardedAdID: "ca-app-pub-3940256099942544/1712485313"
            case .nativeAdID: "ca-app-pub-3940256099942544/3986624511"
            default: nil
            }
        }

        var defaultValue: String {
            switch self {
            case .adsEnabled: "true"
            case .adIntervalTime: "60"
            case .bannerAdID: "ca-app-pub-3940256099942544/2435281174"
            case .interstitialAdID: "ca-app-pub-6846092735508386/8470517269"
            case .rewardedAdID: "ca-app-pub-6846092735508386/4531272259"
            case .nativeAdID: "ca-app-pub-6846092735508386/2500693640"
            case .aiAPIKey: ""
            case .aiModelName: "gemini-3.1-flash-lite"
            case .aiFallbackModels: "gemini-2.5-flash-lite,gemini-2.5-flash"
            case .initialFreeWords: "200"
            case .rewardedAdWords: "100"
            case .minimumRewrite: "20"
            case .isFreeMode: "false"
            case .latestVersionCode: "1"
            case .latestVersionName: "1.0.0"
            case .isUpdateAvailable: "false"
            case .isForceUpdate: "false"
            case .appStoreURL: "https://apps.apple.com/app/id6839286370"
            // Our iOS pages on GitHub Pages (repo farrukh-hussain-shah/neuralkey-legal).
            case .privacyPolicyURL: "https://farrukh-hussain-shah.github.io/neuralkey-legal/privacy-policy.html"
            case .termsURL: "https://farrukh-hussain-shah.github.io/neuralkey-legal/terms-of-use.html"
            case .supportEmail: "neuralkeyboard1@gmail.com"
            case .predictionDataVersion: "25"
            case .predictionVersions: "{}"
            case .dbCollection: "training_data_set_ios"
            case .onboardingVideoEnabled: "true"
            case .afterSetupVideoEnabled: "true"
            case .videoPreloadEnabled: "true"
            // One MP4 for every language (downloaded whole, then played); an HLS playlist link
            // with {language} streams per language instead.
            case .onboardingVideoURL: "https://firebasestorage.googleapis.com/v0/b/find-my-phone-46f77.firebasestorage.app/o/tutorialNeuralKey%2FAdobe%20Express%20-%20NeuralKeyGuide-v8%20(1).mp4?alt=media"
            case .afterSetupVideoURL: "https://firebasestorage.googleapis.com/v0/b/find-my-phone-46f77.firebasestorage.app/o/videos%2FNeuralKey-HLS-V4%2F{language}%2Fmaster.m3u8?alt=media"
            case .videoSupportedLanguages: "en,ar,es,fr,de,pt-BR,ru"
            case .videoDefaultLanguage: "en"
            case .videoPreloadTimeoutSeconds: "10"
            case .videoVersion: "1"
            case .guideVideos: "{}"
            }
        }

        static var defaults: [String: String] {
            Dictionary(uniqueKeysWithValues: allCases.map { ($0.rawValue, $0.defaultValue) })
        }
    }

    /// Raw values by Firebase key, as Remote Config returned them.
    let values: [String: String]

    init(values: [String: String] = [:]) {
        self.values = values
    }

    // MARK: Typed values

    var adsEnabled: Bool { bool(.adsEnabled) }
    var adIntervalTime: Int { int(.adIntervalTime) }
    var bannerAdID: String { string(.bannerAdID) }
    var interstitialAdID: String { string(.interstitialAdID) }
    var rewardedAdID: String { string(.rewardedAdID) }
    var nativeAdID: String { string(.nativeAdID) }

    /// nil until a key is set in Firebase.
    /// Spaces, line breaks and quotes pasted around the key in Firebase are ignored.
    var aiAPIKey: String? {
        let key = string(.aiAPIKey).trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
        return key.isEmpty ? nil : key
    }
    var aiModelName: String { string(.aiModelName) }
    /// Tried in order when the main model is busy or down (comma-separated in Firebase).
    var aiFallbackModels: [String] {
        string(.aiFallbackModels)
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var initialFreeWords: Int { int(.initialFreeWords) }
    var rewardedAdWords: Int { int(.rewardedAdWords) }
    var minimumRewrite: Int { int(.minimumRewrite) }
    var isFreeMode: Bool { bool(.isFreeMode) }

    var latestVersionCode: Int { int(.latestVersionCode) }
    var latestVersionName: String { string(.latestVersionName) }
    var isUpdateAvailable: Bool { bool(.isUpdateAvailable) }
    var isForceUpdate: Bool { bool(.isForceUpdate) }

    var appStoreURL: URL? { URL(string: string(.appStoreURL)) }
    /// `app_store_url` as an `itms-apps://` link, which opens the App Store app straight away
    /// (an https apps.apple.com link may stop in Safari first).
    var appStoreOpenURL: URL? {
        guard let url = appStoreURL, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        if parts.host?.hasSuffix("apple.com") == true, parts.scheme == "https" || parts.scheme == "http" {
            parts.scheme = "itms-apps"
        }
        return parts.url ?? url
    }
    var privacyPolicyURL: URL? { URL(string: string(.privacyPolicyURL)) }
    var termsURL: URL? { URL(string: string(.termsURL)) }
    var supportEmail: String { string(.supportEmail) }

    var predictionDataVersion: Int { int(.predictionDataVersion) }
    /// A version for each language's word suggestions ({"en": 2, "ar": 1 …}): raising one makes
    /// the app download that language's pack again (see `LanguagePackSync`).
    var predictionVersions: [String: Int] {
        guard let data = string(.predictionVersions).data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [:] }
        var versions: [String: Int] = [:]
        for (key, value) in object {
            if let number = value as? NSNumber {
                versions[key.lowercased()] = number.intValue
            } else if let text = value as? String, let number = Int(text.trimmingCharacters(in: .whitespaces)) {
                versions[key.lowercased()] = number
            }
        }
        return versions
    }
    var dbCollection: String { string(.dbCollection) }

    var onboardingVideoEnabled: Bool { bool(.onboardingVideoEnabled) }
    var afterSetupVideoEnabled: Bool { bool(.afterSetupVideoEnabled) }
    var videoPreloadEnabled: Bool { bool(.videoPreloadEnabled) }
    var onboardingVideoURL: String { string(.onboardingVideoURL) }
    var afterSetupVideoURL: String { string(.afterSetupVideoURL) }
    /// The video language folders: "en,ar,es" or a JSON array (["en","ar","es"]).
    var videoSupportedLanguages: [String] {
        string(.videoSupportedLanguages)
            .components(separatedBy: CharacterSet(charactersIn: ",[]\" "))
            .filter { !$0.isEmpty }
    }
    var videoDefaultLanguage: String { string(.videoDefaultLanguage) }
    var videoPreloadTimeoutSeconds: Int { max(3, int(.videoPreloadTimeoutSeconds)) }
    var videoVersion: Int { int(.videoVersion) }

    /// `guide_videos`' on/off switch of a video ("enabled": true / false inside its object);
    /// nil when it isn't given.
    func guideVideoEnabled(_ video: String) -> Bool? {
        guideVideoFlag(video, "enabled")
    }

    /// `guide_videos` → after_setup → "isAdShown": the interstitial after a new user's setup
    /// (on by default). The splash's ad on later launches is not affected.
    var afterSetupAdShown: Bool {
        guideVideoFlag("after_setup", "isadshown") ?? true
    }

    /// A true / false value inside a video's object in `guide_videos` (nil when not given).
    private func guideVideoFlag(_ video: String, _ name: String) -> Bool? {
        guard let data = string(.guideVideos).data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let entry = object.first(where: { $0.key.lowercased() == video })?.value as? [String: Any],
              let flag = entry.first(where: { $0.key.lowercased() == name })?.value else { return nil }
        if let number = flag as? NSNumber { return number.boolValue }
        if let text = (flag as? String)?.trimmingCharacters(in: .whitespaces).lowercased() {
            if ["true", "yes", "1", "on"].contains(text) { return true }
            if ["false", "no", "0", "off"].contains(text) { return false }
        }
        return nil
    }

    /// `guide_videos`: video ("onboarding", "after_setup") → language → link. Language codes
    /// keep their case ("pt-BR"); empty links are left out.
    var guideVideoLinks: [String: [String: String]] {
        guard let data = string(.guideVideos).data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [:] }
        var links: [String: [String: String]] = [:]
        for (video, value) in object {
            guard let languages = value as? [String: Any] else { continue }
            var perLanguage: [String: String] = [:]
            for (language, link) in languages where !["enabled", "isadshown"].contains(language.lowercased()) {
                if let link = link as? String, !link.trimmingCharacters(in: .whitespaces).isEmpty {
                    perLanguage[language.trimmingCharacters(in: .whitespaces)] = link.trimmingCharacters(in: .whitespaces)
                }
            }
            if !perLanguage.isEmpty {
                links[video.lowercased()] = perLanguage
            }
        }
        return links
    }

    /// The value from Firebase, or the default when Firebase has none (or an empty one).
    func string(_ key: Key) -> String {
        let value = values[key.rawValue]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? key.defaultValue : value
    }

    func int(_ key: Key) -> Int {
        Int(string(key)) ?? Int(key.defaultValue) ?? 0
    }

    func bool(_ key: Key) -> Bool {
        ["true", "1", "yes"].contains(string(key).lowercased())
    }

    // MARK: iOS values

    /// The Firebase parameter that holds the iOS app's own values as JSON, so they stay apart
    /// from the Android app's top-level parameters in the same project.
    static let iOSParametersKey = "remote_config_ios"

    /// Reads the iOS values from the `remote_config_ios` JSON. Accepts a Remote Config
    /// template (`parameterGroups` → `parameters` → `defaultValue.value`), a `parameters`
    /// object, or a flat `{"key": "value"}` object. Unreadable JSON gives no values.
    static func iOSValues(fromJSON json: String) -> [String: String] {
        guard let data = json.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return [:]
        }
        var result: [String: String] = [:]
        #if DEBUG
        // Names and kinds only (never values: the JSON holds the AI key).
        NSLog("Remote Config: iOS JSON top level: %@", object.keys.sorted().map { key -> String in
            let value = object[key]
            let kind = value is [String: Any] ? "object(\((value as? [String: Any])?.keys.sorted().joined(separator: ",") ?? ""))"
                : value is [Any] ? "array" : value is String ? "text" : value is NSNumber ? "number" : "other"
            return "\(key):\(kind)"
        }.joined(separator: " "))
        #endif
        func add(_ parameters: [String: Any]) {
            for (key, value) in parameters {
                if let entry = value as? [String: Any] {
                    if let defaultValue = entry["defaultValue"] as? [String: Any], let value = defaultValue["value"] {
                        result[key] = "\(value)"
                    } else if entry["defaultValue"] == nil, entry["valueType"] == nil, entry["conditionalValues"] == nil,
                              let data = try? JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys]),
                              let text = String(data: data, encoding: .utf8) {
                        // An object of the app's own (prediction_versions), kept as JSON text.
                        result[key] = text
                    }
                } else if let value = value as? String {
                    result[key] = value
                } else if let value = value as? NSNumber {
                    result[key] = value.stringValue
                }
            }
        }
        if let groups = object["parameterGroups"] as? [String: Any] {
            for (name, value) in groups {
                guard let group = value as? [String: Any] else { continue }
                if let parameters = group["parameters"] as? [String: Any] {
                    add(parameters)
                } else if group["description"] == nil {
                    // An object of the app's own put among the groups ("prediction_versions":
                    // {"en": 2, …}): read as that parameter.
                    add([name: group])
                }
            }
        }
        if let parameters = object["parameters"] as? [String: Any] {
            add(parameters)
        }
        if object["parameterGroups"] == nil, object["parameters"] == nil {
            add(object)
        }
        return result
    }

    // MARK: Saved copy (App Group)

    private static let valuesKey = "NKRemoteConfigValues"
    private static let fetchedAtKey = "NKRemoteConfigFetchedAt"

    private static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: KeyboardSharedState.appGroupIdentifier)
    }

    /// The last values the app saved, or the defaults before the first fetch.
    static var current: RemoteSettings {
        RemoteSettings(values: sharedDefaults?.dictionary(forKey: valuesKey) as? [String: String] ?? [:])
    }

    /// When the app last saved values from Firebase.
    static var fetchedAt: Date? {
        sharedDefaults?.object(forKey: fetchedAtKey) as? Date
    }

    static func save(_ values: [String: String]) {
        sharedDefaults?.set(values, forKey: valuesKey)
        sharedDefaults?.set(Date(), forKey: fetchedAtKey)
    }
}
