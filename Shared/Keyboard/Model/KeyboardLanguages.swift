import Foundation

/// The keyboard's languages, kept in the App Group so the app and the keyboard share them:
/// the ones the user turned on (Home › Keyboards) and the one being typed in.
///
/// English is always on. A new install starts with the app language, English and the phone
/// region's language (Urdu in Pakistan, Hindi in India…), which the app sets on its first
/// launch (`KeyboardLanguageSetup`). The globe button in the keyboard's toolbar moves to the
/// next language on the list.
enum KeyboardLanguages {
    private static let enabledKey = "NKKeyboardLanguages"
    private static let activeKey = "NKActiveKeyboardLanguage"
    private static let tipCountKey = "NKLanguageTipShown"

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: KeyboardSharedState.appGroupIdentifier)
    }

    /// The languages turned on, in the globe's order, each once; English is always one of them
    /// (first when the list doesn't place it).
    static var enabled: [KeyboardLanguage] {
        get {
            withEnglish(defaults?.stringArray(forKey: enabledKey)?.compactMap(KeyboardLanguage.init(rawValue:)) ?? [])
        }
        set {
            let result = withEnglish(newValue)
            defaults?.set(result.map(\.rawValue), forKey: enabledKey)
            if !result.contains(active) {
                active = .english
            }
        }
    }

    private static func withEnglish(_ languages: [KeyboardLanguage]) -> [KeyboardLanguage] {
        var result: [KeyboardLanguage] = []
        for language in languages where !result.contains(language) {
            result.append(language)
        }
        if !result.contains(.english) {
            result.insert(.english, at: 0)
        }
        return result
    }

    /// Whether the app has set the languages yet (a new install has not).
    static var isSet: Bool {
        defaults?.stringArray(forKey: enabledKey) != nil
    }

    #if DEBUG
    /// Back to a new install's state (UI tests: `-NKNewInstall YES`).
    static func clear() {
        defaults?.removeObject(forKey: enabledKey)
        defaults?.removeObject(forKey: activeKey)
    }
    #endif

    /// Turns `language` on or off (English stays on).
    static func set(_ language: KeyboardLanguage, enabled isOn: Bool) {
        var languages = enabled
        if isOn {
            if !languages.contains(language) { languages.append(language) }
        } else if language != .english {
            languages.removeAll { $0 == language }
        }
        enabled = languages
    }

    /// The language the keyboard types in now: the last one picked, if it is still on.
    static var active: KeyboardLanguage {
        get {
            let stored = defaults?.string(forKey: activeKey).flatMap(KeyboardLanguage.init(rawValue:))
            guard let stored, enabled.contains(stored) else { return .english }
            return stored
        }
        set { defaults?.set(newValue.rawValue, forKey: activeKey) }
    }

    /// The language after `language` on the list, going round (the globe button's tap).
    static func next(after language: KeyboardLanguage) -> KeyboardLanguage {
        let languages = enabled
        guard let index = languages.firstIndex(of: language) else { return languages.first ?? .english }
        return languages[(index + 1) % languages.count]
    }

    /// How many times the keyboard has shown the "tap the globe to switch" tip.
    static var tipShownCount: Int {
        get { defaults?.integer(forKey: tipCountKey) ?? 0 }
        set { defaults?.set(newValue, forKey: tipCountKey) }
    }

    /// The tip shows the first few times the keyboard opens with more than one language.
    static let tipShowCount = 3
}
