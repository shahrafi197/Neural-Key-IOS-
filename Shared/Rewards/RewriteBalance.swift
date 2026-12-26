import Foundation

/// The user's rewrite balance, in the App Group so the app and the keyboard read the same
/// number. It starts at Remote Config's `initial_free_words`; each rewarded ad adds
/// `rewarded_ad_words`. Improve takes 3 (it writes three options) and Translate 1, only when the
/// AI answered. With Premium or Remote Config's `is_free_mode` on, nothing is taken and nothing
/// is blocked.
enum RewriteBalance {
    /// What one answer costs.
    enum Cost {
        static let improve = 3
        static let translate = 1
    }

    /// Posted (in this process) whenever the balance changes.
    static let didChange = Notification.Name("NKRewriteBalanceDidChange")

    private static let key = "NKRewritesLeft"

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: KeyboardSharedState.appGroupIdentifier)
    }

    static var current: Int {
        get {
            guard let defaults, defaults.object(forKey: key) != nil else {
                return max(0, RemoteSettings.current.initialFreeWords)
            }
            return max(0, defaults.integer(forKey: key))
        }
        set {
            defaults?.set(max(0, newValue), forKey: key)
            NotificationCenter.default.post(name: didChange, object: nil)
        }
    }

    /// Premium, or free mode (Remote Config): rewrites and translations are unlimited, nothing
    /// is taken and the out-of-rewrites dialog never shows.
    static var isUnlimited: Bool {
        PremiumStatus.isActive || RemoteSettings.current.isFreeMode
    }

    /// Whether an AI request may start: some rewrites are left (a request may use the last
    /// ones even when it costs more than is left; the balance then stops at 0).
    static var hasRewrites: Bool {
        isUnlimited || current > 0
    }

    /// Half of the free rewrites are used: the user will need more before long, so what Get More
    /// shows (the calculator video) loads now.
    static var isRunningLow: Bool {
        let settings = RemoteSettings.current
        return !isUnlimited && current <= max(settings.minimumRewrite, settings.initialFreeWords / 2)
    }

    /// Takes `amount` for an answer the user got.
    static func spend(_ amount: Int) {
        guard !isUnlimited, amount > 0 else { return }
        current -= amount
    }

    /// Adds the reward for one watched ad and returns how many rewrites it added.
    @discardableResult
    static func addReward() -> Int {
        let amount = RemoteSettings.current.rewardedAdWords
        current += amount
        return amount
    }

    #if DEBUG
    static func reset() {
        defaults?.removeObject(forKey: key)
    }

    /// `-NKStartRewrites <n>` for UI tests: start with this balance. (Not the storage key's
    /// name: a launch argument would shadow the saved value in every UserDefaults.)
    static func applyLaunchOverride() {
        if let value = UserDefaults.standard.string(forKey: "NKStartRewrites"), let count = Int(value) {
            current = count
        }
    }
    #endif
}
