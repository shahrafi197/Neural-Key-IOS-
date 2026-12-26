import Foundation

/// The guide videos, in the user's language from the links in Remote Config:
///
/// - `onboarding`: between the welcome page and the keyboard setup steps.
/// - `afterSetup`: on Home after setup, once the notifications prompt is answered; it shows
///   how to switch to Neural Key with the globe key in other apps.
/// - `calculator`: in place of the first rewarded ad (Get More), to tell the user that the
///   keyboard has a calculator. It gives the same rewrites. Only from `guide_videos`, with
///   "enabled": true there; otherwise the ad shows.
///
/// Each shows once; the first two in the first-time flow only.
enum GuideVideo: String, CaseIterable, Sendable {
    case onboarding
    case afterSetup = "after_setup"
    case calculator

    var isEnabled: Bool {
        #if DEBUG
        // UI tests: only the tests of these videos (`-NKGuideVideos YES`) see them.
        guard UserDefaults.standard.bool(forKey: "NKGuideVideos") else { return false }
        #endif
        let settings = RemoteSettings.current
        // "enabled" in guide_videos first, else the older keys.
        let switchedOn = settings.guideVideoEnabled(rawValue) ?? {
            switch self {
            case .onboarding: settings.onboardingVideoEnabled
            case .afterSetup: settings.afterSetupVideoEnabled
            case .calculator: false
            }
        }()
        return switchedOn && hasLink
    }

    /// With `guide_videos` set in Remote Config, only a video with a link there shows.
    var hasLink: Bool {
        if self == .calculator { return !links.isEmpty }
        // (The calculator's links alone don't switch the other videos off.)
        return RemoteSettings.current.guideVideoLinks.keys.allSatisfy { $0 == Self.calculator.rawValue } || !links.isEmpty
    }

    /// Switched on, and not shown yet.
    var isDue: Bool {
        isEnabled && !wasShown
    }

    // MARK: Shown once

    private var shownKey: String { "NKGuideVideoShown.\(rawValue)" }

    var wasShown: Bool {
        UserDefaults.standard.bool(forKey: shownKey)
    }

    func markShown() {
        UserDefaults.standard.set(true, forKey: shownKey)
    }

    #if DEBUG
    private static var didResetForTests = false

    /// Once per launch (SwiftUI may make the router more than once).
    static func resetForTests() {
        guard !didResetForTests else { return }
        didResetForTests = true
        for video in allCases {
            UserDefaults.standard.removeObject(forKey: video.shownKey)
        }
        // As a fresh install: no video downloaded yet.
        let folder = GuideVideoDownload.localURL(for: URL(string: "https://x/y.mp4")!).deletingLastPathComponent()
        try? FileManager.default.removeItem(at: folder)
    }
    #endif

    // MARK: Language and link

    /// This video's links per language from `guide_videos` (empty when it isn't listed there:
    /// then its URL key, with "{language}", is used).
    var links: [String: String] {
        RemoteSettings.current.guideVideoLinks[rawValue] ?? [:]
    }

    /// The languages this video exists in.
    private var supportedLanguages: [String] {
        let links = links
        return links.isEmpty ? RemoteSettings.current.videoSupportedLanguages : links.keys.sorted()
    }

    /// The video's language for the app's language: its own when there is a video in it
    /// (regional forms count: en-GB is "en", pt-PT is "pt-BR"), else the default (English).
    func language(for appLanguage: AppLanguage) -> String {
        language(forIdentifier: appLanguage.localizationCode)
    }

    func language(forIdentifier identifier: String) -> String {
        let supported = supportedLanguages
        if let exact = supported.first(where: { $0.caseInsensitiveCompare(identifier) == .orderedSame }) {
            return exact
        }
        let code = Locale.Language(identifier: identifier).languageCode?.identifier
        return supported.first { Locale.Language(identifier: $0).languageCode?.identifier == code } ?? fallbackLanguage
    }

    /// The language used when there is no video in the user's one: the default
    /// (`video_default_language`), else English, else any listed.
    var fallbackLanguage: String {
        let settings = RemoteSettings.current
        let supported = supportedLanguages
        let preferred = settings.videoDefaultLanguage
        if supported.contains(preferred) || supported.isEmpty { return preferred }
        if supported.contains("en") { return "en" }
        return supported.first ?? preferred
    }

    /// The video's link in a language; `video_version` in the query, so a new upload isn't
    /// served from an old cache.
    func url(language: String) -> URL? {
        guard hasLink else { return nil }
        let settings = RemoteSettings.current
        let template = links[language] ?? (links.isEmpty ? nil : links[fallbackLanguage]) ?? {
            switch self {
            case .onboarding: settings.onboardingVideoURL
            case .afterSetup: settings.afterSetupVideoURL
            case .calculator: ""
            }
        }()
        let link = template.replacingOccurrences(of: "{language}", with: language)
        guard var parts = URLComponents(string: link), parts.scheme == "https" else { return nil }
        parts.queryItems = (parts.queryItems ?? []) + [URLQueryItem(name: "v", value: "\(settings.videoVersion)")]
        return parts.url
    }
}
