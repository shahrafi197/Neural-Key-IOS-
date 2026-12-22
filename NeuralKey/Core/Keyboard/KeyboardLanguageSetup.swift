import Foundation

/// The keyboard's first languages, set once by the app: the app language (the phone's, or the
/// one chosen), English next on the globe, then the phone region's language (Urdu in Pakistan,
/// Hindi in India, Arabic in Saudi Arabia…). The keyboard starts in the app language.
///
/// - A phone in Pakistan set to English: English, then Urdu.
/// - A phone in Saudi Arabia set to Arabic: Arabic, then English. Set to Hindi: Hindi, English,
///   Arabic.
/// - A phone in Spain set to Spanish: Spanish, then English.
///
/// More are turned on in Home › Keyboards. See `KeyboardLanguages`.
@MainActor
enum KeyboardLanguageSetup {
    static func seedIfNeeded(appLanguage: AppLanguage) {
        #if DEBUG
        if let languages = LaunchOverrides.keyboardLanguages {
            // UI tests: these languages, starting in English, and the "tap the globe" tip only
            // when the test asks for it (`-NKLanguageTip YES`).
            KeyboardLanguages.enabled = languages
            KeyboardLanguages.active = .english
            KeyboardLanguages.tipShownCount = UserDefaults.standard.bool(forKey: "NKLanguageTip") ? 0 : KeyboardLanguages.tipShowCount
            return
        }
        if LaunchOverrides.isNewInstall {
            KeyboardLanguages.clear()
        }
        #endif
        guard !KeyboardLanguages.isSet else { return }
        let region = AppLanguage.forRegion(AppLanguage.deviceRegion)
            .flatMap { KeyboardLanguage(languageCode: $0.localizationCode) }
        let chosen = KeyboardLanguage(languageCode: appLanguage.localizationCode)
        KeyboardLanguages.enabled = [chosen, .english, region].compactMap { $0 }
        KeyboardLanguages.active = chosen ?? .english
    }

    /// The user chose an app language: the keyboard types in it from now on, first on the list
    /// with English next (the languages turned on before stay on, after them).
    static func add(appLanguage: AppLanguage) {
        guard let language = KeyboardLanguage(languageCode: appLanguage.localizationCode) else { return }
        var languages = KeyboardLanguages.enabled.filter { $0 != language && $0 != .english }
        languages.insert(contentsOf: language == .english ? [.english] : [language, .english], at: 0)
        KeyboardLanguages.enabled = languages
        KeyboardLanguages.active = language
    }
}
